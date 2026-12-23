--====================================================================
-- OpenCode AI v2 • cleanup.lua
-- Connection/Tween/Cache Tracker & Memory Optimizer
-- Prevents lag from stacking listeners, dead refs, or stale buffers
--====================================================================

local Cleanup = {
    Connections = {},
    Tweens = {},
    Objects = {},
    Caches = {},
    Stats = {
        lastRun = 0,
        connectionsCleared = 0,
        tweensCleared = 0,
        objectsDestroyed = 0,
        cachesPruned = 0,
    },
}

function Cleanup:TrackConnection(conn)
    if typeof(conn) == "RBXScriptConnection" then
        table.insert(self.Connections, conn)
    end
    return conn
end

function Cleanup:TrackTween(tw)
    if tw then
        table.insert(self.Tweens, tw)
    end
    return tw
end

function Cleanup:TrackObject(inst)
    if typeof(inst) == "Instance" then
        table.insert(self.Objects, inst)
    end
    return inst
end

function Cleanup:RegisterCache(tbl)
    if type(tbl) == "table" then
        table.insert(self.Caches, tbl)
    end
end

-- Remove dead/finished connections & tweens without tearing down the active UI
function Cleanup:Optimize(iconManager, chatsTable, maxMessagesPerChat)
    local cCleared, tCleared, oCleared, cachePruned = 0, 0, 0, 0

    -- Prune disconnected RBXScriptConnections
    for i = #self.Connections, 1, -1 do
        local c = self.Connections[i]
        if not c or not c.Connected then
            table.remove(self.Connections, i)
            cCleared += 1
        end
    end

    -- Cancel & clear completed/cancelled tweens
    for i = #self.Tweens, 1, -1 do
        local tw = self.Tweens[i]
        local ok, state = pcall(function() return tw.PlaybackState end)
        if not ok or state == Enum.PlaybackState.Completed or state == Enum.PlaybackState.Cancelled then
            table.remove(self.Tweens, i)
            tCleared += 1
        end
    end

    -- Drop destroyed Instance refs
    for i = #self.Objects, 1, -1 do
        local obj = self.Objects[i]
        if not obj or not obj.Parent then
            table.remove(self.Objects, i)
            oCleared += 1
        end
    end

    -- Prune orphaned Icon refs
    if iconManager and type(iconManager.ImageRefs) == "table" then
        for i = #iconManager.ImageRefs, 1, -1 do
            local entry = iconManager.ImageRefs[i]
            if not entry or not entry.obj or not entry.obj.Parent then
                table.remove(iconManager.ImageRefs, i)
                cachePruned += 1
            end
        end
    end

    -- Optionally cap excessively long chat histories in memory
    if type(chatsTable) == "table" and maxMessagesPerChat and maxMessagesPerChat > 0 then
        for _, chat in ipairs(chatsTable) do
            if type(chat.messages) == "table" and #chat.messages > maxMessagesPerChat then
                local excess = #chat.messages - maxMessagesPerChat
                for _ = 1, excess do
                    table.remove(chat.messages, 1)
                    cachePruned += 1
                end
            end
        end
    end

    -- Clear transient registered caches
    for _, cache in ipairs(self.Caches) do
        if type(cache) == "table" then
            local count = 0
            for _ in pairs(cache) do count += 1 end
            if count > 120 then
                table.clear(cache)
                cachePruned += count
            end
        end
    end

    if type(collectgarbage) == "function" then
        pcall(collectgarbage, "collect")
    end

    self.Stats = {
        lastRun = os.time(),
        connectionsCleared = cCleared,
        tweensCleared = tCleared,
        objectsDestroyed = oCleared,
        cachesPruned = cachePruned,
    }
    return self.Stats
end

-- Full teardown when closing or re-executing the script
function Cleanup:DestroyAll(iconManager)
    for _, c in ipairs(self.Connections) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(self.Connections)

    for _, tw in ipairs(self.Tweens) do
        pcall(function() tw:Cancel() end)
    end
    table.clear(self.Tweens)

    for _, obj in ipairs(self.Objects) do
        pcall(function()
            if obj and obj.Parent then obj:Destroy() end
        end)
    end
    table.clear(self.Objects)

    if iconManager and type(iconManager.ClearRefs) == "function" then
        iconManager:ClearRefs()
    end

    for _, cache in ipairs(self.Caches) do
        if type(cache) == "table" then table.clear(cache) end
    end

    if type(collectgarbage) == "function" then
        pcall(collectgarbage, "collect")
    end
end

return Cleanup
