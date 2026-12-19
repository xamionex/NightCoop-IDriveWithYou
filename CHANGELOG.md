# Changelog

## 0.4.4

- Ported to NightCoop 0.2.3-beta for Cyberpunk 2077 2.51. NightCoop 0.2.2 is no longer supported.
- Moved the handover bridge to the 0.2.3 refusal path (RVA `0x6ddc6e`, allow path `0x6ddcb7`) and mirror take-wheel entry (RVA `0x6a4f80`). The sending peer is now in `r15d`, and the overwritten refusal prologue is 10 bytes.
- Moved `claim_wait_driver` to RVA `0x1d20954`. The plugin now verifies the instruction that reads the flag before reading or writing it. 0.4.3 running on NightCoop 0.2.3 disabled the handover bridge but still wrote to the old 0.2.2 address.
- The 0.2.3 port is checked statically and by compile only and has not been tested in co-op yet.
- Made diagnostics silent by default and opt-in. With no `debug.flag` next to `init.lua` (or in the game working directory), the CET addon emits no `[IDWY]` console lines, the RED4ext plugin writes no log lines, and the redscript helper emits no `[IDWY][reds]` lines.
- An empty `debug.flag` next to `init.lua` enables CET diagnostics; when CET resolves the plugin, it calls `IDWY_SetDebugLogging(true)` so the same flag enables the plugin log. The flag is read when `init.lua` loads; restart the game or reload the mod after changing it.
- Removed diagnostic hot-path work when off: no per-frame timing, no per-second authority/follower gate counter queries, no diagnostic plugin-native calls (`IDWY_GetInputAgeMs`, `IDWY_GetHookCount`, `IDWY_GetApplyCount`) and no error string formatting on protected failures.
- Removed diagnostic `IDWY_Log` and `NightCoopSdk.Log` calls from the redscript mount helper; mount validation and behavior are unchanged.
- `perf_log` now defaults to `false` and only runs when `debug.flag` is present as well; removed the unused `debug` config entry. Wire protocol, registration identifiers and driving behavior are unchanged.

## 0.4.3

- Added the NightCoop handover bridge in the RED4ext plugin. CET publishes the active shared driver with `IDWY_SetSharedDriver(local_peer, driver_peer)`. The plugin validates NightCoop 0.2.2 byte sequences before installing runtime hooks.
- Added a hook at NightCoop RVA `0x5ea608` (VehicleHandover refusal) that routes a matching active-driver handover to the normal allow path at `0x5ea647`, fixing the host refusal `peer 1 took the wheel of the mirror, but our player drives — refused`.
- Added a hook at NightCoop RVA `0x5b7930` (mirror take-wheel entry) that skips the automatic retake while the local player is not the active shared driver, preventing the old owner from immediately taking the wheel back.
- The handover target is symmetric: host driving the guest car and guest driving the host car both publish the active controller and transfer local simulation ownership/handover.
- Added `handover target: local=... driver=...` CET logs and `[idwy:hook] shared driver ... accept_peer=... block_retake=...` plugin logs. The bridge is disabled with a clear log if NightCoop bytes do not match; the remote-input follower path remains as fallback.
- Local 0.4.2 testing showed the automatic claim working on the partner (`we drive it now ... our player took the wheel`) but the host refusing it and the partner reverting to a mirror. The 0.4.3 bridge addresses that refusal and retake cycle.

## 0.4.2

- Automatic active-driver lead replaces the manual claim test toggle. A non-owner follower that is the selected shared-seat controller clears NightCoop's `claim_wait_driver` flag after `lead_delay` (default 0.20 s). When NightCoop accepts the claim, `EntityLeader` flips and the active driver simulates the car locally, fixing the partner-side follower round trip that caused rubber banding, wonky steering, bulldozer clipping and mirror braking audio.
- The claim flag is restored when control moves to another player, the local player stops driving or the shared seat ends. Shutdown also restores it.
- Removed the `idwy_claim_wait_toggle` diagnostic input and the `claim_wait` config. Added `active_driver_lead = true` and `lead_delay = 0.20` to `config.lua`.
- Added raw throttle/brake/steer values and the claim state to the `authority gate` and `follower gate` logs, plus a one-time `wheel claim armed but NightCoop leader did not flip` diagnostic.
- The 0.4.1 partner log showed the partner as follower for the whole run, NightCoop refusing the wheel with `claim_wait_driver`, and the host-car mirror in local `RideInPhysics` with no distance to the owner's track. That explains why only the partner saw the motion, collision and audio symptoms.

## 0.4.1

- Added the in-game active-driver claim test toggle. A root-level CET Input named “Toggle active-driver claim test (diagnostic)” flips NightCoop’s `claim_wait_driver` flag and shows ON/OFF. Bind it once in CET -> Bindings -> Inputs and press it on both machines.
- Added `IDWY_GetClaimWait` so the toggle reads the actual NightCoop flag before flipping it. The existing console path `Game.IDWY_SetClaimWait(false/true)` remains.
- Added a second in-game toggle, “Toggle priority notifications (diagnostic)”, which turns the “You have driving priority” HUD messages off and on. The default comes from `priority_notifications` in `config.lua`.
- Fixed seat entry while the partner is parked at the wheel. The 0.3.6/0.4.0 driving gate now applies only to the hint, so the bound share key still calls the direct mount while the partner is sitting still and sharing or offering the seat. The hint remains limited to the first entrant who is actively driving.
- The 0.4.0 live log showed the partner as first in the seat (`order=1,0`, `first=1`) but still a follower; the host stayed authority and applied the remote input (`controller=1 remote=true`). The toggle exists to test the active-driver lead that should remove that round trip.

## 0.4.0

- Priority is now seat-entry order in the shared driver seat: the first entrant has top priority, then the other occupants by entry time. Vehicle ownership no longer forces priority.
- Protocol 4: `ENTER` carries the shared-time seat entry stamp (`E2|<ms>`). The authority sorts occupants oldest first and broadcasts that order.
- The seat hint waits for the first entrant and the active controller, not the vehicle owner.
- Added diagnostic `perf_log` timings, `share target`/hint logs, and a `proximity_checks` switch that leaves the mod registered while disabling the hint and direct-mount target checks.
- Added defensive optimizations: on-foot follower tick early-out, 5 Hz hint target, hint hysteresis/clear radius, peer-mod/flags/vehicle-class caches, and a 10 Hz receive poll while on foot.
- Renamed `owner_idle_grace` to `first_idle_grace`; `owner_hold_until` to `first_hold_until`; `priority_peer` to `first_peer`.
- Same protocol 4 is required on every player.
- Added an experimental `claim_wait` switch. With `claim_wait = false`, the plugin clears NightCoop's `claim_wait_driver` data flag so a guest may ask for the wheel while the owner drives. NightCoop still decides whether to grant it. The flag is restored on shutdown; this is a diagnostic test for the active-driver lead, not the default.

## 0.3.6

- The seat hint now appears only while the other player is the vehicle's priority owner and the active controller. An idle partner no longer shows the hint.
- The direct mount uses the same gate, so the input is only armed while that condition holds.
- A guest on foot already read the host's control state. A host on foot now reads the offered guest authority's control state, so both directions use the same driving check.
- Added smoke scenarios for an active and an idle partner on both entry paths.

## 0.3.5

- The seat hint now shows the key actually bound to `idwy_share_driver_seat` through CET's `GetBind`. Binding V shows “Press V”; rebinding updates the hint.
- The input label is now “Share the driver seat” without a hardcoded `(F)`. The input id is unchanged, so existing bindings stay.
- When the input is unbound, the hint asks for a bind and recommends F. CET has no default-binding API, so the mod cannot set the binding itself; one bind in CET -> Bindings -> Inputs is still required.
- Added smoke coverage for the “Press V” hint and the unbound prompt.
- Live tested on 2026-12-14: the hint followed the bound key and the input fired.

## 0.3.4

- Fixed the 0.3.3 gate: `NightCoopSdk.EntityIsMine` and `EntityLeader` take an `EntityID`, not a vehicle object. The old call failed inside `pcall` and returned `nil`, so `ownership == 0` could never be true.
- Added `sdk_call`, which logs the real pcall error once instead of hiding it as `nil`.
- Made seat sharing direction-neutral: the host can enter a guest's occupied driver seat as well as a guest entering the host's.
- Added protocol 3 and channel 3 seat offers. A guest sends `O1` while it owns and drives its own car; the host stores a 3 second offer and can direct-mount that peer's seat. The host's `share_driver_seat` shared state remains for the guest's entry.
- Added `Game.IDWY_ForceDriverMountPeer(peer)` and kept `IDWY_ForceDriverMount()` as a peer 0 wrapper. The redscript helper checks the session, the peer's world, peer 0 shared state, `PartnerVehicle(peer)`, `EntityOfRef` and `EntityIsMine != 1`.
- Replaced the fixed host/guest ticks with authority and follower ticks. The authority is NightCoop's current vehicle leader (`EntityLeader`); the follower sends input to the leader. Ownership is the fallback when no leader is reported.
- Priority is now owner-first: the host in the host's car, the guest in the guest's car. The authority's local input is inserted into the same inputs map as remote packets, so owner-first still holds when NightCoop hands the lead to the other machine.
- `Prio.select_priority`, `Prio.ensure_owner`, follower-capable `Prio.add` and `Prio.remove`, and the owner grace replace the host-only controller selection.
- Added `authority gate:` and `follower gate:` diagnostics with role, ownership, leader, owner, share freshness, input age, hook and apply counts.
- Renamed the CET input label to “Share the driver seat (F)”. The id `idwy_share_driver_seat` is unchanged, so the existing F binding is kept.
- Added `IDWY_GetInputAgeMs`, `IDWY_GetHookCount` and `IDWY_GetApplyCount` to the CET native list.
- Renamed `host_idle_grace` to `owner_idle_grace`; added `offer_hz`.
- Live tested in both directions on 2026-12-14: guest into the host's car and host into the guest's car, with owner-first control and no crash.

## 0.3.3

- Diagnostic build. No control behavior changed.
- Guest logs `guest gate:` once per second while at the wheel: `at_wheel`, `hook`, `age`, `fresh`, `share`, `own`, `ref`, `reg`, `sess`, `in_shared`, seat and vehicle hash.
- Guest logs `host control:` when the host control state arrives or changes.
- Host logs `host gate:` once per second while sharing: input validity, activity, controller, order, remote state and ownership.
- Host logs `input from peer ... accepted` on the first guest input packet.
- These logs identify which guest gate blocks the input forwarding.

## 0.3.2

- Replaced the CET hotkey with a root-level `registerInput` entry. CET does not show a hotkey registered inside `onInit`, and a hotkey on F can be suppressed while the game’s F binding is held.
- The input appears in CET → Bindings → **Inputs** as “Share the host driver seat (F)”. Bind it to F once.
- The input fires on key press and calls the game-thread direct mount; the hint and driver-side proximity checks are unchanged.
- The input also fires on release with `down == false`; the addon ignores the release.

## 0.3.1

- Added a CET hotkey fallback for the host’s occupied driver seat. Bind `idwy_share_driver_seat` (“Share the host driver seat (F)”) to F in CET → Bindings.
- The guest CET checks the host’s control state, `Vehicle`/`Wheel` flags, host vehicle, on-foot state, 3.5 m radius and driver-side position, then calls `Game.IDWY_ForceDriverMount()` on the game thread.
- Added a one-time “Press F: shared driver seat” hint per approach.
- The vanilla door choice is refused by NightCoop while the host’s mirror body occupies the seat; the hotkey bypasses it with a direct `MountingFacility.Mount`.
- No redscript interaction wrapper and no NightCoop SDK call on a worker thread.
- The direct-mount helper remains game-thread only.

## 0.3.0

- Removed the redscript `PushActionsToInteractionComponent` wrapper and all NightCoop SDK calls from the interaction path.
- Fixed the guest crash: the wrapper ran on an interaction worker thread, and `NightCoopSdk.PartnerFlags` (`ApiPartnerState`) is game-thread only. NightCoop refused the call and the game crashed. The 0.2.1 diagnostic had injection disabled and still crashed, confirming the SDK thread violation rather than the injected action.
- Kept the vanilla driver-door prompt. The wrapper is gone; the game’s own prompt is used unchanged.
- Kept `Game.IDWY_ForceDriverMount()` as the game-thread direct-mount fallback.
- Kept the `whandle:vehicleBaseObject` fix: the host now logs `plugin=true`.
- Kept the CET native-error logging and SDK share-state publishing used by the direct-mount helper.

## 0.2.1

- Diagnostic build for the host-exit crash. The driver-door choice injection is disabled; the wrapper only logs whether it would inject.
- Redscript diagnostics now use NightCoop's INFO level. The 0.2.0 lines used TRACE, which the NightCoop log filters.
- Fixed `IDWY_SetLocalVehicle`: the native now takes `whandle:vehicleBaseObject` and stores the weak handle's instance. The 0.2.0 `handle:` parameter made CET return nil from the call.
- CET native call failures are logged once per native instead of being silently swallowed.
- Added failure-reason logging to the share-ready helper: session/guest, host mod, share state, host flags, host vehicle mismatch.
- No prompt is injected in this build; it is for crash isolation only.

## 0.2.0

- Fixed CET plugin-native resolution: `Game` is a sol usertype, so the addon now resolves `IDWY_*` through `Game[name]` with `pcall` and caches the result.
- Removed the CET `Override` seat checks. They never installed because CET expects unprefixed global names and reports lookup failures without throwing.
- Added a redscript wrapper on `VehicleComponentPS.PushActionsToInteractionComponent` that restores the driver-door prompt for the host's shared seat. The vanilla `IsNpcPlayingMountingAnimationPrereq.IsFulfilled` is native and cannot be wrapped by redscript.
- The host now publishes `share_driver_seat` through NightCoop's SDK shared state; registration adds `UsesSharedState` and protocol 2.
- Added `Game.IDWY_ForceDriverMount()` as a diagnostic direct `MountingFacility.Mount` fallback.
- Host sharing is disabled for automated vehicles.
- Added plugin-native readiness retries and clearer local-vehicle logging.
- Updated package, install text and validation matrix.

## 0.1.0-spike

- Initial Phase 0 source scaffold.
- RED4ext plugin: hook `vehicle::BaseObject::UpdateVehicleCameraInput`, read local driving input, apply remote input for the cached local vehicle.
- CET addon: NightCoop SDK registration, input packet protocol, host priority selection, guest entry order, static `IsSlotOccupied` overrides for shared driver seat entry.
- Lua protocol and priority tests.
- Runtime package and source bundle scripts.
- Compiled successfully with MinGW-w64 GCC 16.2.0 against the pinned RED4ext.SDK 2.5 commit.
- Plugin exports verified; no MinGW runtime DLL dependency.
- Lua protocol and priority tests pass under Lua 5.1, Lua 5.4 and LuaJIT.
- Runtime package and source bundle built and hash-verified.
- Live co-op testing still pending.
