local MOD_NAME = "Glitched Crown — 5 Second Cycle"
local MOD_VERSION = "1.0.3"

local SWITCH_FRAMES = 150
local DATA_KEY = "glitchedCrownFiveSecondCycle"

local mod = RegisterMod(MOD_NAME, 1)
local CycleController = include("cycle_controller")
local itemConfig = Isaac.GetItemConfig()

local warnedGetter = false
local warnedSubtype = false
local warnedSprite = false
local loggedPedestals = 0
local hasCrown = false

local function log(message)
    Isaac.DebugString("[GC-5S] " .. message)
end

local function updateCrownOwnership()
    local ok, playerCount = pcall(function()
        return Game():GetNumPlayers()
    end)

    if not ok or type(playerCount) ~= "number" then
        playerCount = 1
    end

    hasCrown = false
    for index = 0, math.max(0, playerCount - 1) do
        local playerOk, player = pcall(function()
            return Isaac.GetPlayer(index)
        end)

        if playerOk and player then
            local ownsOk, owns = pcall(function()
                return player:HasCollectible(CollectibleType.COLLECTIBLE_GLITCHED_CROWN)
            end)

            if ownsOk and owns then
                hasCrown = true
                return
            end
        end
    end
end

local function readCycle(pickup)
    local ok, cycle = pcall(function()
        return pickup:GetCollectibleCycle()
    end)

    if not ok then
        if not warnedGetter then
            warnedGetter = true
            log("GetCollectibleCycle() is unavailable; this build cannot control Glitched Crown.")
        end
        return nil
    end

    if type(cycle) ~= "table" or #cycle < 2 then
        return nil
    end

    local valid = {}
    for _, rawId in ipairs(cycle) do
        local itemId = tonumber(rawId)
        if itemId and itemId > 0 then
            local configOk, config = pcall(function()
                return itemConfig:GetCollectible(itemId)
            end)

            if configOk and config then
                valid[#valid + 1] = itemId
            end
        end
    end

    if #valid < 2 then
        return nil
    end

    return valid
end

local function getState(pickup)
    local dataOk, data = pcall(function()
        return pickup:GetData()
    end)
    if not dataOk or type(data) ~= "table" then
        return nil
    end

    -- Snapshot the native cycle once. REPENTOGON's getter can describe the
    -- remaining items rather than a stable list including the current one;
    -- prepend the currently displayed item when it is absent so the first
    -- five-second interval starts from what the player actually sees.
    local state = data[DATA_KEY]
    if type(state) == "table" then
        return state
    end

    local cycle = readCycle(pickup)
    if not cycle then
        return nil
    end

    local currentItem = tonumber(pickup.SubType)
    local containsCurrent = false
    for _, itemId in ipairs(cycle) do
        if itemId == currentItem then
            containsCurrent = true
            break
        end
    end

    if currentItem and currentItem > 0 and not containsCurrent then
        local configOk, config = pcall(function()
            return itemConfig:GetCollectible(currentItem)
        end)
        if configOk and config then
            table.insert(cycle, 1, currentItem)
        end
    end

    state = CycleController.New(cycle, currentItem, SWITCH_FRAMES)
    data[DATA_KEY] = state

    loggedPedestals = loggedPedestals + 1
    log(
        "controlling pedestal "
        .. loggedPedestals
        .. " with "
        .. #cycle
        .. " item(s); interval = "
        .. SWITCH_FRAMES
        .. " updates"
    )

    return state
end

local function getItemGraphics(itemId)
    local ok, item = pcall(function()
        return itemConfig:GetCollectible(itemId)
    end)

    if not ok or not item then
        return nil
    end

    local gfxOk, gfx = pcall(function()
        return item.GfxFileName
    end)

    if gfxOk and type(gfx) == "string" and gfx ~= "" then
        return gfx
    end

    return nil
end

local function applySelectedItem(pickup, state)
    local selected = state.selected
    if type(selected) ~= "number" or selected <= 0 then
        return
    end

    -- Set the real pickup subtype without Morph(), preserving the pickup's
    -- existing seed, price, wait, touched state, and option-group fields.
    if pickup.SubType ~= selected then
        local subtypeOk, subtypeError = pcall(function()
            pickup.SubType = selected
        end)

        if not subtypeOk then
            if not warnedSubtype then
                warnedSubtype = true
                log("could not set pickup.SubType: " .. tostring(subtypeError))
            end
            return
        end
    end

    local spriteOk, sprite = pcall(function()
        return pickup:GetSprite()
    end)
    if not spriteOk or not sprite then
        return
    end

    local layerOk, layer = pcall(function()
        return sprite:GetLayer(1)
    end)
    if not layer then
        if not warnedSprite then
            warnedSprite = true
            log("could not access collectible sprite layer 1; subtype lock remains active")
        end
        return
    end

    local pathOk, currentPath = pcall(function()
        return layer:GetSpritesheetPath()
    end)
    if not pathOk or type(currentPath) ~= "string" then
        return
    end

    -- Never replace the question-mark sheet: this preserves Curse of the Blind
    -- and any other hidden-pedestal state.
    if string.find(string.lower(currentPath), "questionmark.png", 1, true) then
        return
    end

    local desiredPath = getItemGraphics(selected)
    if not desiredPath or string.lower(currentPath) == string.lower(desiredPath) then
        return
    end

    local replaceOk, replaceError = pcall(function()
        sprite:ReplaceSpritesheet(1, desiredPath)
        sprite:LoadGraphics()
    end)

    if not replaceOk and not warnedSprite then
        warnedSprite = true
        log("sprite refresh failed: " .. tostring(replaceError))
    end
end

local function processPickup(pickup, advance)
    if not hasCrown or not pickup or pickup.Variant ~= PickupVariant.PICKUP_COLLECTIBLE then
        return
    end

    local state = getState(pickup)
    if not state then
        return
    end

    if advance then
        CycleController.Step(state)
    end

    applySelectedItem(pickup, state)
end

mod:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, function()
    loggedPedestals = 0
    updateCrownOwnership()
    log(
        "loaded v" .. MOD_VERSION
        .. "; target interval = 5 seconds ("
        .. SWITCH_FRAMES
        .. " game updates)"
    )
end)

-- A global update is used because the browser port does not expose
-- MC_POST_PICKUP_UPDATE. The player inventory check happens once per tick.
mod:AddCallback(ModCallbacks.MC_POST_UPDATE, function()
    updateCrownOwnership()
    if not hasCrown then
        return
    end

    local ok, entities = pcall(function()
        return Isaac.GetRoomEntities()
    end)

    if not ok or type(entities) ~= "table" then
        return
    end

    for _, entity in ipairs(entities) do
        if entity.Type == EntityType.ENTITY_PICKUP
            and entity.Variant == PickupVariant.PICKUP_COLLECTIBLE
            and entity:Exists() then
            local pickupOk, pickup = pcall(function()
                return entity:ToPickup()
            end)

            if pickupOk and pickup then
                processPickup(pickup, true)
            end
        end
    end
end)

-- The original crown accelerates while paused. POST_UPDATE stops during pause,
-- so PRE_RENDER keeps the chosen sprite/subtype locked without advancing time.
mod:AddCallback(
    ModCallbacks.MC_PRE_PICKUP_RENDER,
    function(_, pickup)
        processPickup(pickup, false)
        return nil
    end,
    PickupVariant.PICKUP_COLLECTIBLE
)

-- Apply the same selection immediately before the vanilla pickup handler.
mod:AddCallback(
    ModCallbacks.MC_PRE_PICKUP_COLLISION,
    function(_, pickup)
        processPickup(pickup, false)
        return nil
    end,
    PickupVariant.PICKUP_COLLECTIBLE
)

log("script registered; waiting for Glitched Crown")
