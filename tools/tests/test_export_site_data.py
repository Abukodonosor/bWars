"""The site's race data must match what each race can really build."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import export_site_data as esd  # noqa: E402

TAGS = {"SUPL", "ECO", "MUT", "BASE", "DEF", "UPG", "UTL", "HERO"}


class ExportSiteData(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        db = {k: esd.load_dir(k) for k in ("units", "buildings", "mutations", "heroes", "combos")}
        db["super_forms"] = esd.load("evolution/super_forms.json")
        cls.races = {r: esd.export_race(r, f, s, db) for r, f, s in esd.RACES}

    def ids(self, race, kind):
        return {x["id"] for x in self.races[race][kind]}

    def test_species_keep_their_own_units(self):
        self.assertNotIn("yellow_runner", self.ids("red_ants", "units"))
        self.assertNotIn("yellow_tunnel_network", self.ids("red_ants", "buildings"))
        self.assertNotIn("ant_major", self.ids("yellow_ants", "units"))
        self.assertIn("red_fire_spitter", self.ids("red_ants", "units"))

    def test_every_race_has_worker_tree_and_tags(self):
        for race, r in self.races.items():
            self.assertIn(r["worker"], self.ids(race, "units"), race)
            self.assertTrue(r["tree"], race)
            for b in r["buildings"]:
                self.assertIn(b["tag"], TAGS, b["id"])

    def test_red_soldier_override_applies(self):
        soldier = next(u for u in self.races["red_ants"]["units"] if u["id"] == "ant_soldier")
        self.assertEqual(soldier["damage"], 17)


if __name__ == "__main__":
    unittest.main()
