local CycleController = {}

CycleController.DEFAULT_INTERVAL = 150

local function findIndex(cycle, currentItem)
    for index, itemId in ipairs(cycle) do
        if itemId == currentItem then
            return index
        end
    end

    return 1
end

function CycleController.New(cycle, currentItem, interval)
    assert(type(cycle) == "table" and #cycle >= 2, "cycle must contain at least two items")

    local copiedCycle = {}
    for index, itemId in ipairs(cycle) do
        copiedCycle[index] = itemId
    end

    local selectedIndex = findIndex(copiedCycle, currentItem)
    return {
        cycle = copiedCycle,
        index = selectedIndex,
        selected = copiedCycle[selectedIndex],
        elapsed = 0,
        interval = interval or CycleController.DEFAULT_INTERVAL,
    }
end

-- Advance one game update. Returns selected item ID and whether it changed.
function CycleController.Step(state)
    assert(type(state) == "table", "state must be a table")
    assert(type(state.cycle) == "table" and #state.cycle >= 2, "state has no valid cycle")
    assert(type(state.interval) == "number" and state.interval >= 1, "state has no valid interval")

    state.elapsed = state.elapsed + 1

    if state.elapsed >= state.interval then
        state.elapsed = state.elapsed - state.interval
        state.index = (state.index % #state.cycle) + 1
        state.selected = state.cycle[state.index]
        return state.selected, true
    end

    return state.selected, false
end

return CycleController
