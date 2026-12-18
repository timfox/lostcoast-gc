# Lost Coast game-code patches

Patches for the engine checkout's `3rdparty/hlsdk-portable` (on top of `52262e60`).
Apply with `git am`. `scripts/build-lostcoastgc.sh` rebuilds the HLSDK archives by itself
when a source or header there was added, removed or changed since they were built.
- 0002: the flashlight drains in 45 seconds and recharges in about 8, like Half-Life 2 (was 2 minutes and 20 seconds).
- 0003: the player spawns holding a real .357 (6 loaded, 12 in reserve), so R fires it (before, the gun on screen was only a picture).
- 0004: no Half-Life 1 ammo icon next to the reserve count (it drew as a 0, so 12 rounds read as 120).
- 0005: the .357 plays its Half-Life 2 gunshot (before, it fired in silence). Needs the soundscape pack rebaked with `tools/bake_lostcoast_soundscape.py`.
- 0006: the .357 reload is audible: the cylinder opens when you press X and spins shut when the rounds are in (before, it reloaded in silence). Needs the soundscape pack rebaked.
- 0007: firing the .357 throws a short warm light on the ground and walls in front of you (before, a shot lit nothing).
- 0008: firing the .357 starts its fire animation (HL1 starts it from the client event this port never runs). Needs engine patch 0004 to be visible.
- 0009: a .357 shot into the beach kicks up sand where it lands (before, bullets passed through the displacement terrain with no effect). Needs engine patch 0005 to be visible.
- 0010: an empty .357 clicks with Half-Life 2's dry-fire sound (before, pulling the trigger on an empty gun was silent). Needs the soundscape pack rebaked.
- 0011: dying and respawning gives you the .357 back (before, the map reloaded and you were unarmed for the rest of the session).
- 0012: "Press A to continue" comes up 1.5 seconds after you die (Half-Life waited out a 4 second animation cap first).
- 0013: the flashlight clicks off when you die (before, it stayed lit on the death screen until you pressed A).
- 0014: after a respawn the .357 is in your hand right away (before, every respawn waited out the 3 s first-boot delay, about 2 s empty-handed).
- 0015: holding L zooms the view in like Half-Life 2's suit zoom and letting go zooms back out (before, L did nothing with the .357). Needs engine patch 0022.
- 0016: you can fire and reload while holding L to zoom (before, the .357 took L for alt fire, so R and X did nothing until you let go). Goes on top of 0015.
- 0017: L is ignored by the death screen (before, holding L kept "Press A to continue" from coming up, and tapping L respawned you).
- 0018: only A continues from the death card. R, X and Z used to reload the beach too, and holding R or Z as you died kept the card from appearing.
- 0019: -gcprofile now splits the player move into stages (checkstuck, categorize, step sound, duck, WalkMove and its traces and slides). Developer tool only; nothing changes in play.
- 0020: walking on open sand is cheaper: when the first slide already covers the whole step, the step-up retry is skipped (saves about 3 ms per walking frame on the sand; at a wall the full check still runs).
