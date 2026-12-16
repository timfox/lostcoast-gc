"""Which map sounds the Lost Coast port plays from the soundscape pack.

The gun break and the fight after it set off ambient_generic sounds through
the map's I/O (sound_gunbreak PlaySound and so on). The pack has room for a
few game sounds next to the soldier's SMG shot, so the ones below, in this
order, are resolved to a wave file each: a soundscript name through the
game's soundscripts (the first wave of a rndwave), a .wav path as it is.

bake_lostcoast_soundscape.py adds the waves to the pack's named sounds;
bake_lostcoast_studio.py gives each ambient_generic an lc_fx entity that
plays its wave when the map says PlaySound.
"""
from __future__ import annotations

import re

# The ambient_generics the port can play, most wanted first.
WANTED = ("sound_gunbreak", "sound_blowfuse_1", "switch_sound", "sound_alarm", "sound_canisters",
	"sound_frontexitblast", "sound_rearexitblast", "sound_lockgate")
# Pack slots for map sounds (the engine names 8 game sounds; the SMG shot has one).
MAX_SOUNDS = 7


def _kv_tokens(text: str):
	for m in re.finditer(r'"([^"]*)"|([{}])|([^\s{}"]+)', re.sub(r"//[^\n]*", "", text)):
		yield m.group(1) if m.group(1) is not None else (m.group(2) or m.group(3))


def _parse(tokens) -> list:
	out = []
	for t in tokens:
		if t == "}":
			return out
		if t == "{":
			continue
		v = next(tokens, None)
		if v == "{":
			out.append((t, _parse(tokens)))
		elif v is not None:
			out.append((t, v))
	return out


def _first_wave(body: list) -> str | None:
	for k, v in body:
		if k.lower() == "wave" and isinstance(v, str):
			return v
		if k.lower() == "rndwave" and isinstance(v, list):
			for kk, vv in v:
				if kk.lower() == "wave" and isinstance(vv, str):
					return vv
	return None


def soundscripts(read) -> dict[str, dict]:
	"""name (lowered) -> {"wave", "volume", "soundlevel"} from every script the
	manifest lists plus the Lost Coast level scripts. read(rel) -> bytes|None."""
	files = ["scripts/level_sounds_lostcoast.txt", "scripts/game_sounds_manifest.txt"]
	man = read("scripts/game_sounds_manifest.txt")
	if man:
		for _k, body in _parse(_kv_tokens(man.decode("latin-1"))):
			if isinstance(body, list):
				files += [v for _kk, v in body if isinstance(v, str)]
	out: dict[str, dict] = {}
	for f in files:
		raw = read(f)
		if not raw or f.endswith("manifest.txt"):
			continue
		for name, body in _parse(_kv_tokens(raw.decode("latin-1"))):
			if not isinstance(body, list) or name.lower() in out:
				continue
			wave = _first_wave(body)
			if wave:
				kv = {k.lower(): v for k, v in body if isinstance(v, str)}
				out[name.lower()] = {"wave": wave, "volume": kv.get("volume", "1"), "soundlevel": kv.get("soundlevel", "")}
	return out


def wave_name(wave: str) -> str:
	"""The sample path as the game code emits it (no sound/, no ^ ) * # marks)."""
	wave = wave.replace("\\", "/")
	while wave[:1] in "*!^)#@<>(}$?":
		wave = wave[1:]
	return wave


def map_sounds(ents: list[dict], read) -> dict[str, str]:
	"""targetname (lowered) -> wave for the wanted ambient_generics that resolve,
	at most MAX_SOUNDS distinct waves."""
	scripts = None
	got: dict[str, str] = {}
	waves: list[str] = []
	for want in WANTED:
		for e in ents:
			if e.get("classname") != "ambient_generic" or (e.get("targetname") or "").lower() != want:
				continue
			msg = e.get("message", "")
			if msg.lower().endswith(".wav"):
				wave = wave_name(msg)
			else:
				if scripts is None:
					scripts = soundscripts(read)
				s = scripts.get(msg.lower())
				if not s:
					print(f"  map sound {want}: no soundscript {msg}")
					continue
				wave = wave_name(s["wave"])
			if wave not in waves:
				if len(waves) >= MAX_SOUNDS:
					continue
				waves.append(wave)
			got[want] = wave
	return got


def reader(vpks, dirs, read_first):
	"""read(rel): a loose file under one of dirs (game folders keep their
	scripts loose), else the first VPK that has it."""
	from pathlib import Path

	def read(rel: str):
		for d in dirs:
			p = Path(d) / rel
			if p.is_file():
				return p.read_bytes()
		return read_first(vpks, rel)
	return read
