EulaliaWorks NightCoop-IDriveWithYou {version}

0.4.4 lets a NightCoop player share a partner's occupied driver seat in either
direction: a guest can enter the host's car, and the host can enter a guest's
car. The first player to enter the shared driver seat has priority; the next
entrant drives when the first is idle. Vehicle ownership does not add priority.
Bind "Share the driver seat" to a key (F recommended) in CET ->
Bindings -> Inputs once. The hint follows the bound key; CET has no default binding. The hint appears only while the partner is the first entrant and is driving; the key still enters the seat while the partner is parked at the wheel. See VALIDATION.md for the test steps.

0.4.0 added seat-entry priority with shared-time stamps and protocol 4. 0.4.1
added the priority-notification toggle and fixed parked seat entry. 0.4.2 made
the active driver request the wheel automatically. 0.4.3 adds a validated
runtime handover bridge so the active driver owns local simulation and the old
owner does not retake the wheel. 0.4.4 makes diagnostics silent by default and
opt-in with an empty debug.flag next to init.lua; perf_log defaults to false
and also requires debug.flag. 0.4.4 targets NightCoop
0.2.3-beta for 2.51. Every player needs the same build.

Lets NightCoop players share an occupied driver seat while a partner is in it.

Requirements:
- Cyberpunk 2077 2.51
- NightCoop 0.2.3-beta for 2.51
- RED4ext
- Cyber Engine Tweaks
- The same version of this mod on every player

Install:
Use Vortex/Amethyst, or copy the contents of the package's payload folder
into the game folder that contains bin, r6 and red4ext.

This package does not replace NightCoop.dll. The Equipment-EX bridge can stay installed.

Diagnostics are silent by default. Create an empty debug.flag next to init.lua
and restart or reload the mod to enable [IDWY] CET and plugin diagnostics.
Set perf_log = true in config.lua for per-second timings while debug.flag is present.

Read INSTALLATION.md for configuration and usage.
