local P = {}

local function input_active(throttle, brake, steer, deadzone)
    return (throttle or 0) > deadzone
        or (brake or 0) > deadzone
        or math.abs(steer or 0) > deadzone
end

function P.has_input(throttle, brake, steer, deadzone)
    return input_active(throttle, brake, steer, deadzone or 0.05)
end

-- order[1] is the first player to enter the shared driver seat and has
-- priority; the rest follow by seat entry. inputs holds the local player's
-- input as well as received packets.
function P.select_priority(order, inputs, now, config, first_hold_until)
    local deadzone = config.input_deadzone or 0.05
    local timeout = config.input_timeout or 0.35
    local first = order[1]

    if first ~= nil then
        local input = inputs[first]
        if input and (now - input.at) <= timeout
            and input_active(input.throttle, input.brake, input.steer, deadzone) then
            return first
        end
        if first_hold_until and now < first_hold_until then
            return first
        end
    end

    for index = 2, #order do
        local peer = order[index]
        local input = inputs[peer]
        if input and (now - input.at) <= timeout
            and input_active(input.throttle, input.brake, input.steer, deadzone) then
            return peer
        end
    end

    return nil
end

function P.contains(order, peer)
    for index = 1, #order do
        if order[index] == peer then
            return true
        end
    end
    return false
end

function P.add(order, peer)
    if type(peer) ~= 'number' or peer < 0 then
        return false
    end
    if P.contains(order, peer) then
        return false
    end
    order[#order + 1] = peer
    return true
end

function P.remove(order, peer)
    for index = #order, 1, -1 do
        if order[index] == peer then
            table.remove(order, index)
            return true
        end
    end

    return false
end

-- Sort the seat-entry order oldest first. Missing entry times go last; equal
-- times keep a deterministic peer order.
function P.sort_by_entry(order, entry_ms)
    table.sort(order, function(left, right)
        local left_ms = entry_ms and entry_ms[left]
        local right_ms = entry_ms and entry_ms[right]

        if left_ms == nil and right_ms == nil then
            return left < right
        end
        if left_ms == nil then
            return false
        end
        if right_ms == nil then
            return true
        end
        if left_ms == right_ms then
            return left < right
        end
        return left_ms < right_ms
    end)
end

return P
