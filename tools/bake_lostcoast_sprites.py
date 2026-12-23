#!/usr/bin/env python3
"""Bake HL2's muzzle flash materials as GoldSrc sprites for the GameCube.

The engine's temp entities draw a muzzle flash from sprites/muzzleflash1..3.spr
(cl_tent.c R_MuzzleFlash, additive). Lost Coast's flashes are HL2 materials
(materials/effects/muzzleflash1..4.vmt: UnlitGeneric, $additive), so the first
three are written as one-frame additive sprites from their own textures:
the colour on a black field, 8-bit with a palette quantised from the
texture, at most 64 texels a side.

  sprites/muzzleflashN.spr  "IDSP" v2, type 2 (parallel), texFormat 1
                            (additive), one single frame
"""
from __future__ import annotations

import argparse
import struct
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from vpk import open_vpk_roots, read_first  # noqa: E402
import vtf  # noqa: E402

SIDE = 64


def spr(rgb: Image.Image) -> bytes:
	w, h = rgb.size
	q = rgb.quantize(colors=256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
	pal = (q.getpalette() or [])[:768]
	pal += [0] * (768 - len(pal))
	idx = q.tobytes()
	hdr = struct.pack("<4siiifiiifi", b"IDSP", 2, 2, 1, (w * w + h * h) ** 0.5 / 2, w, h, 1, 0.0, 0)
	return hdr + struct.pack("<h", 256) + bytes(pal) + struct.pack("<i4i", 0, -w // 2, h // 2, w, h) + idx


def main() -> int:
	ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
	ap.add_argument("--lostcoast", type=Path, required=True)
	ap.add_argument("--hl2", type=Path, required=True)
	ap.add_argument("--out", type=Path, required=True)
	args = ap.parse_args()
	vpks = open_vpk_roots(sorted(args.lostcoast.glob("*_dir.vpk")) + sorted(args.hl2.glob("*_dir.vpk")))
	(args.out / "sprites").mkdir(parents=True, exist_ok=True)
	for i in (1, 2, 3):
		raw = read_first(vpks, f"materials/effects/muzzleflash{i}.vtf")
		if not raw:
			print(f"  muzzleflash{i}: no texture")
			continue
		img = vtf.decode_vtf(raw, max_side=SIDE)
		rgba = Image.frombytes("RGBA", (img.width, img.height), bytes(img.rgba))
		# additive: alpha (vertex alpha in Source) scales the colour
		r, g, b, a = rgba.split()
		black = Image.new("L", rgba.size, 0)
		rgb = Image.merge("RGB", (Image.composite(r, black, a), Image.composite(g, black, a), Image.composite(b, black, a)))
		data = spr(rgb)
		path = args.out / "sprites" / f"muzzleflash{i}.spr"
		path.write_bytes(data)
		print(f"  {path.name}: {img.width}x{img.height}, {len(data)} bytes")
	# env_smokestack's puffs: particle/SmokeStack.vmt is ParticleSphere, whose
	# DX7 path draws $basetexture particle/SmokeStackFallback translucent with
	# the vertex colour. As an index-alpha sprite the texture's alpha is the
	# index and palette 255 its alpha-weighted colour; the stack's rendercolor
	# tints it when drawn.
	raw = read_first(vpks, "materials/particle/smokestackfallback.vtf")
	if raw:
		img = vtf.decode_vtf(raw, max_side=SIDE)
		w, h = img.width, img.height
		px = bytes(img.rgba)
		tot = sum(px[i + 3] for i in range(0, len(px), 4)) or 1
		mean = [round(sum(px[i + c] * px[i + 3] for i in range(0, len(px), 4)) / tot) for c in range(3)]
		pal = b"".join(bytes((v, v, v)) for v in range(255)) + bytes(mean)
		idx = bytes(px[i + 3] for i in range(0, len(px), 4))
		hdr = struct.pack("<4siiifiiifi", b"IDSP", 2, 2, 2, (w * w + h * h) ** 0.5 / 2, w, h, 1, 0.0, 0)
		data = hdr + struct.pack("<h", 256) + pal + struct.pack("<i4i", 0, -w // 2, h // 2, w, h) + idx
		path = args.out / "sprites" / "lc_smokestack.spr"
		path.write_bytes(data)
		print(f"  {path.name}: {w}x{h} index-alpha, colour {mean}, {len(data)} bytes")
	else:
		print("  lc_smokestack: no texture")
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
