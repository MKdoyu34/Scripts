-- Agent.lua
-- Chat loop, multi-step tool orchestration, multi-agent collaboration
-- and chat compaction for MK-Agent.
-- Supports native JSON tool calls and inline TOOL_USE blocks,
-- parallel execution and continuous / unlimited loops.

local Agent = {}

local HttpService = game:GetService("HttpService")

Agent._config = nil
Agent._providers = nil
Agent._tools = nil
Agent._cleanup = nil
Agent._http = nil
Agent._ui = nil
Agent._running = false
Agent._stopRequested = false
Agent._history = {}
Agent._chatId = ""
Agent._chatCounter = 0
Agent._callCounter = 0

local function trim(s)
	if type(s) ~= "string" then
		return ""
	end
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function uiCall(fnName, ...)
	if Agent._ui == nil then
		return
	end
	local fn = Agent._ui[fnName]
	if type(fn) ~= "function" then
		return
	end
	local args = { ... }
	pcall(function()
		fn(Agent._ui, unpack(args))
	end)
end

local function encodeJson(value)
	local ok, raw = pcall(function()
		return HttpService:JSONEncode(value or {})
	end)
	if ok and type(raw) == "string" then
		return raw
	end
	return "{}"
end

local function newChatId()
	Agent._chatCounter = Agent._chatCounter + 1
	return "chat_" .. tostring(os.time()) .. "_" .. tostring(Agent._chatCounter) .. "_" .. tostring(math.floor(os.clock() * 1000))
end

local function ensureChat(cfg)
	if type(cfg.chats) ~= "table" then
		cfg.chats = {}
	end
	if type(cfg.currentChatId) ~= "string" or cfg.currentChatId == "" or cfg.chats[cfg.currentChatId] == nil then
		local id = newChatId()
		cfg.currentChatId = id
		cfg.chats[id] = { id = id, title = "New Chat", messages = {} }
	end
	local chat = cfg.chats[cfg.currentChatId]
	if type(chat.messages) ~= "table" then
		chat.messages = {}
	end
	return chat
end

function Agent.Init(config, providers, tools, cleanup, http)
	Agent._config = config
	Agent._providers = providers
	Agent._tools = tools
	Agent._cleanup = cleanup
	Agent._http = http
	Agent._running = false
	Agent._stopRequested = false
	Agent.LoadCurrentChat()
	return Agent
end

function Agent.SetUI(ui)
	Agent._ui = ui
end

function Agent.IsRunning()
	return Agent._running
end

function Agent.Stop()
	Agent._stopRequested = true
	uiCall("SetCursorVisible", false)
end

function Agent.LoadCurrentChat()
	local cfg = Agent._config.Get()
	local chat = ensureChat(cfg)
	Agent._chatId = cfg.currentChatId
	Agent._history = chat.messages
end

function Agent.SaveHistory()
	local cfg = Agent._config.Get()
	if Agent._chatId == "" then
		Agent.LoadCurrentChat()
	end
	cfg.currentChatId = Agent._chatId
	local chat = ensureChat(cfg)
	chat.messages = Agent._history
	Agent._config.Save()
end

function Agent.NewChat()
	local cfg = Agent._config.Get()
	local id = newChatId()
	cfg.chats[id] = { id = id, title = "New Chat", messages = {} }
	cfg.currentChatId = id
	Agent._chatId = id
	Agent._history = cfg.chats[id].messages
	Agent._config.Save()
	return id
end

function Agent.LoadChat(chatId)
	local cfg = Agent._config.Get()
	if type(cfg.chats[chatId]) ~= "table" then
		return false
	end
	cfg.currentChatId = chatId
	Agent._chatId = chatId
	Agent._history = cfg.chats[chatId].messages or {}
	if type(Agent._history) ~= "table" then
		Agent._history = {}
		cfg.chats[chatId].messages = Agent._history
	end
	Agent._config.Save()
	return true
end

function Agent.GetHistory()
	return Agent._history
end

function Agent.EstimateTokens(text)
	if type(text) ~= "string" then
		text = tostring(text or "")
	end
	return math.max(1, math.floor(#text / 4))
end

function Agent.EstimateHistoryTokens()
	local total = 0
	for _, m in ipairs(Agent._history) do
		total = total + Agent.EstimateTokens(tostring(m.content or ""))
		if type(m.tool_calls) == "table" then
			total = total + Agent.EstimateTokens(encodeJson(m.tool_calls))
		end
	end
	return total
end

local function compactionCutoff()
	local count = #Agent._history
	if count <= 2 then
		return nil
	end
	local last = Agent._history[count]
	if last.role == "assistant" and type(last.tool_calls) == "table" and #last.tool_calls > 0 then
		return nil
	end
	local cutoff = math.max(1, count - 4 + 1)
	while cutoff > 1 do
		local previous = Agent._history[cutoff - 1]
		local current = Agent._history[cutoff]
		local previousHasCalls = previous.role == "assistant" and type(previous.tool_calls) == "table" and #previous.tool_calls > 0
		if current.role == "tool" or previousHasCalls then
			cutoff = cutoff - 1
		else
			break
		end
	end
	if cutoff <= 1 then
		return nil
	end
	return cutoff
end

local function compactDeterministic()
	local cutoff = compactionCutoff()
	if cutoff == nil then
		return true, "History is already short or ends with an unfinished tool call; nothing to compact."
	end
	local older = {}
	local recent = {}
	for i, m in ipairs(Agent._history) do
		if i < cutoff then
			table.insert(older, m)
		else
			table.insert(recent, m)
		end
	end
	if #older == 0 then
		return true, "Nothing to compact."
	end
	local summaryLines = { "Summary of earlier conversation; preserve facts, decisions, file paths and tool results:" }
	for _, m in ipairs(older) do
		local role = tostring(m.role or "user")
		local content = tostring(m.content or "")
		if type(m.tool_calls) == "table" and #m.tool_calls > 0 then
			content = content .. "\n" .. encodeJson(m.tool_calls)
		end
		if #content > 700 then
			content = content:sub(1, 700) .. "..."
		end
		table.insert(summaryLines, role .. ": " .. content)
	end
	local newHistory = { { role = "system", content = table.concat(summaryLines, "\n") } }
	for _, m in ipairs(recent) do
		table.insert(newHistory, m)
	end
	Agent._history = newHistory
	Agent.SaveHistory()
	local msg = "Compacted " .. tostring(#older) .. " older messages into a summary. Recent " .. tostring(#recent) .. " messages kept."
	uiCall("Notify", "success", "Chat compacted", msg)
	return true, msg
end

function Agent.CompactHistory(manual)
	return compactDeterministic()
end

function Agent.CompactWithAI()
	local cutoff = compactionCutoff()
	if cutoff == nil then
		return compactDeterministic()
	end
	local provider = Agent._providers.GetActive()
	if provider == nil or trim(provider.apiKey) == "" or trim(provider.model) == "" then
		return compactDeterministic()
	end
	local older = {}
	local recent = {}
	for i, m in ipairs(Agent._history) do
		if i < cutoff then
			table.insert(older, m)
		else
			table.insert(recent, m)
		end
	end
	if #older == 0 then
		return true, "Nothing to compact."
	end
	local callOk, ok, parsed = pcall(function()
		return Agent._providers.SendChat(provider, {
			{ role = "system", content = "Summarize this conversation for continuation. Preserve all facts, decisions, active file paths, tool results, errors and unanswered questions. Return only the summary." },
			{ role = "user", content = encodeJson(older) },
		}, { temperature = 0.2, maxTokens = 1200, tools = {}, thinkingChoice = "default" })
	end)
	if not callOk or not ok or type(parsed) ~= "table" or trim(tostring(parsed.content or "")) == "" then
		return compactDeterministic()
	end
	Agent._history = {
		{ role = "system", content = "AI conversation summary:\n" .. tostring(parsed.content) },
	}
	for _, m in ipairs(recent) do
		table.insert(Agent._history, m)
	end
	Agent.SaveHistory()
	uiCall("Notify", "success", "AI chat compacted", "The summary preserves facts, decisions, paths and tool results.")
	return true, parsed.content
end

local function buildMessagesForProvider()
	local cfg = Agent._config.Get()
	local msgs = { { role = "system", content = cfg.systemPrompt or "" } }
	for _, m in ipairs(Agent._history) do
		table.insert(msgs, m)
	end
	return msgs
end

local function normalizeArguments(raw)
	if type(raw) == "table" then
		return raw
	end
	if type(raw) == "string" and raw ~= "" then
		local decoded = Agent._http ~= nil and Agent._http.TryDecodeJson and Agent._http.TryDecodeJson(raw) or nil
		if type(decoded) == "table" then
			return decoded
		end
	end
	return {}
end

local function collectToolCalls(parsed)
	local calls = {}
	if type(parsed) ~= "table" then
		return calls
	end
	if type(parsed.toolCalls) == "table" then
		for _, tc in ipairs(parsed.toolCalls) do
			table.insert(calls, {
				id = tc.id,
				name = Agent._tools.NormalizeName(tc.name),
				args = normalizeArguments(tc.arguments),
			})
		end
	end
	local combined = tostring(parsed.thinking or "") .. "\n" .. tostring(parsed.content or "")
	for _, call in ipairs(Agent._tools.ParseToolUseBlocks(combined)) do
		table.insert(calls, call)
	end
	for i, call in ipairs(calls) do
		if call.id == nil or call.id == "" then
			Agent._callCounter = Agent._callCounter + 1
			call.id = "xml_" .. tostring(Agent._callCounter)
		end
		call.name = Agent._tools.NormalizeName(call.name)
		call.args = type(call.args) == "table" and call.args or {}
	end
	return calls
end

local function stripToolUseBlocks(text)
	if type(text) ~= "string" then
		return ""
	end
	return (text:gsub("<TOOL_USE>.-</TOOL_USE>", ""))
end

local function makeAssistantEntry(content, calls)
	local toolCalls = {}
	for i, call in ipairs(calls) do
		toolCalls[i] = {
			id = call.id or ("call_" .. tostring(i)),
			type = "function",
			["function"] = { name = call.name, arguments = encodeJson(call.args) },
		}
	end
	return { role = "assistant", content = content or "", tool_calls = toolCalls }
end

local function appendToolResults(calls, results, destination)
	local resultList = results or {}
	local byId = {}
	for _, result in ipairs(resultList) do
		if result.id ~= nil then
			byId[result.id] = result
		end
	end
	for i, call in ipairs(calls) do
		local result = byId[call.id]
		if result == nil then
			result = resultList[i]
		end
		if result == nil then
			result = { id = call.id, name = call.name, result = "Tool did not return a result.", status = "error" }
		end
		table.insert(destination, {
			role = "tool",
			tool_call_id = result.id or call.id or "",
			tool_name = result.name or call.name or "tool",
			content = tostring(result.result or ""),
		})
	end
end

local function maxSteps()
	local cfg = Agent._config.Get()
	if cfg.unlimitedSteps == true then
		return math.huge
	end
	return math.max(1, math.floor(tonumber(cfg.maxToolSteps) or 10))
end

local function finishUiAfterRun()
	Agent._running = false
	uiCall("SetPending", false)
	uiCall("SetTyping", false)
	uiCall("SetThinking", false)
	uiCall("SetCursorVisible", false)
	uiCall("SetSendState", false)
end

function Agent.SendMessage(userText, attachments)
	if Agent._running then
		return false, "Agent is already running."
	end
	if trim(userText) == "" and (attachments == nil or #attachments == 0) then
		return false, "Message is empty."
	end
	local provider = Agent._providers.GetActive()
	if provider == nil then
		return false, "No active provider."
	end
	if trim(provider.apiKey) == "" then
		return false, "Add an API key for " .. tostring(provider.name) .. " in Settings > Providers."
	end
	if trim(provider.model) == "" then
		return false, "Select a model for " .. tostring(provider.name) .. " in Settings > Providers."
	end
	local displayText = tostring(userText or "")
	if attachments ~= nil and #attachments > 0 then
		local parts = {}
		for _, att in ipairs(attachments) do
			table.insert(parts, "[Attached file: " .. tostring(att.name) .. "]\n" .. tostring(att.content or ""))
		end
		displayText = displayText .. "\n\n" .. table.concat(parts, "\n\n")
	end
	Agent._running = true
	Agent._stopRequested = false
	table.insert(Agent._history, { role = "user", content = displayText })
	Agent.SaveHistory()
	uiCall("AddUserMessage", displayText)
	uiCall("SetPending", true)
	uiCall("SetSendState", true)
	task.spawn(function()
		local callOk, runOk, runErr = pcall(function()
			return Agent.RunLoop(provider)
		end)
		if not callOk then
			runErr = runOk
			runOk = false
		end
		finishUiAfterRun()
		if not runOk then
			uiCall("Notify", "error", "Agent error", tostring(runErr))
			uiCall("SetError", true)
		else
			uiCall("SetError", false)
		end
	end)
	return true, nil
end

function Agent.RunLoop(provider)
	local step = 0
	local limit = maxSteps()
	while true do
		if Agent._stopRequested then
			uiCall("Notify", "info", "Stopped", "Agent loop stopped by user.")
			return true, nil
		end
		if step >= limit then
			uiCall("Notify", "warning", "Step limit", "Reached max tool steps. Increase the limit or enable Unlimited.")
			return true, nil
		end
		step = step + 1
		uiCall("SetThinking", true)
		local ok, parsed = Agent._providers.SendChat(provider, buildMessagesForProvider(), {
			temperature = Agent._config.Get().temperature,
			maxTokens = Agent._config.Get().maxTokens,
			tools = Agent._tools.GetSchemas(),
			thinkingChoice = provider.thinkingChoice or "default",
		})
		uiCall("SetThinking", false)
		if not ok then
			return false, parsed
		end
		if type(parsed) ~= "table" then
			return false, "Provider returned an invalid response."
		end
		if parsed.fellBackToDefault then
			uiCall("Notify", "warning", "Thinking fallback", tostring(parsed.warning or "Retried with Model default."))
		end
		local rawThinking = tostring(parsed.thinking or "")
		local rawContent = tostring(parsed.content or "")
		local cleanThinking = trim(stripToolUseBlocks(rawThinking))
		local cleanContent = trim(stripToolUseBlocks(rawContent))
		local calls = collectToolCalls(parsed)
		if #calls == 0 then
			local finalText = cleanContent
			if finalText == "" then
				finalText = cleanThinking
			end
			if finalText == "" then
				finalText = "(empty response)"
			end
			table.insert(Agent._history, { role = "assistant", content = finalText })
			Agent.SaveHistory()
			uiCall("AddAssistantMessage", finalText, cleanThinking)
			uiCall("IncrementResponseCount")
			uiCall("SetTyping", false)
			return true, nil
		end
		local entry = makeAssistantEntry(cleanContent, calls)
		table.insert(Agent._history, entry)
		Agent.SaveHistory()
		uiCall("AddAssistantMessage", cleanContent ~= "" and cleanContent or cleanThinking, cleanThinking)
		uiCall("AddToolCalls", calls)
		uiCall("SetTyping", true)
		local results = Agent._tools.ExecuteParallel(calls)
		uiCall("SetTyping", false)
		uiCall("UpdateToolResults", results)
		appendToolResults(calls, results, Agent._history)
		Agent.SaveHistory()
		if Agent.EstimateHistoryTokens() > 30000 then
			Agent.CompactHistory(false)
		end
	end
end

local function copyMessages(messages)
	local out = {}
	for _, m in ipairs(messages or {}) do
		table.insert(out, m)
	end
	return out
end

local function callWithModel(provider, model, messages, opts)
	local savedModel = provider.model
	provider.model = model
	local callOk, ok, parsed = pcall(function()
		return Agent._providers.SendChat(provider, messages, opts)
	end)
	provider.model = savedModel
	if not callOk then
		return false, ok
	end
	return ok, parsed
end

local function runCollaborator(provider, model, messages, label)
	local working = copyMessages(messages)
	local allCalls = {}
	local allResults = {}
	local limit = maxSteps()
	local step = 0
	while step < limit do
		step = step + 1
		if Agent._stopRequested then
			return false, "Stopped by user.", "", working, allCalls, allResults
		end
		uiCall("SetThinking", true)
		local ok, parsed = callWithModel(provider, model, working, {
			temperature = Agent._config.Get().temperature,
			maxTokens = Agent._config.Get().maxTokens,
			tools = Agent._tools.GetSchemas(),
			thinkingChoice = provider.thinkingChoice or "default",
		})
		uiCall("SetThinking", false)
		if not ok then
			return false, parsed, "", working, allCalls, allResults
		end
		if type(parsed) ~= "table" then
			return false, "Provider returned an invalid response.", "", working, allCalls, allResults
		end
		local cleanContent = trim(stripToolUseBlocks(tostring(parsed.content or "")))
		local cleanThinking = trim(stripToolUseBlocks(tostring(parsed.thinking or "")))
		local calls = collectToolCalls(parsed)
		if #calls == 0 then
			local text = cleanContent
			if text == "" then
				text = cleanThinking
			end
			if text == "" then
				text = "(empty response)"
			end
			return true, text, cleanThinking, working, allCalls, allResults
		end
		table.insert(working, makeAssistantEntry(cleanContent, calls))
		for _, call in ipairs(calls) do
			table.insert(allCalls, call)
		end
		uiCall("SetTyping", true)
		local results = Agent._tools.ExecuteParallel(calls)
		uiCall("SetTyping", false)
		for _, result in ipairs(results) do
			table.insert(allResults, result)
		end
		appendToolResults(calls, results, working)
	end
	return false, "Collaborator reached the tool-step limit.", "", working, allCalls, allResults
end

function Agent.RunMultiAgent(userText, attachments)
	if Agent._running then
		return false, "Agent is already running."
	end
	if trim(userText) == "" and (attachments == nil or #attachments == 0) then
		return false, "Message is empty."
	end
	local cfg = Agent._config.Get()
	if cfg.multiAgent.enabled ~= true then
		return false, "Multi-Agent mode is not enabled."
	end
	local providerA = Agent._providers.Get(cfg.multiAgent.agentAProviderId)
	local providerB = Agent._providers.Get(cfg.multiAgent.agentBProviderId)
	if providerA == nil or providerB == nil then
		return false, "Multi-Agent providers are not configured."
	end
	local modelA = cfg.multiAgent.agentAModel ~= "" and cfg.multiAgent.agentAModel or providerA.model
	local modelB = cfg.multiAgent.agentBModel ~= "" and cfg.multiAgent.agentBModel or providerB.model
	if trim(modelA) == "" or trim(modelB) == "" then
		return false, "Select models for both agents in Settings > Multi-Agent."
	end
	if trim(providerA.apiKey) == "" or trim(providerB.apiKey) == "" then
		return false, "Add API keys for both Multi-Agent providers in Settings > Providers."
	end
	local displayText = tostring(userText or "")
	if attachments ~= nil and #attachments > 0 then
		local parts = {}
		for _, att in ipairs(attachments) do
			table.insert(parts, "[Attached file: " .. tostring(att.name) .. "]\n" .. tostring(att.content or ""))
		end
		displayText = displayText .. "\n\n" .. table.concat(parts, "\n\n")
	end
	Agent._running = true
	Agent._stopRequested = false
	table.insert(Agent._history, { role = "user", content = displayText })
	Agent.SaveHistory()
	uiCall("AddUserMessage", displayText)
	uiCall("SetPending", true)
	uiCall("SetSendState", true)
	task.spawn(function()
		local callOk, runOk, runErr = pcall(function()
			return Agent.RunMultiAgentLoop(providerA, modelA, providerB, modelB)
		end)
		if not callOk then
			runErr = runOk
			runOk = false
		end
		finishUiAfterRun()
		if not runOk then
			uiCall("Notify", "error", "Multi-Agent error", tostring(runErr))
			uiCall("SetError", true)
		else
			uiCall("SetError", false)
		end
	end)
	return true, nil
end

function Agent.RunMultiAgentLoop(providerA, modelA, providerB, modelB)
	local cfg = Agent._config.Get()
	local originalText = ""
	for i = #Agent._history, 1, -1 do
		if Agent._history[i].role == "user" then
			originalText = tostring(Agent._history[i].content or "")
			break
		end
	end
	local messagesA = {
		{ role = "system", content = tostring(cfg.systemPrompt or "") .. "\nYou are Agent A (Primary / Draft). Produce a first draft. Use tools when needed and return tool results to the conversation." },
		{ role = "user", content = originalText },
	}
	local okA, draftText, draftThinking, transcriptA, callsA, resultsA = runCollaborator(providerA, modelA, messagesA, "Agent A")
	if not okA then
		return false, draftText
	end
	uiCall("AddAssistantMessage", "[Agent A Draft]\n" .. draftText, draftThinking, "Agent A")
	if #callsA > 0 then
		uiCall("AddToolCalls", callsA)
		uiCall("UpdateToolResults", resultsA)
	end
	local contextB = "Original request:\n" .. originalText .. "\n\nAgent A draft:\n" .. draftText
	if #transcriptA > 2 then
		contextB = contextB .. "\n\nAgent A tool/context transcript:\n" .. encodeJson(transcriptA)
	end
	local messagesB = {
		{ role = "system", content = tostring(cfg.systemPrompt or "") .. "\nYou are Agent B (Reviewer / Final). Review Agent A's draft, correct errors, answer open questions, and use the supplied tool/context transcript directly. Produce the final answer." },
		{ role = "user", content = contextB },
	}
	-- Start a distinct UI message so Agent B tool calls/results cannot be
	-- attached to Agent A's draft frame.
	uiCall("AddAssistantMessage", "[Agent B Review]", "", "Agent B")
	local okB, finalText, finalThinking, _transcriptB, callsB, resultsB = runCollaborator(providerB, modelB, messagesB, "Agent B")
	if not okB then
		return false, finalText
	end
	if #callsB > 0 then
		uiCall("AddToolCalls", callsB)
		uiCall("UpdateToolResults", resultsB)
	end
	local combined = "[Agent A Draft]\n" .. draftText .. "\n\n[Agent B Final]\n" .. finalText
	table.insert(Agent._history, { role = "assistant", content = combined })
	Agent.SaveHistory()
	uiCall("AddAssistantMessage", finalText, finalThinking, "Agent B")
	uiCall("IncrementResponseCount")
	return true, nil
end

function Agent.ApplyPreset(presetId)
	local cfg = Agent._config.Get()
	if presetId == "default" then
		cfg.systemPrompt = "You are MK-Agent, a helpful AI assistant inside Roblox. Be concise, accurate and friendly. Use tools when they help."
		cfg.temperature = 0.7
		cfg.maxTokens = 4096
		cfg.toolsEnabled = true
	elseif presetId == "luau" then
		cfg.systemPrompt = "You are a senior Roblox Luau architect. Write clean, performant Luau. Prefer modules, avoid globals, handle cleanup. Use roblox_docs_search for API questions."
		cfg.temperature = 0.3
		cfg.maxTokens = 8192
		cfg.toolsEnabled = true
	elseif presetId == "researcher" then
		cfg.systemPrompt = "You are a DuckDuckGo researcher. Search the web, cite sources, summarize findings clearly. Use web_search and web_fetch."
		cfg.temperature = 0.5
		cfg.maxTokens = 4096
		cfg.toolsEnabled = true
	elseif presetId == "device" then
		cfg.systemPrompt = "You are a Device / Computer-Use agent. Move the visible AI cursor before clicking. Never fake input success. Use computer_mouse and computer_key."
		cfg.temperature = 0.4
		cfg.maxTokens = 4096
		cfg.toolsEnabled = true
	elseif presetId == "math" then
		cfg.systemPrompt = "You are a Math and Logic solver. Show steps, verify with math_eval, be precise."
		cfg.temperature = 0.2
		cfg.maxTokens = 4096
		cfg.toolsEnabled = true
	else
		return false
	end
	cfg.agentPresetId = presetId
	-- Deliberately do not touch provider thinkingChoice/thinkingLevel.
	Agent._config.Save()
	return true
end

return Agent
