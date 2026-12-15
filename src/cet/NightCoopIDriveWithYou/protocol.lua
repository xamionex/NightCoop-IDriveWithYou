local P = {}

P.PROTOCOL = 4
P.CH_INPUT = 1
P.CH_CONTROL = 2
P.CH_SHARE = 3

P.ENTER_PREFIX = 'E2|'
P.LEAVE = 'L1'
P.OFFER_ON = 'O1'
P.OFFER_OFF = 'O0'

local function clamp(value, low, high)
    if value < low then
        return low
    end
    if value > high then
        return high
    end
    return value
end

local function quantize01(value)
    return math.floor(clamp(tonumber(value) or 0, 0, 1) * 255 + 0.5)
end

local function quantize_steer(value)
    return math.floor(clamp(tonumber(value) or 0, -1, 1) * 127 + 0.5)
end

function P.encode_input(sequence, throttle, brake, steer)
    return string.format(
        'I1|%d|%d|%d|%d',
        math.floor(sequence or 0) % 256,
        quantize01(throttle),
        quantize01(brake),
        quantize_steer(steer)
    )
end

function P.decode_input(data)
    if type(data) ~= 'string' or #data < 8 or #data > 64 then
        return nil
    end

    local sequence, throttle, brake, steer = string.match(
        data,
        '^I1|(%d+)|(%d+)|(%d+)|(%-?%d+)$'
    )
    if not sequence then
        return nil
    end

    sequence = tonumber(sequence)
    throttle = tonumber(throttle)
    brake = tonumber(brake)
    steer = tonumber(steer)

    if not sequence or sequence < 0 or sequence > 255 then
        return nil
    end
    if not throttle or throttle < 0 or throttle > 255 then
        return nil
    end
    if not brake or brake < 0 or brake > 255 then
        return nil
    end
    if not steer or steer < -127 or steer > 127 then
        return nil
    end

    return {
        seq = sequence,
        throttle = throttle / 255,
        brake = brake / 255,
        steer = steer / 127,
    }
end

function P.encode_control(revision, share_on, controller, order)
    local parts = {}
    for index = 1, #order do
        parts[index] = tostring(order[index])
    end

    return string.format(
        'C1|%d|%d|%d|%s',
        math.floor(revision or 0) % 1000000,
        share_on and 1 or 0,
        math.floor(controller or -1),
        table.concat(parts, ',')
    )
end

function P.decode_control(data)
    if type(data) ~= 'string' or #data < 8 or #data > 128 then
        return nil
    end

    local revision, share, controller, order_text = string.match(
        data,
        '^C1|(%d+)|([01])|(%-?%d+)|([%d,]*)$'
    )
    if not revision then
        return nil
    end

    revision = tonumber(revision)
    share = tonumber(share)
    controller = tonumber(controller)
    if not revision or not share or not controller then
        return nil
    end

    local order = { 0 }
    if order_text ~= '' then
        order = {}
        for part in string.gmatch(order_text, '(%d+)') do
            local peer = tonumber(part)
            if not peer or peer < 0 or peer > 255 then
                return nil
            end
            if #order >= 8 then
                return nil
            end
            order[#order + 1] = peer
        end
        if #order == 0 then
            order = { 0 }
        end
    end

    if controller ~= -1 and not P.contains(order, controller) then
        return nil
    end

    return {
        rev = revision,
        share_on = share == 1,
        controller = controller,
        order = order,
    }
end

function P.encode_enter(entry_ms)
    return string.format('%s%d', P.ENTER_PREFIX, math.floor(tonumber(entry_ms) or 0))
end

function P.decode_enter(data)
    if type(data) ~= 'string' or #data < 4 or #data > 32 then
        return nil
    end
    local value = string.match(data, '^E2|(%d+)$')
    if not value then
        return nil
    end
    local entry_ms = tonumber(value)
    if not entry_ms or entry_ms < 0 then
        return nil
    end
    return entry_ms
end

function P.encode_leave()
    return P.LEAVE
end

function P.encode_offer(active)
    return active and P.OFFER_ON or P.OFFER_OFF
end

function P.decode_offer(data)
    if data == P.OFFER_ON then
        return true
    end
    if data == P.OFFER_OFF then
        return false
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

function P.seq_newer(sequence, last)
    if last == nil then
        return true
    end

    local difference = (sequence - last) % 256
    return difference ~= 0 and difference < 128
end

function P.rev_newer(revision, last)
    if revision == 1 then
        return true
    end
    if last == nil or last < 0 then
        return true
    end

    local difference = (revision - last) % 1000000
    return difference ~= 0 and difference < 500000
end

return P
