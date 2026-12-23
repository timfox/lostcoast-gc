#!/usr/bin/env python3
"""Bake the map's entity I/O (Source's logic entities and their outputs) for
the GameCube game code's lc_io director (lostcoast_npcs.cpp CLCIO).

GoldSrc has no entity I/O. The map's scripted moments after the cliff path
(the squads' templates, the cannon bolt, the door ambush, the gunship and
the dropship) are chains of logic_relays, logic_timers, math_counters,
logic_cases, triggers and point_templates. This bakes those entities and
their outputs into one small text file the director runs as Source's event
queue does: a fired output waits its delay, then sends its input to every
entity of the target name. Inputs the director cannot run itself go to the
game entity of that name (squads, soldiers, effects), or are logged once.

Format (one entity a line, its outputs on the lines after it):
	LCIO 1
	n <name|-> <class> <flags> <a> <b> [<x0> <y0> <z0> <x1> <y1> <z1> [<tx> <ty> <tz> <fov> <looktime> <timeout>]]
	o <output> <target> <input> <param|-> <delay> <times>
classes: relay timer counter case auto once multi look template maker ent
flags: 1 start disabled
relay a/b: -
timer a/b: refire time, or the random lower/upper bounds (b > 0)
counter a/b: min, max
once/multi a: wait (multi)
"""
from __future__ import annotations

import argparse
import re
import struct
from pathlib import Path

CLASSES = {
	"logic_relay": "relay", "logic_timer": "timer", "math_counter": "counter", "logic_case": "case",
	"logic_auto": "auto", "trigger_once": "once", "trigger_multiple": "multi", "trigger_look": "look",
	"point_template": "template", "npc_template_maker": "maker",
}
# Chains the GameCube game code already runs as one entity of its own:
# the fisherman's scenes (monster_lc_fisherman) and the town shelling
# (lc_cannon). Outputs to these names are dropped.
OWNED = re.compile(r"^(lcs_fisherman|fisherman|cannon_fire|cannister_\d+$|npcmaker_fisherman|"
	r"trigger_fisherman|speaker_nag|seagull|counter_combinedeath|combine_death_case|e3_start|fade_intro|blackout|"
	r"hook3_prop|maker_harpoon|keys$|tonemap_controller)")
# The canister templates are the director's: lc_cannon fires a template's
# OnEntitySpawned with its shot, which turns on that canister's smoke stack
# and (5 s later) its fire in the town.
# ...and the end of the map is the director's: the fisherman's Kill at the
# monastery, his second maker by the gate, and the outro scenes (lc_scene),
# whose OnCompletion fades out and ends the game.
ENDING = {"fisherman", "npcmaker_fisherman_post", "lcs_fisherman_outro1", "lcs_fisherman_outro2"}


def owned(name: str) -> bool:
	return bool(OWNED.match(name)) and name not in ENDING


def entities(bsp: Path) -> list[dict]:
	d = bsp.read_bytes()
	off, ln = struct.unpack_from("<ii", d, 8)
	text = d[off:off + ln].decode("latin-1", "replace")
	out = []
	for b in re.findall(r"\{[^{}]*\}", text):
		pairs = re.findall(r'"([^"]+)"\s+"([^"]*)"', b)
		e = {k: v for k, v in pairs}
		e["__out"] = [(k, v) for k, v in pairs if k.lower().startswith("on") and "," in v]
		out.append(e)
	return out


def brush_box(bsp_bytes: bytes, e: dict):
	m = e.get("model", "")
	if not m.startswith("*"):
		return None
	off, _ln = struct.unpack_from("<ii", bsp_bytes, 8 + 14 * 16)
	v = struct.unpack_from("<6f", bsp_bytes, off + int(m[1:]) * 48)
	o = [float(x) for x in (e.get("origin", "0 0 0").split() + ["0", "0", "0"])[:3]]
	return [v[i] + o[i % 3] for i in range(6)]


def tok(s: str) -> str:
	s = s.strip().lower().replace(" ", "_")
	return s if s else "-"


def bake(bsp: Path, out: Path) -> None:
	ents = entities(bsp)
	raw = bsp.read_bytes()
	by_name: dict[str, list[dict]] = {}
	for e in ents:
		if e.get("targetname"):
			by_name.setdefault(e["targetname"].lower(), []).append(e)
	lines = ["LCIO 1"]
	nodes = nouts = dropped = 0
	for e in ents:
		cls = e.get("classname", "")
		name = e.get("targetname", "").lower()
		if name and owned(name):
			continue
		outs = []
		for k, v in e["__out"]:
			p = [x.strip() for x in v.split(",")]
			while len(p) < 5:
				p.append("")
			if not p[0] or owned(p[0].lower()):
				dropped += 1
				continue
			try:
				delay = float(p[3] or 0)
				times = int(float(p[4] or -1))
			except ValueError:
				delay, times = 0.0, -1
			outs.append(f"o {k.lower()} {tok(p[0])} {tok(p[1])} {tok(p[2])} {delay:g} {times}")
		kind = CLASSES.get(cls)
		if not kind:
			# Any other entity with outputs (OnDeath of a soldier, OnEndSequence
			# of a scripted_sequence...): the director keeps its outputs, the
			# game entity of that name fires them.
			if not outs or not name:
				continue
			kind = "ent"
		elif kind in ("once", "multi", "look") and not outs:
			continue
		# A trigger the player does not touch (spawnflag 1 "clients" off:
		# the gun bolt's, which only its physbox sets off) keeps its outputs
		# for the game entity that stands in for what does touch it.
		if kind in ("once", "multi") and not int(e.get("spawnflags", "0") or 0) & 1:
			if not name:
				continue
			kind = "ent"
		flags = 1 if e.get("StartDisabled", "0") == "1" else 0
		a = b = 0.0
		extra = ""
		if kind == "timer":
			if e.get("UseRandomTime", "0") == "1":
				a, b = float(e.get("LowerRandomBound", 0) or 0), float(e.get("UpperRandomBound", 0) or 0)
			else:
				a = float(e.get("RefireTime", 0) or 0)
		elif kind == "counter":
			a, b = float(e.get("min", 0) or 0), float(e.get("max", 0) or 0)
			flags |= 2 if e.get("StartDisabled", "0") == "1" else 0
		elif kind in ("once", "multi", "look"):
			box = brush_box(raw, e)
			if not box:
				continue
			a = float(e.get("wait", 1) or 0) if kind == "multi" else -1.0
			extra = " " + " ".join(f"{c:g}" for c in box)
			if kind == "look":
				tgt = (by_name.get(e.get("target", "").lower()) or [None])[0]
				if not tgt:
					continue
				t = tgt.get("origin", "0 0 0")
				extra += f" {t} {e.get('FieldOfView', '0.9')} {e.get('LookTime', '0.5')} {e.get('Timeout', '0')}"
				a = -1.0 if int(e.get("spawnflags", "0") or 0) & 128 == 0 else -1.0
		elif kind == "case":
			pass
		elif kind == "maker":
			a = float(e.get("MaxNPCCount", 1) or 1)
			b = float(e.get("SpawnFrequency", 0) or 0)
		lines.append(f"n {name or '-'} {kind} {flags} {a:g} {b:g}{extra}")
		lines.extend(outs)
		nodes += 1
		nouts += len(outs)
	dst = out / "scripts" / "lc" / f"{bsp.stem.lower()}.lcio"
	dst.parent.mkdir(parents=True, exist_ok=True)
	(out / f"{bsp.stem.lower()}.lcio.txt").write_text("\n".join(lines) + "\n")
	dst.write_bytes(pack(lines))
	print(f"  entity I/O: {nodes} entities, {nouts} outputs ({dropped} to the fisherman/cannon dropped), "
		f"{dst.stat().st_size} bytes -> {dst}")


KINDS = ["relay", "timer", "counter", "case", "auto", "once", "multi", "look", "template", "maker", "ent"]


def pack(lines: list[str]) -> bytes:
	"""The text above as the director's tables, big-endian (the console's
	order), used in place from one allocation (the heap has ~70 KB free in
	pieces when the map's entities spawn; 28 KB of text did not load).

	header: "LCIO" u16 2, u16 nodes, outs, trigs, tgtwords, poolbytes
	node (20 B): u16 name, u8 class, u8 flags, i16 trig, u16 out0, u16 nout, u16 0, f32 a, f32 b
	out (16 B): u16 output, target, input, param, f32 delay, i16 times, u16 targets
	trig (48 B): f32 box[6], f32 look[6] (target xyz, fov, looktime, timeout)
	targets: u16 count, then that many node indices (wildcards resolved here)
	pool: the strings, NUL-terminated
	"""
	pool = bytearray(b"-\0")
	offs: dict[str, int] = {"-": 0}

	def S(x: str) -> int:
		if x not in offs:
			offs[x] = len(pool)
			pool.extend(x.encode("latin-1") + b"\0")
		return offs[x]

	nodes, outs, trigs = [], [], []
	for ln in lines[1:]:
		w = ln.split()
		if w[0] == "n":
			f = [float(x) for x in w[3:]]
			trig = -1
			if len(f) >= 9:
				box = f[3:9]
				look = f[9:15] if len(f) >= 15 else [0.0] * 6
				trig = len(trigs)
				trigs.append(box + look)
			nodes.append([w[1], KINDS.index(w[2]), int(f[0]), trig, len(outs), 0, f[1], f[2]])
		elif w[0] == "o":
			outs.append(w[1:])
			nodes[-1][5] += 1
	names = [n[0] for n in nodes]
	tgt_words: list[int] = []
	tgt_at: dict[str, int] = {}

	def T(pat: str) -> int:
		if pat not in tgt_at:
			if pat.endswith("*"):
				hit = [i for i, nm in enumerate(names) if nm.startswith(pat[:-1])]
			else:
				hit = [i for i, nm in enumerate(names) if nm == pat]
			tgt_at[pat] = len(tgt_words)
			tgt_words.extend([len(hit)] + hit)
		return tgt_at[pat]

	b = bytearray()
	body_n = b"".join(struct.pack(">HBBhHHHff", S(n[0]), n[1], n[2], n[3], n[4], n[5], 0, n[6], n[7]) for n in nodes)
	body_o = b"".join(struct.pack(">HHHHfhH", S(o[0]), S(o[1]), S(o[2]), S(o[3]), float(o[4]), int(o[5]), T(o[1])) for o in outs)
	body_t = b"".join(struct.pack(">12f", *t) for t in trigs)
	body_w = b"".join(struct.pack(">H", x) for x in tgt_words)
	if len(body_w) % 4:
		body_w += b"\0\0"
	b += b"LCIO" + struct.pack(">HHHHHH", 2, len(nodes), len(outs), len(trigs), len(body_w) // 2, len(pool))
	b += body_n + body_o + body_t + body_w + bytes(pool)
	return bytes(b)


def main() -> int:
	ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	ap.add_argument("--map", type=Path, required=True)
	ap.add_argument("--out", type=Path, required=True, help="studio bake dir (scripts/lc/ goes under it)")
	args = ap.parse_args()
	bake(args.map, args.out)
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
