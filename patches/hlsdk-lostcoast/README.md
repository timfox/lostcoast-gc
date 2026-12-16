# Lost Coast game-code patches

Patches for the engine checkout's `3rdparty/hlsdk-portable` (on top of `52262e60`).
Apply with `git am`, then rebuild with the engine's
`HLSDK_GAMECUBE_GAMEDIR=lostcoast scripts/hlsdk-gamecube-build.sh` before building the disc;
the disc build reuses existing HLSDK archives.
- 0002: the flashlight drains in 45 seconds and recharges in about 8, like Half-Life 2 (was 2 minutes and 20 seconds). Rebuild the HLSDK archive after applying.
