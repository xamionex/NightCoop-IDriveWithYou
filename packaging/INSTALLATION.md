# NightCoop-IDriveWithYou {version}

**0.4.4 shares a partner's occupied driver seat in either direction.** A guest
can enter the host's car, and the host can enter a guest's car. The first player
to enter the shared driver seat has priority; the next entrant drives when the
first is idle. Vehicle ownership does not add priority. Bind “Share the driver
seat” to a key (F recommended) in CET -> Bindings -> Inputs once. The player
on foot presses the bound key near the driver's side of the partner car; the
addon calls the game-thread direct mount. The vanilla interaction is refused by
NightCoop while a body occupies the seat, so the input is the working entry
path.

0.4.0 added seat-entry priority with shared-time stamps and protocol 4.
0.4.1 kept the direct mount armed while the partner is parked at the wheel and
added the priority-notification toggle. 0.4.2 made the active shared driver
request the NightCoop wheel automatically. 0.4.3 adds a validated runtime
handover bridge in the plugin so the host accepts the partner as the local
driver and the old owner does not immediately retake the wheel. The active
driver simulates the car locally (steering, collision and audio) while the
other player follows a mirror. 0.4.4 makes all diagnostics silent by default
and opt-in with an empty `debug.flag` next to `init.lua`; `perf_log` now
defaults to `false` and also requires `debug.flag`. 0.4.4 targets
NightCoop 0.2.3-beta for 2.51. Every player needs the same build.

## Requirements

- Cyberpunk 2077 2.51.
- NightCoop 0.2.3-beta for 2.51 on every player.
- RED4ext and Cyber Engine Tweaks on every player.
- The same version of this mod on every player.

The Equipment-EX bridge is optional and can stay installed. This package does
not replace `NightCoop.dll`.

## Amethyst or Vortex

1. Close the game.
2. Install this ZIP. There are no FOMOD variants.
3. Deploy Mods and fully restart the game.

## Manual

1. Close the game.
2. Copy the contents of the package's `payload` folder into the game folder that contains `bin`, `r6` and `red4ext`.
3. Confirm these files exist:

```
red4ext/plugins/NightCoopIDriveWithYou/NightCoopIDriveWithYou.dll
bin/x64/plugins/cyber_engine_tweaks/mods/NightCoopIDriveWithYou/init.lua
bin/x64/plugins/cyber_engine_tweaks/mods/NightCoopIDriveWithYou/protocol.lua
bin/x64/plugins/cyber_engine_tweaks/mods/NightCoopIDriveWithYou/priority.lua
bin/x64/plugins/cyber_engine_tweaks/mods/NightCoopIDriveWithYou/config.lua
r6/scripts/NightCoopIDriveWithYou/NightCoopIDriveWithYouShare.reds
```

4. Install the same package on every player.
5. Start the game, load the host world and open CET. Diagnostics are silent by default. To verify diagnostics, create an empty `debug.flag` next to `init.lua` and restart or reload the mod; CET then logs `[IDWY]` lines and the plugin log records the input hook and handover bridge. The redscript helper emits no diagnostic lines.

The package ZIP has a `payload` folder at its root. A manual install copies the contents of `payload`, not the `payload` folder itself.

## Use

1. In CET -> Bindings -> Inputs -> NightCoop Driver Seat Share, bind “Share the driver seat” to a key once. F is recommended. Bind “Toggle priority notifications (diagnostic)” if you want the priority HUD toggle.
2. Guest entering the host's car: the host gets into its own driver seat and drives. The hint only appears while the host is the first entrant and is driving.
3. The guest stands on the driver's side of the host car. While the host is driving, a “Press <key>: shared driver seat” hint appears, using the key actually bound.
4. Press the bound key. The addon calls the direct mount, bypassing the vanilla interaction that NightCoop refuses while the seat is occupied.
5. Host entering the guest's car: the guest gets into its own driver seat and drives. While the guest is driving, the host stands on the driver's side of the guest car, waits for the “Press <key>: share <name>'s driver seat” hint, and presses the bound key.
6. The first entrant has driving priority while giving input.
7. When the first entrant is idle, the next entrant who is actively driving controls the car.
8. If that player stops, control returns to the first entrant on the next input.

The hint follows the current CET bind and updates after a rebind. If the input is unbound, the hint asks for a bind and recommends F. CET does not let a mod set a default binding, so the one-time bind is required.

0.4.3 makes the active-driver handover automatic. There is no claim toggle to bind or press. When the selected shared-seat controller is the partner, the addon publishes the handover target through `IDWY_SetSharedDriver`, the plugin accepts NightCoop's handover on the host side and blocks the old owner's retake while the partner remains the active controller. The driver simulates the car locally and the other player sees a mirror. When control moves back to the other player, the target changes and the vehicle hands back. If the NightCoop 0.2.3 handover bytes do not match, the plugin stays quiet by default and keeps the remote-input path; with `debug.flag` present it logs that the bridge is disabled. Bind “Toggle priority notifications (diagnostic)” to hide or show the priority HUD.

The hint appears only while the partner is the first entrant and is actively driving. The direct mount stays armed while the partner is at the wheel and sharing or offering the seat, so pressing the key while the partner is parked still mounts the shared seat.

The vanilla “Get in” prompt may still appear when both players looked at the empty car first. The CET input stays armed while the partner is at the wheel; the hint appears only while the partner is driving as the first entrant. Use the vanilla prompt for empty cars and passenger seats.

## Configuration

Edit `bin/x64/plugins/cyber_engine_tweaks/mods/NightCoopIDriveWithYou/config.lua`.

Important values:

- `share_driver_seat`: opt-in for sharing the occupied driver seat. Default `true`.
- `first_idle_grace`: seconds before the next entrant can take over. Default `0.20`.
- `hint_hz`: seat hint refresh rate. Default `5.0`.
- `perf_log`: diagnostic CET section timings, once per second. Default `false`; only runs when `debug.flag` is also present.
- `proximity_checks`: set false to disable the hint and direct-mount target while keeping the mod registered. Default `true`.
- `active_driver_lead`: automatically clear NightCoop's `claim_wait_driver` flag while a non-owner is the active shared driver. Default `true`; set `false` to keep the original owner-led remote-input path.
- `lead_delay`: seconds the local player must be the active controller before the wheel claim is armed. Default `0.20`.
- `priority_notifications`: show the “You have driving priority” HUD messages. Default `true`; the diagnostic priority-notification toggle flips it at runtime.
- `input_deadzone`: input below this is idle. Default `0.05`.
- `send_hz`: follower input send rate. Default `30`.
- `offer_hz`: guest seat offer heartbeat. Default `2.0`.
- `share_radius`: how close a player must be for the direct mount. Default `4.0`.

## Diagnostics

Diagnostics are silent by default. Without `debug.flag` next to `init.lua`, CET prints no `[IDWY]` console lines, the RED4ext plugin writes no log lines, and the redscript helper emits no `[IDWY][reds]` lines. When off, the addon also skips frame timing, the per-second gate counter queries and error string formatting.

To opt in, create an empty file named `debug.flag` next to `init.lua` in `bin/x64/plugins/cyber_engine_tweaks/mods/NightCoopIDriveWithYou/` and restart the game or reload the mod. The addon reads the flag at `init.lua` load time and checks the working directory as a fallback. Once the plugin resolves, CET calls `IDWY_SetDebugLogging(true)` so the same flag enables the plugin log.

Set `perf_log = true` in `config.lua` for per-second section timings. It defaults to `false` and only runs when `debug.flag` is present. Do not ship or commit `debug.flag`.

## Logs

With `debug.flag` present:

- CET `[IDWY]` lines: `authority gate: role=authority own=... leader=... first=... controller=... order=...`, `follower gate: role=follower own=... leader=... first=... in_shared=...`, `share target: peer=... veh=...`, `perf: frames=... update=... hint=...`, `seat offer on/off`, `share input: direct mount requested peer=N`.
- Plugin log: `detour installed`, `first remote input applied`, `NightCoop handover bridge installed`, `[idwy:hook] shared driver local=... driver=... accept_peer=... block_retake=...`, `[idwy:nc] claim_wait_driver off/on`.
- CET log: `handover target: local=... driver=...`.

Without `debug.flag`, none of these diagnostic lines are written. The redscript helper has no diagnostic log lines.

## Uninstall

Delete:

```
red4ext/plugins/NightCoopIDriveWithYou
bin/x64/plugins/cyber_engine_tweaks/mods/NightCoopIDriveWithYou
```

No save data is modified.
