local C = {}

C.values = {
    -- Allow players to share the occupied driver seat while the first entrant
    -- is at the wheel. Priority is seat-entry order, not vehicle ownership.
    share_driver_seat = true,

    -- Seconds the first entrant keeps priority after releasing the controls.
    first_idle_grace = 0.20,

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

    -- Seat hint refresh rate.
    hint_hz = 5.0,

    -- Show the 'You have driving priority' HUD message. Toggle in-game with
    -- the diagnostic priority-notification input.
    priority_notifications = true,

    -- Diagnostic: only active when debug.flag is present. Time the CET
    -- update sections and log once per second.
    perf_log = false,

    -- Active-driver lead: when a non-owner is the active shared driver, clear
    -- NightCoop's claim_wait_driver flag so that player's game takes the wheel
    -- and simulates the car locally. The flag is restored when they stop
    -- driving or leave the shared seat. Set false to keep the original
    -- owner-led remote-input path.
    active_driver_lead = true,

    -- Seconds the local player must be the active controller before NightCoop
    -- is asked for the wheel. Avoids claiming on a brief input tap.
    lead_delay = 0.20,

    -- Diagnostic: set false to disable the proximity hint and direct-mount
    -- target checks while leaving the mod registered and the control loop on.
    proximity_checks = true,

    -- How close a player must be to the partner vehicle for the fallback
    -- driver-door action. Default 4.0.
    share_radius = 4.0,

    -- Reserved for the body visibility pass. NightCoop's one-player-per-seat
    -- behaviour is used first.
    hide_non_driver = true,
}

function C.get(key)
    return C.values[key]
end

return C
