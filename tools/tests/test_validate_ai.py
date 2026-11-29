"""Bot data rules in tools/validate.py (data/ai, docs/BOT.md)."""

from __future__ import annotations

import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(TOOLS_DIR))

import validate  # noqa: E402

REPO = TOOLS_DIR.parent


class BotDataTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp())
        self.data = self.tmp / "data"
        shutil.copytree(REPO / "data", self.data)

    def tearDown(self) -> None:
        shutil.rmtree(self.tmp)

    def _edit(self, rel: str, fn) -> None:
        path = self.data / rel
        obj = json.loads(path.read_text())
        fn(obj)
        path.write_text(json.dumps(obj))

    def _errors(self) -> list[str]:
        return validate.validate_data(self.data, REPO / "schema").errors

    def test_shipped_bot_data_is_valid(self) -> None:
        self.assertEqual(self._errors(), [])

    def test_build_step_must_name_a_faction_building(self) -> None:
        self._edit("ai/plans/ants.json",
                   lambda o: o["personalities"]["balanced"]["build_order"].append({"build": "spider_house"}))
        self.assertTrue(any("not a ants building" in e for e in self._errors()))

    def test_step_needs_exactly_one_action(self) -> None:
        self._edit("ai/plans/ants.json",
                   lambda o: o["personalities"]["balanced"]["build_order"].append({"supply": 3}))
        self.assertTrue(any("exactly one of build / hero / expand" in e for e in self._errors()))

    def test_unknown_personality_is_rejected(self) -> None:
        self._edit("ai/plans/ants.json", lambda o: o["personalities"].update({"sneaky": {"army": {"melee": 10}}}))
        self.assertTrue(any("unknown personality 'sneaky'" in e for e in self._errors()))

    def test_unknown_role_is_rejected(self) -> None:
        self._edit("ai/plans/ants.json", lambda o: o["personalities"]["balanced"]["army"].update({"flyer": 10}))
        self.assertTrue(any("flyer" in e for e in self._errors()))

    def test_hero_skills_belong_to_the_faction_hero(self) -> None:
        self._edit("ai/plans/ants.json", lambda o: o["hero_skills"].append("matriarch_web_snare"))
        self.assertTrue(any("not an ability of a ants hero" in e for e in self._errors()))

    def test_evolve_is_for_fighters(self) -> None:
        self._edit("ai/plans/ants.json",
                   lambda o: o["personalities"]["balanced"]["evolve"].update({"mut_ant_worker_to_soldier": 10}))
        self.assertTrue(any("evolve is for fighters" in e for e in self._errors()))

    def test_crew_is_bounded_by_build_slots(self) -> None:
        house = json.loads((self.data / "buildings" / "ants" / "ant_house.json").read_text())
        crew = house["build"]["workers_max"] + 1  # crews are per race, so read the slot count
        self._edit("ai/plans/ants.json",
                   lambda o: o["personalities"]["balanced"]["build_order"].append({"build": "ant_house", "crew": crew}))
        self.assertTrue(any("build slots" in e for e in self._errors()))

    def test_map_reveal_only_on_the_hardest_difficulty(self) -> None:
        def edit(arr):
            for d in arr:
                if d["id"] == "easy":
                    d["reveal_map"] = True
        self._edit("ai/difficulties/difficulties.json", edit)
        self.assertTrue(any("reveal_map" in e for e in self._errors()))

    def test_unknown_ai_folder_is_an_error(self) -> None:
        (self.data / "ai" / "misc").mkdir()
        (self.data / "ai" / "misc" / "x.json").write_text("{}")
        self.assertTrue(any("cannot tell the data type" in e for e in self._errors()))


if __name__ == "__main__":
    unittest.main()
