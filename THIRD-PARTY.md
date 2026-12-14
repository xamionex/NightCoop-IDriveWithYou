## Third-party notices and research credit

This repository contains original code. It does not contain the NightCoop core DLL, the NightCoop SDK files, RED4ext binaries, Cyber Engine Tweaks binaries or game assets.

### Runtime dependencies

- **NightCoop** by the NightCoop authors. The SDK is MIT licensed. The core runtime DLL is not part of this source tree and is not redistributed here.
- **RED4ext** by WopsS and contributors. The plugin links against RED4ext.SDK, fetched by CMake from a pinned upstream commit.
- **Cyber Engine Tweaks** by the Cyber Engine Tweaks contributors. The CET addon runs inside it.
- **Cyberpunk 2077** is a trademark of CD PROJEKT S.A. This is an unofficial fan project.

### Technical facts and public research

The vehicle input hook and the game 2.5 input offsets are public modding facts documented by:

- **Immersive Driving** by ArthurHub, GPL-3.0. Used for the fact that `vehicle::BaseObject::UpdateVehicleCameraInput` runs after input computation and for the 2.5 offsets. No source code is copied.
- **Dryverpunk** memory layout notes. Used for the 2.5 field confirmation. No source code is copied.
- **direct_wheel** by natpoh, MIT. Used for the RED4ext hash hook pattern and the confirmation that a native detour can write the vehicle input fields. No source code is copied.
- **Let There Be Flight** by Jack Humbert, MIT. Source of the `UpdateVehicleCameraInput` address hash used by RED4ext.

The NightCoop SDK documents the channel, session, partner and entity reference APIs used here. The SDK header and Lua helper are not copied into this repository.

### Licensing of this project

The custom plugin and CET code in this repository are provided for review and modification by the project owner. No additional license is asserted over third-party software. Check the upstream licenses before redistributing a runtime package.
