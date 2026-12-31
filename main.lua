local MOD_NAME = "Glitched Crown — 5 Second Cycle"
local MOD_VERSION = "1.0.2"

local UPDATES_PER_SECOND = 30
local SWITCH_SECONDS = 5
local SWITCH_FRAMES = UPDATES_PER_SECOND * SWITCH_SECONDS
local DATA_KEY = "glitchedCrownFiveSecondCycle"

local mod = RegisterMod(MOD_NAME, 1)
local CycleController = include("cycle_controller")
local itemConfig = Isaac.GetItemConfig()

local warnedGetter = false
local warnedSubtype = false
local warnedSprite = false
local loggedPedestals = 0

local function log(message)
    Isaac.DebugString("[GC-5S] " .. message)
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

local function cycleSignature(cycle)
    local parts = {}
    for index, itemId in ipairs(cycle) do
        parts[index] = tostring(itemId)
    end
    return table.concat(parts, ",")
end

local function getState(pickup)
    local dataOk, data = pcall(function()
        return pickup:GetData()
    end)
    if not dataOk or type(data) ~= "table" then
        return nil
    end

    local cycle = readCycle(pickup)
    if not cycle then
        data[DATA_KEY] = nil
        return nil
    end

    local signature = cycleSignature(cycle)
    local state = data[DATA_KEY]

    if type(state) ~= "table" or state.signature ~= signature then
        state = CycleController.New(cycle, pickup.SubType, SWITCH_FRAMES)
        state.signature = signature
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
    end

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
    if not pickup or pickup.Variant ~= PickupVariant.PICKUP_COLLECTIBLE then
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
    log(
        "loaded v" .. MOD_VERSION
        .. "; target interval = "
        .. SWITCH_SECONDS
        .. " seconds ("
        .. SWITCH_FRAMES
        .. " game updates)"
    )
end)

-- The browser port supports MC_POST_UPDATE. MC_POST_PICKUP_UPDATE is not part
-- of the inspected pickup hook table, so process room pickups here instead.
mod:AddCallback(ModCallbacks.MC_POST_UPDATE, function()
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

-- Re-apply the selected subtype immediately before the game's pickup handler.
-- Returning nil leaves the normal collision and pickup logic untouched.
mod:AddCallback(
    ModCallbacks.MC_PRE_PICKUP_COLLISION,
    function(_, pickup)
        processPickup(pickup, false)
        return nil
    end,
    PickupVariant.PICKUP_COLLECTIBLE
)

-- Isaac can advance Glitched Crown rapidly while paused. MC_POST_UPDATE stops
-- during pause, but the render hook still runs and keeps the visible item fixed.
mod:AddCallback(
    ModCallbacks.MC_PRE_PICKUP_RENDER,
    function(_, pickup)
        processPickup(pickup, false)
        return nil
    end,
    PickupVariant.PICKUP_COLLECTIBLE
)

log("script registered; waiting for Glitched Crown pedestals")
