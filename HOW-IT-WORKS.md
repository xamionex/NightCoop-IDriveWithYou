## Two separate problems

Sharing an occupied driver seat has two parts:

1. Mounting a second player into a seat that a partner already occupies.
2. Getting that player's driving input into the vehicle simulation, with a seat-entry priority order.

0.3.4 keeps those separate. Seat entry uses a CET input that calls a game-thread direct mount. The control path uses a RED4ext native plugin plus NightCoop SDK messages.

## Seat entry

The driver-door "Get in" choice is hidden by the vanilla prerequisite
`IsNpcPlayingMountingAnimationPrereq.IsFulfilled`. It checks
`VehicleComponent.IsSlotOccupied` and the vehicle's NPC seat list. NightCoop
wraps `VehicleComponent.IsSlotOccupied` so a partner's mirror body counts as
occupied, which is correct for one player per seat but hides the shared seat
from the second player.

0.2.0/0.2.1 tried to add the choice in a redscript wrapper on
`VehicleComponentPS.PushActionsToInteractionComponent`. That method runs on an
interaction worker thread, and NightCoop's SDK functions are game-thread only.
Calling `NightCoopSdk.PartnerFlags` there was refused and crashed the guest.
0.3.0 removes that wrapper entirely.

The vanilla choice is cached per client. If both players see the empty car's
"Get in" prompt before one enters, the second client keeps the already-built
choice and can press F after the first player sits down. A player who arrives
after the seat is occupied may not get the prompt because the game rebuilds the
choice and the occupied-seat prerequisite hides it. Executing the cached choice
is also refused: NightCoop does not let the local player into `seat_front_left`
while the partner's mirror body occupies it.

0.3.4 uses a direction-neutral CET input:

- Input id `idwy_share_driver_seat`, label "Share the driver seat". The hint reads the key currently bound through CET `GetBind(id)`, so binding V shows “Press V”. CET has no default-binding API; an unbound input shows a bind prompt and recommends F.
- It is registered at root level with `registerInput`, not `registerHotkey`, so
  it appears in CET Bindings -> Inputs and F is not swallowed by the game's own
  F binding.
- The local player must be on foot, on the driver's side of the partner
  vehicle, within 3.5 m. Bikes skip the side check.
- The partner must be in our world, have this mod, and be at the wheel of a
  supported, non-automated vehicle.
- The hint waits until that partner is also the first entrant in the shared
  driver seat and the active controller. A partner who is sitting still does
  not show the hint. The direct mount itself stays armed while the partner is
  at the wheel and sharing or offering the seat, so the player on foot can
  still press the bound key and enter while the partner is parked.
- Guest entering the host's car: the host publishes `share_driver_seat` in
  NightCoop shared state while it owns and drives its own car. The guest's
  target is peer 0.
- Host entering the guest's car: the guest sends an `O1` seat offer on channel
  3 while it owns and drives its own car. The host stores the offer for 3
  seconds and targets the offering guest.
- Both call `Game.IDWY_ForceDriverMountPeer(peer)`. The redscript helper checks
  the session, the peer's world, that the seat is not ours, the host shared
  state for peer 0, `PartnerVehicle(peer)`, `EntityOfRef`, and
  `EntityIsMine(vehicle) != 1`, then calls `MountingFacility.Mount` with an
  instant `seat_front_left` request.

The input path makes no NightCoop SDK calls on a worker thread and creates no
interaction action. The direct-mount helper is game-thread only.

The CET addon does not override `VehicleComponent::IsSlotOccupied` and does not
inject interaction choices.

## Control path

The RED4ext plugin detours `vehicle::BaseObject::UpdateVehicleCameraInput`
through RED4ext's address hash `501486464`. The game calls this function after
computing the local driving inputs and before the vehicle consumes them.

Game 2.5 input fields inside `vehicle::BaseObject`:

| Offset | Meaning | Range |
| --- | --- | --- |
| `+0x264` | throttle / acceleration | 0..1 |
| `+0x268` | brake / deceleration | 0..1 |
| `+0x270` | forward axis | -1..1 |
| `+0x278` | steering | -1..1 |

The plugin stores the raw values for the local player's vehicle. If remote input
is active, it writes the remote throttle, brake, forward axis and steering after
calling the original function. It only writes to the vehicle pointer supplied by
the local CET addon.

NightCoop's current vehicle leader is the simulation authority:

- `EntityLeader(entity)` returns the peer whose machine runs the vehicle's AI or
  physics, or `-1` when NightCoop does not sync it.
- `EntityIsMine(entity)` is ownership: `1` ours, `0` a partner's, `-7` a local
  entity NightCoop does not sync. It takes an `EntityID`, not a vehicle object.

Each client runs one of two ticks, refreshed at 10 Hz:

- Authority tick: runs when `EntityLeader` is the local peer, with ownership as
  the fallback. The authority reads its own input, receives follower input
  packets, selects the controller, and applies either its local input or
  `IDWY_SetRemoteInput`.
- Follower tick: runs when `EntityLeader` is a partner. The follower sends
  `ENTER` and `INPUT` packets to the leader and accepts the leader's control
  state.

The leader broadcasts `C1` control state to everyone on change and at
`control_hz`. Followers accept only the leader's state and only a newer
revision.

## Priority

Seat-entry order in the shared driver seat decides priority, not vehicle
ownership:

- The first player to enter the shared driver seat is first.
- The next entrant is next, then the following entrants.
- Vehicle ownership does not add priority.

The authority maintains:

- `entry_ms[peer]`: the shared-time seat entry stamp for each occupant.
- `order`: `{ first, second, ... }`, sorted oldest entry first.
- `inputs[peer]`: the latest input packet from each remote player.
- `controller`: the first entrant, the authority, another occupant, or none.

Selection rules:

1. First-entrant input above `input_deadzone` sets the controller to the first
   entrant for at least `first_idle_grace` seconds after the last input.
2. When the first entrant is idle, the authority's local input is next, then
   the other occupants by seat-entry order, each with a fresh packet and input
   above the deadzone.
3. If an active player stops giving input, the next active player in order can
   drive.
4. No active input means no remote input is applied.

The authority's own input is inserted into the same `inputs` map as the remote
packets. If the first entrant is remote, its packets get priority and the
authority's local input comes after. The order is carried in the control state,
so a lead change does not lose it.

## Networking

The addon registers with NightCoop as:

- id: `eulaliaworks.idrivewithyou`
- flags: `NeededByAll | UsesChannels | UsesSharedState`
- protocol: `4`

Shared state:

- `share_driver_seat`: `1` while the host owns and drives its own car and the
  seat is ready, `0` otherwise. Kept by the host, read by the guest's redscript
  mount helper.

Channels:

- `1`: follower input packets, unreliable, follower to leader.
- `2`: control state, reliable, authority to everyone; enter and leave notices,
  follower to authority.
- `3`: seat offer, reliable, guest to host. `O1` offers the guest's occupied
  driver seat, `O0` withdraws it. The host stores a fresh offer for 3 seconds.

Input packet:

```
I1|sequence|throttle|brake|steer
```

Throttle and brake are quantized to 0..255. Steering is quantized to -127..127.
The decoder validates the prefix, sequence, ranges and length. The authority
drops stale sequences.

Control state:

```
C1|revision|share_on|controller|peer,peer,...
```

The authority sends on change and at `control_hz`. Followers accept only a
newer revision. The order starts with the first entrant. Entry notices are
`E2|<shared_ms>` and `L1`; the shared-time stamp orders the seat entry. The
authority validates the sender's current vehicle through
`PartnerVehicle(peer)` before adding or removing it from the order. Input
packets also validate the sender's vehicle, so a lost entry notice does not
silently grant control.

## Client state

Each client caches the local mounted vehicle and seat from
`PlayerPuppet.OnMountingEvent` and `OnUnmountingEvent`, with an `onUpdate`
fallback through `GetMountedVehicle` and `GetSlotIdForMountedObject`. The cached
vehicle pointer is passed to the plugin with `IDWY_SetLocalVehicle`.

Every 100 ms the addon refreshes:

- `local_ownership` from `EntityIsMine(vehicle:GetEntityID())`.
- `leader_peer` from `EntityLeader(vehicle:GetEntityID())`.
- `seat_entered_at`: the shared-time stamp when the local player entered the
  shared driver seat.
- `entry_ms`: the shared-time stamp for each local/follower seat entry.
- `local_is_authority`: whether the local peer is NightCoop's leader.

On session end, vehicle change, unmount or a role change, the addon releases
remote input, clears the plugin vehicle pointer, resets the control revision and
withdraws the host shared state or guest offer.

## Authority, ownership and the host

NightCoop gives a shared vehicle to its leader's machine. The leader is the
player NightCoop reports through `EntityLeader`, normally the player at the
wheel. In the host's car the host leads while the host drives. In the guest's
car the guest leads while the guest drives. If NightCoop hands the lead to the
other machine (a claim when the owner gets up), the addon follows the new
leader.

Ownership is separate from leadership and priority. `EntityIsMine` decides
the vehicle's home player; it no longer decides who drives first. Seat entry
does. The host is first in the host's car only if the host entered the shared
driver seat first; the guest is first in the guest's car only if the guest
entered first.

The cost is latency. A follower's input takes one network hop before it reaches
the leader's simulation, and the result takes another hop back through
NightCoop's vehicle stream.

0.4.2 makes the active driver the simulation leader automatically. When the
local follower is the selected shared-seat controller, the addon clears
NightCoop's `claim_wait_driver` data flag at RVA `0x1d20954` in the
NightCoop 0.2.3 DLL, after checking the instruction that reads it. When NightCoop accepts the claim, `EntityLeader` flips,
the existing authority/follower ticks follow, and the active driver's game
simulates the car locally: steering, collision and vehicle audio are local, and
the other client follows a mirror.

Local 0.4.2 testing showed the guest taking the wheel but the host refusing it:
`peer 1 took the wheel of the mirror, but our player drives — refused`. 0.4.3
adds a runtime handover bridge in the RED4ext plugin. CET publishes the active
shared driver through `IDWY_SetSharedDriver(local, driver)`. The plugin validates
the NightCoop 0.2.3 instruction bytes, then hooks two paths:

- `0x6ddc6e` (the handover refusal branch) routes a matching partner handover
  to NightCoop's normal allow path at `0x6ddcb7`, so the host
  accepts the partner as the local driver.
- `0x6a4f80` (the mirror take-wheel entry) returns early while the local player
  is not the active shared driver, preventing the old owner from retaking the
  wheel after NightCoop's handover pause.

The target is symmetric: when the host gives input, the guest publishes the
host as the active driver, the host mirror retake is released, the guest hook
accepts the host handover, and the host becomes the local authority again. The
hooks are only active for our shared driver seat; a NightCoop build whose bytes
do not match disables the bridge and logs it once when diagnostics are enabled,
keeping the old remote-input path. No NightCoop DLL file is replaced.

## Diagnostics

Diagnostics are silent by default. With no `debug.flag`, the CET addon prints no
`[IDWY]` console lines, the RED4ext plugin writes no log lines and the redscript
helper emits no `[IDWY][reds]` lines. Hot-path diagnostic work is skipped as
well: no frame timing, no per-second gate counter queries and no error string
formatting for protected calls.

Create an empty `debug.flag` next to `init.lua` and restart or reload the mod to
opt in. The addon also checks the working directory as a fallback. Once the
plugin resolves, CET calls `IDWY_SetDebugLogging(true)` so the same flag enables
the plugin log. Plugin log levels are gated before formatting or dispatch.

`perf_log` in `config.lua` defaults to `false`. Section timings and the
per-second `perf:` line only run when both `debug.flag` and `perf_log = true`
are present. The flag is read at `init.lua` load time.

## Equipment-EX bridge compatibility

The mod does not change `NightCoop.dll`. The Equipment-EX bridge's patched DLL,
`.ewex` section, pose CRC correction and scripts are untouched.

If live testing shows that NightCoop refuses the duplicate seat even with the
direct mount, the fallback is a minimal native patch with a combined recipe.
That recipe must accept both:

- stock NightCoop 0.2.3 DLL: `278F6BD3969E8D11FC5C784628F94D6E20813D7FB9A49D286EBF5271BF0F4871`
- Equipment-EX bridge DLL: `E4103110627B23F1226F60819E812D5C78205E4B96B322E6350B974653CDFA24`

The combined output must preserve the bridge changes and prove that the new
patch ranges do not overlap the outfit, selector, CRC or PE header edits. That
work is not in this spike.

## Safety boundaries

- Remote input is only applied to the vehicle pointer supplied by the local CET
  addon.
- The authority only applies a remote player's input if `PartnerVehicle(peer)`
  matches the authority's current vehicle and the peer has the mod.
- The host only publishes `share_driver_seat` while it owns and drives its own
  car. A guest only offers a seat while it owns and drives its own car.
- Values are clamped in Lua and again in the plugin.
- Input packet size and ranges are validated.
- The plugin does not touch `NightCoop.dll`.
- The plugin does not write to other vehicles.
- Session end, unmount, role change and plugin unload clear remote input and the
  seat advertisement.
