Engine changes for Lost Coast that are not on a pushed engine branch yet.
Apply in order from the root of the xash3d-gc checkout (branch lc-grok-engine) with `patch -p1`.

- 0001: the flashlight (Y) casts a projected cone of light on the world.
- 0002: the flashlight also lights static props (boats, the pier, rocks).
- 0003: the flashlight on props follows the surface angle (N.L): faces turned to the beam are bright, grazing ones dim.
- 0004: the .357 kicks when it fires and swings open when it reloads (the pinned-camera pose used to reset the gun to sequence 0, frame 0 on every draw). Pairs with game-code patch 0008 for the fire animation.
- 0005: sand particles from bullet hits draw as sand-colored puffs (they were 1px additive dots, and pad replays drew none). Pairs with game-code patch 0009.
- 0006: the sand puffs are soft-edged and fade out (they were hard squares that turned black as they faded).
- 0007: the .357 is drawn at HL2's viewmodel FOV of 54 (at the world's 90 the cut-off ends of the sleeves were on screen).
- 0008: no brown smudge hanging over the sea (0005 drew every particle in the map as sand dust; only bullet puffs do now).
- 0009: you can walk around the beach. The player used to spawn buried in the sand with server movement switched off and the camera fixed; now they stand on the sand, move with the stick, and the camera follows once they leave the spawn.
- 0010: walking makes Half-Life 2's sand footsteps (the game code's HL1 step sounds are not on the disc). Needs the soundscape pack rebaked.
- 0011: Z crouches. The GameCube button layout was never applied on this map (it waited for a config.cfg that the map boot does not run), so Z did nothing and L crouched.
- 0012: crouching, jumping or firing on the spawn hands the camera to the player. Before, the view stayed on the opening shot until the first step.
- 0013: walking through the water makes Half-Life 2's slosh footsteps instead of dry sand. Needs the soundscape pack rebaked.
- 0014: wading slows you down, to 65% speed in the deepest part of the cove's shallows, and you speed back up on the sand.
- 0015: sliding along a wall holds you to normal run speed (320 units/s) instead of creeping up to 400.
- 0016: jumping makes a sound when you come down: a thud on the sand, a splash in the cove. The game code only played a landing step after a hard fall.
- 0017: Start pauses and resumes the game.
- 0018: Y on the pause card inverts the up/down look (and no longer clicks the flashlight while paused).
- 0019: the .357 sways with your stride as you run and settles when you stop.
- 0020: you can no longer walk into deep water. The sea has no water volume, so the player used to walk down the seabed and get stuck underneath it; they now stop at the drop-off.
- 0021: once you have died and a press will reload the beach, a "YOU DIED / Press A to continue" card appears.
- 0022: the renderer follows the suit zoom from HLSDK patch 0015, puts the gun away while zoomed and slows the C-stick look to match the magnification.
- 0023: getting hurt flashes the edges of the screen red, stronger for a bigger hit, fading out in under a second. Damage used to change only the health number.
- 0027: pausing silences the beach. Ambient sounds (gulls, surf one-shots) and game sounds hold while paused and carry on at resume.
- 0028: pausing holds an actor's voice line. It stops with the pause screen and carries on from the same word at resume (it used to keep reading underneath).
- 0029: unplugging the controller pauses the game. It stays paused when the controller comes back, until Start is pressed.
- 0030: X on the pause card restarts the beach. It asks once ("Press again to restart"); any other button takes the question back.
