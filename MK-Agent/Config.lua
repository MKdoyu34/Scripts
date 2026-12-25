-- Config.lua
-- Persistent configuration for MK-Agent.
-- Stores providers, theme, window size, keybind, onboarding, multi-agent,
-- agent presets, tool toggles, chats and rolling rate-limit usage.
-- Loading only fills missing fields; defaults never overwrite saved values.
-- This module returns a table and does nothing on load.

local Config = {}

local HttpService = game:GetService("HttpService")

Config._cfg = nil
Config._cleanup = nil
Config._path = "MK-Agent/config.json"

local function deepCopy(src)
	if type(src) ~= "table" then
		return src
	end
	local out = {}
	for k, v in pairs(src) do
		out[k] = deepCopy(v)
	end
	return out
end

local function fillMissing(target, defaults)
	for k, dv in pairs(defaults) do
		if target[k] == nil then
			target[k] = deepCopy(dv)
		elseif type(target[k]) == "table" and type(dv) == "table" then
			fillMissing(target[k], dv)
		end
	end
	return target
end

local function defaultProviders()
	return {
		openai = {
			id = "openai",
			name = "OpenAI",
			baseUrl = "https://api.openai.com/v1",
			apiFormat = "openai",
			accentHex = "#10A37F",
			apiKey = "",
			model = "",
			autoFetchModels = true,
			thinkingChoice = "default",
			thinkingLevel = "default",
			rateLimits = { rpm = 60, rpd = 1000, rpmonth = 10000 },
			isDefault = true,
			isPreset = false,
			isCustom = false,
			locked = true,
		},
		google_deepmind = {
			id = "google_deepmind",
			name = "Google DeepMind",
			baseUrl = "https://generativelanguage.googleapis.com/v1beta",
			apiFormat = "gemini",
			accentHex = "#4285F4",
			apiKey = "",
			model = "",
			autoFetchModels = true,
			thinkingChoice = "default",
			thinkingLevel = "default",
			rateLimits = { rpm = 60, rpd = 1000, rpmonth = 10000 },
			isDefault = true,
			isPreset = false,
			isCustom = false,
			locked = true,
		},
		anthropic = {
			id = "anthropic",
			name = "Anthropic",
			baseUrl = "https://api.anthropic.com/v1",
			apiFormat = "anthropic",
			accentHex = "#D97757",
			apiKey = "",
			model = "",
			autoFetchModels = true,
			thinkingChoice = "default",
			thinkingLevel = "default",
			rateLimits = { rpm = 60, rpd = 1000, rpmonth = 10000 },
			isDefault = true,
			isPreset = false,
			isCustom = false,
			locked = true,
		},
	}
end

local function defaultConfig()
	return {
		version = 1,
		hasCompletedOnboarding = false,
		themeId = "dark",
		iconPack = "lucide",
		window = { width = 980, height = 640 },
		toggleKey = "RightShift",
		thinkingDisplayMode = "autoscroll",
		systemPrompt = "You are MK-Agent, a helpful AI assistant inside Roblox. Be concise, accurate and friendly. Use tools when they help. Never claim to have done something you did not do.",
		temperature = 0.7,
		maxTokens = 4096,
		maxToolSteps = 10,
		unlimitedSteps = false,
		activeProviderId = "openai",
		providers = defaultProviders(),
		multiAgent = {
			enabled = false,
			agentAProviderId = "openai",
			agentAModel = "",
			agentBProviderId = "anthropic",
			agentBModel = "",
		},
		agentPresetId = "default",
		toolsEnabled = true,
		toolToggles = {},
		chats = {},
		currentChatId = "",
		usage = {},
	}
end

function Config.Init(cleanup)
	Config._cleanup = cleanup
	Config._cfg = defaultConfig()
	Config.Load()
	return Config
end

function Config.Get()
	if Config._cfg == nil then
		Config._cfg = defaultConfig()
	end
	return Config._cfg
end

function Config.Set(key, value)
	local cfg = Config.Get()
	cfg[key] = value
	Config.Save()
end

function Config.Update(fn)
	local cfg = Config.Get()
	fn(cfg)
	Config.Save()
end

function Config.HasFilesystem()
	return type(writefile) == "function" and type(readfile) == "function"
end

function Config.Load()
	local defaults = defaultConfig()
	local loaded = nil
	if Config.HasFilesystem() then
		local ok, exists = pcall(function()
			if type(isfile) == "function" then
				return isfile(Config._path)
			end
			return false
		end)
		if ok and exists then
			local okRead, raw = pcall(function()
				return readfile(Config._path)
			end)
			if okRead and type(raw) == "string" and raw ~= "" then
				local okDec, decoded = pcall(function()
					return HttpService:JSONDecode(raw)
				end)
				if okDec and type(decoded) == "table" then
					loaded = decoded
				end
			end
		end
	end
	if loaded == nil then
		local okG, g = pcall(function()
			return getgenv().MKAgent_Config
		end)
		if okG and type(g) == "table" then
			loaded = g
		end
	end
	if loaded ~= nil then
		fillMissing(loaded, defaults)
		Config._cfg = loaded
	else
		Config._cfg = defaults
	end
	if Config._cfg.providers == nil or type(Config._cfg.providers) ~= "table" then
		Config._cfg.providers = defaults.providers
	end
	for id, def in pairs(defaults.providers) do
		if Config._cfg.providers[id] == nil then
			Config._cfg.providers[id] = deepCopy(def)
		else
			fillMissing(Config._cfg.providers[id], def)
		end
	end
	if Config._cfg.usage == nil then
		Config._cfg.usage = {}
	end
	if Config._cfg.toolToggles == nil then
		Config._cfg.toolToggles = {}
	end
	if Config._cfg.chats == nil then
		Config._cfg.chats = {}
	end
	if Config._cfg.currentChatId == nil or Config._cfg.currentChatId == "" then
		local newId = "chat_" .. tostring(math.floor(os.clock() * 1000))
		Config._cfg.currentChatId = newId
		Config._cfg.chats[newId] = { id = newId, title = "New Chat", messages = {} }
	end
	return Config._cfg
end

function Config.Save()
	local cfg = Config.Get()
	if Config.HasFilesystem() then
		local ok, raw = pcall(function()
			return HttpService:JSONEncode(cfg)
		end)
		if ok and type(raw) == "string" then
			pcall(function()
				if type(isfolder) == "function" and not isfolder("MK-Agent") then
					makefolder("MK-Agent")
				end
			end)
			pcall(function()
				writefile(Config._path, raw)
			end)
		end
	end
	pcall(function()
		getgenv().MKAgent_Config = cfg
	end)
end

function Config.Reset()
	Config._cfg = defaultConfig()
	Config.Save()
	return Config._cfg
end

function Config.GetProvider(id)
	local cfg = Config.Get()
	return cfg.providers[id]
end

function Config.SaveProvider(provider)
	local cfg = Config.Get()
	cfg.providers[provider.id] = provider
	Config.Save()
end

function Config.GetUsage(providerId)
	local cfg = Config.Get()
	if cfg.usage[providerId] == nil then
		cfg.usage[providerId] = {
			minuteWindow = 0,
			minuteCount = 0,
			dayWindow = 0,
			dayCount = 0,
			monthWindow = 0,
			monthCount = 0,
		}
	end
	return cfg.usage[providerId]
end

return Config
