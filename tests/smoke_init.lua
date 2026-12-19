-- Mocked CET smoke test for NightCoopIDriveWithYou init.lua.
-- Run with: lua smoke_init.lua <scenario>

local REPO = arg[0]:gsub('[^/\\]+$', '') .. '..'
local SCENARIO = arg[1]
local EXPECT_DEBUG = arg[2] == 'debug_on'
local MOD_ROOT = os.getenv('IDWY_MOD_ROOT') or (REPO .. '/src/cet/NightCoopIDriveWithYou')
local OUTPUT = {}
local MESSAGES = {}
local EVENTS = {}
local INPUTS = {}
local QUEUE = {}
local SENT = {}
local REMOTE = {}
local MOUNTS = {}
local STATE_WRITES = {}
local CLOCK_CALLS = 0
local AGE_CALLS = 0
local HOOK_COUNT_CALLS = 0
local APPLY_COUNT_CALLS = 0

local function log(...)
    local parts = {}
    for index = 1, select('#', ...) do
        parts[index] = tostring(select(index, ...))
    end
    OUTPUT[#OUTPUT + 1] = table.concat(parts, ' ')
end
print = log

local S = {
    local_peer = 0,
    is_host = true,
    peers = { 1 },
    ownership = 1,
    leader = 0,
    partner_refs = {},
    flags = 24,
    in_world = true,
    has_mod = true,
    host_state = '1',
    shared_ms = 1000,
    bind_key = nil,
    claim_wait = true,
    shared_local = nil,
    shared_driver = nil,
    debug_logging = nil,
    input_valid = true,
    throttle = 0,
    brake = 0,
    steer = 0,
    mounted_vehicle = nil,
    vehicle = nil,
    player_pos = { x = -1.5, y = 0, z = 0 },
    vehicle_pos = { x = 0, y = 0, z = 0 },
    right = { x = 1, y = 0, z = 0 },
}

local function make_vehicle(hash)
    return {
        id = { hash = hash },
        GetEntityID = function(self) return self.id end,
        IsA = function(self, name) return false end,
        IsAutoDriveModeEnabled = function(self) return false end,
        IsPerformingSceneAnimation = function(self) return false end,
        GetSlotIdForMountedObject = function(self, player) return 'seat_front_left' end,
        GetWorldPosition = function(self) return S.vehicle_pos end,
        GetWorldRight = function(self) return S.right end,
    }
end

local player = {
    GetEntityID = function(self) return { hash = 0x999 } end,
    GetMountedVehicle = function(self) return S.mounted_vehicle end,
    GetWorldPosition = function(self) return S.player_pos end,
}

Game = {
    GetPlayer = function() return player end,
    FindEntityByID = function(id)
        if S.vehicle ~= nil and id ~= nil and id.hash == S.vehicle.id.hash then
            return S.vehicle
        end
        return nil
    end,
    IDWY_ForceDriverMountPeer = function(peer)
        MOUNTS[#MOUNTS + 1] = { peer = peer }
        return true
    end,
    IDWY_ForceDriverMount = function()
        MOUNTS[#MOUNTS + 1] = { peer = 0 }
        return true
    end,
}

IsDefined = function(value)
    return value ~= nil
end

GetBind = function(id)
    return S.bind_key or 'Unbound'
end

SharedTimeMs = function()
    return S.shared_ms or 1000
end

NightCoopSdk = {
    Version = function() return 1 end,
    RegisterMod = function() return true end,
    UnregisterMod = function() return true end,
    InSession = function() return true end,
    IsHost = function() return S.is_host end,
    LocalPeer = function() return S.local_peer end,
    Peers = function() return S.peers end,
    PeerInOurWorld = function(peer) return S.in_world end,
    PeerHasMod = function(id, peer) return S.has_mod and 1 or 0 end,
    PartnerFlags = function(peer) return S.flags end,
    PartnerVehicle = function(peer) return S.partner_refs[peer] or 0 end,
    EntityRef = function(entity) return entity.hash end,
    EntityOfRef = function(ref)
        if ref == nil or ref == 0 then
            return nil
        end
        return { hash = ref }
    end,
    EntityIsMine = function(entity)
        assert(type(entity) == 'table' and entity.hash ~= nil,
            'EntityIsMine must receive an EntityID')
        return S.ownership
    end,
    EntityLeader = function(entity)
        assert(type(entity) == 'table' and entity.hash ~= nil,
            'EntityLeader must receive an EntityID')
        return S.leader
    end,
    Send = function(id, to, channel, data, reliable)
        SENT[#SENT + 1] = { to = to, channel = channel, data = data, reliable = reliable }
        return 0
    end,
    SetState = function(id, key, value)
        STATE_WRITES[#STATE_WRITES + 1] = { key = key, value = value }
        return 0
    end,
    GetState = function(id, key) return S.host_state end,
    SharedTimeMs = function() return S.shared_ms or 1000 end,
    ShowMessage = function(id, text)
        MESSAGES[#MESSAGES + 1] = text
        return true
    end,
    PeerName = function(peer) return 'Peer' .. tostring(peer) end,
    PollEvent = function()
        return table.remove(QUEUE, 1)
    end,
    Log = function() end,
}

IDWY_SetLocalVehicle = function(vehicle) return true end
IDWY_ClearLocalVehicle = function() return true end
IDWY_SetRemoteInput = function(throttle, brake, steer, active)
    REMOTE[#REMOTE + 1] = {
        throttle = throttle,
        brake = brake,
        steer = steer,
        active = active,
    }
    return true
end
IDWY_GetLocalThrottle = function() return S.throttle end
IDWY_GetLocalBrake = function() return S.brake end
IDWY_GetLocalSteer = function() return S.steer end
IDWY_GetInputValid = function() return S.input_valid end
IDWY_GetInputAgeMs = function()
    AGE_CALLS = AGE_CALLS + 1
    return 10
end
IDWY_GetHookCount = function()
    HOOK_COUNT_CALLS = HOOK_COUNT_CALLS + 1
    return 100
end
IDWY_GetApplyCount = function()
    APPLY_COUNT_CALLS = APPLY_COUNT_CALLS + 1
    return 10
end
IDWY_SetClaimWait = function(enabled)
    S.claim_wait = enabled == true
    return true
end
IDWY_GetClaimWait = function() return S.claim_wait end
IDWY_SetSharedDriver = function(local_peer, driver_peer)
    S.shared_local = local_peer
    S.shared_driver = driver_peer
    return true
end
IDWY_IsHookInstalled = function() return true end
IDWY_GetVersion = function() return '0.4.4' end
IDWY_SetDebugLogging = function(enabled)
    S.debug_logging = enabled
    return true
end

registerForEvent = function(name, fn)
    EVENTS[name] = fn
end

registerInput = function(id, label, fn)
    INPUTS[id] = fn
end

local function setup(scenario)
    if scenario == 'host_authority' then
        S.local_peer = 0
        S.is_host = true
        S.peers = { 1 }
        S.ownership = 1
        S.leader = 0
        S.vehicle = make_vehicle(0x111)
        S.mounted_vehicle = S.vehicle
        S.partner_refs = { [1] = 0x111 }
    elseif scenario == 'guest_follower_hostcar' then
        S.local_peer = 1
        S.is_host = false
        S.peers = { 0 }
        S.ownership = 0
        S.leader = 0
        S.vehicle = make_vehicle(0x111)
        S.mounted_vehicle = S.vehicle
        S.partner_refs = { [0] = 0x111 }
        QUEUE[#QUEUE + 1] = {
            kind = 2,
            peer = 0,
            a = 2,
            data = 'C1|1|1|0|0,1',
        }
    elseif scenario == 'guest_authority_owncar' then
        S.local_peer = 1
        S.is_host = false
        S.peers = { 0 }
        S.ownership = 1
        S.leader = 1
        S.vehicle = make_vehicle(0x222)
        S.mounted_vehicle = S.vehicle
        S.partner_refs = { [0] = 0x222 }
    elseif scenario == 'host_follower_guestcar' then
        S.local_peer = 0
        S.is_host = true
        S.peers = { 1 }
        S.ownership = 0
        S.leader = 1
        S.vehicle = make_vehicle(0x222)
        S.mounted_vehicle = S.vehicle
        S.partner_refs = { [1] = 0x222 }
        QUEUE[#QUEUE + 1] = {
            kind = 2,
            peer = 1,
            a = 2,
            data = 'C1|1|1|1|1,0',
        }
    elseif scenario == 'host_target_guest_offer' then
        S.local_peer = 0
        S.is_host = true
        S.peers = { 1 }
        S.ownership = nil
        S.leader = nil
        S.vehicle = make_vehicle(0x222)
        S.mounted_vehicle = nil
        S.partner_refs = { [1] = 0x222 }
        S.bind_key = 'V'
        QUEUE[#QUEUE + 1] = {
            kind = 2,
            peer = 1,
            a = 3,
            data = 'O1',
        }
        QUEUE[#QUEUE + 1] = {
            kind = 2,
            peer = 1,
            a = 2,
            data = 'C1|1|1|1|1,0',
        }
    elseif scenario == 'host_target_guest_idle' then
        S.local_peer = 0
        S.is_host = true
        S.peers = { 1 }
        S.ownership = nil
        S.leader = nil
        S.vehicle = make_vehicle(0x222)
        S.mounted_vehicle = nil
        S.partner_refs = { [1] = 0x222 }
        S.bind_key = 'V'
        QUEUE[#QUEUE + 1] = {
            kind = 2,
            peer = 1,
            a = 3,
            data = 'O1',
        }
        QUEUE[#QUEUE + 1] = {
            kind = 2,
            peer = 1,
            a = 2,
            data = 'C1|1|1|-1|1,0',
        }
    elseif scenario == 'guest_target_host' then
        S.local_peer = 1
        S.is_host = false
        S.peers = { 0 }
        S.ownership = nil
        S.leader = nil
        S.vehicle = make_vehicle(0x111)
        S.mounted_vehicle = nil
        S.partner_refs = { [0] = 0x111 }
        QUEUE[#QUEUE + 1] = {
            kind = 2,
            peer = 0,
            a = 2,
            data = 'C1|1|1|0|0,1',
        }
    elseif scenario == 'guest_target_host_idle' then
        S.local_peer = 1
        S.is_host = false
        S.peers = { 0 }
        S.ownership = nil
        S.leader = nil
        S.vehicle = make_vehicle(0x111)
        S.mounted_vehicle = nil
        S.partner_refs = { [0] = 0x111 }
        QUEUE[#QUEUE + 1] = {
            kind = 2,
            peer = 0,
            a = 2,
            data = 'C1|1|1|-1|0,1',
        }
    elseif scenario == 'host_authority_guestcar' then
        S.local_peer = 0
        S.is_host = true
        S.peers = { 1 }
        S.ownership = 0
        S.leader = 0
        S.vehicle = make_vehicle(0x222)
        S.mounted_vehicle = S.vehicle
        S.partner_refs = { [1] = 0x222 }
    elseif scenario == 'guest_target_host_not_first' then
        S.local_peer = 1
        S.is_host = false
        S.peers = { 0 }
        S.ownership = nil
        S.leader = nil
        S.vehicle = make_vehicle(0x111)
        S.mounted_vehicle = nil
        S.partner_refs = { [0] = 0x111 }
        S.bind_key = 'V'
        QUEUE[#QUEUE + 1] = {
            kind = 2,
            peer = 0,
            a = 2,
            data = 'C1|1|1|0|1,0',
        }
    elseif scenario == 'priority_toggle' then
        S.local_peer = 0
        S.is_host = true
        S.peers = { 1 }
        S.ownership = 1
        S.leader = 0
        S.vehicle = make_vehicle(0x111)
        S.mounted_vehicle = S.vehicle
        S.partner_refs = { [1] = 0x111 }
        S.bind_key = 'F'
    elseif scenario == 'guest_active_driver_claim' then
        S.local_peer = 1
        S.is_host = false
        S.peers = { 0 }
        S.ownership = 0
        S.leader = 0
        S.vehicle = make_vehicle(0x111)
        S.mounted_vehicle = S.vehicle
        S.partner_refs = { [0] = 0x111 }
        QUEUE[#QUEUE + 1] = {
            kind = 2,
            peer = 0,
            a = 2,
            data = 'C1|1|1|1|0,1',
        }
    elseif scenario == 'claim_shutdown_restore' then
        S.local_peer = 1
        S.is_host = false
        S.peers = { 0 }
        S.ownership = 0
        S.leader = 0
        S.vehicle = make_vehicle(0x111)
        S.mounted_vehicle = S.vehicle
        S.partner_refs = { [0] = 0x111 }
        QUEUE[#QUEUE + 1] = {
            kind = 2,
            peer = 0,
            a = 2,
            data = 'C1|1|1|1|0,1',
        }
    else
        error('unknown scenario: ' .. tostring(scenario))
    end
end

setup(SCENARIO)

local real_clock = os.clock
os.clock = function()
    CLOCK_CALLS = CLOCK_CALLS + 1
    return real_clock()
end

package.path = MOD_ROOT .. '/?.lua;' .. package.path
local C = require('config')
assert(C.values.debug == nil, 'the unused debug config entry must be removed')
assert(C.values.perf_log == false, 'perf_log must default off')
C.values.perf_log = true
package.loaded['init'] = nil
local M = require('init')

EVENTS.onInit()
EVENTS.onUpdate(0.016)
EVENTS.onUpdate(0.016)

if SCENARIO == 'host_authority' then
    assert(M.local_is_authority == true, 'host owns its car and must be the authority')
    assert(M.first_peer == 0, 'host is the first entrant')
    assert(M.leader_peer == 0, 'host leads its car')
    assert(M.order[1] == 0, 'host order starts at 0')

    S.throttle = 0.0
    QUEUE[#QUEUE + 1] = {
        kind = 2,
        peer = 1,
        a = 1,
        data = 'I1|1|200|0|0',
    }
    EVENTS.onUpdate(0.016)
    assert(M.inputs[1] ~= nil, 'guest input must be accepted')
    assert(M.controller == 1, 'guest controls while the host is idle')
    local last = REMOTE[#REMOTE]
    assert(last ~= nil and last.active == true, 'guest input must be applied remotely')

    S.throttle = 0.8
    EVENTS.onUpdate(0.016)
    assert(M.controller == 0, 'host owner must win when both give input')
    last = REMOTE[#REMOTE]
    assert(last ~= nil and last.active == false, 'owner input must clear remote input')

elseif SCENARIO == 'guest_follower_hostcar' then
    assert(M.local_is_authority == false, 'guest is a follower in the host car')
    assert(M.leader_peer == 0, 'host leads the host car')
    assert(M.first_peer == 0, 'host is the first entrant')
    assert(M.leader_share_on == true, 'host control state must open the gate')
    assert(M.sharing == true, 'follower must report entry')
    local found = false
    for _, message in ipairs(SENT) do
        if message.to == 0 and message.channel == 1 then
            found = true
        end
    end
    assert(found, 'guest must send input to the host')
    assert(M.lead_armed == false, 'a follower that is not the controller must not claim the wheel')
    assert(S.claim_wait == true, 'claim_wait_driver must stay default while the host drives')
    assert(S.shared_local == 1 and S.shared_driver == 0,
        'the guest must report the host as the active shared driver')

elseif SCENARIO == 'guest_authority_owncar' then
    assert(M.local_is_authority == true, 'guest owns its car and leads it')
    assert(M.first_peer == 1, 'guest is the first entrant in its own car')
    local offer = false
    for _, message in ipairs(SENT) do
        if message.to == 0 and message.channel == 3 and message.data == 'O1' then
            offer = true
        end
    end
    assert(offer, 'guest must offer its occupied seat to the host')

    QUEUE[#QUEUE + 1] = {
        kind = 2,
        peer = 0,
        a = 1,
        data = 'I1|1|200|0|0',
    }
    EVENTS.onUpdate(0.016)
    assert(M.inputs[0] ~= nil, 'host input must be accepted on the guest authority')
    assert(M.controller == 0, 'host controls only while the guest owner is idle')
    local last = REMOTE[#REMOTE]
    assert(last ~= nil and last.active == true, 'host input must be applied remotely')

    S.throttle = 0.8
    EVENTS.onUpdate(0.016)
    assert(M.controller == 1, 'guest owner must win when both give input')
    last = REMOTE[#REMOTE]
    assert(last ~= nil and last.active == false, 'owner input must clear remote input')

elseif SCENARIO == 'host_follower_guestcar' then
    assert(M.local_is_authority == false, 'host is a follower in the guest car')
    assert(M.leader_peer == 1, 'guest leads its own car')
    assert(M.first_peer == 1, 'guest is the first entrant in its own car')
    assert(M.leader_share_on == true, 'guest control state must open the gate')
    assert(M.sharing == true, 'host follower must report entry')
    local found = false
    for _, message in ipairs(SENT) do
        if message.to == 1 and message.channel == 1 then
            found = true
        end
    end
    assert(found, 'host must send input to the guest')

elseif SCENARIO == 'host_target_guest_offer' then
    assert(M.offers[1] ~= nil, 'host must store the guest offer')
    assert(M.local_is_authority == false, 'host on foot has no vehicle authority')
    assert(M.hint_bind == 'V', 'the hint must follow the CET bind')
    assert(MESSAGES[#MESSAGES]:find('Press V:', 1, true) ~= nil, 'the hint must use the bound key')
    local callback = INPUTS['idwy_share_driver_seat']
    assert(type(callback) == 'function', 'share input must be registered')
    callback(true)
    assert(#MOUNTS == 1, 'share input must call the direct mount')
    assert(MOUNTS[1].peer == 1, 'host must target the offering guest')

elseif SCENARIO == 'host_target_guest_idle' then
    assert(M.offers[1] ~= nil, 'host must store the guest offer')
    assert(M.offer_control[1] ~= nil, 'host must read the guest control state')
    assert(M.offer_control[1].controller == -1, 'the guest is idle')
    assert(M.hint_bind == nil, 'an idle partner must not show the hint')
    for _, text in ipairs(MESSAGES) do
        assert(text:find('Press', 1, true) == nil and text:find('Bind', 1, true) == nil,
            'an idle partner must not show the seat hint')
    end
    local callback = INPUTS['idwy_share_driver_seat']
    assert(type(callback) == 'function', 'share input must be registered')
    callback(true)
    assert(#MOUNTS == 1, 'the direct mount must still work while the partner is parked')
    assert(MOUNTS[1].peer == 1, 'host must target the parked guest')

elseif SCENARIO == 'guest_target_host' then
    assert(M.leader_share_on == true, 'guest must accept the host control state on foot')
    assert(M.hint_bind == 'unbound', 'an unbound input must show the bind prompt')
    assert(MESSAGES[#MESSAGES]:find('Bind', 1, true) ~= nil, 'the hint must ask for a bind')
    local callback = INPUTS['idwy_share_driver_seat']
    assert(type(callback) == 'function', 'share input must be registered')
    callback(true)
    assert(#MOUNTS == 1, 'share input must call the direct mount')
    assert(MOUNTS[1].peer == 0, 'guest must target the host')

elseif SCENARIO == 'guest_target_host_idle' then
    assert(M.leader_share_on == true, 'guest must accept the host control state')
    assert(M.leader_controller == -1, 'the host is idle')
    assert(M.hint_bind == nil, 'an idle partner must not show the hint')
    for _, text in ipairs(MESSAGES) do
        assert(text:find('Press', 1, true) == nil and text:find('Bind', 1, true) == nil,
            'an idle partner must not show the seat hint')
    end
    local callback = INPUTS['idwy_share_driver_seat']
    assert(type(callback) == 'function', 'share input must be registered')
    callback(true)
    assert(#MOUNTS == 1, 'the direct mount must still work while the host is parked')
    assert(MOUNTS[1].peer == 0, 'guest must target the parked host')

elseif SCENARIO == 'guest_target_host_not_first' then
    assert(M.leader_share_on == true, 'guest must accept the host control state')
    assert(M.leader_controller == 0, 'the host is the active controller')
    assert(M.leader_order[1] == 1, 'the guest is first in the order')
    assert(M.hint_bind == nil, 'a partner who is not first must not show the hint')
    for _, text in ipairs(MESSAGES) do
        assert(text:find('Press', 1, true) == nil and text:find('Bind', 1, true) == nil,
            'a partner who is not first must not show the seat hint')
    end
    local callback = INPUTS['idwy_share_driver_seat']
    assert(type(callback) == 'function', 'share input must be registered')
    callback(true)
    assert(#MOUNTS == 1, 'the direct mount must not depend on the hint gate')
    assert(MOUNTS[1].peer == 0, 'guest must still target the host')

elseif SCENARIO == 'priority_toggle' then
    local priority_callback = INPUTS['idwy_priority_notice_toggle']
    assert(type(priority_callback) == 'function', 'priority toggle must be registered')
    assert(INPUTS['idwy_claim_wait_toggle'] == nil, 'the old manual claim toggle must be gone')
    assert(M.priority_notifications_enabled == true, 'priority notifications start on')
    assert(S.claim_wait == true, 'claim_wait starts on')

    priority_callback(true)
    assert(M.priority_notifications_enabled == false, 'priority toggle must turn notifications off')
    assert(MESSAGES[#MESSAGES] == 'Priority notifications: OFF', 'toggle must show OFF')
    local before = #MESSAGES

    QUEUE[#QUEUE + 1] = {
        kind = 2,
        peer = 1,
        a = 1,
        data = 'I1|1|200|0|0',
    }
    EVENTS.onUpdate(0.016)
    assert(M.controller == 1, 'guest input must still select the controller')
    assert(#MESSAGES == before, 'priority messages must be suppressed while off')

    priority_callback(true)
    assert(M.priority_notifications_enabled == true, 'priority toggle must turn notifications on')
    assert(MESSAGES[#MESSAGES] == 'Priority notifications: ON', 'toggle must show ON')
    assert(M.last_hud_controller == nil, 're-enabling must force a fresh announcement')
    EVENTS.onUpdate(0.016)
    assert(MESSAGES[#MESSAGES] == 'Peer1 has driving priority',
        're-enabling must announce the current controller')

elseif SCENARIO == 'guest_active_driver_claim' then
    for _ = 1, 12 do
        EVENTS.onUpdate(0.05)
    end
    assert(M.sharing == true, 'guest follower must report entry to the host')
    assert(S.shared_local == 1 and S.shared_driver == 1,
        'the guest must report itself as the active shared driver')
    assert(M.lead_armed == true, 'the active guest driver must arm the NightCoop wheel claim')
    assert(S.claim_wait == false, 'claim_wait_driver must be cleared while the guest drives')
    assert(M.claim_wait_state == false, 'claim state must be tracked')

    S.leader = 1
    for _ = 1, 6 do
        EVENTS.onUpdate(0.05)
    end
    assert(M.local_is_authority == true, 'the guest must become the authority after the claim')
    assert(M.leader_peer == 1, 'the guest must lead its claimed vehicle')
    assert(M.lead_armed == true, 'the leader must keep the claim while the local driver is active')
    assert(S.claim_wait == false, 'claim_wait_driver must remain clear while the guest leads')

    S.throttle = 0.0
    QUEUE[#QUEUE + 1] = {
        kind = 2,
        peer = 0,
        a = 2,
        data = 'E2|500',
    }
    QUEUE[#QUEUE + 1] = {
        kind = 2,
        peer = 0,
        a = 1,
        data = 'I1|1|200|0|0',
    }
    for _ = 1, 4 do
        EVENTS.onUpdate(0.05)
    end
    assert(M.controller == 0, 'the first entrant host must take control when active')
    assert(M.lead_armed == false, 'the guest must release the claim when the host takes control')
    assert(S.claim_wait == true, 'claim_wait_driver must be restored when the guest stops driving')
    assert(S.shared_local == 1 and S.shared_driver == 0,
        'the guest must publish the host as the handover target when control moves')

elseif SCENARIO == 'claim_shutdown_restore' then
    for _ = 1, 12 do
        EVENTS.onUpdate(0.05)
    end
    assert(M.lead_armed == true, 'the active guest driver must arm the claim')
    assert(S.claim_wait == false, 'claim_wait_driver must be cleared')
    EVENTS.onShutdown()
    assert(S.claim_wait == true, 'shutdown must restore claim_wait_driver')

elseif SCENARIO == 'host_authority_guestcar' then
    assert(M.local_is_authority == true, 'host leads the guest car in this case')

    QUEUE[#QUEUE + 1] = {
        kind = 2,
        peer = 1,
        a = 2,
        data = 'E2|500',
    }
    QUEUE[#QUEUE + 1] = {
        kind = 2,
        peer = 1,
        a = 1,
        data = 'I1|1|200|0|0',
    }
    EVENTS.onUpdate(0.016)
    assert(M.first_peer == 1, 'guest entered the seat first')
    assert(M.order[1] == 1, 'guest must be first in the order')
    assert(M.order[2] == 0, 'host authority must be second')
    assert(M.controller == 1, 'guest owner must control while the host is idle')
    local last = REMOTE[#REMOTE]
    assert(last ~= nil and last.active == true, 'guest owner input must be applied remotely')

    S.throttle = 0.8
    EVENTS.onUpdate(0.016)
    assert(M.controller == 1, 'guest owner must still win when the host gives input')
    last = REMOTE[#REMOTE]
    assert(last ~= nil and last.active == true, 'guest owner input must stay applied')
end

assert(next(M.errors) == nil, 'no protected call may fail: ' ..
    tostring(next(M.errors)))
assert(M.logged['sdk-error-EntityIsMine'] == nil, 'EntityIsMine must not fail')
assert(M.logged['sdk-error-EntityLeader'] == nil, 'EntityLeader must not fail')

local diag_calls = AGE_CALLS + HOOK_COUNT_CALLS + APPLY_COUNT_CALLS
if EXPECT_DEBUG then
    local joined = table.concat(OUTPUT, '\n')
    assert(#OUTPUT > 0, 'debug.flag must enable diagnostic output')
    assert(joined:find('[IDWY] v0.4.4 active', 1, true) ~= nil,
        'debug output must include the startup line')
    assert(joined:find('[IDWY] perf:', 1, true) ~= nil,
        'debug.flag with perf_log must log timed sections')
    assert(S.debug_logging == true, 'CET must enable plugin logging when debug.flag is present')
    assert(diag_calls > 0, 'debug.flag must enable diagnostic native counters')
    assert(CLOCK_CALLS > 0, 'debug.flag with perf_log must time sections')
else
    assert(#OUTPUT == 0, 'diagnostics must be silent by default: ' ..
        table.concat(OUTPUT, '\n'))
    assert(S.debug_logging == nil, 'plugin logging must stay off by default')
    assert(diag_calls == 0, 'diagnostic natives must not be queried when debug is off')
    assert(CLOCK_CALLS == 0, 'perf timing must not run when debug is off')
end

io.stdout:write('smoke ' .. SCENARIO .. (EXPECT_DEBUG and ' (debug)' or '') .. ': ok\n')
