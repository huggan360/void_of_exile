"""Small terrain fixtures for intersecting roads; no full world bake needed."""
import unittest

import numpy as np

import bake_surface as bake


class RoadJunctions(unittest.TestCase):
    def setUp(self):
        self.old_size = bake.N, bake.HALF
        bake.N, bake.HALF = 256, 128
        self.world = bake.World()
        for field in ("rel", "water"):
            setattr(self.world, field, np.zeros((256, 256), np.float32))
        for field in ("flags", "material", "occupied"):
            setattr(self.world, field, np.zeros((256, 256), np.uint8))
        self.world.land = np.ones((256, 256), bool)
        self.world.json = {"beams": [], "stairs": []}

    def tearDown(self):
        bake.N, bake.HALF = self.old_size

    def test_new_junction_preserves_existing_road_and_grades_approaches(self):
        w = self.world
        bake.carve_path(w, [(-110, 0), (110, 0)], 3, bake.M_ROAD_COBBLE,
                        bake.F_ROAD, 0.25, profile=[20, 20])
        old = w.rel.copy()
        first = (w.flags & bake.F_ROAD) != 0
        bake.carve_path(w, [(0, -110), (0, 110)], 2, bake.M_GRAVEL_ROAD,
                        bake.F_ROAD, 0.25)
        np.testing.assert_array_equal(w.rel[first], old[first])
        line = w.rel[20:236, 128]
        self.assertLessEqual(float(np.abs(np.diff(line)).max()), 0.51)
        self.assertEqual(float(w.rel[bake.pix(0, 0)]), 20.0)

    def test_junction_uses_bridge_deck_instead_of_bed(self):
        w = self.world
        w.water[:, 122:134] = bake.SEA + 4
        bake.carve_path(w, [(-100, 0), (100, 0)], 3, bake.M_ROAD_COBBLE,
                        bake.F_ROAD, 0.2)
        at = bake.pix(0, 0)
        self.assertTrue(w.flags[at] & bake.F_BRIDGE)
        self.assertAlmostEqual(float(w.road_levels[at]), 5.0)
        self.assertEqual(float(w.rel[at]), 0.0)
        bake.carve_path(w, [(0, -100), (0, 100)], 2, bake.M_GRAVEL_ROAD,
                        bake.F_ROAD, 0.2)
        self.assertAlmostEqual(float(w.road_levels[at]), 5.0)

    def test_record_keeps_the_last_endpoint(self):
        record = {}
        bake.carve_path(self.world, [(0, 0), (17, 0)], 2, bake.M_ROAD_COBBLE,
                        bake.F_ROAD, 0.2, record=record)
        self.assertEqual(record["points"][-1], [17.0, 0.0])

    def test_bridge_approach_does_not_raise_a_town_plaza(self):
        w = self.world
        w.rel[:] = 4.0
        w.flags[110:146, 110:146] = bake.F_TOWN
        w.material[110:146, 110:146] = bake.M_FAN_COBBLE
        plaza = w.flags == bake.F_TOWN
        w.water[:, 205:215] = bake.SEA + 9.0
        bake.carve_path(w, [(0, 0), (110, 0)], 3, bake.M_ROAD_COBBLE,
                        bake.F_ROAD, 0.2)
        np.testing.assert_array_equal(w.rel[plaza], np.full(plaza.sum(), 4.0))


if __name__ == "__main__":
    unittest.main()
