# EulaliaWorks NightCoop-IDriveWithYou

Status: **v0.3.5, compiled, statically checked and live tested.**

0.3.4 fixed the 0.3.3 `EntityIsMine` call: NightCoop's native takes an `EntityID`, not a vehicle object, so the old call returned `nil` and kept the follower gate closed. It also made the seat share direction-neutral: a guest can enter the host's occupied driver seat, and the host can enter a guest's occupied driver seat. The vehicle's owner keeps driving priority; the other player takes over when the owner is idle. NightCoop's current vehicle leader is the simulation authority, and the follower forwards input to it. Live co-op on 2026-12-14 passed in both directions.

0.3.5 makes the hint follow the actual CET bind. `GetBind` returns the key bound to `idwy_share_driver_seat`, so binding V shows “Press V” and rebinding updates the hint. The input label is now “Share the driver seat” without a hardcoded `(F)`. CET has no default-binding API, so a new install still needs one bind in CET -> Bindings -> **Inputs**; F is recommended, and an unbound input shows a bind prompt. Live co-op on 2026-12-14 confirmed the hint follows the bound key and the input fires.

This project lets NightCoop players share an occupied driver seat in either direction and share driving control with an explicit priority order. It is built for the same setup as the Equipment-EX bridge: Cyberpunk 2077 2.5 and NightCoop 0.2.2-beta.

## What it does

- A player standing at the driver door of a partner's occupied car can press the bound share key (F recommended; the hint shows the current bind) to share that driver seat.
- The vehicle's owner has priority while giving driving input: the host in the host's car, the guest in the guest's car.
- When the owner is idle, the other player gets control while actively driving.
- Further occupants, if any, follow by seat-entry order.
- NightCoop's current vehicle leader is the simulation authority. A follower's input is forwarded to the leader and written into the leader's vehicle input fields.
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

Build result on 2026-12-14:

- MinGW-w64 GCC 16.2.0, C++23, static RED4ext SDK and static runtime libraries.
- Plugin DLL: `14041400` bytes, SHA256 `5D98C26D77E387D3BA5E0329CE74C2D293E778C5670F6BAB3C2DAD2E43BDEA55`.
- Runtime package and source bundle are written to `dist/` and the repository root. The build scripts print their final SHA256 values, which are also recorded outside the package.
- Lua protocol and priority tests pass under Lua 5.1, Lua 5.4, Lua 5.5 and LuaJIT.
- Mocked CET smoke tests cover host/guest authority, follower forwarding, owner priority and both entry targets under the same interpreters.
- The redscript file compiles with the game's `engine/tools/scc.exe` against `final.redscripts` and the NightCoop SDK declarations; the game recompiles it on launch.
- Plugin exports `Main`, `Query` and `Supports`. It does not depend on `libwinpthread-1.dll`, `libstdc++-6.dll` or `libgcc_s_seh-1.dll`.

## Test

Planned two-instance co-op tests:

1. Host drives. Guest presses the bound share key (F recommended) at the host's driver door and mounts the shared driver seat.
2. Guest drives. Host presses the bound share key at the guest's driver door and mounts the shared driver seat.
3. A quest that requires entering the shared vehicle counts the second player as inside.
4. Host gives no driving input. The guest accelerates, brakes and steers the host's car.
5. Guest gives no driving input. The host accelerates, brakes and steers the guest's car.
6. The owner presses a driving input while the other player is driving. The owner immediately takes priority in both directions.
7. Two guests enter in order. The first active guest drives; if idle, the second can drive; the first can take over again.
8. Guest exits. The order updates. The owner's control is unaffected.
9. The owner exits the driver seat. NightCoop's normal vehicle handover still works.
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
- NightCoop's current vehicle leader is the simulation authority. If NightCoop hands the lead to the other machine, the mod follows it; the vehicle owner still keeps priority.
- The non-driver body hiding first relies on NightCoop's existing one-player-per-seat behavior. A client-side visibility shim is planned but not implemented yet.
- Shared driving is remote control of the leader's car. Network latency is felt.
- Only throttle, brake and steering are forwarded. Handbrake and other vehicle actions are not part of the spike.
- Other mods that rewrite the same vehicle input fields can conflict. Test load order or disable the overlapping feature.
- Bikes are supported on paper but the one-seat camera and lean behavior need live testing.
- The plugin pins game 2.5 input offsets and the RED4ext hook hash. A game update needs a new port.
- Protocol 3 requires the same 0.3.5 build on every player. NightCoop's `NeededByAll` flag refuses a mixed version.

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
