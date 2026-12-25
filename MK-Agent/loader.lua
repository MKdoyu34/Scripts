-- loader.lua
-- MK-Agent entry point. Configure exactly ONE value below:
-- a GitHub directory URL such as:
--   https://github.com/USER/REPO/tree/BRANCH/MK-Agent
-- No per-module URLs. Set USE_LOCAL_IF_AVAILABLE = true to prefer
-- the local MK-Agent/ folder in the executor workspace.
-- This file is never loaded by itself (skipped case-insensitively).

local GITHUB_DIR_URL = "https://github.com/USER/REPO/tree/main/MK-Agent"
local USE_LOCAL_IF_AVAILABLE = true

local FALLBACK_MODULES = {
	"Cleanup.lua",
	"Config.lua",
	"Http.lua",
	"Providers.lua",
	"Tools.lua",
	"Agent.lua",
	"UI.lua",
}

local function trim(s)
	if type(s) ~= "string" then
		return ""
	end
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function detectHttpFn()
	local okSyn, synTbl = pcall(function()
		return syn
	end)
	if okSyn and type(synTbl) == "table" and type(synTbl.request) == "function" then
		return synTbl.request
	end
	local okG, g = pcall(function()
		return getgenv()
	end)
	if okG and type(g) == "table" then
		if type(g.request) == "function" then
			return g.request
		end
		if type(g.http_request) == "function" then
			return g.http_request
		end
	end
	if type(request) == "function" then
		return request
	end
	if type(http_request) == "function" then
		return http_request
	end
	local okHttp, httpTbl = pcall(function()
		return http
	end)
	if okHttp and type(httpTbl) == "table" and type(httpTbl.request) == "function" then
		return httpTbl.request
	end
	local okFlux, fluxTbl = pcall(function()
		return fluxus
	end)
	if okFlux and type(fluxTbl) == "table" and type(fluxTbl.request) == "function" then
		return fluxTbl.request
	end
	return nil
end

local function httpGet(url)
	local fn = detectHttpFn()
	if fn ~= nil then
		local ok, res = pcall(function()
			return fn({ Url = url, Method = "GET", Headers = {} })
		end)
		if ok and type(res) == "table" then
			local body = res.Body or res.body or ""
			local status = res.StatusCode or res.Status or 0
			if status >= 200 and status < 300 and type(body) == "string" and body ~= "" then
				return body
			end
			if type(body) == "string" and body ~= "" and status == 0 then
				return body
			end
		end
	end
	local ok, body = pcall(function()
		return game:HttpGet(url)
	end)
	if ok and type(body) == "string" and body ~= "" then
		return body
	end
	return nil
end

local function parseGithubUrl(url)
	local owner, repo, branch, path = url:match("^https?://github%.com/([^/]+)/([^/]+)/tree/([^/]+)/(.+)$")
	if owner == nil then
		return nil
	end
	return { owner = owner, repo = repo, branch = branch, path = path:gsub("/+$", "") }
end

local function hasFilesystem()
	return type(readfile) == "function" and type(listfiles) == "function"
end

local function listLocalModules()
	if not hasFilesystem() then
		return nil
	end
	local ok, files = pcall(function()
		return listfiles("MK-Agent")
	end)
	if not ok or type(files) ~= "table" then
		return nil
	end
	local out = {}
	for _, f in ipairs(files) do
		if type(f) == "string" then
			local lower = f:lower()
			if lower:sub(-4) == ".lua" then
				local name = f:match("([^/]+)$") or f
				if name:lower() ~= "loader.lua" then
					table.insert(out, name)
				end
			end
		end
	end
	if #out == 0 then
		return nil
	end
	return out
end

local function readLocalModule(name)
	local ok, raw = pcall(function()
		return readfile("MK-Agent/" .. name)
	end)
	if ok and type(raw) == "string" and raw ~= "" then
		return raw
	end
	return nil
end

local function listRemoteModules(parsed)
	local apiUrl = "https://api.github.com/repos/" .. parsed.owner .. "/" .. parsed.repo .. "/contents/" .. parsed.path .. "?ref=" .. parsed.branch
	local raw = httpGet(apiUrl)
	if raw == nil then
		return nil
	end
	local ok, decoded = pcall(function()
		return game:GetService("HttpService"):JSONDecode(raw)
	end)
	if not ok or type(decoded) ~= "table" then
		return nil
	end
	local out = {}
	for _, entry in ipairs(decoded) do
		if type(entry) == "table" and type(entry.name) == "string" then
			local lower = entry.name:lower()
			if lower:sub(-4) == ".lua" and lower ~= "loader.lua" then
				table.insert(out, entry.name)
			end
		end
	end
	if #out == 0 then
		return nil
	end
	return out
end

local function loadModuleSource(name, parsed, rawBase)
	if USE_LOCAL_IF_AVAILABLE and hasFilesystem() then
		local localRaw = readLocalModule(name)
		if localRaw ~= nil then
			return localRaw
		end
	end
	if parsed ~= nil and rawBase ~= nil then
		local url = rawBase .. "/" .. name
		local raw = httpGet(url)
		if raw ~= nil then
			return raw
		end
	end
	return nil
end

local function loadAndRequire(name, source)
	local chunk, err = loadstring(source)
	if chunk == nil then
		error("Failed to compile " .. name .. ": " .. tostring(err))
	end
	local ok, mod = pcall(chunk)
	if not ok then
		error("Failed to load " .. name .. ": " .. tostring(mod))
	end
	if type(mod) ~= "table" then
		error("Module " .. name .. " did not return a table.")
	end
	return mod
end

local function main()
	local okLoading, already = pcall(function()
		return getgenv().MKAgent_Loading
	end)
	if okLoading and already == true then
		error("MK-Agent is already loading.")
	end
	pcall(function()
		getgenv().MKAgent_Loading = true
	end)
	local success, result = pcall(function()
		local okCleanup, prev = pcall(function()
			return getgenv().MKAgent_Cleanup
		end)
		if okCleanup and type(prev) == "function" then
			pcall(prev)
		end
		local parsed = parseGithubUrl(GITHUB_DIR_URL)
		if parsed == nil then
			error("Invalid GITHUB_DIR_URL. Expected https://github.com/USER/REPO/tree/BRANCH/MK-Agent")
		end
		local rawBase = "https://raw.githubusercontent.com/" .. parsed.owner .. "/" .. parsed.repo .. "/" .. parsed.branch .. "/" .. parsed.path
		local moduleNames = nil
		if USE_LOCAL_IF_AVAILABLE then
			moduleNames = listLocalModules()
		end
		if moduleNames == nil then
			moduleNames = listRemoteModules(parsed)
		end
		if moduleNames == nil then
			moduleNames = FALLBACK_MODULES
		end
		local modules = {}
		for _, name in ipairs(moduleNames) do
			if name:lower() ~= "loader.lua" then
				local source = loadModuleSource(name, parsed, rawBase)
				if source == nil then
					error("Missing or unreadable file: " .. name)
				end
				local mod = loadAndRequire(name, source)
				modules[name] = mod
			end
		end
		local function need(name)
			local m = modules[name]
			if m == nil then
				error("Missing module: " .. name)
			end
			return m
		end
		local Cleanup = need("Cleanup.lua")
		local Config = need("Config.lua")
		local Http = need("Http.lua")
		local Providers = need("Providers.lua")
		local Tools = need("Tools.lua")
		local Agent = need("Agent.lua")
		local UI = need("UI.lua")
		Cleanup.Init()
		Config.Init(Cleanup)
		Http.Init(Cleanup)
		Providers.Init(Config, Cleanup, Http)
		Tools.Init(Config, Cleanup, Http)
		Agent.Init(Config, Providers, Tools, Cleanup, Http)
		UI.Init(Config, Providers, Tools, Agent, Cleanup, Http)
		Tools.SetUI(UI)
		Tools.SetAgent(Agent)
		Agent.SetUI(UI)
		UI.Mount()
		pcall(function()
			getgenv().MKAgent_Cleanup = function()
				pcall(function()
					UI.Destroy()
				end)
			end
		end)
		return true
	end)
	pcall(function()
		getgenv().MKAgent_Loading = false
	end)
	if not success then
		error("MK-Agent failed to load: " .. tostring(result))
	end
	return result
end

return main()
