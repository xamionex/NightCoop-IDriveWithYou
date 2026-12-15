package.path = package.path .. ';' .. arg[0]:gsub('[^/\\]+$', '') .. '../src/cet/NightCoopIDriveWithYou/?.lua'

local Prio = require('priority')

local config = {
    input_deadzone = 0.05,
    input_timeout = 0.35,
}

local function assert_equal(actual, expected, label)
    if actual ~= expected then
        error(string.format('%s: expected %s, got %s', label, tostring(expected), tostring(actual)))
    end
end

local function idle(now)
    return { throttle = 0.0, brake = 0.0, steer = 0.0, at = now or 1.0 }
end

local function active(now)
    return { throttle = 0.8, brake = 0.0, steer = 0.0, at = now or 1.0 }
end

local order = { 0 }
assert(Prio.add(order, 2), 'add guest 2')
assert(Prio.add(order, 3), 'add guest 3')
assert(Prio.add(order, 2) == false, 'no duplicate guest')
assert_equal(#order, 3, 'order size')

Prio.sort_by_entry(order, { [0] = 100, [2] = 200, [3] = 300 })
assert_equal(order[1], 0, 'oldest entry first')

local inputs = {
    [0] = idle(),
    [2] = idle(),
    [3] = active(),
}

assert_equal(Prio.select_priority(order, inputs, 1.1, config), 3, 'idle first and second skipped')
inputs[0] = active()
assert_equal(Prio.select_priority(order, inputs, 1.1, config), 0, 'first active wins')
inputs[0] = idle()
assert_equal(Prio.select_priority(order, inputs, 2.0, config), nil, 'stale inputs ignored')

inputs[2].throttle = 0.4
assert_equal(Prio.select_priority(order, inputs, 1.1, config), 2, 'next active entrant wins')

inputs[2].throttle = 0.0
inputs[3].throttle = 0.4
assert_equal(Prio.select_priority(order, inputs, 1.1, config), 3, 'later active entrant wins')

assert_equal(Prio.select_priority(order, inputs, 1.1, config, 1.5), 0, 'first entrant hold wins')
inputs[0].throttle = 0.0

local guest_order = { 1 }
assert(Prio.add(guest_order, 0), 'add host as second entrant')
Prio.sort_by_entry(guest_order, { [0] = 200, [1] = 100 })
assert_equal(guest_order[1], 1, 'guest first by entry time')
assert_equal(guest_order[2], 0, 'host second by entry time')

local guest_inputs = {
    [0] = active(),
    [1] = idle(),
}
assert_equal(Prio.select_priority(guest_order, guest_inputs, 1.1, config), 0, 'second entrant drives while first is idle')
guest_inputs[1] = active()
assert_equal(Prio.select_priority(guest_order, guest_inputs, 1.1, config), 1, 'first entrant wins when active')

assert(Prio.remove(guest_order, 0), 'remove the second entrant')
assert_equal(#guest_order, 1, 'first remains')
assert(Prio.remove(guest_order, 1), 'a first entrant can leave')
assert_equal(#guest_order, 0, 'order empty after the first leaves')

local entry_order = { 0, 1, 2 }
Prio.sort_by_entry(entry_order, { [0] = 300, [1] = 100, [2] = 200 })
assert_equal(entry_order[1], 1, 'earliest entry first')
assert_equal(entry_order[2], 2, 'second earliest next')
assert_equal(entry_order[3], 0, 'latest entry last')

local unknown_entry = { 0, 1 }
Prio.sort_by_entry(unknown_entry, { [0] = 100 })
assert_equal(unknown_entry[1], 0, 'known entry before unknown')
assert_equal(unknown_entry[2], 1, 'unknown entry last')

local tied_entry = { 1, 0 }
Prio.sort_by_entry(tied_entry, { [0] = 100, [1] = 100 })
assert_equal(tied_entry[1], 0, 'equal entries sort by peer')

print('test_priority: ok')
