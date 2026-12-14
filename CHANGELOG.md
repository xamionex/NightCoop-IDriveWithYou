# Changelog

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
