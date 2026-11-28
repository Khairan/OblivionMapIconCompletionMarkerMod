-- This file is part of MapIconCompletionMarkerMod.

print("[MapIconCompletionMarkerMod] MapIconCompletionMarkerMod: script loaded")

-- Includes
local json = require("json")
local Enums = require("enums")
local HookManager = require("hook_manager")
local Config = require("config")

-- State tracking
local wasInWorldMap = false
local wasShiftDown = false
local isPollingStarted = false
local isPollingActive = false
local hoveredIcon = nil
local loaded = false

-- A list of the keys for all icons that have been toggled off
local toggledIconKeys = {}

-- The directory where the toggled icon list is saved
local saveFileDir = "ue4ss/Mods/MapIconCompletionMarkerMod/"

-- The cached map icons and materials
local cachedMapIconsByKey = {}
local cachedMaterialsByKey = {}

-- The player subsystem, used for input polling
local navInput = FindFirstOf("VUINavigationPlayerSubsystem")

--- Checks if the given UObject is valid
local function IsValidObject(obj)
    return obj ~= nil and obj:IsValid()
end

--- Delays execution of the given callback by a number of seconds
local function Delay(seconds, callback)
    local startTime = os.clock()
    LoopAsync(50, function()
        if os.clock() - startTime >= seconds then
            callback()
            return true
        end
        return false
    end)
end

--- Gets the player name
local function GetPlayerName()
    local subsystem = FindFirstOf("VAltarUISubsystem")
    if not IsValidObject(subsystem) then
        return nil
    end

    local ok, playerName = pcall(function() return subsystem:GetPlayerNameTextFromLastLoadedSave() end)
    if not ok or not playerName then return nil end
    return playerName:ToString()
end

--- Gets the file path where the toggled icon list is saved
local function GetJsonFilePath()
    local playerName = GetPlayerName() or "Default"
    return saveFileDir .. playerName .. "_toggled_icons.json"
end

--- Retrieves the saved list of toggled icons from the json file
local function LoadToggledIcons()
    local path = GetJsonFilePath()
    local file = io.open(path, "r")
    if not file then
        print("[MapIconCompletionMarkerMod] [DEBUG] Toggled icon file not found, creating new one: " .. path)
        local newFile = io.open(path, "w")
        if newFile then
            newFile:write("{}")
            newFile:close()
        else
            print("[MapIconCompletionMarkerMod] [ERROR] Failed to create file: " .. path)
        end
        return
    end

    local contents = file:read("*a")
    file:close()

    if not contents or contents:match("^%s*$") then return end

    local success, data = pcall(json.decode, contents)
    if success and type(data) == "table" then
        toggledIconKeys = data
    end
end

--- Saves current list of toggled icons to json
local function SaveToggledIcons()
    local file = io.open(GetJsonFilePath(), "w")
    if not file then return end

    local contents = json.encode(toggledIconKeys)
    file:write(contents)
    file:close()
end

--- Caches materials into a table indexed by their key
local function GetMaterial(materialPath)
    if not cachedMaterialsByKey[materialPath] then
        local material = StaticFindObject(materialPath)
        if not material then
            print("[MapIconCompletionMarkerMod] [ERROR] Material not found: " .. tostring(materialPath))
        end
        cachedMaterialsByKey[materialPath] = material
    end
    return cachedMaterialsByKey[materialPath]
end

--- Caches map icons into a table indexed by their key
local function CacheMapIcons()
    cachedMapIconsByKey = {}
    local mapIcons = FindAllOf("WBP_Modern_MapIcon_C")
    if not mapIcons then return end
    for _, mapIcon in ipairs(mapIcons) do
        if IsValidObject(mapIcon) then
            local key = mapIcon.Properties.Key:ToString()
            if key ~= "None" then
                cachedMapIconsByKey[key] = mapIcon
            end
        end
    end
end

--- Hook into map icon hovered event
local function HookIconHovered()
    HookManager.Register("IconHovered", "/Game/UI/Original/GameMenuLayer/Map/WBP_Modern_MapWidget.WBP_Modern_MapWidget_C:OnIconHovered", function(_, param1)
        local mapIcon = param1
        if type(mapIcon) == "userdata" and mapIcon.get then
            mapIcon = mapIcon:get()
        elseif type(mapIcon) == "table" and mapIcon[1] then
            mapIcon = mapIcon[1]
        end

        if IsValidObject(mapIcon) then
            hoveredIcon = mapIcon
        end
    end)
end

--- Hook into map icon unhovered event
local function HookIconUnhovered()
    HookManager.Register("IconUnhovered", "/Game/UI/Original/GameMenuLayer/Map/WBP_Modern_MapWidget.WBP_Modern_MapWidget_C:OnIconUnhovered", function(_, param1)
        hoveredIcon = nil
    end)
end

--- Toggles the map icon's material between "on" and "off" state
local function ToggleIconState(mapIcon)
    if not IsValidObject(mapIcon) then return end

    local mapIconKey = mapIcon.Properties.Key:ToString()
    local mapIconType = mapIcon.Properties.Type

    local newMaterialPath
    if toggledIconKeys[mapIconKey] then
        newMaterialPath = Enums.iconMaterialsOn[mapIconType]
    else
        newMaterialPath = Enums.iconMaterialsOff[mapIconType]
    end

    local newMaterial = GetMaterial(newMaterialPath)
    if newMaterial then
        if toggledIconKeys[mapIconKey] then
            toggledIconKeys[mapIconKey] = nil
        else
            toggledIconKeys[mapIconKey] = true
        end

        mapIcon.Icon:SetBrushFromMaterial(newMaterial)
        SaveToggledIcons()
        print("[MapIconCompletionMarkerMod] Toggled icon: " .. tostring(mapIconKey))
    else
        print("[MapIconCompletionMarkerMod] [ERROR] Material not found for type: " .. tostring(mapIconType))
    end
end

--- Checks if Shift is pressed via Subsystem or UE4SS Key API
local function CheckShiftDown()
    if IsValidObject(navInput) then
        local ok, res = pcall(function() return navInput:IsShiftKeyDown() end)
        if ok and res then return true end
    else
        navInput = FindFirstOf("VUINavigationPlayerSubsystem")
    end

    if IsKeyDown and Key then
        return IsKeyDown(Key.LEFT_SHIFT) or IsKeyDown(Key.RIGHT_SHIFT)
    end
    return false
end

--- Starts polling for user input (Shift + Hover)
local function StartInputPollingLoop()
    isPollingActive = true
    if isPollingStarted then return end
    isPollingStarted = true

    LoopAsync(30, function()
        if not isPollingActive then
            return false
        end

        local success, err = pcall(function()
            local shiftDown = CheckShiftDown()
            if shiftDown and not wasShiftDown and hoveredIcon then
                ToggleIconState(hoveredIcon)
            end
            wasShiftDown = shiftDown
        end)

        if not success then
            print("[MapIconCompletionMarkerMod] [ERROR] Polling error: " .. tostring(err))
        end
        
        return false
    end)
end

--- Stops polling for user input without breaking LoopAsync handle
local function StopInputPollingLoop()
    isPollingActive = false
    wasShiftDown = false
    hoveredIcon = nil
end

--- Determines whether the player is currently viewing the world map
local function IsOnWorldMapPage()
    local playerMenu = FindFirstOf("VLegacyPlayerMenu")
    if not IsValidObject(playerMenu) then return false end

    local playerMenuViewModel = playerMenu:GetViewModelRef()
    if not IsValidObject(playerMenuViewModel) then return false end

    if not playerMenuViewModel:IsVisible() then return false end

    local currentPage = playerMenuViewModel:GetCurrentPage()
    if currentPage ~= Enums.ELegacyPlayerMenuPage.Map then return false end

    local VMapMenuViewModel = FindFirstOf("VMapMenuViewModel")
    if not IsValidObject(VMapMenuViewModel) then return false end

    return VMapMenuViewModel.CurrentPage == Enums.ELegacyMapMenuPage.WorldMap
end

--- Updates the material of all cached icons based on toggled state
local function ApplyToggledIcons()
    local keysPending = {}
    for key, _ in pairs(toggledIconKeys) do
        local mapIcon = cachedMapIconsByKey[key]

        if not IsValidObject(mapIcon) then
            table.insert(keysPending, key)
        else
            local mapIconType = mapIcon.Properties.Type
            local materialPath = Enums.iconMaterialsOff[mapIconType]
            local material = GetMaterial(materialPath)
            if material then
                mapIcon.Icon:SetBrushFromMaterial(material)
                mapIcon.Icon:InvalidateLayoutAndVolatility()
            else
                print("[MapIconCompletionMarkerMod] [ERROR] Material not found for type: " .. tostring(mapIconType))
                table.insert(keysPending, key)
            end
        end
    end

    if #keysPending > 0 then
        Delay(Config.delaySeconds, function()
            if not IsOnWorldMapPage() then return end
            CacheMapIcons()
            for _, key in ipairs(keysPending) do
                local mapIcon = cachedMapIconsByKey[key]
                if IsValidObject(mapIcon) then
                    local mapIconType = mapIcon.Properties.Type
                    local materialPath = Enums.iconMaterialsOff[mapIconType]
                    local material = StaticFindObject(materialPath, nil)
                    if material then
                        mapIcon.Icon:SetBrushFromMaterial(material)
                    end
                end
            end
        end)
    end
end

-- Main map page watcher loop
LoopAsync(200, function()
    if not loaded then
        local playerName = GetPlayerName()
        if playerName == nil or playerName == "" then
            return false
        else
            LoadToggledIcons()
            HookIconHovered()
            HookIconUnhovered()
            loaded = true
            print("[MapIconCompletionMarkerMod] Initialized for player: " .. playerName)
        end
    end

    local isInWorldMap = IsOnWorldMapPage()
    if isInWorldMap and not wasInWorldMap then
        Delay(Config.delaySeconds, function()
            if IsOnWorldMapPage() then
                cachedMapIconsByKey = {}
                cachedMaterialsByKey = {}
                CacheMapIcons()
                ApplyToggledIcons()
                StartInputPollingLoop()
            end
        end)
    end

    if not isInWorldMap and wasInWorldMap then
        StopInputPollingLoop()
    end

    wasInWorldMap = isInWorldMap
    return false
end)
