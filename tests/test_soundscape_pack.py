"""The soundscape pack names the sounds the game code plays itself."""
import struct
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from bake_lostcoast_soundscape import (  # noqa: E402
    GAME_SOUNDS,
    game_sound_hash,
    gcs_header,
    sound_tables,
)


class SoundscapePackTests(unittest.TestCase):
    def test_footsteps_are_named(self):
        for n in range(1, 5):
            self.assertIn(f"player/footsteps/sand{n}.wav", GAME_SOUNDS)
            self.assertIn(f"player/footsteps/slosh{n}.wav", GAME_SOUNDS)

    def test_smg_hash_matches_the_engine_walk(self):
        # FNV-1a, ASCII lower, after skipping a leading * ! ^ ) #.
        # weapons/smg1/npc_smg1_fire1.wav == 0xceef0e80
        self.assertEqual(game_sound_hash(GAME_SOUNDS[0]), 0xCEEF0E80)
        self.assertEqual(game_sound_hash("*!" + GAME_SOUNDS[0]), 0xCEEF0E80)
        self.assertNotEqual(game_sound_hash("@" + GAME_SOUNDS[0]), 0xCEEF0E80)

    def test_header_word_six_is_the_named_count(self):
        hdr = gcs_header(2, 3, 4, 5, 64, 128, 1)
        self.assertEqual(len(hdr), 32)
        words = struct.unpack(">8I", hdr)
        self.assertEqual(words[0], 0x47435353)  # "GCSS"
        self.assertEqual(words[1] & 0xFFFF, 2)  # n_ent
        self.assertEqual(words[2] >> 16, 3)  # n_rule
        self.assertEqual(words[2] & 0xFFFF, 4)  # n_wave
        self.assertEqual(words[3] >> 16, 5)  # n_ref
        self.assertEqual(words[3] & 0xFFFF, 22050)  # rate
        self.assertEqual(words[4], 64)
        self.assertEqual(words[5], 128)
        self.assertEqual(words[6] >> 16, 1)  # n_named

    def test_named_hash_sits_where_the_loader_seeks(self):
        wave_b, name_b = sound_tables([(0, 100)], list(GAME_SOUNDS))
        n_wave = 1
        # soundscape_gamecube.c: skip ((n*12+31)&~31) - n*12, then read hashes.
        skip = ((n_wave * 12 + 31) & ~31) - n_wave * 12
        blob = wave_b + name_b
        got = struct.unpack_from(">I", blob, n_wave * 12 + skip)[0]
        self.assertEqual(got, 0xCEEF0E80)
        self.assertEqual(len(name_b), 4 * len(GAME_SOUNDS))

    def test_flashlight_click_is_named(self):
        _wave_b, name_b = sound_tables([(0, 100)] * len(GAME_SOUNDS), list(GAME_SOUNDS))
        got = struct.unpack(f">{len(GAME_SOUNDS)}I", name_b)
        # the hash the engine logged when the click was missing
        self.assertIn(0x16FCB695, got)

    def test_revolver_shots_are_named(self):
        _wave_b, name_b = sound_tables([(0, 100)] * len(GAME_SOUNDS), list(GAME_SOUNDS))
        got = struct.unpack(f">{len(GAME_SOUNDS)}I", name_b)
        for n in (2, 3):
            self.assertIn(game_sound_hash(f"weapons/357/357_fire{n}.wav"), got)

    def test_revolver_reload_is_named(self):
        _wave_b, name_b = sound_tables([(0, 100)] * len(GAME_SOUNDS), list(GAME_SOUNDS))
        got = struct.unpack(f">{len(GAME_SOUNDS)}I", name_b)
        for name in ("reload1", "spin1"):
            self.assertIn(game_sound_hash(f"weapons/357/357_{name}.wav"), got)

    def test_revolver_dry_fire_is_named(self):
        _wave_b, name_b = sound_tables([(0, 100)] * len(GAME_SOUNDS), list(GAME_SOUNDS))
        got = struct.unpack(f">{len(GAME_SOUNDS)}I", name_b)
        self.assertIn(game_sound_hash("weapons/pistol/pistol_empty.wav"), got)

    def test_use_deny_is_named(self):
        _wave_b, name_b = sound_tables([(0, 100)] * len(GAME_SOUNDS), list(GAME_SOUNDS))
        got = struct.unpack(f">{len(GAME_SOUNDS)}I", name_b)
        # the hash the engine logged when B was silent
        self.assertIn(0xBEC1AC0B, got)


if __name__ == "__main__":
    unittest.main()
