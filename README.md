# EulaliaWorks NightCoop-IDriveWithYou

Status: **v0.4.3, compiled and statically checked. The 0.3.4 seat sharing, 0.3.5 bind hint and 0.4.0 first-in priority are live tested; 0.4.2 was local tested and showed NightCoop refusing the handover; the 0.4.3 handover bridge is pending live testing.**

0.3.4 fixed the 0.3.3 `EntityIsMine` call: NightCoop's native takes an `EntityID`, not a vehicle object, so the old call returned `nil` and kept the follower gate closed. It also made the seat share direction-neutral: a guest can enter the host's occupied driver seat, and the host can enter a guest's occupied driver seat. The vehicle's owner keeps driving priority; the other player takes over when the owner is idle. NightCoop's current vehicle leader is the simulation authority, and the follower forwards input to it. Live co-op on 2026-12-14 passed in both directions.

0.3.5 makes the hint follow the actual CET bind. `GetBind` returns the key bound to `idwy_share_driver_seat`, so binding V shows “Press V” and rebinding updates the hint. The input label is now “Share the driver seat” without a hardcoded `(F)`. CET has no default-binding API, so a new install still needs one bind in CET -> Bindings -> **Inputs**; F is recommended, and an unbound input shows a bind prompt. Live co-op on 2026-12-14 confirmed the hint follows the bound key and the input fires.

0.3.6 made the seat hint appear only while the other player was the vehicle's priority owner and the active controller. The host on foot reads the offered guest's authority control state, so both entry directions use the same driving check.

0.4.0 changes priority to seat-entry order in the shared driver seat: the first entrant has top priority, then the other occupants by entry time. Vehicle ownership no longer forces priority. Entry uses a shared-time seat stamp (`E2|<ms>`, protocol 4), and the authority sorts the order oldest first. The build also adds `perf_log` timings and a `proximity_checks` switch, and the hint/target checks are cached, rate-limited and hysteretic.

0.4.1 added in-game toggles for the active-driver claim test and the priority HUD, and fixed seat entry while the partner is parked at the wheel. The driving check now gates only the hint, so the direct mount stays armed while the partner is seated and sharing or offering the seat. The manual claim toggle from 0.4.1 is replaced by the automatic active-driver lead in 0.4.2.

0.4.2 makes the active-driver lead automatic. When the non-owner is the selected shared-seat controller, the addon clears NightCoop's `claim_wait_driver` data flag; if NightCoop hands over the wheel, that player's game simulates the car locally, so steering, collisions and vehicle audio are local and the other client follows a mirror. The flag is restored when control moves to another player, the local player stops driving or the shared seat ends. Bindable inputs are now only “Share the driver seat” and “Toggle priority notifications (diagnostic)”. The gate logs include raw throttle/brake/steer values and the claim state. New config: `active_driver_lead = true` and `lead_delay = 0.20`; `claim_wait` is removed.

0.4.3 adds the NightCoop handover bridge in the RED4ext plugin. Local 0.4.2 tests showed the guest taking the wheel and the host refusing it (`peer 1 took the wheel of the mirror, but our player drives — refused`), so the partner reverted to a mirror. The plugin now validates and hooks the NightCoop 0.2.2 refusal path at RVA `0x5ea608` to accept the active shared driver's handover, and the mirror take path at RVA `0x5b7930` to stop the old owner automatically retaking the wheel while the partner remains the active controller. CET publishes the active shared driver through `IDWY_SetSharedDriver`. The bridge is symmetric, only applies while our shared driver seat is active, validates instruction bytes before attaching, and falls back to the remote-input path if the NightCoop build does not match. No NightCoop DLL file is replaced.

This project lets NightCoop players share an occupied driver seat in either direction and share driving control with an explicit priority order. It is built for the same setup as the Equipment-EX bridge: Cyberpunk 2077 2.5 and NightCoop 0.2.2-beta.

## What it does

- A player standing at the driver door of a partner's occupied car can press the bound share key (F recommended; the hint shows the current bind) to share that driver seat. The hint appears only while the partner is the first entrant and is actively driving; pressing the key still enters the seat while the partner is parked at the wheel.
- The first player to enter the shared driver seat has priority while giving driving input.
- When the first entrant is idle, the next entrant gets control while actively driving.
- Further occupants follow by seat-entry order.
- NightCoop's current vehicle leader is the simulation authority. A follower's input is forwarded to the leader and written into the leader's vehicle input fields. The active shared driver is made the leader automatically when NightCoop accepts the wheel claim, so that player simulates the car locally.
- v1 scope is cars and bikes with a player at the wheel, host or guest. NPC-driven cars and AVs keep NightCoop's normal behavior.

## Requirements

- Cyberpunk 2077 2.5.
- NightCoop 0.2.2-beta for 2.5, installed on every player.
- RED4ext, installed by NightCoop.
- Cyber Engine Tweaks, installed on every player.
- The same version of this mod on every player. The NightCoop SDK registration flag is `NeededByAll`.

The Equipment-EX bridge is optional. This spike does not replace `NightCoop.dll`, so the bridge and its patched DLL can stay installed.

## Install

Install the release ZIP with Vortex or Amethyst, or copy the contents of the ZIP's `payload` folder into the game folder that contains `bin`, `r6` and `red4ext`. Install it on every player.

The final game paths are:

```
red4ext/plugins/NightCoopIDriveWithYou/NightCoopIDriveWithYou.dll
bin/x64/plugins/cyber_engine_tweaks/mods/NightCoopIDriveWithYou/init.lua
bin/x64/plugins/cyber_engine_tweaks/mods/NightCoopIDriveWithYou/protocol.lua
bin/x64/plugins/cyber_engine_tweaks/mods/NightCoopIDriveWithYou/priority.lua
bin/x64/plugins/cyber_engine_tweaks/mods/NightCoopIDriveWithYou/config.lua
r6/scripts/NightCoopIDriveWithYou/NightCoopIDriveWithYouShare.reds
```

If the Equipment-EX bridge is installed, keep it installed. This spike does not patch the NightCoop DLL, so no DLL replacement is needed.

## Build

The plugin is built separately from the package. Compilation is intentionally not required for reading the source.

On Linux with MinGW:

```sh
./tools/build_plugin_mingw.sh
```

On Windows with Visual Studio:

```powershell
./tools/build_plugin.ps1
```

The MinGW build writes `build-mingw/bin/NightCoopIDriveWithYou.dll`. The Visual Studio build writes `build/bin/NightCoopIDriveWithYou.dll` (or the configured build directory).

Then package:

```sh
python3 build_mod_package.py --plugin-dll build-mingw/bin/NightCoopIDriveWithYou.dll
```

Build result on 2026-12-15:

- MinGW-w64 GCC 16.2.0, C++23, static RED4ext SDK and static runtime libraries.
- Plugin DLL: `14049438` bytes, SHA256 `3140B21DA4944BC7EAAA9E5608A072A763063341D713F7C9CD3BA5FCED863B5B`.
- Runtime package: `dist/NightCoop-IDriveWithYou-v0.4.3.zip`
- Source bundle: `NightCoop-IDriveWithYou-Source-v0.4.3.zip`
- The build scripts print the final package and source bundle SHA256 values; the release hashes are also recorded outside the package.
- Lua protocol and priority tests pass under Lua 5.1, Lua 5.4, Lua 5.5 and LuaJIT.
- Mocked CET smoke tests cover host/guest authority, follower forwarding, first-entrant priority, both entry targets, the priority toggle, automatic active-driver claim and shutdown restore under the same interpreters.
- The redscript file compiles with the game's `engine/tools/scc.exe` against `final.redscripts` and the NightCoop SDK declarations; the game recompiles it on launch.
- Plugin exports `Main`, `Query` and `Supports`. It does not depend on `libwinpthread-1.dll`, `libstdc++-6.dll` or `libgcc_s_seh-1.dll`.

## Test

Planned two-instance co-op tests:

1. Host drives. Guest presses the bound share key (F recommended) at the host's driver door and mounts the shared driver seat.
2. Guest drives. Host presses the bound share key at the guest's driver door and mounts the shared driver seat.
3. A quest that requires entering the shared vehicle counts the second player as inside.
4. Host gives no driving input. The guest accelerates, brakes and steers the host's car.
5. Guest gives no driving input. The host accelerates, brakes and steers the guest's car.
6. The first entrant presses a driving input while the other player is driving. The first entrant immediately takes priority in both directions.
7. Two guests enter in order. The first active guest drives; if idle, the second can drive; the first can take over again.
8. Guest exits. The order updates. The first entrant's control is unaffected.
9. The first entrant exits the driver seat. NightCoop's normal vehicle handover still works.
10. Car and bike. NPC-driven quest car and AV are untouched.
11. Equipment-EX bridge installed and active. No new NightCoop or RED4ext errors.
12. Session end and save load. No stuck remote input.

See `VALIDATION.md` for the full matrix.

## Known limitations

- The 0.2.0/0.2.1 guest crash was caused by the redscript interaction wrapper calling NightCoop's game-thread SDK from an interaction worker thread. 0.3.5 has no interaction wrapper.
- The vanilla driver-door prompt is built by the game. When a partner is already seated, NightCoop refuses the vanilla mount request: “our player is not let into seat_front_left … where the body of peer 0 is”. The CET input bypasses that refused choice and calls the direct mount.
- Register the CET input `idwy_share_driver_seat` (“Share the driver seat”) at CET → Bindings → **Inputs**, and bind it once (F recommended). It is registered at root level; it will not appear if the registration is inside `onInit`. The in-game hint reads the current bind through CET `GetBind`; if unbound, it asks for a bind. CET has no default-binding API.
- The input only fires on the driver’s side of the partner vehicle and within 3.5 m; the passenger side is excluded. A rear-left door is not distinguished from the driver door yet.
- The direct-mount helper is game-thread only and uses NightCoop's SDK safely. Do not call it from a worker thread.
- NightCoop's current vehicle leader is the simulation authority. If NightCoop hands the lead to the other machine, the mod follows it; the first entrant still keeps priority.
- The non-driver body hiding first relies on NightCoop's existing one-player-per-seat behavior. A client-side visibility shim is planned but not implemented yet.
- When NightCoop does not hand over the wheel, shared driving remains remote control of the leader's car and network latency is felt.
- Only throttle, brake and steering are forwarded. Handbrake and other vehicle actions are not part of the spike.
- Other mods that rewrite the same vehicle input fields can conflict. Test load order or disable the overlapping feature.
- Bikes are supported on paper but the one-seat camera and lean behavior need live testing.
- The plugin pins game 2.5 input offsets and the RED4ext hook hash. A game update needs a new port.
- Protocol 4 requires the same 0.4.3 build on every player. NightCoop's `NeededByAll` flag refuses a mixed version.
- The handover bridge is automatic and symmetric for the active shared driver. Its NightCoop 0.2.2 RVAs are validated at load; a different NightCoop build disables the bridge and keeps the remote-input follower path. Host takeover hands control back through the controller change and the same bridge; if NightCoop does not reclaim within its handover pause, the logs show the pending handover.

## Source layout

```
src/plugin/                 RED4ext plugin
src/cet/                    Cyber Engine Tweaks addon
src/r6/scripts/             redscript direct-mount helper
tests/                      Lua protocol, priority and mocked CET tests
tools/                      Plugin build helpers
packaging/                  Installer text and templates
```

See `HOW-IT-WORKS.md`, `VALIDATION.md` and `THIRD-PARTY.md`.
