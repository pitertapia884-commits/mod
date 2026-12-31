local source = debug.getinfo(1, "S").source:sub(2)
local root = source:match("^(.*)/tests/") or "."
local CycleController = dofile(root .. "/cycle_controller.lua")

local function equal(actual, expected, message)
    assert(actual == expected, (message or "values differ") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local state = CycleController.New({ 10, 20, 30, 40, 50 }, 30, 150)
equal(state.index, 3, "initial index follows the currently displayed item")
equal(state.selected, 30, "initial selected item")

for _ = 1, 149 do
    local selected, changed = CycleController.Step(state)
    equal(selected, 30, "item stays selected before 150 updates")
    equal(changed, false, "no early change")
end

local selected, changed = CycleController.Step(state)
equal(selected, 40, "first change occurs on update 150")
equal(changed, true, "change is reported")

for _ = 1, 150 do
    selected, changed = CycleController.Step(state)
end
equal(selected, 50, "second change occurs after another 150 updates")
equal(changed, true, "second change is reported")

for _ = 1, 150 do
    selected = CycleController.Step(state)
end
equal(selected, 10, "cycle wraps around without creating a new item")

local defaultState = CycleController.New({ 1, 2 }, 999)
equal(defaultState.selected, 1, "unknown current item falls back to the first cycle entry")

print("cycle_controller: all tests passed")
