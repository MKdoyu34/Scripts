--====================================================================
-- OpenCode AI v2 • providers.lua
-- Default Pokemon-Card Providers (OpenAI, Google DeepMind, Anthropic),
-- Custom Providers, Auto Model Fetching, Presets, & Multi-Agent Runner
--====================================================================

local HttpService = game:GetService("HttpService")

local Providers = {}

Providers.THINKING_TYPES = { "None", "Low", "Medium", "High", "Extended" }
Providers.API_FORMATS = { "openai", "gemini", "anthropic" }

Providers.Defaults = {
    {
        id = "openai",
        name = "OpenAI",
        baseUrl = "https://api.openai.com/v1",
        apiFormat = "openai",
        apiKey = "",
        model = "gpt-4o",
        models = { "gpt-4o", "gpt-4o-mini", "o3-mini", "o1", "o1-mini", "gpt-4.1" },
        thinkingType = "Medium",
        isDefault = true,
        badge = "DEFAULT",
        accentHex = "#10A37F",
    },
    {
        id = "google_deepmind",
        name = "Google DeepMind",
        baseUrl = "https://generativelanguage.googleapis.com/v1beta",
        apiFormat = "gemini",
        apiKey = "",
        model = "gemini-2.5-flash",
        models = { "gemini-2.5-flash", "gemini-2.5-pro", "gemini-2.0-flash", "gemini-2.0-flash-thinking-exp" },
        thinkingType = "Medium",
        isDefault = true,
        badge = "DEFAULT",
        accentHex = "#4285F4",
    },
    {
        id = "anthropic",
        name = "Anthropic",
        baseUrl = "https://api.anthropic.com/v1",
        apiFormat = "anthropic",
        apiKey = "",
        model = "claude-sonnet-4-20250514",
        models = { "claude-sonnet-4-20250514", "claude-3-7-sonnet-latest", "claude-3-5-sonnet-latest", "claude-3-5-haiku-latest" },
        thinkingType = "Medium",
        isDefault = true,
        badge = "DEFAULT",
        accentHex = "#D97757",
    },
}

Providers.Presets = {
    {
        id = "default_agent",
        name = "Default Agent",
        description = "Balanced coding, Roblox docs, web search, math, and workspace tools.",
        systemPrompt = "You are OpenCode AI, an autonomous Roblox Luau AI agent with JSON tools for DuckDuckGo web search, Roblox Docs lookup, game inspection, math, Luau execution, filesystem editing, and visible virtual mouse control. Think clearly and call tools whenever helpful.",
        temperature = 0.7,
        maxTokens = 2048,
        thinkingType = "Medium",
        toolsEnabled = true,
    },
    {
        id = "roblox_architect",
        name = "Roblox Luau Architect",
        description = "Uses roblox_docs_search, search_game_instances & run_luau to engineer clean code.",
        systemPrompt = "You are an expert Roblox Luau developer. Use roblox_docs_search to verify API details, inspect_instance/search_game_instances to explore the game hierarchy, and get_script_source when needed.",
        temperature = 0.3,
        maxTokens = 4096,
        thinkingType = "High",
        toolsEnabled = true,
    },
    {
        id = "researcher",
        name = "DuckDuckGo Researcher",
        description = "Grounded no-key web & Roblox documentation researcher.",
        systemPrompt = "Always ground factual answers using web_search, roblox_docs_search, or web_fetch before responding. Cite exact URLs returned by tools.",
        temperature = 0.4,
        maxTokens = 2048,
        thinkingType = "Medium",
        toolsEnabled = true,
    },
    {
        id = "computer_operator",
        name = "Device / Computer-Use Agent",
        description = "Drives the visible AI virtual mouse & keyboard actions carefully.",
        systemPrompt = "You can move the visible AI cursor using computer_mouse (move, move_relative, click, right_click) and tap keys with computer_key. Always state where you are moving before clicking.",
        temperature = 0.2,
        maxTokens = 1536,
        thinkingType = "Low",
        toolsEnabled = true,
    },
    {
        id = "math_solver",
        name = "Math & Logic Solver",
        description = "Verifies every calculation with math_eval.",
        systemPrompt = "Always verify calculations with math_eval and present clear step-by-step reasoning.",
        temperature = 0.1,
        maxTokens = 2048,
        thinkingType = "High",
        toolsEnabled = true,
    },
}

local function trimSlash(url)
    return tostring(url or ""):gsub("/+$", "")
end

local function thinkingBudget(tType)
    if tType == "Low" then return 1024 end
    if tType == "Medium" then return 4096 end
    if tType == "High" then return 10240 end
    if tType == "Extended" then return 20480 end
    return 0
end

function Providers.FetchModels(httpRequest, provider)
    if not httpRequest then return nil, "Executor lacks HTTP request()" end
    local base = trimSlash(provider.baseUrl)
    local key = tostring(provider.apiKey or "")
    if key == "" then return nil, "Enter an API key first" end

    local url, headers = "", {}
    if provider.apiFormat == "gemini" then
        url = base .. "/models?key=" .. HttpService:UrlEncode(key)
    elseif provider.apiFormat == "anthropic" then
        url = base .. "/models"
        headers = { ["x-api-key"] = key, ["anthropic-version"] = "2023-06-01" }
    else
        url = base .. "/models"
        headers = { ["Authorization"] = "Bearer " .. key }
    end

    local ok, res = pcall(httpRequest, { Url = url, Method = "GET", Headers = headers })
    if not ok or not res then return nil, "Request failed" end
    if res.StatusCode < 200 or res.StatusCode >= 300 then
        return nil, "HTTP " .. tostring(res.StatusCode)
    end
    local okJ, data = pcall(function() return HttpService:JSONDecode(res.Body) end)
    if not okJ or type(data) ~= "table" then return nil, "Invalid JSON" end

    local list = {}
    if provider.apiFormat == "gemini" and type(data.models) == "table" then
        for _, m in ipairs(data.models) do
            if m.name then table.insert(list, tostring(m.name):gsub("^models/", "")) end
        end
    elseif type(data.data) == "table" then
        for _, m in ipairs(data.data) do
            if m.id then table.insert(list, tostring(m.id)) end
        end
    end
    table.sort(list)
    if #list == 0 then return nil, "No models returned" end
    return list, nil
end

function Providers.CallLLM(httpRequest, provider, modelOverride, config, messages, tools)
    if not httpRequest then return nil, "Executor lacks HTTP request()" end
    if not provider then return nil, "Provider not found" end
    local base = trimSlash(provider.baseUrl)
    local key = tostring(provider.apiKey or "")
    if key == "" then return nil, "API key is empty for " .. tostring(provider.name) end

    local modelName = (modelOverride and modelOverride ~= "") and modelOverride or provider.model
    local sysPrompt = config.systemPrompt or ""
    local temp = tonumber(config.temperature) or 0.7
    local maxTok = tonumber(config.maxTokens) or 2048
    local tType = provider.thinkingType or "Medium"
    local url, headers, bodyTable

    if provider.apiFormat == "gemini" then
        url = base .. "/models/" .. HttpService:UrlEncode(modelName) .. ":generateContent?key=" .. HttpService:UrlEncode(key)
        headers = { ["Content-Type"] = "application/json" }
        local contents = {}
        for _, msg in ipairs(messages) do
            if msg.role == "user" then
                table.insert(contents, { role = "user", parts = { { text = tostring(msg.content or "") } } })
            elseif msg.role == "assistant" then
                local parts = {}
                if msg.content and msg.content ~= "" then table.insert(parts, { text = tostring(msg.content) }) end
                if type(msg.toolCalls) == "table" then
                    for _, tc in ipairs(msg.toolCalls) do
                        table.insert(parts, { functionCall = { name = tc.name, args = tc.args or {} } })
                    end
                end
                if #parts > 0 then table.insert(contents, { role = "model", parts = parts }) end
            elseif msg.role == "tool" then
                table.insert(contents, {
                    role = "user",
                    parts = { { functionResponse = { name = msg.toolName, response = msg.result or {} } } },
                })
            end
        end
        bodyTable = { contents = contents, generationConfig = { temperature = temp, maxOutputTokens = maxTok } }
        if sysPrompt ~= "" then bodyTable.systemInstruction = { parts = { { text = sysPrompt } } } end
        if tools and #tools > 0 then
            local decls = {}
            for _, t in ipairs(tools) do
                table.insert(decls, { name = t.name, description = t.description, parameters = t.parameters })
            end
            bodyTable.tools = { { functionDeclarations = decls } }
        end

    elseif provider.apiFormat == "anthropic" then
        url = base .. "/messages"
        headers = {
            ["Content-Type"] = "application/json",
            ["x-api-key"] = key,
            ["anthropic-version"] = "2023-06-01",
        }
        local antMsgs = {}
        for _, msg in ipairs(messages) do
            if msg.role == "user" then
                table.insert(antMsgs, { role = "user", content = tostring(msg.content or "") })
            elseif msg.role == "assistant" then
                local blocks = {}
                if msg.content and msg.content ~= "" then table.insert(blocks, { type = "text", text = tostring(msg.content) }) end
                if type(msg.toolCalls) == "table" then
                    for _, tc in ipairs(msg.toolCalls) do
                        table.insert(blocks, { type = "tool_use", id = tc.id, name = tc.name, input = tc.args or {} })
                    end
                end
                if #blocks > 0 then table.insert(antMsgs, { role = "assistant", content = blocks }) end
            elseif msg.role == "tool" then
                table.insert(antMsgs, {
                    role = "user",
                    content = { { type = "tool_result", tool_use_id = msg.toolCallId, content = HttpService:JSONEncode(msg.result or {}) } },
                })
            end
        end
        bodyTable = {
            model = modelName,
            max_tokens = math.max(maxTok, thinkingBudget(tType) + 512),
            system = sysPrompt,
            messages = antMsgs,
        }
        local budget = thinkingBudget(tType)
        if budget > 0 and (modelName:find("3%-7") or modelName:find("sonnet%-4") or modelName:find("opus%-4")) then
            bodyTable.thinking = { type = "enabled", budget_tokens = budget }
        else
            bodyTable.temperature = temp
        end
        if tools and #tools > 0 then
            local aTools = {}
            for _, t in ipairs(tools) do
                table.insert(aTools, { name = t.name, description = t.description, input_schema = t.parameters })
            end
            bodyTable.tools = aTools
        end

    else
        url = base .. "/chat/completions"
        headers = { ["Content-Type"] = "application/json", ["Authorization"] = "Bearer " .. key }
        local oaiMsgs = {}
        if sysPrompt ~= "" then table.insert(oaiMsgs, { role = "system", content = sysPrompt }) end
        for _, msg in ipairs(messages) do
            if msg.role == "user" then
                table.insert(oaiMsgs, { role = "user", content = tostring(msg.content or "") })
            elseif msg.role == "assistant" then
                local m = { role = "assistant", content = msg.content or "" }
                if type(msg.toolCalls) == "table" and #msg.toolCalls > 0 then
                    m.tool_calls = {}
                    for _, tc in ipairs(msg.toolCalls) do
                        table.insert(m.tool_calls, {
                            id = tc.id,
                            type = "function",
                            ["function"] = { name = tc.name, arguments = HttpService:JSONEncode(tc.args or {}) },
                        })
                    end
                end
                table.insert(oaiMsgs, m)
            elseif msg.role == "tool" then
                table.insert(oaiMsgs, {
                    role = "tool",
                    tool_call_id = msg.toolCallId,
                    name = msg.toolName,
                    content = HttpService:JSONEncode(msg.result or {}),
                })
            end
        end
        bodyTable = { model = modelName, messages = oaiMsgs, temperature = temp, max_tokens = maxTok }
        if tType ~= "None" and (modelName:sub(1, 2) == "o1" or modelName:sub(1, 2) == "o3") then
            local eff = tType:lower()
            if eff == "extended" then eff = "high" end
            bodyTable.reasoning_effort = eff
            bodyTable.temperature = nil
        end
        if tools and #tools > 0 then
            local oTools = {}
            for _, t in ipairs(tools) do
                table.insert(oTools, {
                    type = "function",
                    ["function"] = { name = t.name, description = t.description, parameters = t.parameters },
                })
            end
            bodyTable.tools = oTools
        end
    end

    local ok, res = pcall(httpRequest, {
        Url = url,
        Method = "POST",
        Headers = headers,
        Body = HttpService:JSONEncode(bodyTable),
    })
    if not ok or not res then return nil, "HTTP request failed" end
    if res.StatusCode < 200 or res.StatusCode >= 300 then
        return nil, "HTTP " .. tostring(res.StatusCode) .. ": " .. tostring(res.Body or ""):sub(1, 220)
    end
    local okJ, data = pcall(function() return HttpService:JSONDecode(res.Body) end)
    if not okJ or type(data) ~= "table" then return nil, "Invalid JSON response" end

    local replyText, thinkingText, toolCalls = "", "", {}
    if provider.apiFormat == "gemini" then
        local parts = data.candidates and data.candidates[1] and data.candidates[1].content and data.candidates[1].content.parts or {}
        for i, p in ipairs(parts) do
            if p.thought then
                thinkingText = thinkingText .. tostring(p.text or "")
            elseif p.text then
                replyText = replyText .. tostring(p.text)
            elseif p.functionCall then
                table.insert(toolCalls, {
                    id = "gem_" .. tostring(os.time()) .. "_" .. tostring(i),
                    name = p.functionCall.name,
                    args = p.functionCall.args or {},
                })
            end
        end
    elseif provider.apiFormat == "anthropic" then
        for _, b in ipairs(data.content or {}) do
            if b.type == "thinking" then
                thinkingText = thinkingText .. tostring(b.thinking or "")
            elseif b.type == "text" then
                replyText = replyText .. tostring(b.text or "")
            elseif b.type == "tool_use" then
                table.insert(toolCalls, { id = b.id or ("ant_" .. tostring(os.time())), name = b.name, args = b.input or {} })
            end
        end
    else
        local msg = data.choices and data.choices[1] and data.choices[1].message or {}
        replyText = tostring(msg.content or "")
        if msg.reasoning_content then thinkingText = tostring(msg.reasoning_content) end
        for _, tc in ipairs(msg.tool_calls or {}) do
            local args = {}
            if tc["function"] and tc["function"].arguments then
                local okA, dec = pcall(function() return HttpService:JSONDecode(tc["function"].arguments) end)
                if okA and type(dec) == "table" then args = dec end
            end
            table.insert(toolCalls, {
                id = tc.id or ("oai_" .. tostring(os.time())),
                name = tc["function"] and tc["function"].name or "unknown",
                args = args,
            })
        end
    end

    return { text = replyText, thinking = thinkingText, toolCalls = toolCalls }, nil
end

return Providers
