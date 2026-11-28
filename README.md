# MapIconCompletionMarkerMod (Unofficial Bugfix)

This is an unofficial bugfix for [MapIconCompletionMarkerMod](https://github.com/rebecca-butler/OblivionMapIconCompletionMarkerMod) originally created by **rebecca-butler** (also available on [Nexus Mods](https://www.nexusmods.com/oblivionremastered/mods/3786)).
 
Fix for latest UE4SS builds (2026) without downgrading.

If the mod stops responding to Shift on the map with newer UE4SS versions it's caused by three API changes in recent UE4SS releases:
1. FCallbackGarbageCollector cleans up hook callbacks because hook_manager.lua doesn't store a reference to the Lua function.
2. LoopAsync no longer supports :Cancel() in the same way, breaking the input polling loop after closing the map once.
3. Hook parameter unpacking (RemoteUnrealParam) and Shift key detection need a fallback.
