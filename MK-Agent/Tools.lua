-- Tools.lua
-- Built-in tool implementations, JSON schema loading, TOOL_USE parsing
-- and parallel execution for MK-Agent.
-- Visuals stay in UI.lua; this module only drives logic and input.
-- This module returns a table and does nothing on load.

local Tools = {}

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

Tools._config = nil
Tools._cleanup = nil
Tools._http = nil
Tools._ui = nil
Tools._agent = nil
Tools._defs = {}
Tools._jsonSchemas = {}
Tools._jsonHandlers = {}

local function trim(s)
	if type(s) ~= "string" then
		return ""
	end
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function Tools.NormalizeName(name)
	if type(name) ~= "string" then
		return ""
	end
	local n = name:lower():gsub("-", "_"):gsub("%s+", "_")
	return n
end

function Tools.Init(config, cleanup, http)
	Tools._config = config
	Tools._cleanup = cleanup
	Tools._http = http
	Tools.RegisterBuiltins()
	Tools.ReloadJsonSchemas()
	return Tools
end

function Tools.SetUI(ui)
	Tools._ui = ui
end

function Tools.SetAgent(agent)
	Tools._agent = agent
end

function Tools.IsEnabled(name)
	local cfg = Tools._config.Get()
	if cfg.toolsEnabled == false then
		return false
	end
	local n = Tools.NormalizeName(name)
	if cfg.toolToggles[n] == false then
		return false
	end
	return true
end

function Tools.SetEnabled(name, enabled)
	local cfg = Tools._config.Get()
	cfg.toolToggles[Tools.NormalizeName(name)] = enabled
	Tools._config.Save()
end

function Tools.SetGlobalEnabled(enabled)
	local cfg = Tools._config.Get()
	cfg.toolsEnabled = enabled
	Tools._config.Save()
end

function Tools.List()
	return Tools._defs
end

function Tools.GetSchemas()
	local out = {}
	for _, d in ipairs(Tools._defs) do
		if Tools.IsEnabled(d.name) and type(d.run) == "function" then
			table.insert(out, {
				name = d.name,
				description = d.description or "",
				parameters = d.parameters or { type = "object", properties = {} },
			})
		end
	end
	return out
end

function Tools.ReloadJsonSchemas()
	-- Keep one definition per normalized name. Built-in registrations win;
	-- schema-only JSON entries are recreated below, while custom handlers
	-- are retained and reattached.
	local kept = {}
	local byName = {}
	for _, d in ipairs(Tools._defs) do
		local normalized = Tools.NormalizeName(d.name)
		if d.builtin == true and byName[normalized] == nil then
			table.insert(kept, d)
			byName[normalized] = d
		end
	end
	for _, d in ipairs(Tools._defs) do
		local normalized = Tools.NormalizeName(d.name)
		if d.builtin ~= true and type(d.run) == "function" and byName[normalized] == nil then
			table.insert(kept, d)
			byName[normalized] = d
		end
	end
	Tools._defs = kept
	Tools._jsonSchemas = {}
	if type(listfiles) ~= "function" then
		return Tools._jsonSchemas
	end
	local ok, files = pcall(function()
		return listfiles("MK-Agent/tools")
	end)
	if not ok or type(files) ~= "table" then
		return Tools._jsonSchemas
	end
	for _, f in ipairs(files) do
		if type(f) == "string" and f:lower():sub(-5) == ".json" then
			local okRead, raw = pcall(function()
				return readfile(f)
			end)
			if okRead and type(raw) == "string" then
				local decoded = Tools._http and Tools._http.TryDecodeJson(raw) or nil
				if type(decoded) == "table" and decoded.name then
					local normalized = Tools.NormalizeName(decoded.name)
					if normalized ~= "" then
						local parameters = decoded.parameters or decoded.input_schema or { type = "object", properties = {} }
						local def = byName[normalized]
						if def == nil then
							def = {
								name = normalized,
								description = tostring(decoded.description or "Custom JSON tool"),
								parameters = parameters,
								custom = true,
								builtin = false,
							}
							table.insert(Tools._defs, def)
							byName[normalized] = def
						else
							-- Update metadata without replacing run: this is the
							-- key difference between a schema and an executable tool.
							def.description = tostring(decoded.description or def.description or "")
							def.parameters = parameters
						end
						local handler = Tools._jsonHandlers[normalized]
						if type(handler) == "function" then
							def.run = handler
						end
						Tools._jsonSchemas[normalized] = def
					end
				end
			end
		end
	end
	return Tools._jsonSchemas
end

function Tools.RegisterTool(name, description, parameters, run)
	local normalized = Tools.NormalizeName(name)
	if normalized == "" or type(run) ~= "function" then
		return nil
	end
	for _, d in ipairs(Tools._defs) do
		if Tools.NormalizeName(d.name) == normalized then
			d.description = description or d.description or ""
			d.parameters = parameters or d.parameters or { type = "object", properties = {} }
			d.run = run
			if d.builtin == true then
				d.custom = false
			end
			Tools._jsonHandlers[normalized] = run
			return d
		end
	end
	local d = { name = normalized, description = description or "", parameters = parameters or { type = "object", properties = {} }, run = run, custom = true, builtin = false }
	table.insert(Tools._defs, d)
	Tools._jsonHandlers[normalized] = run
	return d
end

function Tools.AttachJsonHandler(name, run)
	local normalized = Tools.NormalizeName(name)
	if type(run) ~= "function" then
		return nil
	end
	Tools._jsonHandlers[normalized] = run
	local def = Tools._jsonSchemas[normalized] or Tools.FindDef(normalized)
	if def == nil then
		return nil
	end
	def.run = run
	return def
end

function Tools.EnsureJsonSchemas()
	if type(writefile) ~= "function" then
		return
	end
	pcall(function()
		if type(isfolder) == "function" and not isfolder("MK-Agent/tools") then
			makefolder("MK-Agent/tools")
		end
	end)
	for _, d in ipairs(Tools._defs) do
		-- Only create missing files. Never overwrite a user-edited schema.
		if d.builtin == true or type(d.run) == "function" then
			local path = "MK-Agent/tools/" .. d.name .. ".json"
			local okExists = false
			pcall(function()
				if type(isfile) == "function" then
					okExists = isfile(path)
				end
			end)
			if not okExists then
				local ok, raw = pcall(function()
					return HttpService:JSONEncode({ name = d.name, description = d.description, parameters = d.parameters })
				end)
				if ok then
					pcall(function()
						writefile(path, raw)
					end)
				end
			end
		end
	end
end

local function getLocalPlayer()
	local ok, lp = pcall(function()
		return Players.LocalPlayer
	end)
	if ok then
		return lp
	end
	return nil
end

local function getExecutorName()
	local ok, name = pcall(function()
		if type(identifyexecutor) == "function" then
			return identifyexecutor()
		end
		return "unknown"
	end)
	if ok then
		return tostring(name)
	end
	return "unknown"
end

local function truncate(s, maxChars)
	if type(s) ~= "string" then
		s = tostring(s)
	end
	maxChars = maxChars or 8000
	if #s > maxChars then
		return s:sub(1, maxChars) .. "\n... [truncated " .. tostring(#s - maxChars) .. " chars]"
	end
	return s
end

local function resolveRoot(path)
	if path == nil or path == "" or path == "game" then
		return game
	end
	local parts = {}
	for part in tostring(path):gmatch("[^%.]+") do
		table.insert(parts, part)
	end
	local cur = game
	for _, part in ipairs(parts) do
		local ok, found = pcall(function()
			return cur:FindFirstChild(part)
		end)
		if ok and found ~= nil then
			cur = found
		else
			local ok2, child = pcall(function()
				return cur[part]
			end)
			if ok2 and child ~= nil then
				cur = child
			else
				return nil
			end
		end
	end
	return cur
end

local function hasVim()
	local ok, vim = pcall(function()
		return game:GetService("VirtualInputManager")
	end)
	return ok and vim ~= nil
end

local function hasMouseApi()
	return type(mouse1click) == "function" or type(mousemoveabs) == "function" or type(mousemoverel) == "function"
end

local function getGuiInset()
	local ok, inset = pcall(function()
		return game:GetService("GuiService"):GetGuiInset()
	end)
	if ok and type(inset) == "table" then
		return inset
	end
	return Vector2.new(0, 0)
end

function Tools.RegisterBuiltins()
	Tools._defs = {}
	local function reg(name, description, parameters, run)
		table.insert(Tools._defs, { name = name, description = description, parameters = parameters, run = run, custom = false, builtin = true })
	end

	reg("ask_user", "Ask the user a question with 2 to 5 clickable options plus a custom answer box. Pauses the agent loop until answered.", {
		type = "object",
		properties = {
			question = { type = "string", description = "The question to ask the user." },
			options = { type = "array", description = "2 to 5 short option strings." },
		},
		required = { "question", "options" },
	}, function(args)
		if Tools._ui == nil or Tools._ui.AskUser == nil then
			return "ask_user is unavailable: UI is not ready."
		end
		local q = tostring(args.question or "Please choose an option.")
		local opts = args.options or {}
		if type(opts) ~= "table" then
			opts = { tostring(opts) }
		end
		return Tools._ui.AskUser(q, opts)
	end)

	reg("chat_compaction", "Compact older chat history into a concise summary to prevent context overflow. Call this when history is long.", {
		type = "object",
		properties = {
			reason = { type = "string", description = "Why compaction is needed." },
		},
	}, function(args)
		if Tools._agent ~= nil and Tools._agent.CompactHistory ~= nil then
			local ok, res = Tools._agent.CompactHistory(true)
			if ok then
				return res
			end
			return "Compaction failed: " .. tostring(res)
		end
		return "Compaction is unavailable: agent is not ready."
	end)

	reg("web_search", "Search the web with DuckDuckGo. No API key needed.", {
		type = "object",
		properties = {
			query = { type = "string", description = "Search query." },
			max_results = { type = "number", description = "Max results, default 5." },
		},
		required = { "query" },
	}, function(args)
		local query = tostring(args.query or "")
		if query == "" then
			return "web_search needs a query."
		end
		local maxResults = tonumber(args.max_results) or 5
		if maxResults < 1 then
			maxResults = 1
		end
		if maxResults > 10 then
			maxResults = 10
		end
		local url = "https://html.duckduckgo.com/html/?q=" .. HttpService:UrlEncode(query)
		local res = Tools._http.Get(url, { ["User-Agent"] = "Mozilla/5.0" })
		if res.success and res.body ~= "" then
			local lines = {}
			local count = 0
			for title, href, snippet in res.body:gmatch("result__a.-href=\"([^\"]+)\".->(.-)</a>.-result__snippet.-*>(.-)</a>") do
				count = count + 1
				if count > maxResults then
					break
				end
				local cleanTitle = tostring(title):gsub("<[^>]+>", ""):gsub("&amp;", "&"):gsub("&quot;", '"')
				local cleanSnippet = tostring(snippet):gsub("<[^>]+>", ""):gsub("&amp;", "&")
				table.insert(lines, tostring(count) .. ". " .. cleanTitle .. "\n   " .. tostring(href) .. "\n   " .. cleanSnippet)
			end
			if #lines > 0 then
				return truncate(table.concat(lines, "\n"), 8000)
			end
		end
		local fallbackUrl = "https://api.duckduckgo.com/?format=json&q=" .. HttpService:UrlEncode(query)
		local res2 = Tools._http.Get(fallbackUrl, {})
		if res2.success then
			local decoded = Tools._http.TryDecodeJson(res2.body)
			if decoded ~= nil then
				local lines = {}
				if decoded.AbstractText and decoded.AbstractText ~= "" then
					table.insert(lines, "Abstract: " .. tostring(decoded.AbstractText))
				end
				if type(decoded.RelatedTopics) == "table" then
					for _, t in ipairs(decoded.RelatedTopics) do
						if type(t) == "table" and t.Text then
							table.insert(lines, "- " .. tostring(t.Text))
							if #lines >= maxResults then
								break
							end
						end
					end
				end
				if #lines > 0 then
					return truncate(table.concat(lines, "\n"), 8000)
				end
			end
		end
		return "No results found for: " .. query
	end)

	reg("roblox_docs_search", "Search Roblox Creator Docs and Luau docs for Luau, Instances and Engine APIs.", {
		type = "object",
		properties = {
			query = { type = "string", description = "Docs search query." },
			max_results = { type = "number", description = "Max results, default 5." },
		},
		required = { "query" },
	}, function(args)
		local query = tostring(args.query or "")
		if query == "" then
			return "roblox_docs_search needs a query."
		end
		local maxResults = tonumber(args.max_results) or 5
		local scoped = query .. " site:create.roblox.com/docs OR site:luau.org"
		local url = "https://html.duckduckgo.com/html/?q=" .. HttpService:UrlEncode(scoped)
		local res = Tools._http.Get(url, { ["User-Agent"] = "Mozilla/5.0" })
		if res.success and res.body ~= "" then
			local lines = {}
			local count = 0
			for href, title in res.body:gmatch("result__a.-href=\"([^\"]+)\".->(.-)</a>") do
				count = count + 1
				if count > maxResults then
					break
				end
				local cleanTitle = tostring(title):gsub("<[^>]+>", ""):gsub("&amp;", "&")
				table.insert(lines, tostring(count) .. ". " .. cleanTitle .. "\n   " .. tostring(href))
			end
			if #lines > 0 then
				return truncate(table.concat(lines, "\n"), 8000)
			end
		end
		return "No docs results found for: " .. query
	end)

	reg("web_fetch", "Fetch a URL with HTTP GET and return truncated text.", {
		type = "object",
		properties = {
			url = { type = "string", description = "Full URL to fetch." },
			max_chars = { type = "number", description = "Max chars to return, default 8000." },
		},
		required = { "url" },
	}, function(args)
		local url = tostring(args.url or "")
		if url == "" then
			return "web_fetch needs a url."
		end
		local maxChars = tonumber(args.max_chars) or 8000
		local res = Tools._http.Get(url, { ["User-Agent"] = "Mozilla/5.0" })
		if not res.success then
			return "Fetch failed: " .. tostring(res.error or res.body)
		end
		return truncate(res.body, maxChars)
	end)

	reg("get_game_info", "Snapshot of PlaceId, GameId, JobId, player count, gravity, time of day, executor and API flags.", {
		type = "object",
		properties = {},
	}, function()
		local lp = getLocalPlayer()
		local lines = {}
		table.insert(lines, "PlaceId=" .. tostring(game.PlaceId))
		table.insert(lines, "GameId=" .. tostring(game.GameId))
		table.insert(lines, "JobId=" .. tostring(game.JobId))
		local okVer, ver = pcall(function()
			return game.PlaceVersion
		end)
		if okVer then
			table.insert(lines, "PlaceVersion=" .. tostring(ver))
		end
		local okCount, count = pcall(function()
			return #Players:GetPlayers()
		end)
		if okCount then
			table.insert(lines, "Players=" .. tostring(count))
		end
		local okMax, maxP = pcall(function()
			return Players.MaxPlayers
		end)
		if okMax then
			table.insert(lines, "MaxPlayers=" .. tostring(maxP))
		end
		local okGrav, grav = pcall(function()
			return Workspace.Gravity
		end)
		if okGrav then
			table.insert(lines, "Gravity=" .. tostring(grav))
		end
		local okTime, tod = pcall(function()
			return game:GetService("Lighting").ClockTime
		end)
		if okTime then
			table.insert(lines, "ClockTime=" .. tostring(tod))
		end
		table.insert(lines, "Executor=" .. getExecutorName())
		table.insert(lines, "httpRequest=" .. tostring(Tools._http.HasExecutorRequest()))
		table.insert(lines, "writefile=" .. tostring(type(writefile) == "function"))
		table.insert(lines, "decompile=" .. tostring(type(decompile) == "function"))
		table.insert(lines, "virtualInput=" .. tostring(hasVim()))
		table.insert(lines, "mouse1click=" .. tostring(type(mouse1click) == "function"))
		if lp ~= nil then
			table.insert(lines, "LocalPlayer=" .. lp.Name)
		end
		return table.concat(lines, "\n")
	end)

	reg("get_player_info", "Info for LocalPlayer or a matched username: name, team, health, position, backpack.", {
		type = "object",
		properties = {
			username = { type = "string", description = "Username to match. Empty = LocalPlayer." },
		},
	}, function(args)
		local target = nil
		local username = trim(tostring(args.username or ""))
		if username == "" then
			target = getLocalPlayer()
		else
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr.Name:lower() == username:lower() or plr.DisplayName:lower() == username:lower() then
					target = plr
					break
				end
			end
		end
		if target == nil then
			return "Player not found: " .. username
		end
		local lines = {}
		table.insert(lines, "Name=" .. target.Name)
		table.insert(lines, "DisplayName=" .. target.DisplayName)
		table.insert(lines, "UserId=" .. tostring(target.UserId))
		if target.Team then
			table.insert(lines, "Team=" .. target.Team.Name)
		else
			table.insert(lines, "Team=nil")
		end
		local char = target.Character
		if char ~= nil then
			local hum = char:FindFirstChildOfClass("Humanoid")
			if hum ~= nil then
				table.insert(lines, "Health=" .. tostring(math.floor(hum.Health)) .. "/" .. tostring(math.floor(hum.MaxHealth)))
			end
			local root = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
			if root ~= nil then
				table.insert(lines, "Position=" .. tostring(root.Position))
			end
		else
			table.insert(lines, "Character=nil")
		end
		local backpack = target:FindFirstChildOfClass("Backpack")
		if backpack ~= nil then
			local items = {}
			for _, tool in ipairs(backpack:GetChildren()) do
				table.insert(items, tool.Name)
			end
			table.insert(lines, "Backpack=" .. table.concat(items, ", "))
		else
			table.insert(lines, "Backpack=nil")
		end
		return table.concat(lines, "\n")
	end)

	reg("get_performance_stats", "FPS estimate, server ping and memory usage.", {
		type = "object",
		properties = {},
	}, function()
		local lines = {}
		local okFps, fps = pcall(function()
			return math.floor(1 / game:GetService("RunService").RenderStepped:Wait())
		end)
		if okFps and fps ~= nil and fps > 0 then
			table.insert(lines, "FPS~" .. tostring(fps))
		else
			table.insert(lines, "FPS=unknown")
		end
		local okPing, ping = pcall(function()
			return Players.LocalPlayer:GetNetworkPing() * 1000
		end)
		if okPing then
			table.insert(lines, "PingMs=" .. tostring(math.floor(ping)))
		end
		local okMem, mem = pcall(function()
			return collectgarbage("count")
		end)
		if okMem then
			table.insert(lines, "MemoryKB=" .. tostring(math.floor(mem)))
		end
		return table.concat(lines, "\n")
	end)

	reg("search_game_instances", "Scan a root path filtering by class and/or name query.", {
		type = "object",
		properties = {
			root = { type = "string", description = "Root path, e.g. Workspace, ReplicatedStorage. Empty = game." },
			class_name = { type = "string", description = "Class to match, e.g. Part, Model, RemoteEvent." },
			name_query = { type = "string", description = "Case-insensitive substring of Name." },
			limit = { type = "number", description = "Max results, default 50." },
		},
	}, function(args)
		local root = resolveRoot(tostring(args.root or ""))
		if root == nil then
			return "Root not found: " .. tostring(args.root or "")
		end
		local className = trim(tostring(args.class_name or ""))
		local nameQuery = trim(tostring(args.name_query or "")):lower()
		local limit = tonumber(args.limit) or 50
		if limit < 1 then
			limit = 1
		end
		if limit > 200 then
			limit = 200
		end
		local results = {}
		local function visit(inst)
			if #results >= limit then
				return
			end
			local matchClass = className == "" or inst:IsA(className)
			local matchName = nameQuery == "" or inst.Name:lower():find(nameQuery, 1, true) ~= nil
			if matchClass and matchName and inst ~= root then
				table.insert(results, inst:GetFullName() .. " [" .. inst.ClassName .. "]")
			end
			for _, child in ipairs(inst:GetChildren()) do
				if #results >= limit then
					break
				end
				visit(child)
			end
		end
		visit(root)
		if #results == 0 then
			return "No instances matched."
		end
		return truncate(table.concat(results, "\n"), 8000)
	end)

	reg("inspect_instance", "Full name, class, key properties, attributes and up to 40 children for a dot path.", {
		type = "object",
		properties = {
			path = { type = "string", description = "Dot path, e.g. Workspace.Part1" },
		},
		required = { "path" },
	}, function(args)
		local path = tostring(args.path or "")
		local inst = resolveRoot(path)
		if inst == nil then
			return "Instance not found: " .. path
		end
		local lines = {}
		table.insert(lines, "FullName=" .. inst:GetFullName())
		table.insert(lines, "ClassName=" .. inst.ClassName)
		table.insert(lines, "Name=" .. inst.Name)
		local okAttrs, attrs = pcall(function()
			return inst:GetAttributes()
		end)
		if okAttrs and type(attrs) == "table" then
			for k, v in pairs(attrs) do
				table.insert(lines, "Attr " .. tostring(k) .. "=" .. tostring(v))
			end
		end
		local children = inst:GetChildren()
		table.insert(lines, "Children=" .. tostring(#children))
		for i, child in ipairs(children) do
			if i > 40 then
				break
			end
			table.insert(lines, "  - " .. child.Name .. " [" .. child.ClassName .. "]")
		end
		if inst:IsA("BasePart") then
			table.insert(lines, "Position=" .. tostring(inst.Position))
			table.insert(lines, "Size=" .. tostring(inst.Size))
			table.insert(lines, "Anchored=" .. tostring(inst.Anchored))
		end
		return table.concat(lines, "\n")
	end)

	reg("get_script_source", "Read LuaSourceContainer source via decompile with max_chars limit.", {
		type = "object",
		properties = {
			path = { type = "string", description = "Dot path to the script." },
			max_chars = { type = "number", description = "Max chars, default 8000." },
		},
		required = { "path" },
	}, function(args)
		if type(decompile) ~= "function" then
			return "decompile is unavailable in this executor."
		end
		local inst = resolveRoot(tostring(args.path or ""))
		if inst == nil then
			return "Script not found: " .. tostring(args.path or "")
		end
		if not inst:IsA("LuaSourceContainer") then
			return "Target is not a LuaSourceContainer: " .. inst.ClassName
		end
		local maxChars = tonumber(args.max_chars) or 8000
		local ok, src = pcall(function()
			return decompile(inst)
		end)
		if not ok then
			return "decompile failed: " .. tostring(src)
		end
		return truncate(tostring(src), maxChars)
	end)

	reg("run_luau", "Run Luau code in a restricted environment and return captured print/warn logs or the result.", {
		type = "object",
		properties = {
			code = { type = "string", description = "Luau code to run. Game, filesystem and input globals are not exposed." },
		},
		required = { "code" },
	}, function(args)
		local code = tostring(args.code or "")
		if code == "" then
			return "run_luau needs code."
		end
		if type(loadstring) ~= "function" or type(setfenv) ~= "function" then
			return "run_luau requires loadstring and setfenv in this executor."
		end
		local logs = {}
		local function capture(...)
			local parts = {}
			for i = 1, select("#", ...) do
				table.insert(parts, tostring(select(i, ...)))
			end
			table.insert(logs, table.concat(parts, " "))
		end
		local result = nil
		local okRun = pcall(function()
			local fn, loadErr = loadstring(code)
			if fn == nil then
				error(loadErr or "loadstring failed")
			end
			local env = {
				math = math,
				string = string,
				table = table,
				tostring = tostring,
				tonumber = tonumber,
				type = type,
				pairs = pairs,
				ipairs = ipairs,
				select = select,
				unpack = unpack,
				print = capture,
				warn = capture,
			}
			setfenv(fn, env)
			result = fn()
		end)
		local out = {}
		if #logs > 0 then
			table.insert(out, "Logs:\n" .. table.concat(logs, "\n"))
		end
		if not okRun then
			table.insert(out, "Error: " .. tostring(result))
		elseif result ~= nil then
			table.insert(out, "Return: " .. tostring(result))
		end
		if #out == 0 then
			return "(no output)"
		end
		return truncate(table.concat(out, "\n"), 8000)
	end)

	reg("math_eval", "Evaluate a safe math expression.", {
		type = "object",
		properties = {
			expression = { type = "string", description = "Math expression, e.g. sqrt(16)+sin(pi/2)." },
		},
		required = { "expression" },
	}, function(args)
		local expr = tostring(args.expression or "")
		if expr == "" then
			return "math_eval needs an expression."
		end
		local allowed = {
			sin = math.sin, cos = math.cos, tan = math.tan,
			asin = math.asin, acos = math.acos, atan = math.atan,
			sqrt = math.sqrt, log = math.log, exp = math.exp,
			abs = math.abs, floor = math.floor, ceil = math.ceil,
			min = math.min, max = math.max, round = function(x) return math.floor(x + 0.5) end,
			pi = math.pi, e = math.exp(1),
		}
		local fn, loadErr = loadstring("return " .. expr)
		if fn == nil then
			return "Parse error: " .. tostring(loadErr)
		end
		setfenv(fn, allowed)
		local ok, res = pcall(fn)
		if not ok then
			return "Eval error: " .. tostring(res)
		end
		return tostring(res)
	end)

	reg("format_json", "Validate and normalize a JSON string.", {
		type = "object",
		properties = {
			json = { type = "string", description = "JSON string to format." },
		},
		required = { "json" },
	}, function(args)
		local raw = tostring(args.json or "")
		if raw == "" then
			return "format_json needs json."
		end
		local ok, decoded = pcall(function()
			return HttpService:JSONDecode(raw)
		end)
		if not ok then
			return "Invalid JSON: " .. tostring(decoded)
		end
		local okEnc, encoded = pcall(function()
			return HttpService:JSONEncode(decoded)
		end)
		if not okEnc then
			return "Encode failed: " .. tostring(encoded)
		end
		return encoded
	end)

	reg("create_file", "Create parent folders and write content inside workspace.", {
		type = "object",
		properties = {
			path = { type = "string", description = "File path inside workspace." },
			content = { type = "string", description = "File content." },
		},
		required = { "path", "content" },
	}, function(args)
		if type(writefile) ~= "function" then
			return "writefile is unavailable in this executor."
		end
		local path = tostring(args.path or "")
		local content = tostring(args.content or "")
		if path == "" then
			return "create_file needs a path."
		end
		local folder = path:match("^(.*)/[^/]+$")
		if folder ~= nil and folder ~= "" then
			pcall(function()
				if type(isfolder) == "function" and not isfolder(folder) then
					makefolder(folder)
				end
			end)
		end
		local ok, err = pcall(function()
			writefile(path, content)
		end)
		if not ok then
			return "Write failed: " .. tostring(err)
		end
		return "Wrote " .. tostring(#content) .. " bytes to " .. path
	end)

	reg("read_file", "Read file contents from workspace.", {
		type = "object",
		properties = {
			path = { type = "string", description = "File path." },
			max_chars = { type = "number", description = "Max chars, default 8000." },
		},
		required = { "path" },
	}, function(args)
		if type(readfile) ~= "function" then
			return "readfile is unavailable in this executor."
		end
		local path = tostring(args.path or "")
		if path == "" then
			return "read_file needs a path."
		end
		local ok, content = pcall(function()
			return readfile(path)
		end)
		if not ok then
			return "Read failed: " .. tostring(content)
		end
		return truncate(tostring(content), tonumber(args.max_chars) or 8000)
	end)

	reg("edit_file", "Overwrite, append, replace or rename a workspace file.", {
		type = "object",
		properties = {
			path = { type = "string", description = "File path." },
			mode = { type = "string", description = "overwrite, append, replace, rename." },
			content = { type = "string", description = "New content or append text." },
			find = { type = "string", description = "Text to find for replace mode." },
			replace = { type = "string", description = "Replacement text." },
			new_path = { type = "string", description = "Destination for rename mode." },
		},
		required = { "path", "mode" },
	}, function(args)
		if type(readfile) ~= "function" or type(writefile) ~= "function" then
			return "Filesystem APIs are unavailable in this executor."
		end
		local path = tostring(args.path or "")
		local mode = tostring(args.mode or "overwrite")
		if path == "" then
			return "edit_file needs a path."
		end
		if mode == "overwrite" then
			local ok, err = pcall(function()
				writefile(path, tostring(args.content or ""))
			end)
			if not ok then
				return "Overwrite failed: " .. tostring(err)
			end
			return "Overwrote " .. path
		elseif mode == "append" then
			local ok, err = pcall(function()
				if type(appendfile) == "function" then
					appendfile(path, tostring(args.content or ""))
				else
					local old = readfile(path)
					writefile(path, old .. tostring(args.content or ""))
				end
			end)
			if not ok then
				return "Append failed: " .. tostring(err)
			end
			return "Appended to " .. path
		elseif mode == "replace" then
			local okRead, old = pcall(function()
				return readfile(path)
			end)
			if not okRead then
				return "Read failed: " .. tostring(old)
			end
			local find = tostring(args.find or "")
			local replace = tostring(args.replace or "")
			if find == "" then
				return "replace mode needs find."
			end
			local newContent = tostring(old):gsub(find:gsub("(%W)", "%%%1"), replace:gsub("%%", "%%%%"))
			local okWrite, err = pcall(function()
				writefile(path, newContent)
			end)
			if not okWrite then
				return "Write failed: " .. tostring(err)
			end
			return "Replaced in " .. path
		elseif mode == "rename" then
			local newPath = tostring(args.new_path or "")
			if newPath == "" then
				return "rename mode needs new_path."
			end
			local okRead, content = pcall(function()
				return readfile(path)
			end)
			if not okRead then
				return "Read failed: " .. tostring(content)
			end
			local okWrite, err = pcall(function()
				writefile(newPath, content)
			end)
			if not okWrite then
				return "Write failed: " .. tostring(err)
			end
			pcall(function()
				if type(delfile) == "function" then
					delfile(path)
				end
			end)
			return "Renamed " .. path .. " to " .. newPath
		end
		return "Unknown mode: " .. mode
	end)

	reg("delete_file", "Delete a workspace file.", {
		type = "object",
		properties = {
			path = { type = "string", description = "File path." },
		},
		required = { "path" },
	}, function(args)
		if type(delfile) ~= "function" then
			return "delfile is unavailable in this executor."
		end
		local path = tostring(args.path or "")
		if path == "" then
			return "delete_file needs a path."
		end
		local ok, err = pcall(function()
			delfile(path)
		end)
		if not ok then
			return "Delete failed: " .. tostring(err)
		end
		return "Deleted " .. path
	end)

	reg("create_folder", "Create a folder in workspace.", {
		type = "object",
		properties = {
			path = { type = "string", description = "Folder path." },
		},
		required = { "path" },
	}, function(args)
		if type(makefolder) ~= "function" then
			return "makefolder is unavailable in this executor."
		end
		local path = tostring(args.path or "")
		if path == "" then
			return "create_folder needs a path."
		end
		local ok, err = pcall(function()
			makefolder(path)
		end)
		if not ok then
			return "Create folder failed: " .. tostring(err)
		end
		return "Created folder " .. path
	end)

	reg("edit_folder", "Recursively copy folder contents to new_path and remove old folder.", {
		type = "object",
		properties = {
			path = { type = "string", description = "Source folder." },
			new_path = { type = "string", description = "Destination folder." },
		},
		required = { "path", "new_path" },
	}, function(args)
		if type(listfiles) ~= "function" or type(readfile) ~= "function" or type(writefile) ~= "function" then
			return "Filesystem APIs are unavailable in this executor."
		end
		local src = tostring(args.path or "")
		local dst = tostring(args.new_path or "")
		if src == "" or dst == "" then
			return "edit_folder needs path and new_path."
		end
		pcall(function()
			if type(isfolder) == "function" and not isfolder(dst) then
				makefolder(dst)
			end
		end)
		local ok, files = pcall(function()
			return listfiles(src)
		end)
		if not ok or type(files) ~= "table" then
			return "List failed for " .. src
		end
		local count = 0
		for _, f in ipairs(files) do
			local name = tostring(f):match("([^/]+)$") or tostring(f)
			local dest = dst .. "/" .. name
			local okFile, isF = pcall(function()
				if type(isfile) == "function" then
					return isfile(f)
				end
				return false
			end)
			if okFile and isF then
				local okRead, content = pcall(function()
					return readfile(f)
				end)
				if okRead then
					pcall(function()
						writefile(dest, content)
					end)
					count = count + 1
				end
			end
		end
		pcall(function()
			if type(delfolder) == "function" then
				delfolder(src)
			end
		end)
		return "Copied " .. tostring(count) .. " files from " .. src .. " to " .. dst .. " and removed source."
	end)

	reg("delete_folder", "Delete a folder in workspace.", {
		type = "object",
		properties = {
			path = { type = "string", description = "Folder path." },
		},
		required = { "path" },
	}, function(args)
		if type(delfolder) ~= "function" then
			return "delfolder is unavailable in this executor."
		end
		local path = tostring(args.path or "")
		if path == "" then
			return "delete_folder needs a path."
		end
		local ok, err = pcall(function()
			delfolder(path)
		end)
		if not ok then
			return "Delete folder failed: " .. tostring(err)
		end
		return "Deleted folder " .. path
	end)

	reg("list_dir", "List files and subfolders in workspace.", {
		type = "object",
		properties = {
			path = { type = "string", description = "Folder path. Empty = workspace root." },
		},
	}, function(args)
		if type(listfiles) ~= "function" then
			return "listfiles is unavailable in this executor."
		end
		local path = tostring(args.path or "")
		if path == "" then
			path = "."
		end
		local ok, files = pcall(function()
			return listfiles(path)
		end)
		if not ok then
			return "List failed: " .. tostring(files)
		end
		if type(files) ~= "table" or #files == 0 then
			return "(empty)"
		end
		return truncate(table.concat(files, "\n"), 8000)
	end)

	reg("computer_mouse", "Move the visible AI cursor and click. Actions: move, move_relative, click, double_click, right_click, drag, scroll, hide.", {
		type = "object",
		properties = {
			action = { type = "string", description = "move, move_relative, click, double_click, right_click, drag, scroll, hide." },
			x = { type = "number", description = "Absolute X or drag start X." },
			y = { type = "number", description = "Absolute Y or drag start Y." },
			dx = { type = "number", description = "Relative X for move_relative/drag." },
			dy = { type = "number", description = "Relative Y for move_relative/drag." },
			x2 = { type = "number", description = "Drag end X." },
			y2 = { type = "number", description = "Drag end Y." },
			scroll = { type = "number", description = "Scroll amount." },
		},
		required = { "action" },
	}, function(args)
		local action = tostring(args.action or "move")
		local ui = Tools._ui
		if action == "hide" then
			if ui ~= nil and ui.SetCursorVisible ~= nil then
				ui.SetCursorVisible(false)
			end
			return "Cursor hidden."
		end
		if ui == nil or ui.MoveCursor == nil then
			return "computer_mouse is unavailable: the MK-Agent UI cursor is not ready. Input was NOT sent."
		end
		ui.SetCursorVisible(true)
		local curX, curY = 0, 0
		if ui.GetCursorPosition ~= nil then
			curX, curY = ui.GetCursorPosition()
		end
		local x = tonumber(args.x) or curX
		local y = tonumber(args.y) or curY
		local dx = tonumber(args.dx) or 0
		local dy = tonumber(args.dy) or 0
		local targetX, targetY = x, y
		if action == "move_relative" then
			targetX, targetY = curX + dx, curY + dy
		elseif action == "drag" then
			targetX, targetY = x, y
		end
		-- MoveCursor starts a tween. Wait for that tween before any input so
		-- the visible pointer and the actual hit point cannot get out of sync.
		ui.MoveCursor(targetX, targetY, false)
		task.wait(0.36)
		local inset = getGuiInset()
		local absX, absY = targetX + inset.X, targetY + inset.Y
		local didInput = false
		local detail = ""
		local lastError = ""
		local function tryInput(fn, label)
			local ok, err = pcall(fn)
			if ok then
				didInput = true
				detail = label
				return true
			end
			lastError = tostring(err)
			return false
		end
		if hasVim() then
			local okVim, vim = pcall(function()
				return game:GetService("VirtualInputManager")
			end)
			if okVim and vim ~= nil then
				if action == "move" or action == "move_relative" then
					tryInput(function()
						vim:SendMouseMoveEvent(absX, absY, game)
					end, "moved via VirtualInputManager")
				elseif action == "click" or action == "double_click" or action == "right_click" then
					tryInput(function()
						vim:SendMouseMoveEvent(absX, absY, game)
						local button = action == "right_click" and 1 or 0
						local repeats = action == "double_click" and 2 or 1
						for _ = 1, repeats do
							vim:SendMouseButtonEvent(absX, absY, button, true, game, 1)
							task.wait(0.05)
							vim:SendMouseButtonEvent(absX, absY, button, false, game, 1)
							task.wait(0.05)
						end
					end, action .. " via VirtualInputManager")
				elseif action == "drag" then
					local endX = tonumber(args.x2) or (targetX + dx)
					local endY = tonumber(args.y2) or (targetY + dy)
					local endAbsX, endAbsY = endX + inset.X, endY + inset.Y
					tryInput(function()
						vim:SendMouseMoveEvent(absX, absY, game)
						vim:SendMouseButtonEvent(absX, absY, 0, true, game, 1)
						for i = 1, 10 do
							local t = i / 10
							vim:SendMouseMoveEvent(absX + (endAbsX - absX) * t, absY + (endAbsY - absY) * t, game)
							task.wait(0.02)
						end
						vim:SendMouseButtonEvent(endAbsX, endAbsY, 0, false, game, 1)
					end, "dragged via VirtualInputManager")
				elseif action == "scroll" then
					tryInput(function()
						vim:SendMouseWheelEvent(absX, absY, tonumber(args.scroll) or 0, game)
					end, "scrolled via VirtualInputManager")
				end
			end
		end
		-- Older executors expose mouse functions instead of VirtualInputManager.
		-- Only claim success after the complete fallback sequence succeeds.
		if not didInput and hasMouseApi() then
			if (action == "move" or action == "move_relative") and type(mousemoveabs) == "function" then
				tryInput(function()
					mousemoveabs(absX, absY)
				end, "moved via mousemoveabs")
			elseif action == "click" and type(mouse1click) == "function" then
				tryInput(function()
					if type(mousemoveabs) == "function" then
						mousemoveabs(absX, absY)
						task.wait(0.1)
					end
					mouse1click()
				end, "clicked via mouse1click")
			elseif action == "right_click" and type(mouse2click) == "function" then
				tryInput(function()
					if type(mousemoveabs) == "function" then
						mousemoveabs(absX, absY)
						task.wait(0.1)
					end
					mouse2click()
				end, "right-clicked via mouse2click")
			elseif action == "double_click" and type(mouse1click) == "function" then
				tryInput(function()
					if type(mousemoveabs) == "function" then
						mousemoveabs(absX, absY)
						task.wait(0.1)
					end
					mouse1click()
					task.wait(0.08)
					mouse1click()
				end, "double-clicked via mouse1click")
			end
		end
		if didInput and (action == "click" or action == "double_click" or action == "right_click") and ui.CursorClickRipple ~= nil then
			ui.CursorClickRipple()
		end
		if didInput then
			return "computer_mouse " .. action .. " at (" .. tostring(math.floor(targetX)) .. "," .. tostring(math.floor(targetY)) .. "): " .. detail
		end
		local suffix = lastError ~= "" and (" Last input error: " .. lastError) or ""
		return "computer_mouse " .. action .. ": real input is unavailable or failed in this executor. The visual cursor moved, but input was NOT sent." .. suffix
	end)

	reg("computer_key", "Send keyboard events via VirtualInputManager with hold_seconds. Optionally move and click a field at x/y before typing.", {
		type = "object",
		properties = {
			key = { type = "string", description = "Key name, e.g. A, Enter, Space, LeftShift." },
			hold_seconds = { type = "number", description = "Hold duration, default 0.1." },
			text = { type = "string", description = "Text to type. If set, types the string." },
			x = { type = "number", description = "Optional field X; the AI cursor clicks here first." },
			y = { type = "number", description = "Optional field Y; the AI cursor clicks here first." },
		},
	}, function(args)
		local okVim, vim = pcall(function()
			return game:GetService("VirtualInputManager")
		end)
		if not okVim or vim == nil then
			return "computer_key: real input is unavailable in this executor (no VirtualInputManager). Input was NOT sent."
		end
		local ui = Tools._ui
		local function clickField(x, y)
			if ui == nil or ui.MoveCursor == nil then
				return false, "UI cursor is not ready"
			end
			ui.SetCursorVisible(true)
			ui.MoveCursor(x, y, false)
			task.wait(0.36)
			local inset = getGuiInset()
			local ok, err = pcall(function()
				vim:SendMouseMoveEvent(x + inset.X, y + inset.Y, game)
				vim:SendMouseButtonEvent(x + inset.X, y + inset.Y, 0, true, game, 1)
				task.wait(0.05)
				vim:SendMouseButtonEvent(x + inset.X, y + inset.Y, 0, false, game, 1)
			end)
			return ok, err
		end
		local text = tostring(args.text or "")
		if text ~= "" then
			local x = tonumber(args.x)
			local y = tonumber(args.y)
			if x == nil or y == nil then
				if ui == nil or ui.GetCursorPosition == nil then
					return "computer_key: provide x/y or initialize the AI cursor before typing. Text was NOT typed."
				end
				x, y = ui.GetCursorPosition()
			end
			local clicked, clickErr = clickField(x, y)
			if not clicked then
				return "computer_key: could not focus the target field: " .. tostring(clickErr) .. ". Text was NOT typed."
			end
			local plainKeys = {
				[" "] = "Space", ["\n"] = "Return", ["\t"] = "Tab",
				["0"] = "Zero", ["1"] = "One", ["2"] = "Two", ["3"] = "Three", ["4"] = "Four",
				["5"] = "Five", ["6"] = "Six", ["7"] = "Seven", ["8"] = "Eight", ["9"] = "Nine",
				["-"] = "Minus", ["="] = "Equals", [","] = "Comma", ["."] = "Period",
				["/"] = "Slash", [";"] = "Semicolon", ["'"] = "Quote", ["\\"] = "Backslash",
				["["] = "LeftBracket", ["]"] = "RightBracket", ["`"] = "Backtick",
			}
			local shiftedKeys = {
				["!"] = "One", ["@"] = "Two", ["#"] = "Three", ["$"] = "Four", ["%"] = "Five",
				["^"] = "Six", ["&"] = "Seven", ["*"] = "Eight", ["("] = "Nine", [")"] = "Zero",
				["_"] = "Minus", ["+"] = "Equals", ["<"] = "Comma", [">"] = "Period", ["?"] = "Slash",
				[":"] = "Semicolon", ["\""] = "Quote", ["|"] = "Backslash", ["{"] = "LeftBracket",
				["}"] = "RightBracket", ["~"] = "Backtick",
			}
			local events = {}
			for i = 1, #text do
				local ch = text:sub(i, i)
				local keyName = plainKeys[ch]
				local shift = false
				if keyName == nil and shiftedKeys[ch] ~= nil then
					keyName = shiftedKeys[ch]
					shift = true
				elseif keyName == nil and ch:match("%a") then
					keyName = ch:upper()
					shift = ch:match("%u") ~= nil
				end
				local keyCode = keyName ~= nil and Enum.KeyCode[keyName] or nil
				if keyCode == nil or keyCode == Enum.KeyCode.Unknown then
					return "computer_key: unsupported character " .. tostring(ch) .. ". No text was typed."
				end
				table.insert(events, { code = keyCode, shift = shift })
			end
			local sent = 0
			for _, event in ipairs(events) do
				local ok, err = pcall(function()
					if event.shift then
						vim:SendKeyEvent(true, Enum.KeyCode.LeftShift, false, game)
					end
					vim:SendKeyEvent(true, event.code, false, game)
					task.wait(0.03)
					vim:SendKeyEvent(false, event.code, false, game)
					if event.shift then
						vim:SendKeyEvent(false, Enum.KeyCode.LeftShift, false, game)
					end
				end)
				if not ok then
					return "computer_key: typed " .. tostring(sent) .. " of " .. tostring(#events) .. " characters before input failed: " .. tostring(err)
				end
				sent = sent + 1
				task.wait(0.02)
			end
			return "Typed " .. tostring(sent) .. " characters via VirtualInputManager after focusing the field."
		end
		local keyName = tostring(args.key or "")
		if keyName == "" then
			return "computer_key needs key or text."
		end
		if args.x ~= nil or args.y ~= nil then
			if tonumber(args.x) == nil or tonumber(args.y) == nil then
				return "computer_key: x and y must both be numbers. Key was NOT sent."
			end
			local clicked, clickErr = clickField(tonumber(args.x), tonumber(args.y))
			if not clicked then
				return "computer_key: could not focus the target field: " .. tostring(clickErr) .. ". Key was NOT sent."
			end
		end
		local hold = tonumber(args.hold_seconds) or 0.1
		hold = math.clamp(hold, 0.01, 5)
		local aliases = {
			enter = "Return", esc = "Escape", space = "Space", backspace = "Backspace",
			delete = "Delete", leftshift = "LeftShift", rightshift = "RightShift",
			leftctrl = "LeftControl", rightctrl = "RightControl",
		}
		local digitNames = { ["0"] = "Zero", ["1"] = "One", ["2"] = "Two", ["3"] = "Three", ["4"] = "Four", ["5"] = "Five", ["6"] = "Six", ["7"] = "Seven", ["8"] = "Eight", ["9"] = "Nine" }
		local normalized = aliases[keyName:lower()] or digitNames[keyName] or keyName
		if keyName == " " then
			normalized = "Space"
		end
		local keyCode = Enum.KeyCode[normalized] or Enum.KeyCode[normalized:upper()]
		if keyCode == nil or keyCode == Enum.KeyCode.Unknown then
			return "computer_key: unknown key " .. keyName .. ". Key was NOT sent."
		end
		local ok, err = pcall(function()
			vim:SendKeyEvent(true, keyCode, false, game)
			task.wait(hold)
			vim:SendKeyEvent(false, keyCode, false, game)
		end)
		if not ok then
			return "computer_key: input failed for " .. keyName .. ": " .. tostring(err)
		end
		return "Sent key " .. keyName .. " for " .. tostring(hold) .. "s via VirtualInputManager."
	end)

	Tools.EnsureJsonSchemas()
end

function Tools.FindDef(name)
	local n = Tools.NormalizeName(name)
	for _, d in ipairs(Tools._defs) do
		if Tools.NormalizeName(d.name) == n then
			return d
		end
	end
	return nil
end

function Tools.ExecuteDetailed(name, args)
	local def = Tools.FindDef(name)
	if def == nil then
		return "Unknown tool: " .. tostring(name), false
	end
	if not Tools.IsEnabled(def.name) then
		return "Tool is disabled: " .. def.name, false
	end
	if type(def.run) ~= "function" then
		return "Tool " .. def.name .. " has a JSON schema but no executable handler. Register it with Tools:RegisterTool.", false
	end
	local ok, res = pcall(function()
		return def.run(args or {})
	end)
	if not ok then
		return "Tool " .. def.name .. " error: " .. tostring(res), false
	end
	if res == nil then
		return "(no output)", true
	end
	return tostring(res), true
end

function Tools.Execute(name, args)
	local result = Tools.ExecuteDetailed(name, args)
	return result
end

function Tools.ExecuteParallel(calls)
	calls = calls or {}
	local results = {}
	local threads = {}
	for i, call in ipairs(calls) do
		call = call or {}
		results[i] = {
			id = call.id,
			name = call.name,
			args = call.args or {},
			result = "Tool did not return a result.",
			status = "error",
		}
		local okStart, thread = pcall(function()
			return task.spawn(function()
				local okRun, runErr = pcall(function()
					local out, ok = Tools.ExecuteDetailed(call.name, call.args or {})
					results[i] = {
						id = call.id,
						name = call.name,
						args = call.args or {},
						result = out,
						status = ok and "success" or "error",
					}
				end)
				if not okRun then
					results[i].result = "Tool thread error: " .. tostring(runErr)
					results[i].status = "error"
				end
			end)
		end)
		if okStart then
			threads[i] = thread
		else
			results[i].result = "Could not start tool thread: " .. tostring(thread)
		end
	end
	for i = 1, #calls do
		local thread = threads[i]
		if thread ~= nil then
			local okWait, waitErr = pcall(function()
				thread:wait()
			end)
			if not okWait then
				results[i].result = "Tool thread failed: " .. tostring(waitErr)
				results[i].status = "error"
			end
		end
	end
	return results
end

local function parseScalar(raw)
	local v = trim(raw)
	if v == "" then
		return ""
	end
	if (v:sub(1, 1) == '"' and v:sub(-1) == '"') or (v:sub(1, 1) == "'" and v:sub(-1) == "'") then
		return v:sub(2, -2)
	end
	local lower = v:lower()
	if lower == "true" then
		return true
	elseif lower == "false" then
		return false
	elseif lower == "nil" or lower == "null" then
		return nil
	end
	local num = tonumber(v)
	if num ~= nil then
		return num
	end
	return v
end

local function stripOuterQuotes(value)
	value = trim(value)
	if (value:sub(1, 1) == '"' and value:sub(-1) == '"') or (value:sub(1, 1) == "'" and value:sub(-1) == "'") then
		return value:sub(2, -2)
	end
	return value
end

function Tools.ParseToolUseBlocks(text)
	local calls = {}
	if type(text) ~= "string" or text == "" then
		return calls
	end
	local tagPattern = "<([%w_%.]+)>(.-)</([%w_%.]+)>"
	for block in text:gmatch("<TOOL_USE>(.-)</TOOL_USE>") do
		local toolName = block:match("use%.tool:%s*([%w_%-%.]+)")
		if toolName ~= nil and toolName ~= "" then
			local args = {}
			-- Read nested tags first. Lua patterns do not support regex-style
			-- backreferences, so compare the opening and closing captures.
			for openTag, body, closeTag in block:gmatch(tagPattern) do
				if openTag == closeTag then
					local key = openTag:gsub("%.", "_")
					if key == "query" then
						args[key] = stripOuterQuotes(body)
					else
						args[key] = parseScalar(body)
					end
				end
			end
			-- Remove nested tags and the tool declaration before reading scalar
			-- key/value assignments. This also handles the documented one-line form.
			local scalarText = block:gsub(tagPattern, function(openTag, body, closeTag)
				if openTag == closeTag then
					return " "
				end
				return ""
			end)
			scalarText = scalarText:gsub("use%.tool:%s*[%w_%-%.]+", " ")
			for line in (scalarText .. "\n"):gmatch("(.-)\n") do
				local trimmed = trim(line)
				if trimmed ~= "" and not trimmed:match("^<") then
					local key, value = trimmed:match("^([%w_%.]+)%s*=%s*(.+)$")
					if key == nil then
						key, value = trimmed:match("^([%w_%.]+)%s*:%s*(.+)$")
					end
					if key ~= nil and value ~= nil then
						args[key:gsub("%.", "_")] = parseScalar(value)
					end
				end
			end
			table.insert(calls, { name = Tools.NormalizeName(toolName), args = args })
		end
	end
	return calls
end

function Tools.FormatToolResults(results)
	local lines = {}
	for _, r in ipairs(results) do
		table.insert(lines, "Tool " .. tostring(r.name) .. " result:\n" .. tostring(r.result))
	end
	return table.concat(lines, "\n\n")
end

return Tools
