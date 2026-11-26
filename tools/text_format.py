"""Placeholder formatter for player-facing text (descriptions and tooltips).

Text in data never hardcodes numbers: it says "{damage}" and the UI fills the value in from the same
data object, so a balance change can never leave a tooltip lying. docs/TEXT_STYLE.md is the writer's
guide; client/scripts/ui/text_format.gd is the GDScript twin of this module and must behave the same
(tools/tests/test_text_format.py and client/tests/test_text_format.gd pin both to the same cases).

Syntax: {name} or {name|modifier}.
- name is an alias from ALIASES or a dotted path into the data object: cost.minerals, attack.range,
  effects.1.add. A segment effects[type] or effects[type:stat] picks the first effect of that type
  (and stat_mod stat).
- Lookup tries the object itself, then its parent: a hero form falls back to its hero, a level unlock
  to its hero, an ability effect to its ability.
- A value with a <key>_per_level sibling is shown for every rank ("90/145/200") unless a rank is given.
- modifiers: pct (multiplier to percent change: 0.7 -> 30%, 1.12 -> 12%), abs (drop the sign).
"""

from __future__ import annotations

import re

PLACEHOLDER = re.compile(r"\{([a-z_][a-z0-9_.:\[\]]*)(?:\|([a-z_]+))?\}")
SELECTOR = re.compile(r"^([a-z_]+)\[([a-z_]+)(?::([a-z_]+))?\]$")
MODIFIERS = {"pct", "abs"}

# Short names for the common values. Each maps to candidate paths tried in order; the first one present
# wins. A candidate may carry a default modifier ("path|pct"); an explicit modifier replaces it.
ALIASES: dict[str, list[str]] = {
    # Attacks: units and buildings carry attack, heroes base_stats.attack, abilities a damage effect.
    "damage": ["attack.dmg", "base_stats.attack.dmg", "effects[damage].amount"],
    "range": ["range", "attack.range", "base_stats.attack.range"],
    "cooldown": ["cooldown", "attack.cooldown", "base_stats.attack.cooldown"],
    "splash": ["attack.splash_radius", "base_stats.attack.splash_radius"],
    "damage_type": ["attack.damage_type", "base_stats.attack.damage_type"],
    "attack_kind": ["attack.kind", "base_stats.attack.kind"],
    # Body.
    "hp": ["hp", "base_stats.hp"],
    "armor": ["armor", "base_stats.armor"],
    "armor_type": ["armor_type", "base_stats.armor_type"],
    "speed": ["speed", "base_stats.speed"],
    "mana": ["mana", "base_stats.mana"],
    # Ability effects.
    "radius": ["radius"],
    "duration": [
        "duration", "effects[stat_mod].duration", "effects[dot].duration",
        "effects[stun].duration", "effects[root].duration", "effects[hot].duration",
        "effects[heal_zone].duration",
    ],
    "hps": ["hps", "effects[hot].hps", "effects[heal_zone].hps"],
    "threshold": ["autocast_threshold"],
    "heal": ["effects[heal].amount"],
    "dps": ["dps", "effects[dot].dps"],
    "stun": ["effects[stun].duration"],
    "root": ["effects[root].duration"],
    "slow": ["effects[stat_mod:speed].mul|pct"],
    "count": ["count", "effects[spawn_eggs].count", "effects[summon].count"],
    "hatch": ["delay", "effects[spawn_eggs].delay"],
    "life": ["effects[spawn_eggs].duration", "effects[summon].duration"],
    "knockback": ["effects[knockback].distance"],
    # Production and buildings.
    "time": ["time", "build.time", "build_time"],
    "workers": ["build.workers_required"],
    "workers_max": ["build.workers_max"],
    "income": ["income.food"],
    "travel_time": ["tunnel.travel_time"],
    "capacity": ["tunnel.capacity"],
    "gather": ["gather.amount"],
}


class Unresolved(KeyError):
    """A placeholder names a field the data object (and its parent) does not have."""


def placeholders(template: str) -> list[tuple[str, str | None]]:
    """(name, modifier) for every placeholder in template, in order."""
    return [(m.group(1), m.group(2)) for m in PLACEHOLDER.finditer(template)]


def render(template: str, src: dict, level: int = 0, parent: dict | None = None) -> str:
    """Fill every placeholder from src (then parent). level > 0 shows that rank only.

    Raises Unresolved for an unknown field or modifier: the validator turns that into an error, so the
    game never shows a raw "{...}".
    """
    def fill(match: re.Match) -> str:
        return resolve(match.group(1), match.group(2), src, level, parent)
    return PLACEHOLDER.sub(fill, template)


def resolve(name: str, modifier: str | None, src: dict, level: int = 0, parent: dict | None = None) -> str:
    if modifier is not None and modifier not in MODIFIERS:
        raise Unresolved(f"{{{name}|{modifier}}}: unknown modifier (use {', '.join(sorted(MODIFIERS))})")
    candidates = ALIASES.get(name, [name])
    for scope in (src, parent):
        if not isinstance(scope, dict):
            continue
        for cand in candidates:
            path, _, default_mod = cand.partition("|")
            found = _lookup(scope, path)
            if found is None:
                continue
            container, key = found
            ranks = _max_level(src, parent)
            return _format(container, key, modifier or default_mod or None, level, ranks)
    raise Unresolved(f"{{{name}}}: no such field")


def _lookup(obj, path: str):
    """(container, key) holding path's value, or None. The value must be a number, string or cost."""
    node = obj
    container = key = None
    for seg in path.split("."):
        container = node
        sel = SELECTOR.match(seg)
        if sel:
            items = node.get(sel.group(1)) if isinstance(node, dict) else None
            if not isinstance(items, list):
                return None
            node = next((e for e in items if _matches(e, sel.group(2), sel.group(3))), None)
            if node is None:
                return None
            container = key = None
            continue
        if isinstance(node, list) and seg.isdigit():
            if int(seg) >= len(node):
                return None
            key = int(seg)
            node = node[key]
        elif isinstance(node, dict) and seg in node:
            key = seg
            node = node[seg]
        else:
            return None
    if container is None or isinstance(node, bool):
        return None
    if isinstance(node, (int, float, str)) or (isinstance(node, dict) and path.split(".")[-1] == "cost"):
        return container, key
    return None


def _matches(effect, etype: str, stat: str | None) -> bool:
    return isinstance(effect, dict) and effect.get("type") == etype and (stat is None or effect.get("stat") == stat)


def _max_level(src: dict, parent: dict | None) -> int:
    for scope in (src, parent):
        if isinstance(scope, dict) and isinstance(scope.get("max_level"), int) and "effects" in scope:
            return scope["max_level"]
    return 1


def _format(container, key, modifier: str | None, level: int, ranks: int) -> str:
    value = container[key]
    if isinstance(value, dict):
        return cost_text(value)
    if isinstance(value, str):
        return value
    step = container.get(f"{key}_per_level") if isinstance(container, dict) else None
    if isinstance(step, (int, float)) and not isinstance(step, bool) and step != 0 and ranks > 1:
        values = [value + step * i for i in range(ranks)]
        if level > 0:
            return _number(values[min(level, ranks) - 1], modifier)
        return "/".join(_number(v, modifier) for v in values)
    return _number(value, modifier)


def _number(value: float, modifier: str | None) -> str:
    suffix = ""
    if modifier == "pct":
        value, suffix = abs(value - 1) * 100, "%"
    elif modifier == "abs":
        value = abs(value)
    return number_text(value) + suffix


def number_text(value: float) -> str:
    """12 -> "12", 1.5 -> "1.5", 0.75 -> "0.75", 1.2000000001 -> "1.2"."""
    text = f"{round(float(value), 2):.2f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def cost_text(cost: dict) -> str:
    """{"food": 40, "minerals": 50} -> "40 food, 50 minerals"; nothing to pay -> "free"."""
    parts = [f"{number_text(v)} {k}" for k, v in cost.items() if isinstance(v, (int, float)) and v]
    return ", ".join(parts) if parts else "free"
