--====================================================================
-- OpenCode AI v2 • tools.lua
-- JSON Tool Schemas + Free DuckDuckGo, Roblox Docs, Game Info/Search,
-- get_script_source, Math, Luau, Filesystem, & Visible Computer-Use Mouse
--====================================================================

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local Stats = game:GetService("Stats")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local VirtualInputManager = nil
pcall(function()
    VirtualInputManager = game:GetService("VirtualInputManager")
end)

local Tools = {
    Loaded = {},
    RootFolder = "OpenCodeAI",
    ToolsFolder = "OpenCodeAI/tools",
    WorkspaceRoot = "OpenCodeAI/workspace",
    httpRequest = nil,
    fs = {},
    VirtualCursor = {
        Frame = nil,
        X = 400,
        Y = 300,
        Enabled = false,
    },
}

function Tools:Configure(opts)
    self.httpRequest = opts.httpRequest
    self.fs = opts.fs or {}
    self.RootFolder = opts.rootFolder or "OpenCodeAI"
    self.ToolsFolder = self.RootFolder .. "/tools"
    self.WorkspaceRoot = opts.workspaceRoot or (self.RootFolder .. "/workspace")
end

--// Visible AI Virtual Mouse Overlay (watch the AI slide & click!)
function Tools:AttachCursorGui(screenGui)
    local existing = screenGui:FindFirstChild("AI_VirtualMouse")
    if existing then existing:Destroy() end

    local cursor = Instance.new("Frame")
    cursor.Name = "AI_VirtualMouse"
    cursor.Size = UDim2.fromOffset(22, 22)
    cursor.Position = UDim2.fromOffset(self.VirtualCursor.X, self.VirtualCursor.Y)
    cursor.BackgroundColor3 = Color3.fromRGB(99, 102, 241)
    cursor.BackgroundTransparency = 0.25
    cursor.Visible = false
    cursor.ZIndex = 999
    cursor.Parent = screenGui

    local cr = Instance.new("UICorner")
    cr.CornerRadius = UDim.new(1, 0)
    cr.Parent = cursor

    local st = Instance.new("UIStroke")
    st.Color = Color3.fromRGB(255, 255, 255)
    st.Thickness = 2
    st.Parent = cursor

    local dot = Instance.new("Frame")
    dot.AnchorPoint = Vector2.new(0.5, 0.5)
    dot.Position = UDim2.fromScale(0.5, 0.5)
    dot.Size = UDim2.fromOffset(6, 6)
    dot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    dot.ZIndex = 1000
    dot.Parent = cursor
    local dr = Instance.new("UICorner")
    dr.CornerRadius = UDim.new(1, 0)
    dr.Parent = dot

    local tag = Instance.new("TextLabel")
    tag.Position = UDim2.fromOffset(24, 2)
    tag.Size = UDim2.fromOffset(58, 18)
    tag.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
    tag.BackgroundTransparency = 0.2
    tag.Font = Enum.Font.GothamBold
    tag.TextSize = 10
    tag.TextColor3 = Color3.fromRGB(255, 255, 255)
    tag.Text = "AI Cursor"
    tag.ZIndex = 1000
    tag.Parent = cursor
    local tr = Instance.new("UICorner")
    tr.CornerRadius = UDim.new(0, 5)
    tr.Parent = tag

    self.VirtualCursor.Frame = cursor
end

function Tools:AnimateCursor(x, y, doClick)
    local cur = self.VirtualCursor.Frame
    self.VirtualCursor.X = x
    self.VirtualCursor.Y = y
    if cur then
        cur.Visible = true
        local tw = TweenService:Create(
            cur,
            TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
            { Position = UDim2.fromOffset(x, y) }
        )
        tw:Play()
        if doClick then
            task.delay(0.33, function()
                if not cur or not cur.Parent then return end
                local ripple = Instance.new("Frame")
                ripple.AnchorPoint = Vector2.new(0.5, 0.5)
                ripple.Position = UDim2.fromScale(0.5, 0.5)
                ripple.Size = UDim2.fromOffset(10, 10)
                ripple.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
                ripple.BackgroundTransparency = 0.2
                ripple.ZIndex = 998
                ripple.Parent = cur
                local rc = Instance.new("UICorner")
                rc.CornerRadius = UDim.new(1, 0)
                rc.Parent = ripple
                TweenService:Create(
                    ripple,
                    TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
                    { Size = UDim2.fromOffset(48, 48), BackgroundTransparency = 1 }
                ):Play()
                task.delay(0.36, function()
                    if ripple and ripple.Parent then ripple:Destroy() end
                end)
            end)
        end
    end
end

--// Default JSON Tool Schemas
Tools.DefaultSchemas = {
    -- Web / Free No-Key Search & Roblox Docs
    {
        name = "web_search",
        category = "web",
        description = "Free no-API-key DuckDuckGo web search returning titles, URLs, and snippets.",
        parameters = {
            type = "object",
            properties = {
                query = { type = "string", description = "Search query." },
                max_results = { type = "number", description = "Max results (default 6)." },
            },
            required = { "query" },
        },
    },
    {
        name = "roblox_docs_search",
        category = "web",
        description = "Quickly search official Roblox Creator Hub docs and Luau docs for APIs, Instances, and optimizations (no API key needed).",
        parameters = {
            type = "object",
            properties = {
                query = { type = "string", description = "Roblox API, Instance, or Luau topic, e.g. 'TweenService EasingStyle' or 'Luau optimization'." },
            },
            required = { "query" },
        },
    },
    {
        name = "web_fetch",
        category = "web",
        description = "Fetch raw text/HTML/JSON from an HTTP/HTTPS URL.",
        parameters = {
            type = "object",
            properties = {
                url = { type = "string", description = "Target URL." },
                max_chars = { type = "number", description = "Max chars (default 4000)." },
            },
            required = { "url" },
        },
    },
    -- Information & Game Info
    {
        name = "get_game_info",
        category = "game_info",
        description = "Get current Roblox game/server info (PlaceId, GameId, JobId, Gravity, TimeOfDay, PlayerCount, Executor capabilities).",
        parameters = { type = "object", properties = {} },
    },
    {
        name = "get_player_info",
        category = "game_info",
        description = "Get info about the LocalPlayer or a named player in the server (UserId, Team, Health, Position, Backpack).",
        parameters = {
            type = "object",
            properties = {
                username = { type = "string", description = "Optional player name (defaults to LocalPlayer)." },
            },
        },
    },
    {
        name = "get_performance_stats",
        category = "game_info",
        description = "Get client FPS estimate, ping (ms), and total memory usage (MB).",
        parameters = { type = "object", properties = {} },
    },
    -- Game Search & Script Inspection
    {
        name = "search_game_instances",
        category = "game_search",
        description = "Search the Roblox DataModel for Parts, Models, LocalScripts, ModuleScripts, RemoteEvents, etc.",
        parameters = {
            type = "object",
            properties = {
                root = { type = "string", description = "Root service path (default 'game.Workspace', or 'game', 'game.ReplicatedStorage', 'game.Players')." },
                class_name = { type = "string", description = "Optional ClassName filter using IsA(), e.g. 'LocalScript', 'BasePart', 'RemoteEvent'." },
                name_query = { type = "string", description = "Optional case-insensitive name substring." },
                max_results = { type = "number", description = "Max matches to return (default 25)." },
            },
        },
    },
    {
        name = "inspect_instance",
        category = "game_search",
        description = "Inspect children, attributes, and key properties of an instance by path (e.g. 'game.Workspace.Baseplate').",
        parameters = {
            type = "object",
            properties = {
                path = { type = "string", description = "Dot-separated instance path." },
            },
            required = { "path" },
        },
    },
    {
        name = "get_script_source",
        category = "game_search",
        description = "Read source code of a LocalScript or ModuleScript using executor decompile() if supported.",
        parameters = {
            type = "object",
            properties = {
                path = { type = "string", description = "Dot-separated path to the script." },
                max_chars = { type = "number", description = "Max chars (default 4000)." },
            },
            required = { "path" },
        },
    },
    -- Code & Math
    {
        name = "run_luau",
        category = "code",
        description = "Execute a Luau snippet and capture printed output and return value.",
        parameters = {
            type = "object",
            properties = { code = { type = "string", description = "Luau source code." } },
            required = { "code" },
        },
    },
    {
        name = "math_eval",
        category = "math",
        description = "Safely evaluate a math expression (+ - * / ^ % sqrt sin cos tan abs floor ceil round log exp min max pi e).",
        parameters = {
            type = "object",
            properties = { expression = { type = "string", description = "Math expression." } },
            required = { "expression" },
        },
    },
    {
        name = "format_json",
        category = "code",
        description = "Validate and normalize a JSON string.",
        parameters = {
            type = "object",
            properties = { json_text = { type = "string", description = "Raw JSON string." } },
            required = { "json_text" },
        },
    },
    -- Filesystem
    {
        name = "create_file",
        category = "filesystem",
        description = "Create a new file inside the executor workspace.",
        parameters = {
            type = "object",
            properties = {
                path = { type = "string", description = "Relative or full workspace path." },
                content = { type = "string", description = "File contents." },
            },
            required = { "path", "content" },
        },
    },
    {
        name = "read_file",
        category = "filesystem",
        description = "Read an existing workspace file.",
        parameters = {
            type = "object",
            properties = { path = { type = "string", description = "File path." } },
            required = { "path" },
        },
    },
    {
        name = "edit_file",
        category = "filesystem",
        description = "Edit a file: overwrite, append, replace, or rename/move.",
        parameters = {
            type = "object",
            properties = {
                path = { type = "string", description = "File path." },
                action = { type = "string", description = "overwrite | append | replace | rename" },
                content = { type = "string", description = "Content for overwrite/append." },
                find_text = { type = "string", description = "Text to find for replace." },
                replace_text = { type = "string", description = "Replacement text." },
                new_path = { type = "string", description = "Destination path for rename." },
            },
            required = { "path", "action" },
        },
    },
    {
        name = "delete_file",
        category = "filesystem",
        description = "Delete a file from the workspace.",
        parameters = {
            type = "object",
            properties = { path = { type = "string", description = "File path." } },
            required = { "path" },
        },
    },
    {
        name = "create_folder",
        category = "filesystem",
        description = "Create a folder in the workspace.",
        parameters = {
            type = "object",
            properties = { path = { type = "string", description = "Folder path." } },
            required = { "path" },
        },
    },
    {
        name = "edit_folder",
        category = "filesystem",
        description = "Rename/move a folder by copying contents to new_path and removing the old folder.",
        parameters = {
            type = "object",
            properties = {
                path = { type = "string", description = "Source folder." },
                new_path = { type = "string", description = "Destination folder." },
            },
            required = { "path", "new_path" },
        },
    },
    {
        name = "delete_folder",
        category = "filesystem",
        description = "Delete a folder from the workspace.",
        parameters = {
            type = "object",
            properties = { path = { type = "string", description = "Folder path." } },
            required = { "path" },
        },
    },
    {
        name = "list_dir",
        category = "filesystem",
        description = "List files and folders inside a workspace directory.",
        parameters = {
            type = "object",
            properties = { path = { type = "string", description = "Folder path (defaults to workspace root)." } },
        },
    },
    -- Computer-Use / Device-Use (Visible Virtual Mouse + VirtualInputManager)
    {
        name = "computer_mouse",
        category = "device_use",
        description = "Move the visible AI virtual mouse cursor (absolute x,y or relative dx,dy) and optionally click (left/right). You will see the cursor slide smoothly on screen.",
        parameters = {
            type = "object",
            properties = {
                action = { type = "string", description = "move | click | move_relative | right_click | hide" },
                x = { type = "number", description = "Screen X coordinate." },
                y = { type = "number", description = "Screen Y coordinate." },
                dx = { type = "number", description = "Relative X offset (e.g. -150 slides left)." },
                dy = { type = "number", description = "Relative Y offset." },
            },
            required = { "action" },
        },
    },
    {
        name = "computer_key",
        category = "device_use",
        description = "Send a keyboard key tap using VirtualInputManager (e.g. 'Space', 'E', 'Return').",
        parameters = {
            type = "object",
            properties = {
                key = { type = "string", description = "Enum.KeyCode name." },
                hold_seconds = { type = "number", description = "Optional hold time (default 0.05)." },
            },
            required = { "key" },
        },
    },
}

--// Helpers
function Tools:EnsureFolder(path)
    if self.fs.isfolder and self.fs.makefolder and not self.fs.isfolder(path) then
        pcall(self.fs.makefolder, path)
    end
end

function Tools:NormalizePath(p)
    p = tostring(p or ""):gsub("\\", "/"):gsub("^/+", "")
    if p == "" then return self.WorkspaceRoot end
    if p:sub(1, #self.RootFolder) == self.RootFolder then return p end
    return self.WorkspaceRoot .. "/" .. p
end

local function ensureParentFolders(self, filePath)
    local parts = string.split(filePath, "/")
    local cur = ""
    for i = 1, #parts - 1 do
        cur = (cur == "") and parts[i] or (cur .. "/" .. parts[i])
        self:EnsureFolder(cur)
    end
end

local function resolveInstancePath(pathStr)
    local clean = tostring(pathStr or "game.Workspace"):gsub("^game%.", "")
    if clean == "game" or clean == "" then return game end
    local cur = game
    for seg in string.gmatch(clean, "[^%.]+") do
        if not cur then return nil end
        local ok, child = pcall(function() return cur:FindFirstChild(seg) end)
        if not ok or not child then
            local okS, svc = pcall(function() return cur:GetService(seg) end)
            if okS and svc then
                cur = svc
            else
                return nil
            end
        else
            cur = child
        end
    end
    return cur
end

local function stripHtml(s)
    s = tostring(s or "")
    s = s:gsub("<[^>]+>", "")
    s = s:gsub("&amp;", "&"):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"'):gsub("&#x27;", "'")
    s = s:gsub("%s+", " ")
    return s:match("^%s*(.-)%s*$") or ""
end

local function duckDuckGoSearch(self, query, maxResults)
    maxResults = math.clamp(tonumber(maxResults) or 6, 1, 12)
    local encoded = HttpService:UrlEncode(tostring(query or ""))
    local results = {}

    local function httpGet(url)
        if self.httpRequest then
            local ok, res = pcall(self.httpRequest, {
                Url = url,
                Method = "GET",
                Headers = { ["User-Agent"] = "Mozilla/5.0 RobloxOpenCodeAI" },
            })
            if ok and res and res.Body then return res.Body end
        end
        local ok, raw = pcall(function() return game:HttpGet(url) end)
        if ok then return raw end
        return nil
    end

    -- 1. Try DuckDuckGo HTML endpoint (no API key, returns real links + snippets)
    local html = httpGet("https://html.duckduckgo.com/html/?q=" .. encoded)
    if html and #html > 200 then
        for link, title in html:gmatch('<a[^>]+class="result__a"[^>]+href="([^"]+)"[^>]*>(.-)</a>') do
            if #results >= maxResults then break end
            local decodedUrl = link:match("uddg=([^&]+)")
            if decodedUrl then decodedUrl = HttpService:UrlDecode(decodedUrl) end
            table.insert(results, {
                title = stripHtml(title),
                url = decodedUrl or link,
            })
        end
        local i = 1
        for snip in html:gmatch('<a[^>]+class="result__snippet"[^>]*>(.-)</a>') do
            if results[i] then
                results[i].snippet = stripHtml(snip)
                i += 1
            end
        end
    end

    -- 2. Fallback to DuckDuckGo Instant Answer JSON API (still free, no key)
    if #results == 0 then
        local jsonBody = httpGet("https://api.duckduckgo.com/?q=" .. encoded .. "&format=json&no_html=1&skip_disambig=1")
        if jsonBody then
            local ok, data = pcall(function() return HttpService:JSONDecode(jsonBody) end)
            if ok and type(data) == "table" then
                if data.AbstractText and data.AbstractText ~= "" then
                    table.insert(results, { title = data.Heading or "Summary", snippet = data.AbstractText, url = data.AbstractURL })
                end
                if type(data.RelatedTopics) == "table" then
                    for j = 1, math.min(maxResults, #data.RelatedTopics) do
                        local t = data.RelatedTopics[j]
                        if t and t.Text then
                            table.insert(results, { snippet = t.Text, url = t.FirstURL })
                        end
                    end
                end
            end
        end
    end

    return { query = query, engine = "DuckDuckGo (No Key)", count = #results, results = results }
end

local function evalMathSafe(expr)
    local env = {
        abs = math.abs, acos = math.acos, asin = math.asin, atan = math.atan,
        atan2 = math.atan2, ceil = math.ceil, cos = math.cos, deg = math.deg,
        exp = math.exp, floor = math.floor, fmod = math.fmod, log = math.log,
        log10 = math.log10, max = math.max, min = math.min, pi = math.pi,
        pow = math.pow, rad = math.rad, random = math.random, sin = math.sin,
        sqrt = math.sqrt, tan = math.tan, e = math.exp(1),
        round = function(x, d)
            local m = 10 ^ (d or 0)
            return math.floor(x * m + 0.5) / m
        end,
    }
    local sanitized = tostring(expr or ""):gsub("[^%w%s%+%-%*/%^%%%(%)%.,_]", "")
    local fn, err = loadstring("return (" .. sanitized .. ")")
    if not fn then return nil, "Syntax error: " .. tostring(err) end
    setfenv(fn, env)
    local ok, res = pcall(fn)
    if not ok then return nil, "Eval error: " .. tostring(res) end
    return res, nil
end

local function copyFolderRecursive(fs, src, dst, ensureFn)
    ensureFn(dst)
    local ok, items = pcall(fs.listfiles, src)
    if not ok or type(items) ~= "table" then return false, "Cannot list source folder" end
    for _, item in ipairs(items) do
        local norm = tostring(item):gsub("\\", "/")
        local name = norm:match("([^/]+)$") or norm
        local target = dst .. "/" .. name
        if fs.isfolder and fs.isfolder(item) then
            copyFolderRecursive(fs, item, target, ensureFn)
        elseif fs.isfile and fs.isfile(item) then
            fs.writefile(target, fs.readfile(item))
        end
    end
    return true, nil
end

function Tools:WriteDefaults()
    self:EnsureFolder(self.ToolsFolder)
    if not self.fs.writefile or not self.fs.isfile then return end
    for _, schema in ipairs(self.DefaultSchemas) do
        local p = self.ToolsFolder .. "/" .. schema.name .. ".json"
        if not self.fs.isfile(p) then
            pcall(function()
                self.fs.writefile(p, HttpService:JSONEncode(schema))
            end)
        end
    end
end

function Tools:LoadFromDisk()
    self:WriteDefaults()
    local loaded, seen = {}, {}
    if self.fs.listfiles and self.fs.readfile and self.fs.isfolder and self.fs.isfolder(self.ToolsFolder) then
        local ok, files = pcall(self.fs.listfiles, self.ToolsFolder)
        if ok and type(files) == "table" then
            for _, fpath in ipairs(files) do
                if tostring(fpath):sub(-5):lower() == ".json" then
                    local okR, dec = pcall(function() return HttpService:JSONDecode(self.fs.readfile(fpath)) end)
                    if okR and type(dec) == "table" and dec.name then
                        table.insert(loaded, dec)
                        seen[dec.name] = true
                    end
                end
            end
        end
    end
    for _, schema in ipairs(self.DefaultSchemas) do
        if not seen[schema.name] then
            table.insert(loaded, schema)
        end
    end
    table.sort(loaded, function(a, b)
        local ca, cb = tostring(a.category or ""), tostring(b.category or "")
        if ca == cb then return tostring(a.name) < tostring(b.name) end
        return ca < cb
    end)
    self.Loaded = loaded
    return loaded
end

function Tools:Execute(name, args)
    args = type(args) == "table" and args or {}
    local fs = self.fs

    if name == "web_search" then
        return duckDuckGoSearch(self, args.query, args.max_results)

    elseif name == "roblox_docs_search" then
        local q = "site:create.roblox.com/docs OR site:luau.org " .. tostring(args.query or "")
        return duckDuckGoSearch(self, q, 6)

    elseif name == "web_fetch" then
        local url = tostring(args.url or "")
        if url == "" then return { error = "Missing url" } end
        local maxChars = tonumber(args.max_chars) or 4000
        if self.httpRequest then
            local ok, res = pcall(self.httpRequest, { Url = url, Method = "GET" })
            if ok and res then
                local body = tostring(res.Body or "")
                return { status = res.StatusCode or 0, content = body:sub(1, maxChars), truncated = #body > maxChars }
            end
        end
        local ok, body = pcall(function() return game:HttpGet(url) end)
        if ok and body then
            body = tostring(body)
            return { status = 200, content = body:sub(1, maxChars), truncated = #body > maxChars }
        end
        return { error = "Fetch failed: " .. tostring(body) }

    elseif name == "get_game_info" then
        local execName = "Unknown"
        if typeof(identifyexecutor) == "function" then
            local ok, n = pcall(identifyexecutor)
            if ok and n then execName = tostring(n) end
        end
        return {
            placeId = game.PlaceId,
            gameId = game.GameId,
            jobId = game.JobId,
            placeVersion = game.PlaceVersion,
            playerCount = #Players:GetPlayers(),
            maxPlayers = Players.MaxPlayers,
            gravity = workspace.Gravity,
            timeOfDay = Lighting.TimeOfDay,
            executor = execName,
            capabilities = {
                httpRequest = self.httpRequest ~= nil,
                writefile = fs.writefile ~= nil,
                decompile = typeof(decompile) == "function",
                virtualInput = VirtualInputManager ~= nil,
                mouse1click = typeof(mouse1click) == "function",
            },
        }

    elseif name == "get_player_info" then
        local target = Players.LocalPlayer
        if args.username and args.username ~= "" then
            for _, p in ipairs(Players:GetPlayers()) do
                if p.Name:lower():find(tostring(args.username):lower(), 1, true) then
                    target = p
                    break
                end
            end
        end
        if not target then return { error = "Player not found" } end
        local char = target.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local bpItems = {}
        local bp = target:FindFirstChildOfClass("Backpack")
        if bp then
            for _, it in ipairs(bp:GetChildren()) do table.insert(bpItems, it.Name) end
        end
        return {
            name = target.Name,
            displayName = target.DisplayName,
            userId = target.UserId,
            team = target.Team and target.Team.Name or "None",
            health = hum and hum.Health or nil,
            maxHealth = hum and hum.MaxHealth or nil,
            position = hrp and tostring(hrp.Position) or nil,
            backpack = bpItems,
        }

    elseif name == "get_performance_stats" then
        local dt = RunService.RenderStepped:Wait()
        local fps = dt > 0 and math.floor(1 / dt + 0.5) or 0
        local ping = nil
        pcall(function()
            ping = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5)
        end)
        local memMb = nil
        pcall(function()
            memMb = math.floor(Stats:GetTotalMemoryUsageMb() * 10 + 0.5) / 10
        end)
        return { fps = fps, pingMs = ping, memoryMB = memMb }

    elseif name == "search_game_instances" then
        local root = resolveInstancePath(args.root or "game.Workspace")
        if not root then return { error = "Root path not found: " .. tostring(args.root) } end
        local cls = args.class_name and tostring(args.class_name) or ""
        local nq = args.name_query and tostring(args.name_query):lower() or ""
        local limit = math.clamp(tonumber(args.max_results) or 25, 1, 80)
        local matches = {}
        local ok, descs = pcall(function() return root:GetDescendants() end)
        if not ok then return { error = "Failed to scan descendants" } end
        for _, inst in ipairs(descs) do
            if #matches >= limit then break end
            local okCls = (cls == "") or inst:IsA(cls)
            local okName = (nq == "") or inst.Name:lower():find(nq, 1, true) ~= nil
            if okCls and okName then
                table.insert(matches, {
                    name = inst.Name,
                    className = inst.ClassName,
                    fullName = inst:GetFullName(),
                })
            end
        end
        return { root = root:GetFullName(), count = #matches, matches = matches }

    elseif name == "inspect_instance" then
        local inst = resolveInstancePath(args.path)
        if not inst then return { error = "Instance not found: " .. tostring(args.path) } end
        local children = {}
        for i, ch in ipairs(inst:GetChildren()) do
            if i > 40 then break end
            table.insert(children, { name = ch.Name, className = ch.ClassName })
        end
        local attrs = {}
        pcall(function() attrs = inst:GetAttributes() end)
        local props = {}
        if inst:IsA("BasePart") then
            props.Position = tostring(inst.Position)
            props.Size = tostring(inst.Size)
            props.Anchored = inst.Anchored
            props.CanCollide = inst.CanCollide
        elseif inst:IsA("LuaSourceContainer") then
            props.Disabled = inst:IsA("LocalScript") and inst.Disabled or nil
        end
        return {
            fullName = inst:GetFullName(),
            className = inst.ClassName,
            properties = props,
            attributes = attrs,
            children = children,
        }

    elseif name == "get_script_source" then
        local inst = resolveInstancePath(args.path)
        if not inst then return { error = "Script not found: " .. tostring(args.path) } end
        if not inst:IsA("LuaSourceContainer") then
            return { error = "Target is not a script (" .. inst.ClassName .. ")" }
        end
        if typeof(decompile) ~= "function" then
            return { error = "Executor does not provide decompile() for get_script_source" }
        end
        local maxChars = tonumber(args.max_chars) or 4000
        local ok, src = pcall(decompile, inst)
        if not ok then return { error = "decompile failed: " .. tostring(src) } end
        src = tostring(src or "")
        return { path = inst:GetFullName(), source = src:sub(1, maxChars), truncated = #src > maxChars }

    elseif name == "math_eval" then
        local res, err = evalMathSafe(args.expression)
        if err then return { error = err } end
        return { expression = args.expression, result = res }

    elseif name == "run_luau" then
        local logs = {}
        local env = setmetatable({
            print = function(...)
                local parts = {}
                for i = 1, select("#", ...) do table.insert(parts, tostring(select(i, ...))) end
                table.insert(logs, table.concat(parts, "\t"))
            end,
            warn = function(...)
                local parts = {}
                for i = 1, select("#", ...) do table.insert(parts, tostring(select(i, ...))) end
                table.insert(logs, "[WARN] " .. table.concat(parts, "\t"))
            end,
        }, { __index = getfenv(0) })
        local fn, cerr = loadstring(tostring(args.code or ""))
        if not fn then return { error = "Compile error: " .. tostring(cerr) } end
        setfenv(fn, env)
        local ok, ret = pcall(fn)
        if not ok then return { error = "Runtime error: " .. tostring(ret), logs = logs } end
        return { success = true, returnValue = tostring(ret), logs = logs }

    elseif name == "format_json" then
        local ok, dec = pcall(function() return HttpService:JSONDecode(tostring(args.json_text or "")) end)
        if not ok then return { valid = false, error = tostring(dec) } end
        return { valid = true, parsed = HttpService:JSONEncode(dec) }

    elseif name == "create_file" then
        if not fs.writefile then return { error = "Executor lacks writefile" } end
        local p = self:NormalizePath(args.path)
        ensureParentFolders(self, p)
        local ok, err = pcall(fs.writefile, p, tostring(args.content or ""))
        if not ok then return { error = tostring(err) } end
        if p:sub(1, #self.ToolsFolder) == self.ToolsFolder then self:LoadFromDisk() end
        return { success = true, path = p }

    elseif name == "read_file" then
        if not fs.readfile or not fs.isfile then return { error = "Executor lacks readfile" } end
        local p = self:NormalizePath(args.path)
        if not fs.isfile(p) then return { error = "File not found: " .. p } end
        local ok, content = pcall(fs.readfile, p)
        if not ok then return { error = tostring(content) } end
        return { path = p, content = content }

    elseif name == "edit_file" then
        if not fs.readfile or not fs.writefile or not fs.isfile then return { error = "Executor lacks file edit APIs" } end
        local p = self:NormalizePath(args.path)
        if not fs.isfile(p) then return { error = "File not found: " .. p } end
        local action = tostring(args.action or "overwrite"):lower()
        if action == "overwrite" then
            fs.writefile(p, tostring(args.content or ""))
            return { success = true, action = "overwrite", path = p }
        elseif action == "append" then
            if fs.appendfile then fs.appendfile(p, tostring(args.content or "")) else fs.writefile(p, fs.readfile(p) .. tostring(args.content or "")) end
            return { success = true, action = "append", path = p }
        elseif action == "replace" then
            local src = fs.readfile(p)
            local findStr = tostring(args.find_text or "")
            if findStr == "" then return { error = "Missing find_text" } end
            local esc = findStr:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
            local updated, count = src:gsub(esc, tostring(args.replace_text or ""))
            fs.writefile(p, updated)
            return { success = true, action = "replace", path = p, replacements = count }
        elseif action == "rename" then
            if not args.new_path then return { error = "Missing new_path" } end
            local np = self:NormalizePath(args.new_path)
            ensureParentFolders(self, np)
            fs.writefile(np, fs.readfile(p))
            if fs.delfile then pcall(fs.delfile, p) end
            return { success = true, action = "rename", old_path = p, new_path = np }
        end
        return { error = "Unknown edit_file action: " .. action }

    elseif name == "delete_file" then
        if not fs.delfile then return { error = "Executor lacks delfile" } end
        local p = self:NormalizePath(args.path)
        local ok, err = pcall(fs.delfile, p)
        if not ok then return { error = tostring(err) } end
        return { success = true, deleted = p }

    elseif name == "create_folder" then
        if not fs.makefolder then return { error = "Executor lacks makefolder" } end
        local p = self:NormalizePath(args.path)
        local ok, err = pcall(fs.makefolder, p)
        if not ok then return { error = tostring(err) } end
        return { success = true, folder = p }

    elseif name == "edit_folder" then
        if not fs.listfiles or not fs.makefolder or not fs.writefile or not fs.readfile then
            return { error = "Executor lacks folder copy/move APIs" }
        end
        local src = self:NormalizePath(args.path)
        local dst = self:NormalizePath(args.new_path)
        local ok, err = copyFolderRecursive(fs, src, dst, function(fp) self:EnsureFolder(fp) end)
        if not ok then return { error = tostring(err) } end
        if fs.delfolder then pcall(fs.delfolder, src) end
        return { success = true, old_folder = src, new_folder = dst }

    elseif name == "delete_folder" then
        if not fs.delfolder then return { error = "Executor lacks delfolder" } end
        local p = self:NormalizePath(args.path)
        local ok, err = pcall(fs.delfolder, p)
        if not ok then return { error = tostring(err) } end
        return { success = true, deleted = p }

    elseif name == "list_dir" then
        if not fs.listfiles then return { error = "Executor lacks listfiles" } end
        local p = self:NormalizePath(args.path)
        self:EnsureFolder(p)
        local ok, items = pcall(fs.listfiles, p)
        if not ok then return { error = tostring(items) } end
        return { path = p, entries = items }

    elseif name == "computer_mouse" then
        local action = tostring(args.action or "move"):lower()
        if action == "hide" then
            if self.VirtualCursor.Frame then self.VirtualCursor.Frame.Visible = false end
            return { success = true, action = "hide" }
        end
        local tx, ty = self.VirtualCursor.X, self.VirtualCursor.Y
        if action == "move_relative" then
            tx = math.max(0, tx + (tonumber(args.dx) or 0))
            ty = math.max(0, ty + (tonumber(args.dy) or 0))
        else
            tx = tonumber(args.x) or tx
            ty = tonumber(args.y) or ty
        end
        local doClick = (action == "click" or action == "right_click")
        self:AnimateCursor(tx, ty, doClick)

        local dispatched = false
        if VirtualInputManager then
            pcall(function()
                VirtualInputManager:SendMouseMoveEvent(tx, ty, game)
                if action == "click" then
                    task.wait(0.34)
                    VirtualInputManager:SendMouseButtonEvent(tx, ty, 0, true, game, 1)
                    task.wait(0.05)
                    VirtualInputManager:SendMouseButtonEvent(tx, ty, 0, false, game, 1)
                elseif action == "right_click" then
                    task.wait(0.34)
                    VirtualInputManager:SendMouseButtonEvent(tx, ty, 1, true, game, 1)
                    task.wait(0.05)
                    VirtualInputManager:SendMouseButtonEvent(tx, ty, 1, false, game, 1)
                end
                dispatched = true
            end)
        elseif doClick and typeof(mouse1click) == "function" then
            pcall(function()
                if typeof(mousemoveabs) == "function" then mousemoveabs(tx, ty) end
                task.wait(0.34)
                if action == "right_click" and typeof(mouse2click) == "function" then
                    mouse2click()
                else
                    mouse1click()
                end
                dispatched = true
            end)
        end
        return { success = true, action = action, x = tx, y = ty, inputDispatched = dispatched }

    elseif name == "computer_key" then
        local keyName = tostring(args.key or "")
        local kc = Enum.KeyCode[keyName]
        if not kc then return { error = "Invalid KeyCode: " .. keyName } end
        if not VirtualInputManager then return { error = "Executor lacks VirtualInputManager" } end
        local hold = tonumber(args.hold_seconds) or 0.05
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, kc, false, game)
            task.wait(hold)
            VirtualInputManager:SendKeyEvent(false, kc, false, game)
        end)
        return { success = true, key = keyName }
    end

    return { error = "Unknown tool: " .. tostring(name) }
end

return Tools
