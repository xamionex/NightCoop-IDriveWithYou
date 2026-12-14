# Validation plan

Current status: **v0.3.5, compiled, statically checked and live tested.**

0.3.4 fixed the 0.3.3 `EntityIsMine` argument (`EntityID`, not a vehicle object) and added the reverse direction. The car owner has priority: the host in the host's car, the guest in the guest's car. NightCoop's current vehicle leader is the simulation authority; the other player forwards input to it. Each client logs `authority gate:` or `follower gate:` once per second while mounted.

0.3.5 makes the hint follow the actual CET bind through `GetBind`. Binding V shows “Press V”; rebinding updates the hint. The input label is “Share the driver seat” without a hardcoded F. CET has no default-binding API, so a new install still needs one bind in CET -> Bindings -> Inputs; F is recommended, and an unbound input shows a bind prompt. Live testing on 2026-12-14 confirmed the hint follows the bound key and the input fires.

## Completed checks

| Check | Result |
| --- | --- |
| CMake configure against the pinned RED4ext.SDK commit | passed |
| Plugin DLL build with MinGW-w64 GCC 16.2.0, C++23 | passed |
| Plugin exports `Main`, `Query` and `Supports` | passed (0.3.5) |
| Plugin has no MinGW runtime DLL dependency | passed |
| CET Lua syntax check under Lua 5.1 and Lua 5.4 | passed |
| `tests/test_protocol.lua` under Lua 5.4 and LuaJIT | passed |
| `tests/test_priority.lua` under Lua 5.4 and LuaJIT | passed |
| Mocked CET role/priority smoke tests (7 scenarios) under Lua 5.1, Lua 5.4, Lua 5.5 and LuaJIT | passed |
| Redscript compile with the game's `engine/tools/scc.exe` against `final.redscripts` and the NightCoop SDK declarations | passed |
| Runtime package build and manifest hash verification | passed |
| Source bundle build and content verification | passed |
| FOMOD XML parse | passed |

Build artifacts:

- Plugin: `build-mingw/bin/NightCoopIDriveWithYou.dll`
- SHA256: `5D98C26D77E387D3BA5E0329CE74C2D293E778C5670F6BAB3C2DAD2E43BDEA55`
- Runtime package: `dist/NightCoop-IDriveWithYou-v0.3.5.zip`
- Source bundle: `NightCoop-IDriveWithYou-Source-v0.3.5.zip`
- The build scripts print the final package and source bundle SHA256 values; the release hashes are also recorded outside the package.

## Static checks still dependent on the game

1. Plugin load resolves `vehicle::BaseObject::UpdateVehicleCameraInput` hash `501486464`.
2. CET resolves the plugin natives through `Game[name]` and logs `plugin native ready: 0.3.5`.
3. `IDWY_SetLocalVehicle` accepts the CET weak reference and logs `plugin=true` on mount. The 0.2.0 `handle:` parameter returned nil.
4. The redscript file loads in-game with `IDWY_ForceDriverMountPeer(peer)` and the `IDWY_ForceDriverMount()` wrapper; there is no interaction wrapper and no off-thread NightCoop SDK call.
5. CET registers the root-level `idwy_share_driver_seat` input; it appears under Bindings -> Inputs as “Share the driver seat”, and the “Press <key>: shared driver seat” hint shows near a partner car with the currently bound key.
6. NightCoop accepts the registration with `UsesSharedState`, protocol 3. The host publishes `share_driver_seat` for the guest's direct mount; a guest sends `O1` offers for the host's direct mount.
7. The role refresh reads `EntityIsMine(EntityID)` and `EntityLeader(EntityID)` without an SDK error, and the role lines show `own`, `leader` and `owner`.
8. Plugin transition from load to unload detaches the hook and clears the local vehicle.
9. No RED4ext or NightCoop load-time error.

## Live run findings so far

### 2026-12-14, 11:30-11:41

- CET could not see the earlier plugin natives because the addon checked `type(Game) == 'table'`; `Game` is a sol usertype. Fixed in 0.2.0.
- All five CET `Override` registrations failed. CET logged `Function VehicleComponent::IsSlotOccupied;... does not exist`; the addon treated the non-throwing call as success. Removed in 0.2.0.
- The guest mounted `seat_front_left` at 11:41:04 only after the host left the seat at 11:40:58. That run did not test an occupied seat.

### 2026-12-14, 12:49-12:52 (0.2.0)

- Both sides registered 0.2.0, protocol 2. The host CET logged `plugin native ready: 0.2.0`, `SDK share state on` and `SDK share state off`.
- Host CET logged `mount vehicle ... plugin=nil`. The `handle:vehicleBaseObject` native call failed.
- Redscript diagnostics used NightCoop TRACE level 0, which the log filters.
- The guest log showed `driver's door Available` at 12:52:17; the guest crashed at 12:52:21.

### 2026-12-14, 13:11-13:14 (0.2.1)

- The `whandle:vehicleBaseObject` fix works: host CET logged `mount vehicle ... plugin=true`.
- INFO-level `[IDWY][reds]` lines appear.
- The guest crashed at 13:14:59.187 immediately after:
  `a mod called the SDK's game-thread function ApiPartnerState from another thread — refused`
  followed by `[IDWY][reds] helper: host flags unavailable` and the access violation at 13:14:59.189.
- Injection was disabled in 0.2.1, so the injected door action was not the cause. The crash was the off-thread `NightCoopSdk.PartnerFlags` call. The same `ApiPartnerState` warnings appear in the 0.2.0 crash log.
- 0.3.0 removes that wrapper entirely.

### 2026-12-14, 13:33-13:37 (0.3.0)

- No crash. The host CET logged `v0.3.0 active`, `plugin native ready: 0.3.0` and `mount vehicle ... plugin=true`.
- The vanilla driver-door choice was visible while both players looked at the empty car, and the cached choice stayed after the host entered.
- Executing it did nothing. The guest log said:
  `our player is not let into seat_front_left of vehicle 0x898c4a, where the body of peer 0 is (by a script at exe+0x2a1499f)`
- Looking away removed the prompt until the host exited. That is the game rebuilding the occupied-seat choice, not a mod bug.
- The direct mount was not called in this run.

### 2026-12-14, 14:08-14:13 (0.3.2)

- The root-level Input appeared in CET Bindings and F triggered the direct mount: `share input: direct mount requested (true)`.
- The guest mounted `seat_front_left` with `plugin=true`; no crash.
- The guest did not send input: no `guest is sending shared driver input`, `remote-apply` or `guest ... entered the driver order`.
- The guest’s local car only turned and returned to the owner’s track: that is the host-car mirror. The host car did not move because no input packet reached the host.
- The host’s `SDK share state on` was active from 14:11:23 to 14:12:16. The host only became a mirror after it left the seat (`peer 1 drives it now` at 14:12:18). While the host was seated, the host appears to have remained the leader; the guest gate is the immediate suspect.
- The host’s bind is guest-only by design. It targets `PartnerVehicle(0)`, which is self on the host, and `share_prompt_target` returns nil for hosts. The host entering the guest’s car is a separate symmetric feature.

### 2026-12-14, 14:27-14:31 (0.3.3)

- Both instances loaded 0.3.3 as the `0.3.3` plugin. The guest mounted `seat_front_left` with `plugin=true`; no crash.
- Guest gate: `at_wheel=true hook=true age=0.17 fresh=true share=false own=nil ref=false reg=true sess=true in_shared=false`; after the host mounted, `share=true ref=true own=nil` still.
- Host gate: `share=on valid=true active=false controller=-1 order=0 remote=false own=nil`.
- No `guest is sending`, no `input from peer ... accepted`, no `remote-apply`, no plugin `first remote input applied`.
- Root cause: `NightCoopSdk.EntityIsMine` takes an `EntityID` (`NightCoopSdkNative.reds:82`), but the addon passed the vehicle object. `pcall` failed and `call()` returned nil, so the `ownership == 0` gate could never open. The host diagnostic had the same bug.
- NightCoop's own log explains the mirror: `our player sits at the wheel of the mirror while its owner, peer 0, drives it himself — the wheel is not asked for (they would refuse); it is ours when they get up`. Forwarding into the owner is the correct path; NightCoop will not hand over the wheel while the owner drives.
- By symmetry, when the host enters the guest's car, the guest should remain the owner and usually the leader. The reverse path must forward the host's input to the guest.

## 0.3.4 test focus

1. Install the 0.3.4 ZIP with Amethyst on both players. Do not use a manual copy.
2. In CET -> Bindings -> **Inputs** -> NightCoop Driver Seat Share, bind “Share the driver seat” to a key once. F is recommended; the hint must show the key actually bound.
3. Guest enters the host's car: host sits and stays seated. Guest uses F near the driver's side, mounts, and holds W or steering for several seconds.
   - Guest CET: `follower gate: role=follower own=0 leader=0 ... in_shared=true`, then `follower is sending shared driver input`.
   - Host CET: `authority gate: role=authority own=1 leader=0 owner=0 ... controller=1 remote=true`.
   - Host plugin: `first remote input applied`.
   - The host car must move. Host taps W and the host controller returns to 0.
4. Host enters the guest's car: guest sits at the wheel of its own car and stays there. Host uses F near the driver's side, mounts, and holds W or steering.
   - Host CET: `follower gate: role=follower own=0 leader=1 ...` when the guest keeps the lead, or `authority gate: role=authority own=0 leader=0 owner=1 ...` if NightCoop hands the lead to the host.
   - Guest CET: the opposite role line. `owner=` must be the guest in the guest's car.
   - The guest car must move. The guest (owner) must keep priority when both give input; the host drives when the guest is idle.
5. Capture both CET `[IDWY]` logs, both plugin logs and the NightCoop segment around each attempt.

## 0.3.4 live result

Live co-op on 2026-12-14 passed in both directions:

- Guest entered the host's occupied driver seat and drove the host car.
- Host entered the guest's occupied driver seat and drove the guest car.
- The car owner kept driving priority in both cars.
- No crash, and the Equipment-EX bridge stayed installed.

The detailed checklist below is kept for the next regression run.

## 0.3.5 bind hint test

Live result on 2026-12-14: passed. The hint followed the bound key and the input fired.

1. Bind the input to V in CET -> Bindings -> Inputs.
2. Stand at the driver's side of a partner's occupied car. The hint must say “Press V: ...”.
3. Rebind it to F. The next hint must say “Press F: ...”.
4. Unbind it. The hint must ask for a bind, name “Share the driver seat” and recommend F.
5. The input must fire on the key currently bound.

CET does not provide a default-binding API, so this one-time bind remains even though F is recommended.

## Live two-instance matrix

| ID | Scenario | Expected |
| --- | --- | --- |
| S1 | Host drives and stays seated, guest presses F at the host's driver door | Guest mounts the shared driver seat, host remains seated |
| S2 | Guest drives its own car and stays seated, host presses F at the guest's driver door | Host mounts the shared driver seat, guest remains seated |
| S3 | Host idle, guest accelerates, brakes and steers the host's car | Host car moves from guest input |
| S4 | Guest driving the host's car, host presses throttle or steering | Host (owner) takes priority immediately |
| S5 | Guest idle, host accelerates, brakes and steers the guest's car | Guest car moves from host input |
| S6 | Host driving the guest's car, guest presses throttle or steering | Guest (owner) takes priority immediately |
| S7 | Two guests enter the host's car in order, both active | Earlier guest controls |
| S8 | Earlier guest idle, later guest active | Later guest controls |
| S9 | Earlier guest resumes | Earlier guest takes control back |
| S10 | Guest exits the host's seat | Guest leaves order, input stops, host control remains |
| S11 | Guest re-enters | New entry is appended after existing guests |
| S12 | The owner exits the driver seat | Remote input is released, NightCoop normal handover works |
| S13 | The authority changes vehicle | Driver order resets, no stale input |
| S14 | Session ends or save loads | Remote input clears, seat advertisement withdraws |
| S15 | Car | Normal camera, wheel, door, quest behaviour |
| S16 | Bike | Driver seat sharing, camera and lean checked |
| S17 | NPC-driven quest car | Sharing is disabled, NightCoop's existing behaviour remains |
| S18 | AV | Sharing is disabled, no input injection |
| S19 | Equipment-EX bridge installed | No NightCoop DLL conflict, bridge still works |
| S20 | NightCoopFlight installed | Flight handover still works, remote input skipped when flying |
| S21 | One player missing the mod | Normal NightCoop behaviour, no session breakage |
| S22 | Malformed or stale input packets | Rejected, last valid state retained |
| S23 | A player opens a pause menu alone, world keeps running | The other player can continue; no stuck input |
| S24 | Photo mode | No crash, input released if the hook stops firing |
| S25 | Vehicle destroyed while shared | Remote input clears |

## Readiness gates

0.3.4 passed live on 2026-12-14. 0.3.5 changes only the hint and keeps the same control path. The list below is the regression target:

- The guest enters the host's car, sends input, and the host car moves.
- The host enters the guest's car, sends input, and the guest car moves.
- The owner keeps priority in both cars when both players give input.
- No crash occurs, no input sticks, and the Equipment-EX bridge still loads.

Decision tree:

- `follower gate in_shared=true` but no `follower is sending` -> check `valid`, `input_age_ms`, `hook`; the input hook may not be firing for the mirror.
- `follower gate share=false` or `fresh=false` -> the authority's control state is not reaching the follower.
- `own=nil` or `SDK call failed: EntityIsMine` -> the SDK ownership call failed; check the argument and the CET log.
- `leader=` is not the expected peer -> NightCoop's leader differs; the role model follows it. Check the NightCoop vehicle log.
- `authority gate apply=` increases but the car does not move -> check the plugin's input offsets and the `first remote input applied` line.
- The host cannot mount the guest's car -> check the guest's `seat offer on`, the host's `peer N offers its driver seat`, the CET `share input: direct mount requested peer=N`, and the redscript refusal lines.
- The guest cannot mount the host's car -> check the host's `SDK share state on`, the host's `PartnerFlags` wheel bit, and the CET target radius and side.
- Owner priority is wrong -> check `owner=` in the authority gate and the `order=` field. The owner must be `order[1]`.

## Logs to collect

- `red4ext/logs/red4ext-*.log` and `red4ext/logs/nightcoopidrivewithyou-*.log` for plugin load, hook attach, native registration and detach.
- The host and guest NightCoop session logs for SDK registration, share state, seat offers and seat events. `[IDWY][reds]` appears when `Game.IDWY_ForceDriverMountPeer(peer)` is called; there is no interaction wrapper line.
- The host and guest CET `scripting.log` for `[IDWY]` lines: `authority gate:`, `follower gate:`, `authority control:`, `input from peer ... accepted`, `seat offer`, `share target` and native-call errors.
- `r6/logs/redscript_rCURRENT.log` on both installs for `Compilation complete`.
- `red4ext/plugins/NightCoop/logs/nightcoop-last-*-crash.log` if a player crashes.

## Not validated yet

- Body hiding when the non-controlling player is in the shared seat.
- Quest-specific first-person and camera behaviour in story rides.
- Multiple simultaneous shared seats in different vehicles.
- Other input-rewriting mods.
- Game saves created with the mod active.
