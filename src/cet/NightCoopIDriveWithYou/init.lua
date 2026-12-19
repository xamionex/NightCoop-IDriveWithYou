local P = require('protocol')
local Prio = require('priority')
local C = require('config')

local ID = 'eulaliaworks.idrivewithyou'
local MOD_NAME = 'NightCoop Driver Seat Share'
local MOD_VERSION = '0.4.4'
local PROTOCOL = P.PROTOCOL
local FLAGS = 1 + 256 + 512 -- NeededByAll | UsesChannels | UsesSharedState

local DRIVER_SEAT = 'seat_front_left'
local BIT_DOWN = 2
local BIT_VEHICLE = 8
local BIT_WHEEL = 16
local BIT_SCENE = 32
local BIT_LINK_LOST = 128

local FORCE_MOUNT_RADIUS = 3.5
local FORCE_MOUNT_CLEAR_RADIUS = 5.0
local FORCE_MOUNT_LEFT_DOT = -0.4
local FORCE_MOUNT_COOLDOWN = 1.5

-- Resolve the plugin natives once at module load. CET's custom environment may
-- hide _G, while the native names themselves and the Game table remain usable.
local PLUGIN_NATIVES = {
    IDWY_SetLocalVehicle = IDWY_SetLocalVehicle,
    IDWY_ClearLocalVehicle = IDWY_ClearLocalVehicle,
    IDWY_SetRemoteInput = IDWY_SetRemoteInput,
    IDWY_GetLocalThrottle = IDWY_GetLocalThrottle,
    IDWY_GetLocalBrake = IDWY_GetLocalBrake,
    IDWY_GetLocalSteer = IDWY_GetLocalSteer,
    IDWY_GetInputValid = IDWY_GetInputValid,
    IDWY_GetInputAgeMs = IDWY_GetInputAgeMs,
    IDWY_GetHookCount = IDWY_GetHookCount,
    IDWY_GetApplyCount = IDWY_GetApplyCount,
    IDWY_SetClaimWait = IDWY_SetClaimWait,
    IDWY_GetClaimWait = IDWY_GetClaimWait,
    IDWY_SetSharedDriver = IDWY_SetSharedDriver,
    IDWY_IsHookInstalled = IDWY_IsHookInstalled,
    IDWY_GetVersion = IDWY_GetVersion,
    IDWY_SetDebugLogging = IDWY_SetDebugLogging,
}

local function debugEnabled()
    if type(io) ~= 'table' or type(io.open) ~= 'function' then
        return false
    end
    local source = ''
    if debug and debug.getinfo then
        local info = debug.getinfo(1, 'S')
        source = info and info.source or ''
    end
    if source:sub(1, 1) == '@' then
        source = source:sub(2)
    end
    local scriptDir = source:match('^(.*[\\/])') or ''
    for _, path in ipairs({ scriptDir .. 'debug.flag', 'debug.flag' }) do
        local flag = io.open(path, 'r')
        if flag then
            flag:close()
            return true
        end
    end
    return false
end

-- An empty debug.flag next to this file restores diagnostic logging.
local DEBUG = debugEnabled()

local M = {
    wall_start = os.time(),
    elapsed = 0,
    next_poll = 0,
    next_register = 0,
    next_follower_send = 0,
    next_control = 0,
    registered = false,
    plugin_seen = false,
    plugin_missing_logged = false,
    next_plugin_check = 0,
    session = false,
    is_host = false,
    local_peer = -1,
    peers = {},
    local_vehicle = nil,
    local_vehicle_hash = 0,
    local_seat = nil,
    local_ownership = nil,
    local_is_authority = false,
    leader_peer = nil,
    first_peer = nil,
    seat_entered_at = nil,
    entry_ms = {},
    offers = {},
    offer_control = {},
    offer_active = false,
    next_offer = 0,
    next_role = 0,
    sharing = false,
    follower_sequence = 0,
    leader_share_on = false,
    leader_controller = -1,
    leader_control_rev = -1,
    leader_control_at = -1,
    leader_control_payload = nil,
    leader_order = {},
    seat_driver_peer = nil,
    shared_local_sent = nil,
    shared_driver_sent = nil,
    order = { 0 },
    inputs = {},
    last_input_sequence = {},
    controller = nil,
    first_hold_until = 0,
    authority_vehicle_hash = 0,
    control_rev = 1,
    last_control = nil,
    last_hud_controller = nil,
    priority_notifications_enabled = C.values.priority_notifications ~= false,
    sdk_share_state = nil,
    sdk_share_last_try = 0,
    peer_mod_cache = {},
    flags_cache = {},
    vehicle_class_cache = {},
    hint_target_hash = 0,
    hint_bind = nil,
    next_hint = 0,
    last_force_mount = 0,
    next_follower_debug = 0,
    next_authority_debug = 0,
    next_perf = 0,
    next_lead = 0,
    lead_armed = false,
    lead_arm_since = nil,
    lead_arm_at = 0,
    lead_pending_logged = false,
    claim_wait_state = nil,
    claim_wait_changed = false,
    perf_frames = 0,
    perf_total = 0,
    perf_total_max = 0,
    perf_receive = 0,
    perf_role = 0,
    perf_vehicle = 0,
    perf_hint = 0,
    perf_hint_max = 0,
    perf_hint_calls = 0,
    perf_tick = 0,
    logged = {},
    errors = {},
}

local function log(message)
    if not DEBUG then
        return
    end
    print('[IDWY] ' .. tostring(message))
end

local function log_once(key, message)
    if not DEBUG or M.logged[key] then
        return
    end
    M.logged[key] = true
    log(message)
end

local function protect(key, fn)
    local ok, err = pcall(fn)
    if not ok and DEBUG then
        local text = tostring(err)
        if M.errors[key] ~= text then
            M.errors[key] = text
            log(key .. ': ' .. text)
        end
    end
    return ok
end

local function call(fn, ...)
    if fn == nil then
        return nil
    end
    local ok, result = pcall(fn, ...)
    if not ok then
        return nil
    end
    return result
end

-- NightCoop's SDK natives take EntityID, not a vehicle object. The plain call()
-- helper hides a bad argument as nil, so SDK calls that matter use this variant
-- and log the real pcall error once.
local function sdk_call(key, fn, ...)
    if fn == nil then
        return nil
    end
    local ok, result = pcall(fn, ...)
    if not ok then
        if DEBUG then
            log_once('sdk-error-' .. key, 'SDK call failed: ' .. key .. ': ' .. tostring(result))
        end
        return nil
    end
    return result
end

local function entity_id_of(vehicle)
    if vehicle == nil then
        return nil
    end
    local ok, value = pcall(function()
        return vehicle:GetEntityID()
    end)
    if ok then
        return value
    end
    return nil
end

local function entity_is_mine(entity_id)
    if entity_id == nil then
        return nil
    end
    local value = sdk_call('EntityIsMine', NightCoopSdk.EntityIsMine, entity_id)
    if value == nil then
        return nil
    end
    return tonumber(value)
end

local function entity_leader(entity_id)
    if entity_id == nil then
        return nil
    end
    local value = sdk_call('EntityLeader', NightCoopSdk.EntityLeader, entity_id)
    if value == nil then
        return nil
    end
    return tonumber(value)
end

local function resolve_plugin_native(name)
    local fn = PLUGIN_NATIVES[name]
    if fn ~= nil then
        return fn
    end

    -- CET runs mods in a custom environment and does not expose _G. Try the
    -- function environment first, then the Game table, which resolves native
    -- globals registered by RED4ext plugins.
    if type(getfenv) == 'function' then
        local ok, env = pcall(getfenv, 1)
        if ok and env ~= nil then
            fn = env[name]
        end
    end

    if fn == nil and Game ~= nil then
        local ok, value = pcall(function()
            return Game[name]
        end)
        if ok then
            fn = value
        end
    end

    if fn ~= nil then
        PLUGIN_NATIVES[name] = fn
    end
    return fn
end

local function plugin_call(name, ...)
    local fn = resolve_plugin_native(name)
    if fn == nil then
        if DEBUG then
            log_once('native-missing-' .. name, 'native not resolved: ' .. name)
        end
        return nil
    end

    local ok, result = pcall(fn, ...)
    if not ok then
        if DEBUG then
            log_once('native-error-' .. name, 'native call failed: ' .. name .. ': ' .. tostring(result))
        end
        return nil
    end
    return result
end

local function is_defined(value)
    if value == nil then
        return false
    end

    local ok, result = pcall(IsDefined, value)
    if ok then
        return result == true
    end
    return true
end

local function hasbit(value, mask)
    if value == nil or value < 0 then
        return false
    end
    return math.floor(value / mask) % 2 == 1
end

local function cname_text(value)
    if value == nil then
        return nil
    end
    if type(value) == 'string' then
        return value
    end

    local ok, text = pcall(function()
        return value.value
    end)
    if ok and type(text) == 'string' and text ~= '' then
        return text
    end

    local fallback = tostring(value)
    if fallback and fallback ~= '' then
        return fallback
    end
    return nil
end

local function entity_hash(entity_id)
    if entity_id == nil then
        return 0
    end

    local ok, hash = pcall(function()
        return entity_id.hash
    end)
    if ok and hash then
        return hash
    end
    return 0
end

local function same_entity(left, right)
    if left == nil or right == nil then
        return false
    end
    return entity_hash(left) ~= 0 and entity_hash(left) == entity_hash(right)
end

local function entity_of_ref(ref)
    if ref == nil then
        return nil
    end
    return sdk_call('EntityOfRef', NightCoopSdk.EntityOfRef, ref)
end

local function partner_vehicle_ref(peer)
    return sdk_call('PartnerVehicle', NightCoopSdk.PartnerVehicle, peer)
end

local function partner_flags(peer)
    local cached = M.flags_cache[peer]
    if cached and (M.elapsed - cached.at) < 0.5 then
        return cached.value
    end

    local value = sdk_call('PartnerFlags', NightCoopSdk.PartnerFlags, peer)
    local result = value == nil and -1 or (tonumber(value) or -1)
    M.flags_cache[peer] = { at = M.elapsed, value = result }
    return result
end

local function peer_in_world(peer)
    return call(NightCoopSdk.PeerInOurWorld, peer) == true
end

local function host_share_state_on()
    if NightCoopSdk == nil then
        return false
    end
    return call(NightCoopSdk.GetState, ID, 'share_driver_seat') == '1'
end

local function peer_has_mod(peer)
    local cached = M.peer_mod_cache[peer]
    if cached and (M.elapsed - cached.at) < 5.0 then
        return cached.value
    end

    local result = call(NightCoopSdk.PeerHasMod, ID, peer) == 1
    if result then
        M.peer_mod_cache[peer] = { at = M.elapsed, value = true }
    end
    return result
end

local function partner_in_vehicle(vehicle_id)
    if vehicle_id == nil then
        return nil
    end

    local function matches(peer)
        if peer == M.local_peer then
            return nil
        end
        if not peer_in_world(peer) or not peer_has_mod(peer) then
            return nil
        end
        local other = entity_of_ref(partner_vehicle_ref(peer))
        if other ~= nil and same_entity(other, vehicle_id) then
            return peer
        end
        return nil
    end

    for _, peer in ipairs(M.peers) do
        local found = matches(peer)
        if found ~= nil then
            return found
        end
    end

    -- A guest's Peers() list is not guaranteed to include the host at 0.
    if not M.is_host and M.local_peer ~= 0 then
        return matches(0)
    end

    return nil
end

local function is_supported_vehicle(vehicle)
    if not is_defined(vehicle) then
        return false
    end

    local vehicle_id = entity_id_of(vehicle)
    local hash = entity_hash(vehicle_id)
    if hash ~= 0 then
        local cached = M.vehicle_class_cache[hash]
        if cached and (M.elapsed - cached.at) < 30.0 then
            return cached.value
        end
    end

    local supported = true
    local ok, is_av = pcall(function()
        return vehicle:IsA('vehicleAVBaseObject')
    end)
    if ok and is_av then
        supported = false
    end

    if supported then
        local ok2, is_tank = pcall(function()
            return vehicle:IsA('vehicleTankBaseObject')
        end)
        if ok2 and is_tank then
            supported = false
        end
    end

    if hash ~= 0 then
        M.vehicle_class_cache[hash] = { at = M.elapsed, value = supported }
    end
    return supported
end

local function vehicle_is_automated(vehicle)
    if not is_defined(vehicle) then
        return true
    end

    local ok, auto = pcall(function()
        return vehicle:IsAutoDriveModeEnabled()
    end)
    if ok and auto then
        return true
    end

    local ok2, scene = pcall(function()
        return vehicle:IsPerformingSceneAnimation()
    end)
    if ok2 and scene then
        return true
    end

    return false
end

local function send(to, channel, data, reliable)
    local result = call(NightCoopSdk.Send, ID, to, channel, data, reliable)
    if result == nil then
        return -1
    end
    return tonumber(result) or -1
end

local function show_message(text)
    call(NightCoopSdk.ShowMessage, ID, text, 2.0, 0)
end

local function shared_time_ms()
    local value = call(NightCoopSdk.SharedTimeMs)
    if value ~= nil then
        local number = tonumber(value)
        if number and number > 0 then
            return number
        end
    end
    return math.floor(M.elapsed * 1000)
end

local function note_driver_seat(seat)
    local at_wheel = seat ~= nil
        and string.find(seat, DRIVER_SEAT, 1, true) ~= nil
    if at_wheel then
        if M.seat_entered_at == nil then
            M.seat_entered_at = shared_time_ms()
        end
    else
        M.seat_entered_at = nil
    end
end

-- CET exposes GetBind(id) inside the mod sandbox. It returns the key currently
-- bound to the input, or "Unbound". CET has no default-binding API, so a new
-- install still needs one bind in CET -> Bindings -> Inputs.
local function share_bind_key()
    if type(GetBind) ~= 'function' then
        return nil
    end
    local ok, value = pcall(GetBind, 'idwy_share_driver_seat')
    if not ok or type(value) ~= 'string' then
        return nil
    end
    value = value:gsub('%s+$', '')
    if value == '' or value == 'Unbound' then
        return nil
    end
    return value
end

local function local_player()
    return Game.GetPlayer()
end

local function is_local_player(puppet)
    local player = local_player()
    if not is_defined(player) or not is_defined(puppet) then
        return false
    end
    return same_entity(player:GetEntityID(), puppet:GetEntityID())
end

local function mounted_vehicle(player)
    if not is_defined(player) then
        return nil
    end

    local ok, vehicle = pcall(function()
        return player:GetMountedVehicle()
    end)
    if ok then
        if is_defined(vehicle) then
            return vehicle
        end
        return nil
    end

    local ok2, vehicle2 = pcall(function()
        return Game.GetMountedVehicle(player)
    end)
    if ok2 and is_defined(vehicle2) then
        return vehicle2
    end

    return nil
end

local function mounted_seat(vehicle, player)
    if not is_defined(vehicle) or not is_defined(player) then
        return nil
    end

    local ok, seat = pcall(function()
        return vehicle:GetSlotIdForMountedObject(player)
    end)
    if ok and seat ~= nil then
        local text = cname_text(seat)
        if text and text ~= '' and text ~= 'None' then
            return text
        end
    end

    return M.local_seat
end

local function vehicle_share_geometry(player, vehicle)
    local ok, player_pos = pcall(function()
        return player:GetWorldPosition()
    end)
    if not ok or player_pos == nil then
        return nil, nil
    end

    local ok2, vehicle_pos = pcall(function()
        return vehicle:GetWorldPosition()
    end)
    if not ok2 or vehicle_pos == nil then
        return nil, nil
    end

    local ok3, right = pcall(function()
        return vehicle:GetWorldRight()
    end)
    if not ok3 or right == nil then
        return nil, nil
    end

    local dx = (player_pos.x or 0) - (vehicle_pos.x or 0)
    local dy = (player_pos.y or 0) - (vehicle_pos.y or 0)
    local dz = (player_pos.z or 0) - (vehicle_pos.z or 0)
    local dot = dx * (right.x or 0) + dy * (right.y or 0) + dz * (right.z or 0)
    return dx * dx + dy * dy + dz * dz, dot
end

-- The entry hint waits until the partner in the seat is both the first
-- entrant and the active controller. A guest on foot reads the host's control
-- state; a host on foot reads the offered guest's control state. The direct
-- mount does not use this gate, so entry still works while the partner is
-- parked at the wheel.
local function partner_is_driving(peer)
    if M.is_host then
        local control = M.offer_control[peer]
        if control == nil or (M.elapsed - control.at) > 3.0 then
            return false
        end
        return control.share_on == true
            and control.controller == peer
            and control.first == peer
    end

    if M.leader_controller ~= peer then
        return false
    end
    if M.leader_order == nil or M.leader_order[1] ~= peer then
        return false
    end
    if M.leader_control_at < 0 or (M.elapsed - M.leader_control_at) > 3.0 then
        return false
    end
    return M.leader_share_on == true
end

local function share_candidate(peer, player, max_radius)
    local flags = partner_flags(peer)
    if flags < 0 then
        return nil
    end
    if hasbit(flags, BIT_DOWN)
        or hasbit(flags, BIT_SCENE)
        or hasbit(flags, BIT_LINK_LOST)
        or not hasbit(flags, BIT_VEHICLE)
        or not hasbit(flags, BIT_WHEEL) then
        return nil
    end

    local vehicle_id = entity_of_ref(partner_vehicle_ref(peer))
    local hash = entity_hash(vehicle_id)
    if hash == 0 then
        return nil
    end
    local vehicle = Game.FindEntityByID(vehicle_id)
    if not is_defined(vehicle) or not is_supported_vehicle(vehicle) then
        return nil
    end

    local distance_squared, side_dot = vehicle_share_geometry(player, vehicle)
    if distance_squared == nil then
        return nil
    end
    local limit = max_radius or FORCE_MOUNT_RADIUS
    if distance_squared > limit * limit then
        return nil
    end

    local ok_bike, is_bike = pcall(function()
        return vehicle:IsA('vehicleBikeBaseObject')
    end)
    if not (ok_bike and is_bike) and side_dot > FORCE_MOUNT_LEFT_DOT then
        return nil
    end

    return vehicle, hash, distance_squared
end

local function share_target_for_local(max_radius)
    if C.values.share_driver_seat == false then
        return nil
    end
    if C.values.proximity_checks == false then
        return nil
    end
    if not M.registered or not M.session then
        return nil
    end

    local player = local_player()
    if not is_defined(player) or is_defined(mounted_vehicle(player)) then
        return nil
    end

    local candidates = {}
    if M.is_host then
        -- The host enters an offering guest's occupied driver seat.
        for _, peer in ipairs(M.peers) do
            local offered_at = M.offers[peer]
            if offered_at ~= nil
                and (M.elapsed - offered_at) <= 3.0
                and peer_in_world(peer)
                and peer_has_mod(peer) then
                candidates[#candidates + 1] = peer
            end
        end
    else
        -- The guest enters the host's occupied driver seat.
        if M.leader_share_on
            and host_share_state_on()
            and M.leader_control_at >= 0
            and (M.elapsed - M.leader_control_at) <= 3.0
            and peer_in_world(0)
            and peer_has_mod(0) then
            candidates[1] = 0
        end
    end

    local best_peer, best_vehicle, best_hash, best_distance = nil, nil, nil, nil
    for _, peer in ipairs(candidates) do
        local vehicle, hash, distance_squared = share_candidate(peer, player, max_radius)
        if vehicle ~= nil and (best_distance == nil or distance_squared < best_distance) then
            best_peer = peer
            best_vehicle = vehicle
            best_hash = hash
            best_distance = distance_squared
        end
    end

    return best_peer, best_vehicle, best_hash
end

local function refresh_share_hint()
    local perf = DEBUG and C.values.perf_log == true
    local t0 = perf and os.clock() or nil
    local peer, vehicle, hash = share_target_for_local(FORCE_MOUNT_RADIUS)
    if vehicle == nil and M.hint_target_hash ~= 0 then
        peer, vehicle, hash = share_target_for_local(FORCE_MOUNT_CLEAR_RADIUS)
    end
    if t0 ~= nil then
        local ms = (os.clock() - t0) * 1000
        M.perf_hint = M.perf_hint + ms
        M.perf_hint_calls = M.perf_hint_calls + 1
        if ms > M.perf_hint_max then
            M.perf_hint_max = ms
        end
    end

    if vehicle == nil or not partner_is_driving(peer) then
        M.hint_target_hash = 0
        M.hint_bind = nil
        return
    end

    local key = share_bind_key()
    local bind_state = key or 'unbound'
    if DEBUG and M.hint_target_hash ~= hash then
        log('share target: peer=' .. tostring(peer)
            .. ' veh=0x' .. string.format('%08x', hash))
    end
    if M.hint_target_hash ~= hash or M.hint_bind ~= bind_state then
        M.hint_target_hash = hash
        M.hint_bind = bind_state

        local text
        if key == nil then
            text = 'Bind "Share the driver seat" to F in CET -> Bindings -> Inputs'
        elseif M.is_host and peer ~= nil then
            local name = call(NightCoopSdk.PeerName, peer)
            if name and name ~= '' then
                text = 'Press ' .. key .. ': share ' .. tostring(name) .. "'s driver seat"
            else
                text = 'Press ' .. key .. ': shared driver seat'
            end
        else
            text = 'Press ' .. key .. ': shared driver seat'
        end
        show_message(text)
    end
end

local function force_mount_from_input()
    local peer = share_target_for_local()
    if peer == nil then
        if DEBUG then
            log_once('share-input-outside', 'share input ignored: no ready shared driver seat')
        end
        return
    end
    if M.elapsed < M.last_force_mount then
        return
    end
    M.last_force_mount = M.elapsed + FORCE_MOUNT_COOLDOWN

    local target = peer
    local ok, fn = pcall(function()
        return Game.IDWY_ForceDriverMountPeer
    end)
    if not ok or type(fn) ~= 'function' then
        if target == 0 then
            local ok_old, old = pcall(function()
                return Game.IDWY_ForceDriverMount
            end)
            if ok_old and type(old) == 'function' then
                fn = old
                target = nil
            end
        end
    end
    if type(fn) ~= 'function' then
        if DEBUG then
            log_once('share-input-missing', 'share input: Game.IDWY_ForceDriverMountPeer is not available')
        end
        return
    end

    local ok_call, result
    if target == nil then
        ok_call, result = pcall(fn)
    else
        ok_call, result = pcall(fn, target)
    end
    if ok_call then
        if DEBUG then
            log('share input: direct mount requested peer=' .. tostring(peer)
                .. ' (' .. tostring(result) .. ')')
        end
    elseif DEBUG then
        log_once('share-input-error', 'share input failed: ' .. tostring(result))
    end
end

local function toggle_priority_notifications()
    M.priority_notifications_enabled = not M.priority_notifications_enabled
    if M.priority_notifications_enabled then
        M.last_hud_controller = nil
    end
    show_message('Priority notifications: '
        .. (M.priority_notifications_enabled and 'ON' or 'OFF'))
    if DEBUG then
        log('priority notifications '
            .. (M.priority_notifications_enabled and 'on' or 'off'))
    end
end

-- CET requires inputs at root level, outside any event. Use registerInput, not
-- registerHotkey: a hotkey on F can be suppressed while the game's F binding is
-- held, and Inputs are shown in their own group in CET Bindings.
if type(registerInput) == 'function' then
    registerInput('idwy_share_driver_seat', 'Share the driver seat', function(down)
        if down then
            protect('share input', force_mount_from_input)
        end
    end)
    registerInput('idwy_priority_notice_toggle', 'Toggle priority notifications (diagnostic)', function(down)
        if down then
            protect('priority notifications toggle', toggle_priority_notifications)
        end
    end)
    if DEBUG then
        local bound_key = share_bind_key()
        if bound_key ~= nil then
            log('share input bound to ' .. bound_key)
        else
            log('share input registered: bind it in CET Bindings > Inputs (F recommended)')
        end
        log('priority notification toggle input registered: bind it in CET Bindings > Inputs')
    end
elseif DEBUG then
    log('CET registerInput is unavailable; the share input is disabled')
end

local function read_plugin_input()
    local valid = plugin_call('IDWY_GetInputValid') == true
    if not valid then
        return { valid = false, throttle = 0, brake = 0, steer = 0 }
    end

    return {
        valid = true,
        throttle = tonumber(plugin_call('IDWY_GetLocalThrottle')) or 0,
        brake = tonumber(plugin_call('IDWY_GetLocalBrake')) or 0,
        steer = tonumber(plugin_call('IDWY_GetLocalSteer')) or 0,
    }
end

local function publish_share_state(share_on)
    share_on = share_on == true
    if not M.is_host then
        return
    end
    if M.sdk_share_state == share_on then
        return
    end
    if M.elapsed < M.sdk_share_last_try then
        return
    end

    if NightCoopSdk == nil then
        return
    end

    local value = share_on and '1' or '0'
    local result = sdk_call('SetState', NightCoopSdk.SetState, ID, 'share_driver_seat', value)
    if result ~= nil and tonumber(result) >= 0 then
        M.sdk_share_state = share_on
        M.sdk_share_last_try = 0
        if DEBUG then
            log('SDK share state ' .. (share_on and 'on' or 'off'))
        end
    else
        M.sdk_share_last_try = M.elapsed + 1.0
        if DEBUG then
            log_once('share-state-error', 'SDK share state write failed: ' .. tostring(result))
        end
    end
end

-- A guest offers its own occupied driver seat to the host. The host cannot read
-- a guest's shared state, so the offer travels on its own channel.
local function update_offer(active)
    if M.is_host then
        return
    end
    active = active == true
    if not active and not M.offer_active then
        return
    end
    if M.elapsed < M.next_offer then
        return
    end

    M.next_offer = M.elapsed + (1.0 / (C.values.offer_hz or 2.0))
    local result = send(0, P.CH_SHARE, P.encode_offer(active), true)
    if result >= 0 then
        if DEBUG and M.offer_active ~= active then
            log('seat offer ' .. (active and 'on' or 'off'))
        end
        M.offer_active = active
    end
end

local function reset_leader_control()
    M.leader_share_on = false
    M.leader_controller = -1
    M.leader_control_rev = -1
    M.leader_control_at = -1
    M.leader_control_payload = nil
    M.leader_order = {}
    M.sharing = false
    plugin_call('IDWY_SetRemoteInput', 0, 0, 0, false)
end

-- EntityIsMine is NightCoop's ownership call: 1 is ours, 0 is a partner's,
-- -7 is a local entity NightCoop does not sync. The owner of a shared vehicle
-- is its authority: the host in the host's car, the guest in the guest's car.
local function refresh_role()
    if M.elapsed < M.next_role then
        return
    end
    M.next_role = M.elapsed + 0.1

    local vehicle = M.local_vehicle
    if not is_defined(vehicle) then
        if M.local_is_authority or M.leader_peer ~= nil then
            reset_leader_control()
            M.order = { M.local_peer or 0 }
            M.entry_ms = {}
            M.inputs = {}
            M.last_input_sequence = {}
        end
        M.local_ownership = nil
        M.local_is_authority = false
        M.leader_peer = nil
        M.first_peer = nil
        M.seat_driver_peer = nil
        M.seat_entered_at = nil
        return
    end

    local vehicle_id = entity_id_of(vehicle)
    local ownership = entity_is_mine(vehicle_id)
    local leader = entity_leader(vehicle_id)
    local partner = partner_in_vehicle(vehicle_id)

    -- The simulation authority is NightCoop's current leader. Ownership is the
    -- fallback when NightCoop has no leader (a local, unsynced entity).
    local authority = false
    local leader_peer = nil
    if ownership == nil then
        if DEBUG then
            log_once('ownership-unknown', 'EntityIsMine is unavailable; using the host/guest fallback')
        end
        if M.is_host then
            authority = true
            leader_peer = M.local_peer
        else
            authority = false
            leader_peer = 0
        end
    elseif leader ~= nil and leader >= 0 then
        if leader == M.local_peer then
            authority = true
            leader_peer = M.local_peer
        else
            authority = false
            leader_peer = leader
        end
    elseif ownership == 1 or ownership == -7 then
        authority = true
        leader_peer = M.local_peer
    else
        authority = false
        leader_peer = partner
    end

    local changed = (M.local_is_authority ~= authority)
        or (M.leader_peer ~= leader_peer)
    M.local_ownership = ownership
    M.local_is_authority = authority
    M.leader_peer = leader_peer

    if changed then
        reset_leader_control()
        M.entry_ms = {}
        M.entry_ms[M.local_peer] = M.seat_entered_at or shared_time_ms()
        M.order = { M.local_peer or 0 }
        M.first_peer = nil
        M.inputs = {}
        M.last_input_sequence = {}
        M.controller = nil
        M.authority_vehicle_hash = 0
        M.last_control = nil
        if not authority then
            if M.is_host then
                publish_share_state(false)
            else
                update_offer(false)
            end
        end
    end
end

local function reset_session(in_session)
    publish_share_state(false)
    update_offer(false)
    M.session = in_session
    M.inputs = {}
    M.last_input_sequence = {}
    M.order = { 0 }
    M.controller = nil
    reset_leader_control()
    M.first_hold_until = 0
    M.authority_vehicle_hash = 0
    M.offer_active = false
    M.offers = {}
    M.offer_control = {}
    M.local_ownership = nil
    M.local_is_authority = false
    M.leader_peer = nil
    M.first_peer = nil
    M.seat_driver_peer = nil
    M.shared_local_sent = nil
    M.shared_driver_sent = nil
    M.seat_entered_at = nil
    M.entry_ms = {}
    M.peer_mod_cache = {}
    M.flags_cache = {}
    M.vehicle_class_cache = {}
    M.local_vehicle = nil
    M.local_vehicle_hash = 0
    M.local_seat = nil
    M.next_offer = 0
    M.next_role = 0
    M.follower_sequence = 0
    M.next_follower_send = 0
    M.next_control = 0
    M.last_hud_controller = nil
    M.last_control = nil
    M.control_rev = 1
    M.sdk_share_state = nil
    M.sdk_share_last_try = 0
    M.hint_target_hash = 0
    M.hint_bind = nil
    M.next_hint = 0
    M.last_force_mount = 0
    M.next_follower_debug = 0
    M.next_authority_debug = 0
    M.next_perf = 0
    plugin_call('IDWY_ClearLocalVehicle')
    plugin_call('IDWY_SetRemoteInput', 0, 0, 0, false)
    if M.plugin_seen then
        plugin_call('IDWY_SetSharedDriver', -1, -1)
    end
end

local function check_plugin_native()
    if M.plugin_seen then
        return true
    end
    if M.elapsed < M.next_plugin_check then
        return false
    end
    M.next_plugin_check = M.elapsed + 2.0

    local plugin_version = plugin_call('IDWY_GetVersion')
    if plugin_version ~= nil then
        M.plugin_seen = true
        if DEBUG then
            log('plugin native ready: ' .. tostring(plugin_version))
            plugin_call('IDWY_SetDebugLogging', true)
        end
        return true
    end

    if DEBUG and not M.plugin_missing_logged and M.elapsed >= 5.0 then
        M.plugin_missing_logged = true
        log('plugin native functions are not visible to CET yet')
    end
    return false
end

-- Write NightCoop's claim_wait_driver byte only when the desired state changes.
-- False lets NightCoop take the wheel on this client; true restores the wait.
local function set_claim_wait(desired, reason)
    if not M.plugin_seen then
        return false
    end
    if M.claim_wait_state == desired then
        return true
    end

    local current = plugin_call('IDWY_GetClaimWait')
    if current == nil then
        return false
    end
    if current ~= desired then
        local result = plugin_call('IDWY_SetClaimWait', desired)
        if result ~= true then
            if DEBUG then
                log_once('lead-claim-failed', 'active-driver lead: IDWY_SetClaimWait failed')
            end
            return false
        end
    end

    M.claim_wait_state = desired
    if desired == false then
        M.claim_wait_changed = true
        if DEBUG then
            log('active-driver lead: NightCoop wheel claim armed (' .. tostring(reason) .. ')')
        end
    elseif DEBUG then
        log('active-driver lead: NightCoop wheel claim released (' .. tostring(reason) .. ')')
    end
    return true
end

local function reset_active_lead(reason)
    if M.lead_armed or M.claim_wait_state == false then
        set_claim_wait(true, reason)
    end
    M.lead_armed = false
    M.lead_arm_since = nil
    M.lead_arm_at = 0
    M.lead_pending_logged = false
end

-- The active shared driver should own the simulation. A follower that is the
-- selected controller asks NightCoop for the wheel by clearing
-- claim_wait_driver. Once the role flips, the local authority keeps its own
-- local input, collision and audio. The flag is restored when control moves to
-- another player or the shared seat ends.
local function update_active_driver_lead()
    if C.values.active_driver_lead == false then
        if M.lead_armed then
            reset_active_lead('active driver lead disabled')
        end
        return
    end
    if not M.plugin_seen or not M.registered or not M.session then
        if M.lead_armed then
            reset_active_lead('session ended')
        end
        return
    end

    local vehicle = M.local_vehicle
    local seat = M.local_seat
    local at_wheel = is_defined(vehicle)
        and is_supported_vehicle(vehicle)
        and not vehicle_is_automated(vehicle)
        and seat ~= nil
        and string.find(seat, DRIVER_SEAT, 1, true) ~= nil
    local base_ok = at_wheel
        and C.values.share_driver_seat ~= false
        and plugin_call('IDWY_IsHookInstalled') == true

    local driving = false
    local reason = nil

    if base_ok and M.lead_armed then
        if M.local_is_authority then
            if M.controller == M.local_peer or M.controller == nil then
                driving = true
                reason = 'local leader'
            else
                if DEBUG then
                    reason = 'controller moved to ' .. tostring(M.controller)
                end
            end
        elseif M.sharing
            and M.leader_share_on
            and M.leader_controller == M.local_peer
            and M.leader_control_at >= 0
            and (M.elapsed - M.leader_control_at) <= 3.0 then
            driving = true
            reason = 'local controller'
        else
            reason = 'local control lost'
        end
    elseif base_ok and not M.local_is_authority then
        if M.local_ownership ~= 1
            and M.sharing
            and M.leader_share_on
            and M.leader_controller == M.local_peer
            and M.leader_control_at >= 0
            and (M.elapsed - M.leader_control_at) <= 3.0 then
            driving = true
            reason = 'controller active'
        end
    elseif M.lead_armed then
        reason = 'left shared seat'
    end

    if driving then
        if M.lead_armed then
            M.lead_arm_since = nil
            if DEBUG and not M.local_is_authority and M.lead_arm_at > 0
                and not M.lead_pending_logged
                and (M.elapsed - M.lead_arm_at) > 2.0 then
                M.lead_pending_logged = true
                log_once('lead-claim-pending', 'active-driver lead: wheel claim armed but NightCoop leader did not flip')
            end
            return
        end

        if M.lead_arm_since == nil then
            M.lead_arm_since = M.elapsed
        end
        local delay = tonumber(C.values.lead_delay) or 0.20
        if M.elapsed - M.lead_arm_since >= delay then
            if set_claim_wait(false, reason) then
                M.lead_armed = true
                M.lead_arm_since = nil
                M.lead_arm_at = M.elapsed
                M.lead_pending_logged = false
            end
        end
        return
    end

    M.lead_arm_since = nil
    if M.lead_armed then
        reset_active_lead(reason or 'not driving')
    end
end

local function ensure_registered()
    if M.registered then
        check_plugin_native()
        return true
    end
    if M.elapsed < M.next_register then
        return false
    end
    M.next_register = M.elapsed + 2.0

    if NightCoopSdk == nil then
        return false
    end

    local version = call(NightCoopSdk.Version)
    if version == nil or version <= 0 then
        return false
    end

    local ok, result = pcall(
        NightCoopSdk.RegisterMod,
        ID,
        MOD_NAME,
        MOD_VERSION,
        PROTOCOL,
        FLAGS
    )
    if not ok then
        if DEBUG then
            log_once('register-error', 'register failed: ' .. tostring(result))
        end
        return false
    end

    M.registered = result == true
    if M.registered then
        if DEBUG then
            log('registered with NightCoop SDK v' .. tostring(version))
            local actions = call(NightCoopSdk.Actions)
            if actions ~= nil then
                local names = {}
                for _, action in ipairs(actions) do
                    names[#names + 1] = tostring(action)
                end
                log('NightCoop actions: ' .. table.concat(names, ', '))
            end
        end
        check_plugin_native()
    elseif DEBUG then
        log_once('register-refused', 'NightCoop refused the mod registration')
    end
    return M.registered
end

local function sync_shared_driver_state()
    local local_peer = M.local_peer
    local lp = (local_peer ~= nil and local_peer >= 0) and local_peer or -1
    local driver = -1
    if lp >= 0 and M.session and M.registered and M.plugin_seen
        and C.values.share_driver_seat ~= false
        and M.seat_driver_peer ~= nil and M.seat_driver_peer >= 0 then
        local vehicle = M.local_vehicle
        local seat = M.local_seat
        local at_wheel = is_defined(vehicle)
            and is_supported_vehicle(vehicle)
            and not vehicle_is_automated(vehicle)
            and seat ~= nil
            and string.find(seat, DRIVER_SEAT, 1, true) ~= nil
        if at_wheel then
            driver = M.seat_driver_peer
        end
    end
    if M.shared_local_sent == lp and M.shared_driver_sent == driver then
        return
    end

    local result = plugin_call('IDWY_SetSharedDriver', lp, driver)
    if result == true then
        M.shared_local_sent = lp
        M.shared_driver_sent = driver
        if DEBUG then
            log('handover target: local=' .. tostring(lp) .. ' driver=' .. tostring(driver))
        end
    elseif DEBUG then
        log_once('handover-hook-missing', 'handover hook is unavailable; using the remote-input path')
    end
end

local function update_session()
    local in_session = call(NightCoopSdk.InSession) == true
    if in_session ~= M.session then
        reset_session(in_session)
        if DEBUG then
            log(in_session and 'session started' or 'session ended')
        end
    end
    if not in_session then
        return false
    end

    M.is_host = call(NightCoopSdk.IsHost) == true
    M.local_peer = tonumber(call(NightCoopSdk.LocalPeer)) or -1

    local peers = call(NightCoopSdk.Peers) or {}
    M.peers = {}
    for _, value in ipairs(peers) do
        local peer = tonumber(value)
        if peer then
            M.peers[#M.peers + 1] = peer
        end
    end

    return true
end

local function send_enter()
    if M.sharing then
        return
    end

    local leader = M.leader_peer or 0
    local entry_ms = M.seat_entered_at or shared_time_ms()
    local result = send(leader, P.CH_CONTROL, P.encode_enter(entry_ms), true)
    if result >= 0 then
        M.sharing = true
        if DEBUG then
            log('reported shared driver seat entry to peer ' .. tostring(leader))
        end
    end
end

local function send_leave()
    if not M.sharing then
        return
    end

    local leader = M.leader_peer or 0
    send(leader, P.CH_CONTROL, P.encode_leave(), true)
    M.sharing = false
    M.follower_sequence = 0
    if DEBUG then
        log('reported shared driver seat exit to peer ' .. tostring(leader))
    end
end

local function refresh_local_vehicle()
    local player = local_player()
    if not is_defined(player) then
        return
    end

    local vehicle = mounted_vehicle(player)
    if is_defined(vehicle) then
        local hash = entity_hash(vehicle:GetEntityID())
        if hash ~= 0 and hash ~= M.local_vehicle_hash then
            if M.sharing then
                send_leave()
            end

            M.seat_entered_at = nil
            M.entry_ms = {}
            M.first_peer = nil
            M.seat_driver_peer = nil
            M.first_hold_until = 0
            M.local_vehicle = vehicle
            M.local_vehicle_hash = hash
            M.local_seat = mounted_seat(vehicle, player)
            note_driver_seat(M.local_seat)
            local set_ok = plugin_call('IDWY_SetLocalVehicle', vehicle)
            if DEBUG then
                log('local vehicle 0x' .. string.format('%08x', hash)
                    .. ' seat=' .. tostring(M.local_seat)
                    .. ' plugin=' .. tostring(set_ok))
            end
        elseif hash == M.local_vehicle_hash and hash ~= 0 then
            M.local_vehicle = vehicle
            local seat = mounted_seat(vehicle, player)
            if seat then
                M.local_seat = seat
                note_driver_seat(seat)
            end
        end
        return
    end

    if M.local_vehicle_hash ~= 0 then
        if M.sharing then
            send_leave()
        end

        reset_leader_control()
        M.local_vehicle = nil
        M.local_vehicle_hash = 0
        M.local_seat = nil
        M.local_ownership = nil
        M.local_is_authority = false
        M.leader_peer = nil
        M.first_peer = nil
        M.seat_driver_peer = nil
        M.seat_entered_at = nil
        M.entry_ms = {}
        M.first_hold_until = 0
        M.next_role = 0
        M.order = { M.local_peer or 0 }
        M.inputs = {}
        M.last_input_sequence = {}
        M.controller = nil
        M.authority_vehicle_hash = 0
        M.last_control = nil
        M.last_hud_controller = nil
        if M.is_host then
            publish_share_state(false)
        else
            update_offer(false)
        end
        plugin_call('IDWY_ClearLocalVehicle')
        plugin_call('IDWY_SetRemoteInput', 0, 0, 0, false)
        if DEBUG then
            log('local vehicle cleared')
        end
    end
end

local function peer_in_local_vehicle(peer)
    if not peer_in_world(peer) or not peer_has_mod(peer) then
        return false
    end

    local local_vehicle = M.local_vehicle
    if not is_defined(local_vehicle) then
        return false
    end
    local local_id = entity_id_of(local_vehicle)
    if local_id == nil then
        return false
    end

    local remote_vehicle = entity_of_ref(partner_vehicle_ref(peer))
    if remote_vehicle == nil or not same_entity(remote_vehicle, local_id) then
        return false
    end

    local flags = partner_flags(peer)
    if flags >= 0 and not hasbit(flags, BIT_VEHICLE) then
        return false
    end
    return true
end

local function handle_input(peer, data)
    if not M.local_is_authority or peer == M.local_peer then
        return
    end
    if not peer_in_local_vehicle(peer) then
        if DEBUG then
            log_once('input-rejected-' .. tostring(peer),
                     'input from peer ' .. tostring(peer) .. ' rejected: not in the shared vehicle')
        end
        return
    end

    local packet = P.decode_input(data)
    if not packet then
        return
    end
    if not P.seq_newer(packet.seq, M.last_input_sequence[peer]) then
        return
    end

    M.last_input_sequence[peer] = packet.seq
    M.inputs[peer] = {
        throttle = packet.throttle,
        brake = packet.brake,
        steer = packet.steer,
        at = M.elapsed,
    }

    if DEBUG then
        log_once('input-first-' .. tostring(peer),
                 'input from peer ' .. tostring(peer) .. ' accepted; seq=' .. tostring(packet.seq)
                 .. ' throttle=' .. string.format('%.2f', packet.throttle)
                 .. ' brake=' .. string.format('%.2f', packet.brake)
                 .. ' steer=' .. string.format('%.2f', packet.steer))
    end

    if not Prio.contains(M.order, peer) then
        Prio.add(M.order, peer)
        if DEBUG then
            log('peer ' .. tostring(peer) .. ' added to driver order by input')
        end
    end
end

local function announce(controller)
    if M.priority_notifications_enabled == false then
        return
    end
    if M.last_hud_controller == controller then
        return
    end
    M.last_hud_controller = controller

    local text
    if controller == nil or controller < 0 then
        text = 'No shared driver'
    elseif controller == M.local_peer then
        text = 'You have driving priority'
    else
        local name = call(NightCoopSdk.PeerName, controller)
        if name and name ~= '' then
            text = tostring(name) .. ' has driving priority'
        else
            text = 'Peer ' .. tostring(controller) .. ' has driving priority'
        end
    end

    show_message(text)
end

local function handle_control(peer, data)
    if M.local_is_authority then
        local entry_ms = P.decode_enter(data)
        if entry_ms ~= nil then
            if peer ~= M.local_peer and peer_in_local_vehicle(peer) then
                M.entry_ms[peer] = entry_ms
                if Prio.add(M.order, peer) and DEBUG then
                    log('peer ' .. tostring(peer) .. ' entered the driver order')
                end
                Prio.sort_by_entry(M.order, M.entry_ms)
            elseif DEBUG then
                log_once('enter-rejected-' .. tostring(peer),
                         'entry from peer ' .. tostring(peer) .. ' rejected: not in the shared vehicle')
            end
        elseif data == P.LEAVE then
            if Prio.remove(M.order, peer) then
                M.entry_ms[peer] = nil
                M.inputs[peer] = nil
                M.last_input_sequence[peer] = nil
                if DEBUG then
                    log('peer ' .. tostring(peer) .. ' left the driver order')
                end
            end
        end
        return
    end

    -- A host on foot has no local vehicle. Read the offered guest's authority
    -- control state so the hint can wait until that guest is driving.
    if M.is_host and not is_defined(M.local_vehicle) then
        local offered_at = M.offers[peer]
        if offered_at == nil or (M.elapsed - offered_at) > 3.0 then
            return
        end
        local offered_state = P.decode_control(data)
        if not offered_state then
            return
        end
        M.offer_control[peer] = {
            at = M.elapsed,
            share_on = offered_state.share_on,
            controller = offered_state.controller,
            first = offered_state.order[1],
        }
        return
    end

    -- A follower accepts the authority's control state. A guest on foot still
    -- needs the host's state for the entry hint.
    local source = M.leader_peer
    if source == nil and not M.is_host then
        source = 0
    end
    if source == nil or peer ~= source then
        return
    end

    local state = P.decode_control(data)
    if not state then
        return
    end

    local same_revision = state.rev == M.leader_control_rev
    local newer_revision = P.rev_newer(state.rev, M.leader_control_rev)
    if not same_revision and not newer_revision then
        return
    end

    -- The authority repeats the same control state as a heartbeat. Refresh the
    -- freshness timer without treating the packet as a new state.
    if same_revision and data == M.leader_control_payload then
        M.leader_control_at = M.elapsed
        return
    end

    local first_state = false
    local state_changed = false
    if DEBUG then
        first_state = M.leader_control_rev < 0
        state_changed = M.leader_share_on ~= state.share_on
            or M.leader_controller ~= state.controller
            or M.first_peer ~= state.order[1]
    end

    M.leader_control_rev = state.rev
    M.leader_control_at = M.elapsed
    M.leader_control_payload = data
    M.leader_share_on = state.share_on
    M.leader_controller = state.controller
    M.leader_order = state.order
    M.first_peer = state.order[1]
    if state.controller ~= nil and state.controller >= 0 then
        M.seat_driver_peer = state.controller
    end

    if DEBUG and (first_state or state_changed) then
        log('authority control: share=' .. tostring(state.share_on)
            .. ' controller=' .. tostring(state.controller)
            .. ' first=' .. tostring(state.order[1])
            .. ' order=' .. table.concat(state.order, ','))
    end

    if not state.share_on and M.sharing then
        send_leave()
    end

    announce(state.controller)
end

local function receive()
    for _ = 1, 64 do
        local event = call(NightCoopSdk.PollEvent, ID)
        if event == nil or not is_defined(event) then
            break
        end

        local kind = tonumber(event.kind)
        if kind == 2 then
            local peer = tonumber(event.peer)
            local channel = tonumber(event.a)
            local data = event.data
            if peer and peer ~= M.local_peer and type(data) == 'string' and data ~= '' then
                if peer_has_mod(peer) then
                    if channel == P.CH_INPUT then
                        protect('handle input', function()
                            handle_input(peer, data)
                        end)
                    elseif channel == P.CH_CONTROL then
                        protect('handle control', function()
                            handle_control(peer, data)
                        end)
                    elseif channel == P.CH_SHARE and M.is_host then
                        local offer = P.decode_offer(data)
                        if offer == true then
                            if DEBUG and M.offers[peer] == nil then
                                log('peer ' .. tostring(peer) .. ' offers its driver seat')
                            end
                            M.offers[peer] = M.elapsed
                        elseif offer == false then
                            if DEBUG and M.offers[peer] ~= nil then
                                log('peer ' .. tostring(peer) .. ' withdrew its driver seat offer')
                            end
                            M.offers[peer] = nil
                            M.offer_control[peer] = nil
                        end
                    end
                end
            end
        end
    end
end

local function broadcast_control(share_on, controller, order, force)
    local state = P.encode_control(M.control_rev, share_on, controller, order)
    local changed = state ~= M.last_control

    if changed then
        M.control_rev = (M.control_rev + 1) % 1000000
        state = P.encode_control(M.control_rev, share_on, controller, order)
    end

    if not force and not changed and M.elapsed < M.next_control then
        return
    end

    M.next_control = M.elapsed + (1.0 / (C.values.control_hz or 2.0))

    if send(-2, P.CH_CONTROL, state, true) >= 0 then
        M.last_control = state
    end
end

local function prune_order()
    M.entry_ms[M.local_peer] = M.seat_entered_at or shared_time_ms()
    if not Prio.contains(M.order, M.local_peer) then
        Prio.add(M.order, M.local_peer)
    end
    Prio.sort_by_entry(M.order, M.entry_ms)

    local index = #M.order
    while index >= 1 do
        local peer = M.order[index]
        if peer ~= M.local_peer then
            local listed = peer == 0
            if not listed then
                for _, candidate in ipairs(M.peers) do
                    if candidate == peer then
                        listed = true
                        break
                    end
                end
            end

            if not listed or not peer_in_world(peer) or not peer_in_local_vehicle(peer) then
                table.remove(M.order, index)
                M.entry_ms[peer] = nil
                M.inputs[peer] = nil
                M.last_input_sequence[peer] = nil
            end
        end

        index = index - 1
    end

    Prio.sort_by_entry(M.order, M.entry_ms)
    M.first_peer = M.order[1]
end

local function authority_tick()
    local vehicle = M.local_vehicle
    local seat = M.local_seat

    local at_wheel = is_defined(vehicle)
        and is_supported_vehicle(vehicle)
        and seat ~= nil
        and string.find(seat, DRIVER_SEAT, 1, true) ~= nil

    local hook_ok = plugin_call('IDWY_IsHookInstalled') == true
    local automated = vehicle_is_automated(vehicle)
    local share_on = at_wheel
        and not automated
        and hook_ok
        and C.values.share_driver_seat
        and M.registered
        and M.session
        and M.local_is_authority

    if M.is_host then
        if M.local_ownership == 1 then
            publish_share_state(share_on)
        else
            publish_share_state(false)
        end
    elseif M.local_peer > 0 then
        if M.local_ownership == 1 then
            update_offer(share_on)
        else
            update_offer(false)
        end
    end

    if DEBUG and share_on and M.local_ownership ~= nil and M.local_ownership ~= 1 then
        log_once('authority-remote-vehicle',
                 'authority is driving a partner vehicle; the first entrant keeps priority')
    end

    if not share_on then
        M.controller = nil
        M.seat_driver_peer = nil
        M.first_hold_until = 0
        plugin_call('IDWY_SetRemoteInput', 0, 0, 0, false)
        M.inputs = {}
        M.entry_ms[M.local_peer] = M.seat_entered_at or shared_time_ms()
        M.order = { M.local_peer or 0 }
        M.first_peer = M.order[1]
        M.authority_vehicle_hash = 0
        broadcast_control(false, -1, { M.local_peer or 0 }, false)
        announce(nil)
        return
    end

    if M.authority_vehicle_hash ~= M.local_vehicle_hash then
        M.authority_vehicle_hash = M.local_vehicle_hash
        M.entry_ms = {}
        M.entry_ms[M.local_peer] = M.seat_entered_at or shared_time_ms()
        M.order = { M.local_peer or 0 }
        M.first_peer = M.order[1]
        M.inputs = {}
        M.last_input_sequence = {}
        M.controller = nil
        M.seat_driver_peer = nil
        M.first_hold_until = 0
        if DEBUG then
            log('authority vehicle changed; driver order reset')
        end
    end

    local previous_first = M.first_peer
    M.entry_ms[M.local_peer] = M.seat_entered_at or shared_time_ms()
    if not Prio.contains(M.order, M.local_peer) then
        Prio.add(M.order, M.local_peer)
    end
    Prio.sort_by_entry(M.order, M.entry_ms)
    prune_order()

    local first_peer = M.first_peer or M.order[1] or M.local_peer
    if first_peer ~= previous_first then
        M.first_hold_until = 0
    end

    local raw = read_plugin_input()

    local inputs = {}
    for peer, input in pairs(M.inputs) do
        inputs[peer] = input
    end
    inputs[M.local_peer] = {
        throttle = raw.throttle,
        brake = raw.brake,
        steer = raw.steer,
        at = M.elapsed,
    }

    local first_input = inputs[first_peer]
    local first_age = -1
    if first_input ~= nil then
        first_age = M.elapsed - first_input.at
    end
    local first_active = first_input ~= nil
        and first_age <= (C.values.input_timeout or 0.35)
        and Prio.has_input(first_input.throttle, first_input.brake, first_input.steer,
                           C.values.input_deadzone)

    if first_active then
        M.first_hold_until = M.elapsed + (C.values.first_idle_grace or 0.20)
    end

    M.controller = Prio.select_priority(M.order, inputs, M.elapsed, C.values, M.first_hold_until)
    if M.controller ~= nil then
        M.seat_driver_peer = M.controller
    end

    if M.controller and M.controller ~= M.local_peer then
        local input = M.inputs[M.controller]
        if input == nil then
            M.controller = nil
        else
            plugin_call('IDWY_SetRemoteInput', input.throttle, input.brake, input.steer, true)
            if DEBUG then
                log_once('remote-apply', 'authority is applying remote input')
            end
        end
    else
        plugin_call('IDWY_SetRemoteInput', 0, 0, 0, false)
    end

    if DEBUG and M.elapsed >= M.next_authority_debug then
        M.next_authority_debug = M.elapsed + 1.0
        local input_age = tonumber(plugin_call('IDWY_GetInputAgeMs')) or -1
        local hook_count = tonumber(plugin_call('IDWY_GetHookCount')) or -1
        local apply_count = tonumber(plugin_call('IDWY_GetApplyCount')) or -1
        log('authority gate: role=authority'
            .. ' own=' .. tostring(M.local_ownership)
            .. ' leader=' .. tostring(M.leader_peer)
            .. ' first=' .. tostring(M.first_peer)
            .. ' share=on valid=' .. tostring(raw.valid)
            .. ' input_age_ms=' .. tostring(input_age)
            .. ' first_age=' .. string.format('%.2f', first_age)
            .. ' active=' .. tostring(first_active)
            .. ' raw=' .. string.format('%.2f/%.2f/%.2f', raw.throttle, raw.brake, raw.steer)
            .. ' claim=' .. tostring(M.lead_armed)
            .. ' controller=' .. tostring(M.controller or -1)
            .. ' order=' .. table.concat(M.order, ',')
            .. ' remote=' .. tostring(M.controller ~= nil and M.controller ~= M.local_peer)
            .. ' hook=' .. tostring(hook_count)
            .. ' apply=' .. tostring(apply_count))
    end

    broadcast_control(share_on, M.controller or -1, M.order, false)
    announce(M.controller)
end

local function follower_tick()
    local vehicle = M.local_vehicle
    local seat = M.local_seat

    if not is_defined(vehicle) then
        if M.sharing then
            send_leave()
        end
        return
    end

    local at_wheel = is_supported_vehicle(vehicle)
        and seat ~= nil
        and string.find(seat, DRIVER_SEAT, 1, true) ~= nil

    local hook_ok = plugin_call('IDWY_IsHookInstalled') == true
    local raw = read_plugin_input()
    local leader_peer = M.leader_peer
    local leader_state_fresh = M.leader_control_at >= 0
        and (M.elapsed - M.leader_control_at) <= 3.0

    local leader_ref_match = false
    if is_defined(vehicle) and leader_peer ~= nil then
        local vehicle_id = entity_id_of(vehicle)
        local leader_vehicle = entity_of_ref(partner_vehicle_ref(leader_peer))
        leader_ref_match = vehicle_id ~= nil
            and leader_vehicle ~= nil
            and same_entity(leader_vehicle, vehicle_id)
    end

    local in_shared = at_wheel
        and hook_ok
        and leader_peer ~= nil
        and leader_peer ~= M.local_peer
        and leader_state_fresh
        and M.leader_share_on
        and M.registered
        and M.session
        and leader_ref_match

    if DEBUG and at_wheel and M.elapsed >= M.next_follower_debug then
        M.next_follower_debug = M.elapsed + 1.0
        local leader_age = -1
        if M.leader_control_at >= 0 then
            leader_age = M.elapsed - M.leader_control_at
        end
        local input_age = tonumber(plugin_call('IDWY_GetInputAgeMs')) or -1
        local hook_count = tonumber(plugin_call('IDWY_GetHookCount')) or -1
        local apply_count = tonumber(plugin_call('IDWY_GetApplyCount')) or -1
        log('follower gate: role=follower'
            .. ' at_wheel=' .. tostring(at_wheel)
            .. ' own=' .. tostring(M.local_ownership)
            .. ' leader=' .. tostring(leader_peer)
            .. ' first=' .. tostring(M.first_peer)
            .. ' age=' .. string.format('%.2f', leader_age)
            .. ' fresh=' .. tostring(leader_state_fresh)
            .. ' share=' .. tostring(M.leader_share_on)
            .. ' ref=' .. tostring(leader_ref_match)
            .. ' reg=' .. tostring(M.registered)
            .. ' sess=' .. tostring(M.session)
            .. ' in_shared=' .. tostring(in_shared)
            .. ' valid=' .. tostring(raw.valid)
            .. ' raw=' .. string.format('%.2f/%.2f/%.2f', raw.throttle, raw.brake, raw.steer)
            .. ' claim=' .. tostring(M.lead_armed)
            .. ' input_age_ms=' .. tostring(input_age)
            .. ' hook=' .. tostring(hook_count)
            .. ' apply=' .. tostring(apply_count)
            .. ' seat=' .. tostring(seat)
            .. ' veh=0x' .. string.format('%08x', M.local_vehicle_hash))
    end

    if not in_shared then
        if M.sharing then
            send_leave()
        end
        plugin_call('IDWY_SetRemoteInput', 0, 0, 0, false)
        return
    end

    if not M.sharing then
        send_enter()
    end

    if M.elapsed < M.next_follower_send then
        return
    end

    M.next_follower_send = M.elapsed + (1.0 / (C.values.send_hz or 30))

    if not raw.valid then
        return
    end

    M.follower_sequence = (M.follower_sequence + 1) % 256
    local payload = P.encode_input(M.follower_sequence, raw.throttle, raw.brake, raw.steer)
    local result = send(leader_peer, P.CH_INPUT, payload, false)
    if result < 0 then
        if DEBUG then
            log_once('input-send-failed-' .. tostring(leader_peer), 'follower input send failed')
        end
    elseif DEBUG then
        log_once('follower-input-sent', 'follower is sending shared driver input')
    end
end

local function on_mount(puppet, event)
    if not is_local_player(puppet) then
        return
    end

    local request = event and event.request
    local info = request and request.lowLevelMountingInfo
    if info == nil then
        return
    end

    local vehicle = Game.FindEntityByID(info.parentId)
    local seat = cname_text(info.slotId and info.slotId.id or nil)
    if is_defined(vehicle) then
        if M.sharing then
            send_leave()
        end
        reset_leader_control()
        M.local_ownership = nil
        M.local_is_authority = false
        M.leader_peer = nil
        M.first_peer = nil
        M.seat_driver_peer = nil
        M.seat_entered_at = nil
        M.entry_ms = {}
        M.first_hold_until = 0
        M.next_role = 0
        M.order = { M.local_peer or 0 }
        M.inputs = {}
        M.last_input_sequence = {}
        M.controller = nil
        M.authority_vehicle_hash = 0
        M.last_control = nil
        M.follower_sequence = 0
        M.next_follower_send = 0
        M.last_hud_controller = nil
        if M.is_host then
            publish_share_state(false)
        else
            update_offer(false)
        end

        M.local_vehicle = vehicle
        M.local_vehicle_hash = entity_hash(vehicle:GetEntityID())
        M.local_seat = seat
        note_driver_seat(seat)
        local set_ok = plugin_call('IDWY_SetLocalVehicle', vehicle)
        if DEBUG then
            log('mount vehicle 0x' .. string.format('%08x', M.local_vehicle_hash)
                .. ' seat=' .. tostring(seat)
                .. ' plugin=' .. tostring(set_ok))
        end
    end

    if seat == nil or string.find(seat, DRIVER_SEAT, 1, true) == nil then
        if M.sharing then
            send_leave()
        end
    end
end

local function on_unmount(puppet, event)
    if not is_local_player(puppet) then
        return
    end

    if M.sharing then
        send_leave()
    end
    reset_leader_control()

    M.local_vehicle = nil
    M.local_vehicle_hash = 0
    M.local_seat = nil
    M.local_ownership = nil
    M.local_is_authority = false
    M.leader_peer = nil
    M.first_peer = nil
    M.seat_driver_peer = nil
    M.seat_entered_at = nil
    M.entry_ms = {}
    M.first_hold_until = 0
    M.next_role = 0
    M.order = { M.local_peer or 0 }
    M.inputs = {}
    M.last_input_sequence = {}
    M.controller = nil
    M.authority_vehicle_hash = 0
    M.last_control = nil
    M.last_hud_controller = nil
    if M.is_host then
        publish_share_state(false)
    else
        update_offer(false)
    end
    plugin_call('IDWY_ClearLocalVehicle')
    plugin_call('IDWY_SetRemoteInput', 0, 0, 0, false)
end

registerForEvent('onInit', function()
    if type(Observe) == 'function' then
        Observe('PlayerPuppet', 'OnMountingEvent', function(self, event)
            protect('mount event', function()
                on_mount(self, event)
            end)
        end)
        Observe('PlayerPuppet', 'OnUnmountingEvent', function(self, event)
            protect('unmount event', function()
                on_unmount(self, event)
            end)
        end)
    elseif DEBUG then
        log('CET Observe is unavailable; mount tracking falls back to onUpdate')
    end

    if DEBUG then
        log('v' .. MOD_VERSION .. ' active; waiting for NightCoop SDK')
    end
end)

registerForEvent('onUpdate', function(delta)
    M.elapsed = math.max(
        M.elapsed + math.max(0, tonumber(delta) or 0),
        os.difftime(os.time(), M.wall_start)
    )

    local perf = DEBUG and C.values.perf_log == true
    local frame_start = perf and os.clock() or nil

    if not ensure_registered() then
        return
    end

    if not protect('session', update_session) or not M.session then
        return
    end

    local started = perf and os.clock() or nil
    protect('local vehicle', refresh_local_vehicle)
    if started ~= nil then
        M.perf_vehicle = M.perf_vehicle + (os.clock() - started) * 1000
    end

    started = perf and os.clock() or nil
    protect('role', refresh_role)
    if started ~= nil then
        M.perf_role = M.perf_role + (os.clock() - started) * 1000
    end

    if M.elapsed >= M.next_poll then
        local interval = 0.02
        if not M.local_is_authority and not is_defined(M.local_vehicle) then
            interval = 0.10
        end
        M.next_poll = M.elapsed + interval

        started = perf and os.clock() or nil
        protect('receive', receive)
        if started ~= nil then
            M.perf_receive = M.perf_receive + (os.clock() - started) * 1000
        end
    end

    started = perf and os.clock() or nil
    if M.local_is_authority then
        protect('authority tick', authority_tick)
    else
        protect('follower tick', follower_tick)
    end
    if started ~= nil then
        M.perf_tick = M.perf_tick + (os.clock() - started) * 1000
    end

    if M.elapsed >= M.next_lead then
        M.next_lead = M.elapsed + 0.05
        protect('shared driver sync', sync_shared_driver_state)
        protect('active driver lead', update_active_driver_lead)
    end

    if M.elapsed >= M.next_hint then
        M.next_hint = M.elapsed + (1.0 / (C.values.hint_hz or 5.0))
        protect('share hint', refresh_share_hint)
    end

    if frame_start ~= nil then
        M.perf_frames = M.perf_frames + 1
        local total = (os.clock() - frame_start) * 1000
        M.perf_total = M.perf_total + total
        if total > M.perf_total_max then
            M.perf_total_max = total
        end
    end

    if perf and M.elapsed >= M.next_perf then
        M.next_perf = M.elapsed + 1.0
        local frames = math.max(1, M.perf_frames)
        log(string.format(
            'perf: frames=%d update=%.2f/%.2f receive=%.2f vehicle=%.2f role=%.2f hint=%.2f/%.2f tick=%.2f',
            frames,
            M.perf_total / frames,
            M.perf_total_max,
            M.perf_receive / frames,
            M.perf_vehicle / frames,
            M.perf_role / frames,
            M.perf_hint / frames,
            M.perf_hint_max,
            M.perf_tick / frames))

        M.perf_frames = 0
        M.perf_total = 0
        M.perf_total_max = 0
        M.perf_receive = 0
        M.perf_vehicle = 0
        M.perf_role = 0
        M.perf_hint = 0
        M.perf_hint_max = 0
        M.perf_hint_calls = 0
        M.perf_tick = 0
    end
end)

registerForEvent('onShutdown', function()
    if M.sharing then
        send_leave()
    end

    publish_share_state(false)
    update_offer(false)
    plugin_call('IDWY_SetSharedDriver', -1, -1)
    plugin_call('IDWY_SetRemoteInput', 0, 0, 0, false)
    plugin_call('IDWY_ClearLocalVehicle')
    if M.lead_armed or M.claim_wait_state == false or M.claim_wait_changed then
        plugin_call('IDWY_SetClaimWait', true)
    end

    if M.registered and NightCoopSdk ~= nil then
        call(NightCoopSdk.UnregisterMod, ID)
    end

    M.registered = false
    M.session = false
    M.sharing = false
    M.offers = {}
    M.offer_control = {}
end)

return M
