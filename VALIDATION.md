# Validation plan

Current status: **v0.4.4, compiled and statically checked. The 0.3.4 seat sharing, 0.3.5 bind hint and 0.4.0 first-in priority are live tested; 0.4.2 was local tested and showed NightCoop refusing the handover; the 0.4.3 handover bridge, the 0.4.4 port to NightCoop 0.2.3 and the 0.4.4 opt-in diagnostics are pending live testing.**

0.3.4 fixed the 0.3.3 `EntityIsMine` argument (`EntityID`, not a vehicle object) and added the reverse direction. The car owner has priority: the host in the host's car, the guest in the guest's car. NightCoop's current vehicle leader is the simulation authority; the other player forwards input to it. Each client can log `authority gate:` or `follower gate:` once per second while mounted when `debug.flag` is present.

0.3.5 makes the hint follow the actual CET bind through `GetBind`. Binding V shows “Press V”; rebinding updates the hint. The input label is “Share the driver seat” without a hardcoded F. CET has no default-binding API, so a new install still needs one bind in CET -> Bindings -> Inputs; F is recommended, and an unbound input shows a bind prompt. Live testing on 2026-12-14 confirmed the hint follows the bound key and the input fires.

0.3.6 made the hint and the direct mount wait until the other player was the vehicle's priority owner and the active controller. The host on foot reads the offered guest authority's control state; the guest on foot already read the host's control state.

0.4.0 changes priority to seat-entry order in the shared driver seat: the first entrant has top priority, then the other occupants by entry time. Vehicle ownership no longer forces priority. `ENTER` is protocol 4 `E2|<shared_ms>`; the authority sorts the order oldest first. The hint gate still waits for the other player to be the first entrant and the active controller.

0.4.1 added in-game toggles for the active-driver lead test and the priority HUD and fixed seat entry while the partner is parked at the wheel. 0.4.1 was not live tested for the active-driver lead: the partner log kept `the wheel is not asked for ... (claim_wait_driver)` and the host remained the simulation authority.

0.4.2 replaces the manual claim toggle with automatic active-driver lead. The non-owner follower clears NightCoop's `claim_wait_driver` flag after being the selected controller for `lead_delay` seconds, and restores it when control moves to another player, the local player stops driving or the shared seat ends. If NightCoop grants the wheel, `EntityLeader` flips, the active driver simulates the car locally (steering, collision and audio) and the other client follows a mirror. Gate logs now include raw throttle/brake/steer values and claim state. Config: `active_driver_lead = true`, `lead_delay = 0.20`; `claim_wait` and the `idwy_claim_wait_toggle` input are removed.

## Completed checks

| Check | Result |
| --- | --- |
| CMake configure against the pinned RED4ext.SDK commit | passed |
| Plugin DLL build with MinGW-w64 GCC 16.2.0, C++23 | passed |
| Plugin exports `Main`, `Query` and `Supports` | passed (0.4.4) |
| Plugin has no MinGW runtime DLL dependency | passed |
| CET Lua syntax check under Lua 5.1 and Lua 5.4 | passed |
| `tests/test_protocol.lua` under Lua 5.4 and LuaJIT | passed |
| `tests/test_priority.lua` under Lua 5.4 and LuaJIT | passed |
| Mocked CET role/priority smoke tests (13 scenarios, including active-driver target publication, automatic claim and shutdown restore) under Lua 5.1, Lua 5.4, Lua 5.5 and LuaJIT | passed |
| Silent default diagnostics, zero perf timing and zero diagnostic counter queries when `debug.flag` is absent, plus debug-on detection from `init.lua`'s directory and the working directory | passed |
| Handover hook byte validation against stock and EEX-patched NightCoop 0.2.3-beta (RVAs `0x6ddc6e`, `0x6a4f80`, flag read at `0x6a517d`) | passed (static) |
| Plugin registers `IDWY_SetClaimWait`/`IDWY_GetClaimWait`; CET registers the priority-notification and seat-share inputs | passed (static) |
| Redscript compile with the game's `engine/tools/scc.exe` against `final.redscripts` and the NightCoop SDK declarations | passed |
| Runtime package build and manifest hash verification | passed |
| Source bundle build and content verification | passed |
| FOMOD XML parse | passed |

Build artifacts:

- Plugin: `build-mingw/bin/NightCoopIDriveWithYou.dll`
- SHA256: `FCE6392A693140A2BC7C8FDA8FFD627AAA5ED2574D3610178015651B979B9EA5`
- Runtime package: `dist/NightCoop-IDriveWithYou-v0.4.4.zip`
- Source bundle: `NightCoop-IDriveWithYou-Source-v0.4.4.zip`
- The build scripts print the final package and source bundle SHA256 values; the release hashes are also recorded outside the package.

## Static checks still dependent on the game

Diagnostic lines below are opt-in: create an empty `debug.flag` next to `init.lua` (or in the game working directory as a fallback) and restart or reload the mod to see CET and plugin output. Without it, CET, plugin and redscript diagnostics stay silent.

1. With no `debug.flag`, a normal launch produces no `[IDWY]` CET console lines, no new RED4ext plugin log lines and no `[IDWY][reds]` NightCoop lines. Wire behavior and registration are unchanged.
2. With `debug.flag` present, CET prints `[IDWY] v0.4.4 active; waiting for NightCoop SDK` and calls `IDWY_SetDebugLogging(true)` when it resolves the plugin.
3. Plugin load resolves `vehicle::BaseObject::UpdateVehicleCameraInput` hash `501486464`.
4. With `debug.flag`, CET resolves the plugin natives through `Game[name]` and logs `plugin native ready: 0.4.4`.
5. `IDWY_SetLocalVehicle` accepts the CET weak reference and logs `plugin=true` on mount when diagnostics are enabled. The 0.2.0 `handle:` parameter returned nil.
6. The redscript file loads in-game with `IDWY_ForceDriverMountPeer(peer)` and the `IDWY_ForceDriverMount()` wrapper; it needs no interaction wrapper, makes no off-thread NightCoop SDK call and emits no `[IDWY][reds]` lines.
7. CET registers the root-level `idwy_share_driver_seat` and `idwy_priority_notice_toggle` inputs; they appear under Bindings -> Inputs, and the “Press <key>: shared driver seat” hint shows near a partner car with the currently bound key. The old `idwy_claim_wait_toggle` is gone.
8. With `debug.flag`, the plugin logs `NightCoop handover bridge installed` and `shared driver local=... driver=... accept_peer=... block_retake=...`. CET logs `handover target: local=... driver=...`.
9. NightCoop accepts the registration with `UsesSharedState`, protocol 4. The host publishes `share_driver_seat` for the guest's direct mount; a guest sends `O1` offers for the host's direct mount.
10. The role refresh reads `EntityIsMine(EntityID)` and `EntityLeader(EntityID)` without an SDK error, and the role lines show `own`, `leader` and `owner`.
11. Plugin transition from load to unload detaches the hook and clears the local vehicle.
12. No RED4ext or NightCoop load-time error.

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

## 0.4.0 first-in priority test

1. Both players sit in the shared driver seat. The player who entered the seat first must have priority, even if the other player is the vehicle owner.
2. The second entrant drives when the first entrant is idle; the first entrant's next input preempts immediately.
3. The first entrant leaves the seat. The next entrant by seat-entry time becomes first.
4. Repeat in both directions: guest entering the host's car, and host entering the guest's car.
5. CET logs must show `E2|<ms>` entry traffic, `first=` in the authority/follower gates, and the sorted `order=`.
6. With `debug.flag` present and `perf_log = true`, `perf_log` prints a `perf:` line once per second; without `debug.flag` it prints nothing and does no timing. `proximity_checks = false` disables the hint and direct-mount target while the mod stays registered.
7. The hint must show only while the first entrant is the active controller, not for a second entrant who is driving.
8. The 0.4.0 manual claim test was replaced by the automatic active-driver lead in 0.4.2 and the handover bridge in 0.4.3; see the 0.4.3 section above.
9. (The manual claim toggle was removed in 0.4.2.)
10. Bind “Toggle priority notifications (diagnostic)”, press it, and confirm the next “You have driving priority” message is suppressed. Press again to restore.

## 0.4.4 opt-in diagnostics test

1. Install the 0.4.4 ZIP with no `debug.flag` present. Launch and play normally. CET `scripting.log` must contain no new `[IDWY]` lines, the RED4ext plugin log must contain no new lines from `NightCoopIDriveWithYou`, and NightCoop logs must contain no new `[IDWY][reds]` lines. Registration, seat mounting and driving behavior must match 0.4.3.
2. Confirm `config.lua` has `perf_log = false` and no `debug` entry.
3. Create an empty `debug.flag` next to `init.lua` in `bin/x64/plugins/cyber_engine_tweaks/mods/NightCoopIDriveWithYou/` and restart or reload the mod. CET must log `[IDWY] v0.4.4 active`, `plugin native ready: 0.4.4`, and call `IDWY_SetDebugLogging(true)`. The plugin log must show load, hook and native registration lines. Gate and control diagnostics must appear while mounted; `perf:` lines must stay absent until `perf_log = true`.
4. Set `perf_log = true` while `debug.flag` is present. Confirm a `perf:` line prints once per second with update, receive, vehicle, role, hint and tick timings.
5. Remove `debug.flag` while leaving `perf_log = true`. Restart or reload. All CET `[IDWY]` lines, plugin log lines and `perf:` timing must be absent, including when `perf_log` is still true.
6. Test the working-directory fallback: remove `debug.flag` next to `init.lua`, create an empty `debug.flag` in the game working directory, and restart. Diagnostics must be enabled. Remove it and restart to confirm silence returns.
7. Inspect the runtime ZIP: no `debug.flag` may be packaged.

## 0.4.3 handover bridge, active-driver lead and parked-entry test

1. Install the 0.4.4 ZIP on both players. Create an empty `debug.flag` next to `init.lua` on each install to capture diagnostics. Bind “Share the driver seat” and, if wanted, “Toggle priority notifications (diagnostic)” in CET -> Bindings -> Inputs. There is no claim toggle.
2. Check the plugin log after launch: `NightCoop handover bridge installed` and `ready: hook=installed handover=installed`. If NightCoop bytes do not match, the log says the bridge is disabled and the old remote-input path stays active.
3. Parked entry, both directions: the partner sits at the wheel of its own car without touching throttle, brake or steering. Stand at the driver's side. No hint must appear. Press the bound share key anyway; the direct mount must succeed and put you in the shared driver seat.
4. Driving hint: while the partner is the first entrant and actively driving, the hint must appear with the bound key. Pressing the key must still mount.
5. Priority notifications: press the priority toggle. The CET message must show “Priority notifications: OFF” and a controller change must not show “has driving priority” or “You have driving priority”. Press it again; the message must show ON and the next controller change must announce the current controller.
6. Active-driver handover: partner enters the host car and drives while the host gives no input. Expect on the partner:
   - CET: `active-driver lead: NightCoop wheel claim armed (controller active)`, `handover target: local=1 driver=1`, then `authority gate ... claim=true ... remote=false`.
   - Plugin log: `[idwy:nc] claim_wait_driver off`, `[idwy:hook] shared driver local=1 driver=1 accept_peer=-1 block_retake=0`.
   - NightCoop log: `we drive it now ... our player took the wheel` / `we took the wheel from peer 0` and it must stay; no `peer 0 drives it now, ours is a mirror` revert.
   Expect on the host:
   - Plugin log: `shared driver local=0 driver=1 accept_peer=1 block_retake=1`, then `NightCoop handover bridge installed` was already present.
   - NightCoop log: `peer took the wheel` / `peer 1 drives it now, ours is a mirror` instead of `refused`.
   - CET: `follower gate`, plugin `apply=` flat.
   Driver-side rubber banding, wonky steering, bulldozer collision/clipping and constant braking audio should stop because the partner is now the local simulation leader.
7. Host takeover: while the partner drives, the host gives throttle or steering. Expect the guest CET to publish `handover target: local=1 driver=0`, the host plugin `shared driver local=0 driver=0 accept_peer=-1 block_retake=0`, the host NightCoop to reclaim the wheel, the guest to accept the handover, and host to become the local authority. Repeat in the other direction.
8. Hint gate: the hint must stay hidden for a partner who is not the first entrant, even when that partner is the active controller. The direct mount must still work when the partner is at the wheel.
9. Capture both CET logs, both NightCoop logs and both plugin logs if the handover bridge does not appear, the `refused` line remains, or the old owner retakes immediately.

## 2026-12-15 04:22-04:30 local 0.4.2 result

Two local instances were tested with 0.4.2. The automatic claim armed and NightCoop took the wheel on the partner, but the host refused:

- Partner NightCoop: `we drive it now (was peer 0, home peer 0): our player took the wheel` and `we took the wheel from peer 0`.
- Host NightCoop: `peer 1 took the wheel of the mirror, but our player drives — refused`.
- Partner NightCoop immediately after: `peer 0 drives it now, ours is a mirror: the owner's player drives it`.
- Plugin log: `claim_wait_driver off/on` repeated every ~1.5 s because of the refusal/revert cycle.

0.4.3 adds the runtime handover bridge in the plugin to accept the partner's handover on the host and to block the old owner's automatic mirror retake while the partner is the active controller.

## 0.4.0 first-in live result

The 0.4.0 live log showed the partner first in the seat (`first=1`, `order=1,0`) and as the controller, while the host remained authority and applied the remote input (`controller=1 remote=true`). The first-in order works. The active-driver lead was not enabled, so the partner’s input still took the follower round trip.

## 0.3.6 driving gate test

1. The first entrant sits in the driver seat and does not touch the controls. Stand at the driver's side. No hint must appear.
2. Press the bound key anyway. In 0.4.1 the mount must work even though the hint is hidden; the 0.3.6/0.4.0 build blocked the mount here.
3. The first entrant starts driving with throttle or steering. The hint must appear while that player is the first entrant and the active controller.
4. Press the bound key. The mount must still work.
5. The partner stops driving. The hint must not reappear; a new approach must stay silent until the partner drives again.
6. Repeat in both directions: guest entering the host's car, and host entering the guest's car.
7. The hint message may stay on screen for up to its 2 s lifetime after the partner stops; it must not be re-shown.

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

0.3.4 passed live on 2026-12-14. 0.3.5 passed the bind hint live. 0.4.0 added the first-in priority and diagnostics. 0.4.1 added the priority toggle and parked-entry fix. 0.4.2 added automatic claim and raw input diagnostics; local testing showed the host refusal. 0.4.3 adds the handover bridge and mirror retake guard. 0.4.4 makes all diagnostics silent by default and opt-in with `debug.flag`; the list below is the regression target:

- The guest enters the host's car, sends input, and the host car moves.
- The host enters the guest's car, sends input, and the guest car moves.
- The first entrant keeps priority in both cars when both players give input.
- No crash occurs, no input sticks, and the Equipment-EX bridge still loads.

Decision tree:

- `follower gate in_shared=true` but no `follower is sending` -> check `valid`, `input_age_ms`, `hook`; the input hook may not be firing for the mirror.
- `follower gate share=false` or `fresh=false` -> the authority's control state is not reaching the follower.
- `own=nil` or `SDK call failed: EntityIsMine` -> the SDK ownership call failed; check the argument and the CET log.
- `leader=` is not the expected peer -> NightCoop's leader differs; the role model follows it. Check the NightCoop vehicle log.
- `authority gate apply=` increases but the car does not move -> check the plugin's input offsets and the `first remote input applied` line.
- The host cannot mount the guest's car -> check the guest's `seat offer on`, the host's `peer N offers its driver seat`, the CET `share input: direct mount requested peer=N`, and the redscript refusal lines.
- The guest cannot mount the host's car -> check the host's `SDK share state on`, the host's `PartnerFlags` wheel bit, and the CET target radius and side.
- Priority is wrong -> check `first=` and `order=` in the authority/follower gates. The first entrant must be `order[1]`; vehicle ownership does not add priority.

## Logs to collect

Diagnostics are opt-in. Create an empty `debug.flag` next to `init.lua` and restart or reload before collecting CET or plugin diagnostic logs. Without it, these logs stay silent by default.

- `red4ext/logs/red4ext-*.log` and `red4ext/logs/nightcoopidrivewithyou-*.log` for plugin load, hook attach, native registration and detach.
- The host and guest NightCoop session logs for SDK registration, share state, seat offers and seat events. The redscript helper emits no diagnostic lines; there is no interaction wrapper line.
- With `debug.flag` present, the host and guest CET `scripting.log` for `[IDWY]` lines: `authority gate:`, `follower gate:`, `authority control:`, `input from peer ... accepted`, `seat offer`, `share target` and native-call errors. Without `debug.flag`, none of these lines appear.
- `r6/logs/redscript_rCURRENT.log` on both installs for `Compilation complete`.
- `red4ext/plugins/NightCoop/logs/nightcoop-last-*-crash.log` if a player crashes.

## Not validated yet

- Body hiding when the non-controlling player is in the shared seat.
- Quest-specific first-person and camera behaviour in story rides.
- Multiple simultaneous shared seats in different vehicles.
- Other input-rewriting mods.
- Game saves created with the mod active.
