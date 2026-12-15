# Lost Coast game-code patches

Patches for the engine checkout's `3rdparty/hlsdk-portable` (on top of `52262e60`).
Apply with `git am`, then rebuild with the engine's
`HLSDK_GAMECUBE_GAMEDIR=lostcoast scripts/hlsdk-gamecube-build.sh` before building the disc;
the disc build reuses existing HLSDK archives.
