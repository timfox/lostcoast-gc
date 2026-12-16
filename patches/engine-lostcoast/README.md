Engine changes for Lost Coast that are not on a pushed engine branch yet.
Apply in order from the root of the xash3d-gc checkout (branch lc-grok-engine) with `patch -p1`.

- 0001: the flashlight (Y) casts a projected cone of light on the world.
- 0002: the flashlight also lights static props (boats, the pier, rocks).
- 0003: the flashlight on props follows the surface angle (N.L): faces turned to the beam are bright, grazing ones dim.
