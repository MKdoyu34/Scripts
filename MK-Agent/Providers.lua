-- Providers.lua
-- Provider registry, presets, rate limits, model fetching, thinking discovery
-- and API adapters for OpenAI-compatible, Gemini and Anthropic formats.
-- Thinking levels are never hardcoded: they are detected per model.
-- This module returns a table and does nothing on load.

local Providers = {}

local HttpService = game:GetService("HttpService")

Providers._config = nil
Providers._cleanup = nil
Providers._http = nil
Providers._modelsDevCache = nil
Providers._modelsDevAt = 0
Providers._modelMetaCache = {}

local PRESETS = {
	{ id = "openrouter", name = "OpenRouter", baseUrl = "https://openrouter.ai/api/v1", apiFormat = "openai", accentHex = "#5B5BD6", rateLimits = { rpm = 60, rpd = 1000, rpmonth = 10000 } },
	{ id = "groq", name = "Groq", baseUrl = "https://api.groq.com/openai/v1", apiFormat = "openai", accentHex = "#F55036", rateLimits = { rpm = 60, rpd = 1000, rpmonth = 10000 } },
	{ id = "deepseek", name = "DeepSeek", baseUrl = "https://api.deepseek.com", apiFormat = "openai", accentHex = "#4D6BFE", rateLimits = { rpm = 60, rpd = 1000, rpmonth = 10000 } },
	{ id = "mistral", name = "Mistral", baseUrl = "https://api.mistral.ai/v1", apiFormat = "openai", accentHex = "#FF7000", rateLimits = { rpm = 60, rpd = 1000, rpmonth = 10000 } },
	{ id = "xai", name = "xAI", baseUrl = "https://api.x.ai/v1", apiFormat = "openai", accentHex = "#E7E7E7", rateLimits = { rpm = 60, rpd = 1000, rpmonth = 10000 } },
	{ id = "together", name = "Together AI", baseUrl = "https://api.together.ai/v1", apiFormat = "openai", accentHex = "#7C3AED", rateLimits = { rpm = 60, rpd = 1000, rpmonth = 10000 } },
	{ id = "nvidia", name = "NVIDIA NIM", baseUrl = "https://integrate.api.nvidia.com/v1", apiFormat = "openai", accentHex = "#76B900", rateLimits = { rpm = 60, rpd = 1000, rpmonth = 10000 } },
}

local function trim(s)
	if type(s) ~= "string" then
		return ""
	end
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function stripTrailingSlash(s)
	return (trim(s):gsub("/+$", ""))
end

local function nowSec()
	return math.floor(os.time())
end

local function normalizeLimits(limits)
	limits = limits or {}
	return {
		rpm = tonumber(limits.rpm) or 60,
		rpd = tonumber(limits.rpd) or 1000,
		rpmonth = tonumber(limits.rpmonth) or 10000,
	}
end

function Providers.Init(config, cleanup, http)
	Providers._config = config
	Providers._cleanup = cleanup
	Providers._http = http
	Providers._modelMetaCache = {}
	Providers._modelsDevCache = nil
	Providers._modelsDevLoaded = false
	return Providers
end

function Providers.GetPresets()
	return PRESETS
end

function Providers.List()
	local cfg = Providers._config.Get()
	local out = {}
	for _, p in pairs(cfg.providers) do
		table.insert(out, p)
	end
	table.sort(out, function(a, b)
		if a.isDefault and not b.isDefault then
			return true
		end
		if b.isDefault and not a.isDefault then
			return false
		end
		return (a.name or "") < (b.name or "")
	end)
	return out
end

function Providers.Get(id)
	local cfg = Providers._config.Get()
	return cfg.providers[id]
end

function Providers.GetActive()
	local cfg = Providers._config.Get()
	local p = cfg.providers[cfg.activeProviderId]
	if p == nil then
		p = cfg.providers["openai"]
	end
	return p
end

function Providers.SetActive(id)
	local cfg = Providers._config.Get()
	if cfg.providers[id] ~= nil then
		cfg.activeProviderId = id
		Providers._config.Save()
		return true
	end
	return false
end

function Providers.AddCustom(data)
	data = data or {}
	local cfg = Providers._config.Get()
	local baseId = data.id or ("custom_" .. tostring(math.floor(os.clock() * 1000)))
	local id = baseId
	local suffix = 0
	while cfg.providers[id] ~= nil do
		suffix = suffix + 1
		id = baseId .. "_" .. tostring(suffix)
	end
	local provider = {
		id = id,
		name = data.name or "Custom Provider",
		baseUrl = data.baseUrl or "",
		apiFormat = data.apiFormat or "openai",
		accentHex = data.accentHex or "#60A5FA",
		apiKey = data.apiKey or "",
		model = data.model or "",
		autoFetchModels = true,
		thinkingChoice = data.thinkingChoice or data.thinkingLevel or "default",
		thinkingLevel = data.thinkingChoice or data.thinkingLevel or "default",
		rateLimits = normalizeLimits(data.rateLimits),
		isDefault = false,
		isPreset = false,
		isCustom = true,
		locked = false,
	}
	cfg.providers[id] = provider
	Providers._config.Save()
	return provider
end

function Providers.AddPreset(presetId)
	local found = nil
	for _, p in ipairs(PRESETS) do
		if p.id == presetId then
			found = p
			break
		end
	end
	if found == nil then
		return nil
	end
	local cfg = Providers._config.Get()
	if cfg.providers[presetId] ~= nil then
		return cfg.providers[presetId]
	end
	local provider = {
		id = found.id,
		name = found.name,
		baseUrl = found.baseUrl,
		apiFormat = found.apiFormat,
		accentHex = found.accentHex,
		apiKey = "",
		model = "",
		autoFetchModels = true,
		thinkingChoice = "default",
		thinkingLevel = "default",
		rateLimits = normalizeLimits(found.rateLimits),
		isDefault = false,
		isPreset = true,
		isCustom = false,
		locked = false,
	}
	cfg.providers[presetId] = provider
	Providers._config.Save()
	return provider
end

function Providers.Update(id, patch)
	local cfg = Providers._config.Get()
	local p = cfg.providers[id]
	if p == nil or type(patch) ~= "table" then
		return nil
	end
	for k, v in pairs(patch) do
		local identityField = k == "name" or k == "baseUrl" or k == "apiFormat" or k == "accentHex"
		if not identityField or (not p.isDefault and not p.isPreset) then
			p[k] = v
		end
	end
	if patch.thinkingChoice ~= nil then
		p.thinkingLevel = patch.thinkingChoice
	elseif patch.thinkingLevel ~= nil then
		p.thinkingChoice = patch.thinkingLevel
	end
	Providers._config.Save()
	return p
end

function Providers.Remove(id)
	local cfg = Providers._config.Get()
	local p = cfg.providers[id]
	if p == nil then
		return false
	end
	if p.isDefault then
		return false
	end
	cfg.providers[id] = nil
	if cfg.activeProviderId == id then
		cfg.activeProviderId = "openai"
	end
	Providers._config.Save()
	return true
end

function Providers.GetUsage(id)
	local p = Providers.Get(id)
	local usage = Providers._config.GetUsage(id)
	local limits = normalizeLimits(p and p.rateLimits)
	local now = nowSec()
	local minuteWindow = math.floor(now / 60)
	local dayWindow = math.floor(now / 86400)
	local monthWindow = math.floor(now / 2592000)
	if usage.minuteWindow ~= minuteWindow then
		usage.minuteWindow = minuteWindow
		usage.minuteCount = 0
	end
	if usage.dayWindow ~= dayWindow then
		usage.dayWindow = dayWindow
		usage.dayCount = 0
	end
	if usage.monthWindow ~= monthWindow then
		usage.monthWindow = monthWindow
		usage.monthCount = 0
	end
	return {
		rpmUsed = usage.minuteCount or 0,
		rpmLimit = limits.rpm or 60,
		rpdUsed = usage.dayCount or 0,
		rpdLimit = limits.rpd or 1000,
		rpmonthUsed = usage.monthCount or 0,
		rpmonthLimit = limits.rpmonth or 10000,
	}
end

function Providers.CanRequest(id)
	local u = Providers.GetUsage(id)
	if u.rpmLimit > 0 and u.rpmUsed >= u.rpmLimit then
		return false, "RPM limit reached (" .. tostring(u.rpmUsed) .. "/" .. tostring(u.rpmLimit) .. "). Wait a minute or raise the limit."
	end
	if u.rpdLimit > 0 and u.rpdUsed >= u.rpdLimit then
		return false, "RPD limit reached (" .. tostring(u.rpdUsed) .. "/" .. tostring(u.rpdLimit) .. "). Reset tomorrow or raise the limit."
	end
	if u.rpmonthLimit > 0 and u.rpmonthUsed >= u.rpmonthLimit then
		return false, "Monthly limit reached (" .. tostring(u.rpmonthUsed) .. "/" .. tostring(u.rpmonthLimit) .. "). Raise the limit in provider settings."
	end
	return true, nil
end

function Providers.RecordRequest(id)
	local usage = Providers._config.GetUsage(id)
	local now = nowSec()
	usage.minuteWindow = math.floor(now / 60)
	usage.dayWindow = math.floor(now / 86400)
	usage.monthWindow = math.floor(now / 2592000)
	usage.minuteCount = (usage.minuteCount or 0) + 1
	usage.dayCount = (usage.dayCount or 0) + 1
	usage.monthCount = (usage.monthCount or 0) + 1
	Providers._config.Save()
end

function Providers.FetchModels(id)
	local p = Providers.Get(id)
	if p == nil then
		return false, "Provider not found."
	end
	if trim(p.apiKey) == "" then
		return false, "Enter an API key first."
	end
	local base = stripTrailingSlash(p.baseUrl)
	if base == "" then
		return false, "Base URL is empty."
	end
	local url = ""
	local headers = {}
	if p.apiFormat == "gemini" then
		url = base .. "/models?key=" .. HttpService:UrlEncode(p.apiKey)
	elseif p.apiFormat == "anthropic" then
		url = base .. "/models"
		headers["x-api-key"] = p.apiKey
		headers["anthropic-version"] = "2023-06-01"
	else
		url = base .. "/models"
		headers["Authorization"] = "Bearer " .. p.apiKey
	end
	local res = Providers._http.Get(url, headers)
	if not res.success then
		return false, "Model fetch failed: " .. tostring(res.error or res.body)
	end
	local decoded = Providers._http.TryDecodeJson(res.body)
	if decoded == nil then
		return false, "Could not parse model list response."
	end
	local models = {}
	if p.apiFormat == "gemini" then
		local list = decoded.models or decoded
		if type(list) == "table" then
			for _, m in ipairs(list) do
				if type(m) == "table" and m.name then
					local short = tostring(m.name):gsub("^models/", "")
					table.insert(models, { id = short, name = short, raw = m })
				end
			end
		end
	elseif p.apiFormat == "anthropic" then
		local list = decoded.data or {}
		for _, m in ipairs(list) do
			if type(m) == "table" and m.id then
				table.insert(models, { id = tostring(m.id), name = tostring(m.display_name or m.id), raw = m })
			end
		end
	else
		local list = decoded.data or {}
		for _, m in ipairs(list) do
			if type(m) == "table" and m.id then
				table.insert(models, { id = tostring(m.id), name = tostring(m.id), raw = m })
			end
		end
	end
	if #models == 0 then
		return false, "No models returned by this provider."
	end
	table.sort(models, function(a, b)
		return a.id < b.id
	end)
	for _, m in ipairs(models) do
		Providers._modelMetaCache[p.id .. ":" .. m.id] = m.raw
	end
	return true, models
end

function Providers.FetchModelsDev()
	if Providers._modelsDevLoaded then
		return Providers._modelsDevCache
	end
	Providers._modelsDevLoaded = true
	local res = Providers._http.Get("https://models.dev/api.json", {})
	if not res.success then
		return nil
	end
	local decoded = Providers._http.TryDecodeJson(res.body)
	if type(decoded) == "table" then
		Providers._modelsDevCache = decoded
		Providers._modelsDevAt = os.clock()
	end
	return Providers._modelsDevCache
end

local function thinkingDefault()
	return { kind = "default", values = { "default" }, mandatory = false, default = "default" }
end

local function thinkingArray(values)
	if type(values) ~= "table" then
		return nil
	end
	local out = {}
	for k, v in pairs(values) do
		if type(k) == "number" then
			table.insert(out, v)
		elseif type(v) == "boolean" and v == true then
			table.insert(out, k)
		end
	end
	if #out == 0 then
		return nil
	end
	return out
end

local function thinkingBudget(value)
	if type(value) ~= "table" then
		return nil
	end
	local minValue = tonumber(value.min or value.minimum or value.min_tokens)
	local maxValue = tonumber(value.max or value.maximum or value.max_tokens)
	if minValue == nil or maxValue == nil then
		return nil
	end
	return {
		min = minValue,
		max = maxValue,
		default = tonumber(value.default or value.default_tokens or value.budget),
	}
end

local function thinkingEffort(values, mandatory, defaultValue, budget)
	local array = thinkingArray(values)
	if array == nil then
		return nil
	end
	return {
		kind = "effort",
		values = array,
		mandatory = mandatory == true,
		default = defaultValue or "default",
		budget = budget,
	}
end

local function thinkingToggle(mandatory, defaultValue, budget)
	return {
		kind = "toggle",
		values = { "on", "off" },
		mandatory = mandatory == true,
		default = defaultValue or "default",
		budget = budget,
	}
end

local function thinkingFromReasoningOptions(ro)
	if type(ro) ~= "table" then
		return nil
	end
	if type(ro.effort) == "table" then
		return thinkingEffort(ro.effort, ro.mandatory, ro.default_effort or ro.default, thinkingBudget(ro.budget))
	end
	if type(ro.budget) == "table" then
		local budget = thinkingBudget(ro.budget)
		if budget ~= nil then
			return {
				kind = "budget",
				min = budget.min,
				max = budget.max,
				default = budget.default or "default",
				mandatory = ro.mandatory == true,
			}
		end
	end
	if ro.enabled == true or ro.supported == true or ro.on_off == true then
		return thinkingToggle(ro.mandatory, ro.default or "default", thinkingBudget(ro.budget))
	end
	return nil
end

local function thinkingFromRaw(raw)
	if type(raw) ~= "table" then
		return nil
	end
	local caps = raw.capabilities
	if type(caps) == "table" and caps.thinking == true then
		local budget = thinkingBudget(caps.budget or raw.budget)
		if type(caps.effort) == "table" then
			return thinkingEffort(caps.effort, false, raw.default_effort, budget)
		end
		return thinkingToggle(false, "default", budget)
	end
	local reasoning = raw.reasoning
	if type(reasoning) == "table" then
		if type(reasoning.supported_efforts) == "table" then
			return thinkingEffort(reasoning.supported_efforts, reasoning.mandatory, reasoning.default_effort, thinkingBudget(reasoning.budget))
		end
		if reasoning.supported == true or reasoning.enabled == true then
			return thinkingToggle(reasoning.mandatory, "default", thinkingBudget(reasoning.budget))
		end
	end
	if raw.thinking == true then
		return thinkingToggle(false, "default", thinkingBudget(raw.budget))
	end
	return thinkingFromReasoningOptions(raw.reasoning_options)
end

local function thinkingCatalogEntry(catalog, providerId, modelId)
	if type(catalog) ~= "table" then
		return nil
	end
	if type(catalog[modelId]) == "table" then
		return catalog[modelId]
	end
	local providerEntry = catalog[providerId]
	if type(providerEntry) == "table" then
		if type(providerEntry[modelId]) == "table" then
			return providerEntry[modelId]
		end
		if type(providerEntry.models) == "table" and type(providerEntry.models[modelId]) == "table" then
			return providerEntry.models[modelId]
		end
	end
	for _, entry in pairs(catalog) do
		if type(entry) == "table" then
			if type(entry.models) == "table" and type(entry.models[modelId]) == "table" then
				return entry.models[modelId]
			end
			if type(entry[modelId]) == "table" then
				return entry[modelId]
			end
		end
	end
	return nil
end

function Providers.GetThinkingOptions(provider, modelId)
	if provider == nil or modelId == nil or modelId == "" then
		return thinkingDefault()
	end
	local raw = Providers._modelMetaCache[provider.id .. ":" .. modelId]
	local fromRaw = thinkingFromRaw(raw)
	if fromRaw ~= nil then
		return fromRaw
	end
	local catalog = Providers.FetchModelsDev()
	local entry = thinkingCatalogEntry(catalog, provider.id, modelId)
	local fromCatalog = thinkingFromReasoningOptions(type(entry) == "table" and entry.reasoning_options or nil)
	if fromCatalog ~= nil then
		return fromCatalog
	end
	return thinkingDefault()
end

function Providers.IsThinkingSupported(provider, modelId, choice)
	if choice == nil or choice == "default" or choice == "" then
		return true
	end
	local opts = Providers.GetThinkingOptions(provider, modelId)
	if opts.kind == "default" then
		return false
	end
	if opts.kind == "effort" then
		for _, v in ipairs(opts.values or {}) do
			if tostring(v) == tostring(choice) then
				return true
			end
		end
		return false
	end
	if opts.kind == "budget" then
		local n = tonumber(choice)
		if n == nil then
			return false
		end
		return n >= (opts.min or 0) and n <= (opts.max or 999999)
	end
	if opts.kind == "toggle" then
		return choice == "on" or choice == "off" or choice == "default"
	end
	return false
end

local function buildOpenAIMessages(messages)
	local out = {}
	for _, m in ipairs(messages) do
		if m.role == "tool" then
			table.insert(out, { role = "tool", tool_call_id = m.tool_call_id or "", content = tostring(m.content or "") })
		elseif m.role == "assistant" and type(m.tool_calls) == "table" and #m.tool_calls > 0 then
			table.insert(out, { role = "assistant", content = m.content or "", tool_calls = m.tool_calls })
		else
			table.insert(out, { role = m.role or "user", content = tostring(m.content or "") })
		end
	end
	return out
end

local function buildGeminiContents(messages)
	local contents = {}
	local systemText = ""
	for _, m in ipairs(messages) do
		if m.role == "system" then
			systemText = systemText .. tostring(m.content or "") .. "\n"
		elseif m.role == "tool" then
			table.insert(contents, {
				role = "user",
				parts = { { functionResponse = { name = m.tool_name or "tool", response = { result = tostring(m.content or "") } } } },
			})
		elseif m.role == "assistant" and type(m.tool_calls) == "table" and #m.tool_calls > 0 then
			local parts = {}
			if m.content and m.content ~= "" then
				table.insert(parts, { text = tostring(m.content) })
			end
			for _, tc in ipairs(m.tool_calls) do
				local args = tc["function"] and tc["function"].arguments or "{}"
				local decoded = Providers._http.TryDecodeJson(args) or {}
				table.insert(parts, { functionCall = { name = tc["function"].name, args = decoded } })
			end
			table.insert(contents, { role = "model", parts = parts })
		else
			local role = (m.role == "assistant") and "model" or "user"
			table.insert(contents, { role = role, parts = { { text = tostring(m.content or "") } } })
		end
	end
	return contents, systemText
end

local function buildAnthropicMessages(messages)
	local out = {}
	local systemText = ""
	for _, m in ipairs(messages) do
		if m.role == "system" then
			systemText = systemText .. tostring(m.content or "") .. "\n"
		elseif m.role == "tool" then
			table.insert(out, {
				role = "user",
				content = { { type = "tool_result", tool_use_id = m.tool_call_id or "", content = tostring(m.content or "") } },
			})
		elseif m.role == "assistant" and type(m.tool_calls) == "table" and #m.tool_calls > 0 then
			local blocks = {}
			if m.content and m.content ~= "" then
				table.insert(blocks, { type = "text", text = tostring(m.content) })
			end
			for _, tc in ipairs(m.tool_calls) do
				local args = tc["function"] and tc["function"].arguments or "{}"
				local decoded = Providers._http.TryDecodeJson(args) or {}
				table.insert(blocks, { type = "tool_use", id = tc.id or "", name = tc["function"].name, input = decoded })
			end
			table.insert(out, { role = "assistant", content = blocks })
		else
			table.insert(out, { role = m.role or "user", content = tostring(m.content or "") })
		end
	end
	return out, systemText
end

local function thinkingBudgetChoice(options)
	if type(options.budget) ~= "table" then
		return nil
	end
	if options.budget.default ~= nil then
		return options.budget.default
	end
	return options.budget.min
end

local function applyThinking(provider, body, generation, choice)
	if choice == nil or choice == "" or choice == "default" then
		return
	end
	local options = Providers.GetThinkingOptions(provider, provider.model)
	if not Providers.IsThinkingSupported(provider, provider.model, choice) then
		return
	end
	local format = provider.apiFormat or "openai"
	if options.kind == "effort" then
		if format == "anthropic" then
			local budget = thinkingBudgetChoice(options)
			if budget ~= nil then
				body.thinking = { type = "enabled", budget_tokens = budget }
			end
			body.output_config = { effort = choice }
		elseif provider.id == "openrouter" then
			body.reasoning = { effort = choice }
		else
			body.reasoning_effort = choice
		end
	elseif options.kind == "budget" then
		local budget = tonumber(choice)
		if budget == nil then
			return
		end
		if format == "gemini" then
			generation.thinkingConfig = { thinkingBudget = budget }
		elseif format == "anthropic" then
			body.thinking = { type = "enabled", budget_tokens = budget }
		elseif provider.id == "openrouter" then
			body.reasoning = { max_tokens = budget }
		else
			body.thinking = { budget_tokens = budget }
		end
	elseif options.kind == "toggle" then
		if choice == "off" then
			if format == "gemini" then
				generation.thinkingConfig = { thinkingBudget = 0 }
			elseif format == "anthropic" then
				body.thinking = { type = "disabled" }
			else
				body.thinking = { type = "disabled" }
			end
		elseif choice == "on" then
			local budget = thinkingBudgetChoice(options)
			if format == "gemini" then
				if budget ~= nil then
					generation.thinkingConfig = { thinkingBudget = budget }
				end
			elseif format == "anthropic" then
				if budget ~= nil then
					body.thinking = { type = "enabled", budget_tokens = budget }
				end
			elseif provider.id == "openrouter" then
				body.reasoning = { enabled = true }
				if budget ~= nil then
					body.reasoning.max_tokens = budget
				end
			else
				body.thinking = { type = "enabled" }
				if budget ~= nil then
					body.thinking.budget_tokens = budget
				end
			end
		end
	end
end

function Providers.BuildRequest(provider, messages, opts)
	opts = opts or {}
	local base = stripTrailingSlash(provider.baseUrl)
	local headers = {}
	local url = ""
	local body = {}
	local generation = {}
	local format = provider.apiFormat or "openai"
	if format == "gemini" then
		url = base .. "/models/" .. HttpService:UrlEncode(provider.model) .. ":generateContent?key=" .. HttpService:UrlEncode(provider.apiKey)
		local contents, systemText = buildGeminiContents(messages)
		body.contents = contents
		if systemText ~= "" then
			body.systemInstruction = { parts = { { text = systemText } } }
		end
		if opts.temperature ~= nil then
			generation.temperature = opts.temperature
		end
		if opts.maxTokens ~= nil then
			generation.maxOutputTokens = opts.maxTokens
		end
		if opts.tools and #opts.tools > 0 then
			local declarations = {}
			for _, tool in ipairs(opts.tools) do
				table.insert(declarations, {
					name = tool.name,
					description = tool.description or "",
					parameters = tool.parameters or { type = "object", properties = {} },
				})
			end
			body.tools = { { functionDeclarations = declarations } }
		end
		applyThinking(provider, body, generation, opts.thinkingChoice or "default")
		-- applyThinking may add thinkingConfig after generationConfig was
		-- populated for temperature/maxOutputTokens. Attach it last so a
		-- thinking-only request is not silently stripped.
		if next(generation) ~= nil then
			body.generationConfig = generation
		end
	elseif format == "anthropic" then
		url = base .. "/messages"
		headers["x-api-key"] = provider.apiKey
		headers["anthropic-version"] = "2023-06-01"
		local anthropicMessages, systemText = buildAnthropicMessages(messages)
		body.model = provider.model
		body.messages = anthropicMessages
		if systemText ~= "" then
			body.system = systemText
		end
		body.max_tokens = opts.maxTokens or 4096
		if opts.temperature ~= nil then
			body.temperature = opts.temperature
		end
		if opts.tools and #opts.tools > 0 then
			local tools = {}
			for _, tool in ipairs(opts.tools) do
				table.insert(tools, { name = tool.name, description = tool.description or "", input_schema = tool.parameters or { type = "object", properties = {} } })
			end
			body.tools = tools
		end
		applyThinking(provider, body, generation, opts.thinkingChoice or "default")
	else
		url = base .. "/chat/completions"
		headers["Authorization"] = "Bearer " .. provider.apiKey
		body.model = provider.model
		body.messages = buildOpenAIMessages(messages)
		if opts.temperature ~= nil then
			body.temperature = opts.temperature
		end
		if opts.maxTokens ~= nil then
			body.max_tokens = opts.maxTokens
		end
		if opts.tools and #opts.tools > 0 then
			local tools = {}
			for _, tool in ipairs(opts.tools) do
				table.insert(tools, { type = "function", ["function"] = { name = tool.name, description = tool.description or "", parameters = tool.parameters or { type = "object", properties = {} } } })
			end
			body.tools = tools
			body.tool_choice = "auto"
		end
		applyThinking(provider, body, generation, opts.thinkingChoice or "default")
	end
	return url, headers, body
end

local function responseText(value)
	if type(value) == "string" then
		return value
	elseif type(value) == "table" then
		local parts = {}
		for _, item in ipairs(value) do
			if type(item) == "string" then
				table.insert(parts, item)
			elseif type(item) == "table" and item.text ~= nil then
				table.insert(parts, tostring(item.text))
			end
		end
		return table.concat(parts)
	elseif value ~= nil then
		return tostring(value)
	end
	return ""
end

local function nextCallId(prefix)
	Providers._callCounter = (Providers._callCounter or 0) + 1
	return prefix .. "_" .. tostring(Providers._callCounter)
end

local function parseOpenAIResponse(decoded)
	local out = { content = "", thinking = "", toolCalls = {}, usage = nil }
	if type(decoded) ~= "table" then
		return out
	end
	local choice = decoded.choices and decoded.choices[1]
	if type(choice) ~= "table" then
		return out
	end
	local msg = choice.message or {}
	out.content = responseText(msg.content)
	out.thinking = responseText(msg.reasoning_content or msg.reasoning)
	if type(msg.tool_calls) == "table" then
		for _, tc in ipairs(msg.tool_calls) do
			local fn = tc["function"] or {}
			table.insert(out.toolCalls, {
				id = tc.id or nextCallId("call"),
				name = fn.name or "",
				arguments = fn.arguments or "{}",
			})
		end
	end
	out.usage = decoded.usage
	return out
end

local function parseGeminiResponse(decoded)
	local out = { content = "", thinking = "", toolCalls = {}, usage = nil }
	if type(decoded) ~= "table" then
		return out
	end
	local cand = decoded.candidates and decoded.candidates[1]
	if type(cand) ~= "table" then
		return out
	end
	local parts = cand.content and cand.content.parts or {}
	for _, part in ipairs(parts) do
		if part.thought == true and part.text ~= nil then
			out.thinking = out.thinking .. responseText(part.text)
		elseif part.text ~= nil then
			out.content = out.content .. responseText(part.text)
		end
		if part.functionCall ~= nil then
			local ok, raw = pcall(function()
				return HttpService:JSONEncode(part.functionCall.args or {})
			end)
			table.insert(out.toolCalls, {
				id = nextCallId("gemini"),
				name = part.functionCall.name or "",
				arguments = ok and raw or "{}",
			})
		end
	end
	out.usage = decoded.usageMetadata
	return out
end

local function parseAnthropicResponse(decoded)
	local out = { content = "", thinking = "", toolCalls = {}, usage = nil }
	if type(decoded) ~= "table" then
		return out
	end
	local blocks = decoded.content or {}
	for _, b in ipairs(blocks) do
		if b.type == "text" and b.text ~= nil then
			out.content = out.content .. responseText(b.text)
		elseif b.type == "thinking" and b.thinking ~= nil then
			out.thinking = out.thinking .. responseText(b.thinking)
		elseif b.type == "tool_use" then
			local ok, raw = pcall(function()
				return HttpService:JSONEncode(b.input or {})
			end)
			table.insert(out.toolCalls, {
				id = b.id or nextCallId("toolu"),
				name = b.name or "",
				arguments = ok and raw or "{}",
			})
		end
	end
	out.usage = decoded.usage
	return out
end

local function parseResponse(provider, decoded)
	if provider.apiFormat == "gemini" then
		return parseGeminiResponse(decoded)
	elseif provider.apiFormat == "anthropic" then
		return parseAnthropicResponse(decoded)
	end
	return parseOpenAIResponse(decoded)
end

local function dispatchChat(provider, messages, opts, thinkingChoice)
	local ok, url, headers, body = pcall(function()
		return Providers.BuildRequest(provider, messages, {
			temperature = opts.temperature,
			maxTokens = opts.maxTokens,
			tools = opts.tools,
			thinkingChoice = thinkingChoice,
		})
	end)
	if not ok then
		return { success = false, status = 0, body = "", error = tostring(url) }
	end
	Providers.RecordRequest(provider.id)
	return Providers._http.PostJson(url, headers, body)
end

local function thinkingRejection(res, thinkingChoice)
	if thinkingChoice == nil or thinkingChoice == "" or thinkingChoice == "default" then
		return false
	end
	local text = (tostring(res.error or "") .. " " .. tostring(res.body or "")):lower()
	if text:find("thinking", 1, true) or text:find("reasoning", 1, true) or text:find("effort", 1, true) or text:find("budget", 1, true) then
		return true
	end
	-- A 400/422 can also mean a bad model, malformed tool schema, or
	-- unsupported parameter. Only retry when the response actually points
	-- at thinking/reasoning configuration; otherwise return the real error.
	return false
end

local function failureText(provider, res)
	local detail = tostring(res.error or "") .. " " .. tostring(res.body or "")
	return "Request failed for " .. tostring(provider.name) .. ": " .. trim(detail)
end

function Providers.SendChat(provider, messages, opts)
	opts = opts or {}
	if type(provider) ~= "table" then
		return false, "No active provider."
	end
	local okLimit, limitErr = Providers.CanRequest(provider.id)
	if not okLimit then
		return false, limitErr
	end
	if trim(provider.apiKey) == "" then
		return false, "API key is missing for " .. tostring(provider.name) .. ". Add it in Settings > Providers."
	end
	if trim(provider.model) == "" then
		return false, "No model selected for " .. tostring(provider.name) .. ". Pick a model in Settings > Providers."
	end
	local thinkingChoice = opts.thinkingChoice or provider.thinkingChoice or "default"
	local requestOpts = {
		temperature = opts.temperature,
		maxTokens = opts.maxTokens,
		tools = opts.tools,
	}
	local res = dispatchChat(provider, messages, requestOpts, thinkingChoice)
	if res.success then
		local decoded = Providers._http.TryDecodeJson(res.body)
		if type(decoded) ~= "table" then
			return false, "Could not parse response from " .. tostring(provider.name) .. "."
		end
		return true, parseResponse(provider, decoded)
	end
	local originalError = failureText(provider, res)
	if not thinkingRejection(res, thinkingChoice) then
		return false, originalError
	end
	local fallbackAllowed, fallbackLimit = Providers.CanRequest(provider.id)
	if not fallbackAllowed then
		return false, originalError .. " " .. tostring(fallbackLimit)
	end
	local retry = dispatchChat(provider, messages, requestOpts, "default")
	if not retry.success then
		return false, originalError .. " Model default retry also failed: " .. failureText(provider, retry)
	end
	local decoded = Providers._http.TryDecodeJson(retry.body)
	if type(decoded) ~= "table" then
		return false, "Model default retry returned an invalid response."
	end
	local parsed = parseResponse(provider, decoded)
	parsed.fellBackToDefault = true
	parsed.rejectedError = originalError
	parsed.warning = originalError .. " Retried once with Model default."
	return true, parsed
end

return Providers
