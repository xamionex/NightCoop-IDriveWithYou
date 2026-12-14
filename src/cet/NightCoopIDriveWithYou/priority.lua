local P = {}

local function input_active(throttle, brake, steer, deadzone)
    return (throttle or 0) > deadzone
        or (brake or 0) > deadzone
        or math.abs(steer or 0) > deadzone
end

function P.has_input(throttle, brake, steer, deadzone)
    return input_active(throttle, brake, steer, deadzone or 0.05)
end

function P.select_controller(owner_active, order, inputs, now, config)
    if owner_active then
        return order[1] or 0
    end

    local deadzone = config.input_deadzone or 0.05
    local timeout = config.input_timeout or 0.35

    for index = 2, #order do
        local peer = order[index]
        local input = inputs[peer]
        if input and (now - input.at) <= timeout then
            if input_active(input.throttle, input.brake, input.steer, deadzone) then
                return peer
            end
        end
    end

    return nil
end

-- order[1] is the vehicle's owner and has priority; the rest follow by seat
-- entry. inputs holds the local player's input as well as received packets.
function P.select_priority(order, inputs, now, config, owner_hold_until)
    local deadzone = config.input_deadzone or 0.05
    local timeout = config.input_timeout or 0.35
    local owner = order[1]

    if owner ~= nil then
        local input = inputs[owner]
        if input and (now - input.at) <= timeout
            and input_active(input.throttle, input.brake, input.steer, deadzone) then
            return owner
        end
        if owner_hold_until and now < owner_hold_until then
            return owner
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
    if #order == 0 or order[1] == peer then
        return false
    end

    for index = #order, 2, -1 do
        if order[index] == peer then
            table.remove(order, index)
            return true
        end
    end

    return false
end

function P.ensure_owner(order, owner)
    if type(owner) ~= 'number' or owner < 0 then
        return
    end
    if order[1] == owner then
        return
    end

    for index = #order, 1, -1 do
        if order[index] == owner then
            table.remove(order, index)
        end
    end
    table.insert(order, 1, owner)
end

function P.ensure_host(order)
    P.ensure_owner(order, 0)
end

return P
