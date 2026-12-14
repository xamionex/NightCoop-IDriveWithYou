local C = {}

C.values = {
    -- Authority/owner: allow the other player to share the driver seat while
    -- the owner is at the wheel. The host is the owner in the host's car; a
    -- guest is the owner in the guest's car.
    share_driver_seat = true,

    -- Seconds the owner/authority keeps priority after releasing the controls.
    owner_idle_grace = 0.20,

    -- Inputs below this magnitude count as idle.
    input_deadzone = 0.05,

    -- A follower input packet older than this is ignored.
    input_timeout = 0.35,

    -- Follower input send rate.
    send_hz = 30,

    -- Authority control state heartbeat rate.
    control_hz = 2.0,

    -- Guest seat offer heartbeat rate.
    offer_hz = 2.0,

    -- How close a player must be to the partner vehicle for the fallback
    -- driver-door action. Default 4.0.
    share_radius = 4.0,

    -- Reserved for the body visibility pass. NightCoop's one-player-per-seat
    -- behaviour is used first.
    hide_non_driver = true,

    debug = true,
}

function C.get(key)
    return C.values[key]
end

return C
