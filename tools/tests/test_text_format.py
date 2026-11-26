"""Tests for tools/text_format.py, the placeholder resolver behind every tooltip.

client/tests/test_text_format.gd runs the same cases against the GDScript twin; keep them in step.
"""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import text_format as tf  # noqa: E402

UNIT = {
    "id": "ant_spitter", "hp": 120, "armor": 0, "speed": 3.0,
    "attack": {"kind": "ranged", "dmg": 15, "range": 4.5, "cooldown": 1.3, "splash_radius": 0.6, "damage_type": "acid"},
    "cost": {"food": 0, "minerals": 0},
}
ABILITY = {
    "id": "formic_spray", "max_level": 3, "range": 5.0, "radius": 2.0, "cooldown": 10, "mana": 90,
    "cooldown_per_level": -2,
    "effects": [
        {"type": "damage", "amount": 90, "amount_per_level": 55},
        {"type": "stat_mod", "stat": "armor", "add": -2, "add_per_level": -1, "duration": 8},
        {"type": "stat_mod", "stat": "speed", "mul": 0.7, "duration": 3},
    ],
}
HERO = {
    "id": "queen", "max_level": 10, "base_stats": {"hp": 100, "attack": {"dmg": 2, "range": 1.0}},
    "forms": [{"level": 5, "id": "winged", "attack": {"range": 5.0}}],
}
BUILDING = {
    "id": "forge", "cost": {"food": 50, "minerals": 140}, "build": {"workers_required": 2, "workers_max": 4, "time": 40},
    "tunnel": {"travel_time": 4, "capacity": 3}, "income": {"food": 30},
}


class ResolveTest(unittest.TestCase):
    def test_aliases_on_a_unit(self):
        self.assertEqual(tf.render("{damage} {damage_type} dmg, range {range}, every {cooldown}s", UNIT),
                         "15 acid dmg, range 4.5, every 1.3s")
        self.assertEqual(tf.render("splash {splash}, {hp} HP", UNIT), "splash 0.6, 120 HP")

    def test_dotted_paths(self):
        self.assertEqual(tf.render("{attack.range} / {cost.minerals}", UNIT), "4.5 / 0")
        self.assertEqual(tf.render("{effects.1.duration}s", ABILITY), "8s")

    def test_per_level_values_show_every_rank(self):
        self.assertEqual(tf.render("{damage} damage", ABILITY), "90/145/200 damage")
        self.assertEqual(tf.render("{cooldown}s", ABILITY), "10/8/6s")

    def test_level_picks_one_rank(self):
        self.assertEqual(tf.render("{damage}", ABILITY, level=2), "145")
        self.assertEqual(tf.render("{damage}", ABILITY, level=9), "200")  # clamped to the top rank

    def test_effect_selector_and_modifiers(self):
        self.assertEqual(tf.render("{effects[stat_mod:armor].add|abs}", ABILITY), "2/3/4")
        self.assertEqual(tf.render("{slow}", ABILITY), "30%")
        self.assertEqual(tf.render("{effects[stat_mod:speed].mul|pct}", ABILITY), "30%")
        self.assertEqual(tf.render("{duration}", ABILITY), "8")  # first effect with a duration

    def test_pct_of_a_bonus(self):
        aura = {"max_level": 3, "effects": [{"type": "stat_mod", "stat": "damage", "mul": 1.1, "mul_per_level": 0.05}]}
        self.assertEqual(tf.render("+{effects[stat_mod:damage].mul|pct}", aura), "+10%/15%/20%")

    def test_parent_fallback(self):
        form = HERO["forms"][0]
        self.assertEqual(tf.render("range {range}, {damage} dmg, level {level}", form, parent=HERO),
                         "range 5, 2 dmg, level 5")
        effect = ABILITY["effects"][1]
        self.assertEqual(tf.render("{add|abs} armor for {duration}s, {radius} wide", effect, parent=ABILITY),
                         "2/3/4 armor for 8s, 2 wide")

    def test_building_aliases_and_cost(self):
        self.assertEqual(tf.render("{workers}-{workers_max} workers, {time}s, {cost}", BUILDING),
                         "2-4 workers, 40s, 50 food, 140 minerals")
        self.assertEqual(tf.render("{travel_time}s, {capacity} at once, +{income} food", BUILDING),
                         "4s, 3 at once, +30 food")
        self.assertEqual(tf.render("{cost}", UNIT), "free")

    def test_heal_aliases(self):
        heal = {"max_level": 1, "autocast_threshold": 60,
                "effects": [{"type": "heal", "amount": 20}, {"type": "hot", "hps": 5, "duration": 8}]}
        self.assertEqual(tf.render("{heal} now, {hps}/s for {duration}s, below {threshold}%", heal),
                         "20 now, 5/s for 8s, below 60%")

    def test_unknown_field_raises(self):
        with self.assertRaises(tf.Unresolved):
            tf.render("{heal}", UNIT)
        with self.assertRaises(tf.Unresolved):
            tf.render("{attack}", UNIT)  # an object, not a value
        with self.assertRaises(tf.Unresolved):
            tf.render("{effects.7.amount}", ABILITY)

    def test_unknown_modifier_raises(self):
        with self.assertRaises(tf.Unresolved):
            tf.render("{damage|double}", UNIT)

    def test_text_without_placeholders_is_unchanged(self):
        self.assertEqual(tf.render("Plain words, no braces.", UNIT), "Plain words, no braces.")

    def test_placeholders_lists_names_and_modifiers(self):
        self.assertEqual(tf.placeholders("{damage} and {slow|pct}"), [("damage", None), ("slow", "pct")])

    def test_number_text(self):
        self.assertEqual([tf.number_text(v) for v in (12, 1.5, 0.75, 1.2000000001, 2.0, -0.0)],
                         ["12", "1.5", "0.75", "1.2", "2", "0"])


if __name__ == "__main__":
    unittest.main()
