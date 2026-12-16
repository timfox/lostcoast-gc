"""Baked prop normals point out of the model (Source meshes wind clockwise)."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))

from bake_lostcoast_props import _corner_normal_ids, oct_normal_table  # noqa: E402


class PropNormals(unittest.TestCase):
	def check_face(self, pts, expected):
		table = oct_normal_table()
		for i in _corner_normal_ids(pts, [(0, 1, 2)]):
			self.assertGreater(sum(a * b for a, b in zip(table[i], expected)), 0.9)

	def test_top_face(self):
		# Clockwise seen from +Z.
		self.check_face([(0, 0, 0), (0, 1, 0), (1, 0, 0)], (0, 0, 1))

	def test_bottom_face(self):
		self.check_face([(0, 0, 0), (1, 0, 0), (0, 1, 0)], (0, 0, -1))


if __name__ == "__main__":
	unittest.main()
