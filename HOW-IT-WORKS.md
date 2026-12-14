## Two separate problems

Sharing an occupied driver seat has two parts:

1. Mounting a second player into a seat that a partner already occupies.
2. Getting that player's driving input into the vehicle simulation, with an owner-first priority order.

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

The vehicle's owner is first, not always the host:

- Host's car: the host is the owner and has priority.
- Guest's car: the guest is the owner and has priority.

The authority maintains:

- `order`: `{ owner, authority, follower, ... }`, where the owner is first and
  the rest are appended when they enter the shared seat.
- `inputs[peer]`: the latest input packet from each remote player.
- `controller`: the owner, the authority, another occupant, or none.

Selection rules:

1. Owner input above `input_deadzone` sets the controller to the owner for at
   least `owner_idle_grace` seconds after the last owner input.
2. When the owner is idle, the authority's local input is next, then the other
   occupants by seat-entry order, each with a fresh packet and input above the
   deadzone.
3. If an active player stops giving input, the next active player in order can
   drive.
4. No active input means no remote input is applied.

The authority's own input is inserted into the same `inputs` map as the remote
packets. This keeps owner-first correct even when NightCoop hands leadership to
the other machine: if the owner is remote, its packets get priority and the
authority's local input comes after.

This is intentionally not a lock held by the first player. It matches the rule
that the owner wins while driving, and the next active occupant wins when the
owner is idle.

## Networking

The addon registers with NightCoop as:

- id: `eulaliaworks.idrivewithyou`
- flags: `NeededByAll | UsesChannels | UsesSharedState`
- protocol: `3`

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
newer revision. The order starts with the vehicle owner. Entry notices are `E1`
and `L1`. The authority validates the sender's current vehicle through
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
- `priority_peer`: the local player when it owns the vehicle, otherwise the
  partner seen in the same vehicle.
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

Ownership is separate from leadership. `EntityIsMine` decides who is the
vehicle's home player and therefore who has priority. This is what keeps the
host first in the host's car and the guest first in the guest's car, even if
NightCoop's leader changes.

The cost is latency. A follower's input takes one network hop before it reaches
the leader's simulation, and the result takes another hop back through
NightCoop's vehicle stream.

## Equipment-EX bridge compatibility

The mod does not change `NightCoop.dll`. The Equipment-EX bridge's patched DLL,
`.ewex` section, pose CRC correction and scripts are untouched.

If live testing shows that NightCoop refuses the duplicate seat even with the
direct mount, the fallback is a minimal native patch with a combined recipe.
That recipe must accept both:

- stock NightCoop 0.2.2 DLL: `962DDC7BB525F8FE54D3E42FC29FCE4C639570C706C8493249C94F675139329E`
- Equipment-EX bridge DLL: `5EBEA7DE1D00EB12DF5C60E55F3D5E75C261E18485ACFFA42426C7E472A08B70`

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
