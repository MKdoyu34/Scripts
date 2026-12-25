-- Cleanup.lua
-- Memory / connection optimizer for MK-Agent.
-- Tracks connections, tweens, instances and transient caches.
-- Optimize() prunes dead listeners, finished tweens, orphaned refs and stale caches.
-- DestroyAll() tears everything down on close or re-execution.
-- This module returns a table and does nothing on load.

local Cleanup = {}

Cleanup._connections = {}
Cleanup._tweens = {}
Cleanup._instances = {}
Cleanup._caches = {}
Cleanup._destroyed = false

function Cleanup.Init()
	Cleanup._connections = {}
	Cleanup._tweens = {}
	Cleanup._instances = {}
	Cleanup._caches = {}
	Cleanup._destroyed = false
	return Cleanup
end

function Cleanup.TrackConnection(conn)
	if conn == nil then
		return conn
	end
	table.insert(Cleanup._connections, conn)
	return conn
end

function Cleanup.TrackTween(tween)
	if tween == nil then
		return tween
	end
	table.insert(Cleanup._tweens, tween)
	return tween
end

function Cleanup.TrackInstance(inst)
	if inst == nil then
		return inst
	end
	table.insert(Cleanup._instances, inst)
	return inst
end

function Cleanup.TrackCache(name, tbl)
	if name == nil then
		return tbl
	end
	if tbl == nil then
		tbl = {}
	end
	Cleanup._caches[name] = tbl
	return tbl
end

function Cleanup.GetCache(name)
	return Cleanup._caches[name]
end

function Cleanup.ClearCache(name)
	if name == nil then
		Cleanup._caches = {}
		return
	end
	Cleanup._caches[name] = nil
end

function Cleanup.IsConnectionAlive(conn)
	if conn == nil then
		return false
	end
	local ok, connected = pcall(function()
		return conn.Connected
	end)
	if not ok then
		return false
	end
	return connected == true
end

function Cleanup.IsTweenFinished(tween)
	if tween == nil then
		return true
	end
	local ok, state = pcall(function()
		return tween.PlaybackState
	end)
	if not ok then
		return true
	end
	if state == Enum.PlaybackState.Completed then
		return true
	end
	if state == Enum.PlaybackState.Cancelled then
		return true
	end
	return false
end

function Cleanup.IsInstanceAlive(inst)
	if inst == nil then
		return false
	end
	local ok, parent = pcall(function()
		return inst.Parent
	end)
	if not ok then
		return false
	end
	if parent == nil then
		local ok2, inGame = pcall(function()
			return game:IsAncestorOf(inst)
		end)
		if ok2 and inGame then
			return true
		end
		return false
	end
	return true
end

function Cleanup.Optimize()
	local stats = {
		connections = 0,
		tweens = 0,
		refs = 0,
		caches = 0,
	}
	if Cleanup._destroyed then
		return stats
	end
	local keptConns = {}
	for _, conn in ipairs(Cleanup._connections) do
		if Cleanup.IsConnectionAlive(conn) then
			table.insert(keptConns, conn)
		else
			pcall(function()
				conn:Disconnect()
			end)
			stats.connections = stats.connections + 1
		end
	end
	Cleanup._connections = keptConns
	local keptTweens = {}
	for _, tween in ipairs(Cleanup._tweens) do
		if Cleanup.IsTweenFinished(tween) then
			pcall(function()
				tween:Cancel()
			end)
			stats.tweens = stats.tweens + 1
		else
			table.insert(keptTweens, tween)
		end
	end
	Cleanup._tweens = keptTweens
	local keptInsts = {}
	for _, inst in ipairs(Cleanup._instances) do
		if Cleanup.IsInstanceAlive(inst) then
			table.insert(keptInsts, inst)
		else
			pcall(function()
				inst:Destroy()
			end)
			stats.refs = stats.refs + 1
		end
	end
	Cleanup._instances = keptInsts
	local staleNames = {}
	for name, tbl in pairs(Cleanup._caches) do
		if type(tbl) == "table" and tbl._stale == true then
			table.insert(staleNames, name)
		elseif type(tbl) == "table" and tbl._expiresAt ~= nil then
			local ok, now = pcall(function()
				return os.clock()
			end)
			if ok and now > tbl._expiresAt then
				table.insert(staleNames, name)
			end
		end
	end
	for _, name in ipairs(staleNames) do
		Cleanup._caches[name] = nil
		stats.caches = stats.caches + 1
	end
	if type(collectgarbage) == "function" then
		pcall(collectgarbage, "collect")
	end
	return stats
end

function Cleanup.DestroyAll()
	if Cleanup._destroyed then
		return
	end
	Cleanup._destroyed = true
	for _, conn in ipairs(Cleanup._connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	for _, tween in ipairs(Cleanup._tweens) do
		pcall(function()
			tween:Cancel()
		end)
	end
	for _, inst in ipairs(Cleanup._instances) do
		pcall(function()
			inst:Destroy()
		end)
	end
	Cleanup._connections = {}
	Cleanup._tweens = {}
	Cleanup._instances = {}
	Cleanup._caches = {}
	if type(collectgarbage) == "function" then
		pcall(collectgarbage, "collect")
	end
end

function Cleanup.GetStats()
	return {
		connections = #Cleanup._connections,
		tweens = #Cleanup._tweens,
		instances = #Cleanup._instances,
		caches = 0,
	}
end

return Cleanup
