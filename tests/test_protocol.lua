package.path = package.path .. ';' .. arg[0]:gsub('[^/\\]+$', '') .. '../src/cet/NightCoopIDriveWithYou/?.lua'

local P = require('protocol')

local function near(left, right, epsilon)
    return math.abs(left - right) <= (epsilon or 0.01)
end

local function assert_equal(actual, expected, label)
    if actual ~= expected then
        error(string.format('%s: expected %s, got %s', label, tostring(expected), tostring(actual)))
    end
end

local input = P.encode_input(7, 0.5, 0.0, -0.5)
assert_equal(input, 'I1|7|128|0|-63', 'input encoding')

local decoded = P.decode_input(input)
assert(decoded ~= nil, 'input must decode')
assert_equal(decoded.seq, 7, 'input sequence')
assert(near(decoded.throttle, 0.5), 'throttle roundtrip')
assert(near(decoded.brake, 0.0), 'brake roundtrip')
assert(near(decoded.steer, -0.5), 'steer roundtrip')

assert(P.decode_input('I1|999|0|0|0') == nil, 'bad sequence must fail')
assert(P.decode_input('I1|1|999|0|0') == nil, 'bad throttle must fail')
assert(P.decode_input('I1|1|0|0|-999') == nil, 'bad steer must fail')
assert(P.decode_input('I2|1|0|0|0') == nil, 'bad version must fail')
assert(P.decode_input('garbage') == nil, 'garbage must fail')

assert(P.seq_newer(1, nil) == true, 'first sequence')
assert(P.seq_newer(2, 1) == true, 'next sequence')
assert(P.seq_newer(1, 2) == false, 'stale sequence')
assert(P.seq_newer(0, 255) == true, 'wrapped sequence')

local control = P.encode_control(5, true, 1, { 0, 1, 2 })
local state = P.decode_control(control)
assert(state ~= nil, 'control must decode')
assert_equal(state.rev, 5, 'control revision')
assert_equal(state.share_on, true, 'control share flag')
assert_equal(state.controller, 1, 'control controller')
assert_equal(#state.order, 3, 'control order size')
assert_equal(state.order[1], 0, 'control host first')
assert_equal(state.order[3], 2, 'control last guest')

local stopped = P.decode_control(P.encode_control(6, false, -1, { 0 }))
assert(stopped ~= nil, 'stopped control must decode')
assert_equal(stopped.share_on, false, 'stopped share flag')
assert_equal(stopped.controller, -1, 'stopped controller')

assert(P.decode_control('C1|1|1|3|0,1,2') == nil, 'controller outside order must fail')
assert(P.decode_control('C1|1|2|0|0') == nil, 'bad share flag must fail')
assert(P.decode_control('garbage') == nil, 'garbage control must fail')

assert(P.rev_newer(2, 1) == true, 'newer revision')
assert(P.rev_newer(3, 2) == true, 'newer revision again')
assert(P.rev_newer(1, 1) == true, 'revision reset is accepted')
assert(P.rev_newer(1, 2) == true, 'revision reset after a higher revision')

assert_equal(P.PROTOCOL, 4, 'protocol version')
assert_equal(P.CH_SHARE, 3, 'share channel')
assert_equal(P.encode_enter(12345), 'E2|12345', 'entry encoding')
assert_equal(P.decode_enter('E2|12345'), 12345, 'entry decoding')
assert(P.decode_enter('E1') == nil, 'old entry must fail')
assert(P.decode_enter('E2|') == nil, 'empty entry must fail')
assert(P.decode_enter('E2|abc') == nil, 'bad entry must fail')
assert_equal(P.encode_leave(), 'L1', 'leave encoding')

assert_equal(P.encode_offer(true), 'O1', 'offer on encoding')
assert_equal(P.encode_offer(false), 'O0', 'offer off encoding')
assert_equal(P.decode_offer('O1'), true, 'offer on decoding')
assert_equal(P.decode_offer('O0'), false, 'offer off decoding')
assert(P.decode_offer('garbage') == nil, 'garbage offer must fail')

local guest_control = P.decode_control(P.encode_control(7, true, 1, { 1, 0 }))
assert(guest_control ~= nil, 'guest owner control must decode')
assert_equal(guest_control.order[1], 1, 'guest owner is first')
assert_equal(guest_control.order[2], 0, 'host follower is second')
assert_equal(guest_control.controller, 1, 'guest owner controller')

print('test_protocol: ok')
