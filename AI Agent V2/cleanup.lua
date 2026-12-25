--[[ MK-Agent / cleanup.lua
	Central registry for everything that can leak: connections, tweens, instances,
	background threads and transient caches.
]]

local TweenService = game:GetService("TweenService")

local Cleanup = {
	Connections = {},
	Tweens = {},
	Instances = {},
	Threads = {},
	Caches = {},
	Callbacks = {},
	Destroyed = false,
}

local AUTO_PRUNE_EVERY = 400
local addedSincePrune = 0

local function pruneConnections(self)
	local kept, removed = {}, 0
	for _, connection in ipairs(self.Connections) do
		if connection.Connected then
			table.insert(kept, connection)
		else
			removed += 1
		end
	end
	self.Connections = kept
	return removed
end

local function pruneInstances(self)
	local kept, removed = {}, 0
	for _, instance in ipairs(self.Instances) do
		if instance.Parent ~= nil then
			table.insert(kept, instance)
		else
			removed += 1
		end
	end
	self.Instances = kept
	return removed
end

local function pruneThreads(self)
	for thread in pairs(self.Threads) do
		if coroutine.status(thread) == "dead" then
			self.Threads[thread] = nil
		end
	end
end

-- Connects a signal and remembers the connection. Destroying the owning instance
-- disconnects it automatically; the reference is dropped at the next prune.
function Cleanup:Connect(signal, callback)
	local connection = signal:Connect(callback)
	table.insert(self.Connections, connection)
	addedSincePrune += 1
	if addedSincePrune >= AUTO_PRUNE_EVERY then
		addedSincePrune = 0
		pruneConnections(self)
	end
	return connection
end

function Cleanup:Track(instance)
	table.insert(self.Instances, instance)
	return instance
end

function Cleanup:Tween(instance, info, properties)
	local tween = TweenService:Create(instance, info, properties)
	self.Tweens[tween] = true
	tween.Completed:Once(function()
		self.Tweens[tween] = nil
	end)
	tween:Play()
	return tween
end

function Cleanup:Spawn(callback, ...)
	pruneThreads(self)
	local thread = task.spawn(callback, ...)
	if coroutine.status(thread) ~= "dead" then
		self.Threads[thread] = true
	end
	return thread
end

function Cleanup:Cache(name)
	self.Caches[name] = self.Caches[name] or {}
	return self.Caches[name]
end

function Cleanup:OnDestroy(callback)
	table.insert(self.Callbacks, callback)
end

local OLD_RESULT_LIMIT = 1500

-- Keeps the newest messages in each chat, and shortens bulky tool output in older ones.
local function trimChats(chats, maxMessages)
	local removed = 0
	for _, chat in pairs(chats or {}) do
		local messages = chat.messages
		if type(messages) == "table" then
			local excess = #messages - maxMessages
			if excess > 0 then
				local kept = table.move(messages, excess + 1, #messages, 1, {})
				chat.messages = kept
				removed += excess
				if chat.compactedUpTo then
					chat.compactedUpTo = math.max(0, chat.compactedUpTo - excess)
				end
			end
			for index = 1, #chat.messages - 6 do
				for _, segment in ipairs(chat.messages[index].segments or {}) do
					for _, run in ipairs(segment.tools or {}) do
						if type(run.result) == "string" and #run.result > OLD_RESULT_LIMIT then
							run.result = run.result:sub(1, OLD_RESULT_LIMIT) .. "\n[shortened by the optimizer]"
						end
					end
				end
			end
		end
	end
	return removed
end

function Cleanup:Optimize(iconManager, chatsTable, maxMessagesPerChat)
	local before = collectgarbage("count")
	local report = { connections = 0, tweens = 0, instances = 0, icons = 0, caches = 0, messages = 0 }

	report.connections = pruneConnections(self)
	report.instances = pruneInstances(self)
	pruneThreads(self)

	for tween in pairs(self.Tweens) do
		local state = tween.PlaybackState
		if state == Enum.PlaybackState.Completed or state == Enum.PlaybackState.Cancelled then
			self.Tweens[tween] = nil
			report.tweens += 1
		end
	end

	if iconManager and iconManager.Prune then
		report.icons = iconManager:Prune()
	end

	for _, cache in pairs(self.Caches) do
		for key in pairs(cache) do
			cache[key] = nil
			report.caches += 1
		end
	end

	report.messages = trimChats(chatsTable, maxMessagesPerChat or 200)

	-- Some executors and Studio only allow "count"; a refused collect is harmless.
	pcall(function()
		collectgarbage("collect")
	end)
	report.freedKB = math.max(0, math.floor(before - collectgarbage("count")))
	return report
end

function Cleanup:DestroyAll(iconManager)
	if self.Destroyed then
		return
	end
	self.Destroyed = true

	for _, callback in ipairs(self.Callbacks) do
		pcall(callback)
	end
	for _, connection in ipairs(self.Connections) do
		pcall(connection.Disconnect, connection)
	end
	for tween in pairs(self.Tweens) do
		pcall(tween.Cancel, tween)
	end
	if iconManager and iconManager.Clear then
		pcall(iconManager.Clear, iconManager)
	end
	for _, instance in ipairs(self.Instances) do
		pcall(instance.Destroy, instance)
	end

	local current = coroutine.running()
	for thread in pairs(self.Threads) do
		if thread ~= current then
			pcall(task.cancel, thread)
		end
	end

	self.Connections, self.Tweens, self.Instances = {}, {}, {}
	self.Threads, self.Caches, self.Callbacks = {}, {}, {}
	pcall(function()
		collectgarbage("collect")
	end)
end

return Cleanup
