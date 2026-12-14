# NightCoop-IDriveWithYou {version}

**0.3.4 shares a partner's occupied driver seat in either direction.** A guest
can enter the host's car, and the host can enter a guest's car. The car owner
keeps driving priority; the other player drives when the owner is idle. Bind
“Share the driver seat” to a key (F recommended) in CET -> Bindings -> Inputs once. The player
on foot presses F near the driver's side of the partner car; the addon calls the
game-thread direct mount. The vanilla interaction is refused by NightCoop while
a body occupies the seat, so the input is the working entry path.

0.3.4 fixes the 0.3.3 `EntityIsMine` call and adds authority/follower control.
NightCoop's current vehicle leader runs the simulation; the other player's input
is forwarded to it. Priority is owner-first. Protocol 3 requires the same build
on every player.

## Requirements

- Cyberpunk 2077 2.5.
- NightCoop 0.2.2-beta for 2.5 on every player.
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
5. Start the game, load the host world and open CET. Check the CET console for `[IDWY]` lines and confirm the plugin log says the vehicle input hook is installed. The redscript helper logs `[IDWY][reds]` lines to the NightCoop log.

The package ZIP has a `payload` folder at its root. A manual install copies the contents of `payload`, not the `payload` folder itself.

## Use

1. In CET -> Bindings -> Inputs -> NightCoop Driver Seat Share, bind “Share the driver seat” to a key once. F is recommended.
2. Guest entering the host's car: the host gets into its own driver seat and stays there.
3. The guest stands on the driver's side of the host car. A “Press <key>: shared driver seat” hint appears, using the key actually bound.
4. Press the bound key. The addon calls the direct mount, bypassing the vanilla interaction that NightCoop refuses while the seat is occupied.
5. Host entering the guest's car: the guest gets into its own driver seat and stays there. The host stands on the driver's side of the guest car, waits for the “Press <key>: share <name>'s driver seat” hint, and presses the bound key.

The hint follows the current CET bind and updates after a rebind. If the input is unbound, the hint asks for a bind and recommends F. CET does not let a mod set a default binding, so the one-time bind is required.
6. The car owner has driving priority while giving input: the host in the host's car, the guest in the guest's car.
7. When the owner is idle, the other player who is actively driving controls the car.
8. If that player stops, control returns to the owner on the next input.

The vanilla “Get in” prompt may still appear when both players looked at the empty car first. Pressing F works either way; the input calls the direct mount.

## Configuration

Edit `bin/x64/plugins/cyber_engine_tweaks/mods/NightCoopIDriveWithYou/config.lua`.

Important values:

- `share_driver_seat`: opt-in for sharing the occupied driver seat. Default `true`.
- `owner_idle_grace`: seconds before the other player can take over. Default `0.20`.
- `input_deadzone`: input below this is idle. Default `0.05`.
- `send_hz`: follower input send rate. Default `30`.
- `offer_hz`: guest seat offer heartbeat. Default `2.0`.
- `share_radius`: how close a player must be for the direct mount. Default `4.0`.
- `debug`: extra CET console output. Default `true`.

## Logs

- CET `[IDWY]` lines: `authority gate: role=authority own=... leader=... owner=... controller=... order=...`, `follower gate: role=follower own=... leader=... owner=... in_shared=...`, `seat offer on/off`, `share input: direct mount requested peer=N`.
- Plugin log: `detour installed`, `first remote input applied`.
- NightCoop log: `[IDWY][reds] forced driver mount requested for peer N`.

## Uninstall

Delete:

```
red4ext/plugins/NightCoopIDriveWithYou
bin/x64/plugins/cyber_engine_tweaks/mods/NightCoopIDriveWithYou
```

No save data is modified.
