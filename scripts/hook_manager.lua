-- This file is part of MapIconCompletionMarkerMod.

local HookManager = {}
HookManager.activeHooks = {}

-- Register a hook and keep callback reference alive for UE4SS GC
function HookManager.Register(key, functionPath, callback)
    if HookManager.activeHooks[key] then
        HookManager.Unregister(key)
    end

    local preId, postId = RegisterHook(functionPath, callback)
    HookManager.activeHooks[key] = {
        path = functionPath,
        pre = preId,
        post = postId,
        fn = callback -- Удерживаем ссылку от FCallbackGarbageCollector
    }
end

-- Unregister the hook by key if it was registered
function HookManager.Unregister(key)
    local hookData = HookManager.activeHooks[key]
    if hookData then
        pcall(function()
            UnregisterHook(hookData.path, hookData.pre or 0, hookData.post or 0)
        end)
        HookManager.activeHooks[key] = nil
    end
end

return HookManager
