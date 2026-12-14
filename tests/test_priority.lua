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

local order = { 0 }
assert(Prio.add(order, 2), 'add guest 2')
assert(Prio.add(order, 3), 'add guest 3')
assert(Prio.add(order, 2) == false, 'no duplicate guest')
assert_equal(#order, 3, 'order size')
Prio.ensure_host(order)
assert_equal(order[1], 0, 'host first')

local inputs = {
    [2] = { throttle = 0.0, brake = 0.0, steer = 0.0, at = 1.0 },
    [3] = { throttle = 0.8, brake = 0.0, steer = 0.0, at = 1.0 },
}

assert_equal(Prio.select_controller(true, order, inputs, 1.1, config), 0, 'host active wins')
assert_equal(Prio.select_controller(false, order, inputs, 1.1, config), 3, 'idle first guest skipped')
assert_equal(Prio.select_controller(false, order, inputs, 2.0, config), nil, 'stale inputs ignored')

inputs[2].throttle = 0.4
assert_equal(Prio.select_controller(false, order, inputs, 1.1, config), 2, 'first active guest wins')

inputs[2].throttle = 0.0
inputs[3].throttle = 0.4
assert_equal(Prio.select_controller(false, order, inputs, 1.1, config), 3, 'next active guest wins')

inputs[3].at = 1.0
inputs[2].at = 1.0
inputs[2].throttle = 0.4
assert_equal(Prio.select_controller(false, order, inputs, 1.1, config), 2, 'first guest resumes')

assert(Prio.remove(order, 3), 'remove guest 3')
assert_equal(#order, 2, 'order after remove')
assert(Prio.remove(order, 0) == false, 'host is not removable')

local guest_order = { 1 }
assert(Prio.add(guest_order, 0), 'add host as follower')
assert_equal(guest_order[1], 1, 'guest owner first')
assert_equal(guest_order[2], 0, 'host follower second')
assert_equal(Prio.select_controller(true, guest_order, inputs, 1.1, config), 1, 'guest owner active wins')
assert_equal(Prio.select_controller(false, guest_order, inputs, 1.1, config), nil, 'no follower input yet')

inputs[0] = { throttle = 0.6, brake = 0.0, steer = 0.0, at = 1.0 }
assert_equal(Prio.select_controller(false, guest_order, inputs, 1.1, config), 0, 'host follower drives when owner is idle')
assert(Prio.remove(guest_order, 0), 'remove host follower')
assert_equal(#guest_order, 1, 'owner remains')
assert(Prio.remove(guest_order, 1) == false, 'owner is not removable')
Prio.ensure_owner(guest_order, 1)
assert_equal(guest_order[1], 1, 'ensure owner keeps guest first')

local priority_order = { 1, 0 }
local priority_inputs = {
    [1] = { throttle = 0.0, brake = 0.0, steer = 0.0, at = 1.0 },
    [0] = { throttle = 0.7, brake = 0.0, steer = 0.0, at = 1.0 },
}
assert_equal(Prio.select_priority(priority_order, priority_inputs, 1.1, config), 0, 'follower drives when owner is idle')
priority_inputs[1].throttle = 0.3
assert_equal(Prio.select_priority(priority_order, priority_inputs, 1.1, config), 1, 'owner wins when active')
priority_inputs[1].throttle = 0.0
assert_equal(Prio.select_priority(priority_order, priority_inputs, 1.1, config, 1.5), 1, 'owner hold keeps priority')

print('test_priority: ok')
