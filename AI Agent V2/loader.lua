--[[ MK-Agent / loader.lua
	Entry point. Run this file in your executor.

	Hosted:  set BASE_URL to the raw folder URL that contains the modules, or fill in
	         MODULE_URLS one by one.
	Local:   put the MK-Agent folder inside your executor's workspace folder.
]]

local BASE_URL = "" -- e.g. "https://raw.githubusercontent.com/<user>/<repo>/main/MK-Agent/"

-- Optional per-module overrides. An empty entry uses BASE_URL .. "<module>.lua".
local MODULE_URLS = {
	themes = "https://raw.githubusercontent.com/MKdoyu34/Scripts/main/AI%20Agent%20V2/themes.lua",
	cleanup = "https://raw.githubusercontent.com/MKdoyu34/Scripts/main/AI%20Agent%20V2/cleanup.lua",
	icons = "https://raw.githubusercontent.com/MKdoyu34/Scripts/main/AI%20Agent%20V2/icons.lua",
	notifications = "https://raw.githubusercontent.com/MKdoyu34/Scripts/main/AI%20Agent%20V2/notifications.lua",
	tools = "https://raw.githubusercontent.com/MKdoyu34/Scripts/main/AI%20Agent%20V2/tools.lua",
	providers = "https://raw.githubusercontent.com/MKdoyu34/Scripts/main/AI%20Agent%20V2/providers.lua",
	ui = "https://raw.githubusercontent.com/MKdoyu34/Scripts/main/AI%20Agent%20V2/ui.lua",
}

local USE_LOCAL_IF_AVAILABLE = true

--------------------------------------------------------------------------------

local ROOT = "MK-Agent"
local LOAD_ORDER = { "themes", "cleanup", "icons", "notifications", "tools", "providers", "ui" }

local HttpService = game:GetService("HttpService")
local StarterGui = game:GetService("StarterGui")

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local sharedEnv = (type(getgenv) == "function" and getgenv()) or _G

-- Tear down a previous instance before anything else is created.
if type(sharedEnv.MKAgent_Cleanup) == "function" then
	pcall(sharedEnv.MKAgent_Cleanup)
end
sharedEnv.MKAgent_Cleanup = nil

local function fail(message)
	warn("[MK-Agent] " .. message)
	pcall(function()
		StarterGui:SetCore("SendNotification", { Title = "MK-Agent", Text = message:sub(1, 180), Duration = 12 })
	end)
end

if type(loadstring) ~= "function" then
	fail("This executor has no loadstring, so MK-Agent cannot start.")
	return
end

-- HTTP -------------------------------------------------------------------------

local rawRequest = (type(syn) == "table" and syn.request)
	or (type(http) == "table" and http.request)
	or http_request
	or (type(fluxus) == "table" and fluxus.request)
	or request

-- Returns response, nil or nil, error. Response has StatusCode, Body and Headers.
local function httpRequest(options)
	if type(rawRequest) == "function" then
		local ok, response = pcall(rawRequest, options)
		if not ok then
			return nil, "HTTP request failed: " .. tostring(response)
		end
		if type(response) ~= "table" then
			return nil, "HTTP request returned no response"
		end
		return {
			StatusCode = tonumber(response.StatusCode or response.Status) or 0,
			Body = response.Body or "",
			Headers = response.Headers or {},
		}
	end
	if (options.Method or "GET") == "GET" then
		local ok, body = pcall(function()
			return game:HttpGet(options.Url)
		end)
		if ok then
			return { StatusCode = 200, Body = body, Headers = {} }
		end
		return nil, "HTTP request failed: " .. tostring(body)
	end
	return nil, "This executor has no HTTP request function, which AI providers need."
end

-- Filesystem -------------------------------------------------------------------

local fs = {
	read = readfile,
	write = writefile,
	isFile = isfile,
	isFolder = isfolder,
	makeFolder = makefolder,
	list = listfiles,
	deleteFile = delfile,
	deleteFolder = delfolder,
}
fs.available = type(fs.read) == "function" and type(fs.write) == "function"
	and type(fs.isFile) == "function" and type(fs.isFolder) == "function"
	and type(fs.makeFolder) == "function"

if fs.available and not fs.isFolder(ROOT) then
	pcall(fs.makeFolder, ROOT)
end

-- JSON -------------------------------------------------------------------------

-- Roblox encodes an empty table as []. EMPTY_OBJECT marks places that must be {}.
local EMPTY_OBJECT = { __mk_empty = true }

local function encode(value)
	return (HttpService:JSONEncode(value):gsub('{"__mk_empty":true}', "{}"))
end

local function decode(text)
	local ok, value = pcall(HttpService.JSONDecode, HttpService, text)
	if ok then
		return value
	end
	return nil, tostring(value)
end

local function loadJson(name)
	local path = ROOT .. "/" .. name
	if not fs.available or not fs.isFile(path) then
		return nil
	end
	local ok, text = pcall(fs.read, path)
	return ok and decode(text) or nil
end

local function saveJson(name, value)
	if not fs.available then
		return false
	end
	local ok, message = pcall(function()
		fs.write(ROOT .. "/" .. name, encode(value))
	end)
	if not ok then
		warn("[MK-Agent] Could not save " .. name .. ": " .. tostring(message))
	end
	return ok
end

-- Modules ----------------------------------------------------------------------

local function moduleSource(name)
	local path = ROOT .. "/" .. name .. ".lua"
	if USE_LOCAL_IF_AVAILABLE and fs.available and fs.isFile(path) then
		local ok, source = pcall(fs.read, path)
		if ok and type(source) == "string" and #source > 0 then
			return source
		end
	end

	local url = MODULE_URLS[name]
	if not url or url == "" then
		if BASE_URL == "" then
			return nil, ("%s was not found in the workspace folder, and no BASE_URL is set in loader.lua."):format(path)
		end
		url = BASE_URL:match("^(.-)/*$") .. "/" .. name .. ".lua"
	end
	local ok, source = pcall(function()
		return game:HttpGet(url)
	end)
	if not ok or type(source) ~= "string" or #source == 0 then
		return nil, ("Could not download %s.lua: %s"):format(name, tostring(source))
	end
	return source
end

local modules = {}
for _, name in ipairs(LOAD_ORDER) do
	local source, sourceError = moduleSource(name)
	if not source then
		fail(sourceError)
		return
	end
	local chunk, compileError = loadstring(source, "=MK-Agent/" .. name .. ".lua")
	if not chunk then
		fail(("%s.lua did not compile: %s"):format(name, tostring(compileError)))
		return
	end
	local ok, module = pcall(chunk)
	if not ok or type(module) ~= "table" then
		fail(("%s.lua failed to load: %s"):format(name, tostring(module)))
		return
	end
	modules[name] = module
end

-- Config -----------------------------------------------------------------------

local DEFAULT_CONFIG = {
	theme = modules.themes.Default,
	iconPack = "lucide",
	hasCompletedOnboarding = false,
	windowWidth = 980,
	windowHeight = 600,
	toggleKey = "RightShift",
	thinkingDisplay = "scroll", -- "scroll" or "auto"
	systemPrompt = modules.providers.Presets[1].systemPrompt,
	preset = modules.providers.Presets[1].id,
	temperature = 0.7,
	maxTokens = 4096,
	maxToolSteps = 12,
	unlimitedSteps = false,
	toolsEnabled = true,
	approveRiskyTools = true,
	disabledTools = {},
	autoCompact = true,
	compactThreshold = 24000,
	maxMessagesPerChat = 200,
	activeProvider = "openai",
	providers = {},
	multiAgent = { enabled = false, rounds = 2, agents = {} },
}

local function merge(defaults, saved)
	local result = {}
	for key, value in pairs(defaults) do
		local savedValue = saved[key]
		if savedValue == nil or type(savedValue) ~= type(value) then
			result[key] = type(value) == "table" and merge(value, {}) or value
		elseif type(value) == "table" and next(value) ~= nil and #value == 0 then
			result[key] = merge(value, savedValue)
		else
			result[key] = savedValue
		end
	end
	return result
end

local config = merge(DEFAULT_CONFIG, loadJson("config.json") or {})

local ctx = {
	Root = ROOT,
	Env = sharedEnv,
	Config = config,
	Themes = modules.themes,
	Theme = modules.themes.Get(config.theme),
	Icons = modules.icons,
	Cleanup = modules.cleanup,
	Notifications = modules.notifications,
	Tools = modules.tools,
	Providers = modules.providers,
	UI = modules.ui,
	Http = httpRequest,
	HasHttp = type(rawRequest) == "function",
	FS = fs,
	Encode = encode,
	Decode = decode,
	EMPTY_OBJECT = EMPTY_OBJECT,
	LoadJson = loadJson,
	SaveJson = saveJson,
}

-- Sliders and text fields can change config many times per second, so writes are batched.
local savePending = false
function ctx.SaveConfig()
	if savePending then
		return
	end
	savePending = true
	task.delay(0.4, function()
		if savePending then
			savePending = false
			saveJson("config.json", config)
		end
	end)
end

modules.cleanup:OnDestroy(function()
	if savePending then
		savePending = false
		saveJson("config.json", config)
	end
end)

function ctx.Shutdown()
	modules.cleanup:DestroyAll(modules.icons)
	if sharedEnv.MKAgent_Cleanup == ctx.Shutdown then
		sharedEnv.MKAgent_Cleanup = nil
	end
end
sharedEnv.MKAgent_Cleanup = ctx.Shutdown

local started, startError = pcall(function()
	local iconsLoaded, iconError = modules.icons:Load(config.iconPack)
	modules.providers:Init(ctx)
	modules.tools:Init(ctx)
	modules.ui:Mount(ctx)
	if not iconsLoaded then
		modules.notifications:Notify("error", "Icons did not load", tostring(iconError))
	end
	if not ctx.HasHttp then
		modules.notifications:Notify("error", "No HTTP support", "This executor cannot send requests to AI providers.")
	end
	if not fs.available then
		modules.notifications:Notify("warning", "No file access", "Settings and chats will not be saved in this executor.")
	end
end)

if not started then
	ctx.Shutdown()
	fail("MK-Agent failed to start: " .. tostring(startError))
end
