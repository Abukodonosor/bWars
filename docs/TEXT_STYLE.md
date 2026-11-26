# Game text: style guide and placeholder vocabulary

Owner: Agent N (game text). Every player-facing string in `data/` follows this page, and
`python3 tools/validate.py` enforces the mechanical parts.

## Which text goes where

| field | where | job | limit |
|---|---|---|---|
| `description` | units, buildings, heroes, hero forms, abilities, mutations, status effects | 1-2 sentences: what it is and its role, with flavour from the real insect | 160 chars |
| `tooltip` | the same | the gameplay lines: what it does, numbers, good and bad against, how to use it, counters, requirements | 320 chars |
| `description` | hero `unlocks[]` (optional) | what the unlock gives | 160 chars |
| `term` / `short` / `long` | `data/glossary.json` | a game term: name, one-line definition, full explanation | 40 / 160 / 900 chars |

Limits are measured **after** placeholders are filled, with every ability rank shown ("90/145/200"),
so the longest case always fits the HUD tooltip.

**Status effects** (buffs and debuffs) are the ability effects that leave something on a unit:
`stat_mod`, `dot`, `stun`, `root`, `ground_flyer`, `burrow`, `stealth`, `reveal`, `hot`, `heal_zone`. Each such effect
carries its own `description` (what the status does, starting with its name: "Corroded: ...") and
`tooltip` (how to play around it). The buff bar shows the ability's name as the title.

## Writing rules

- **Plain English, printable ASCII only.** No Cyrillic, no smart quotes, no em dashes or ellipsis
  characters. Use `:` `;` `,` and `-` instead.
- **No hardcoded numbers.** Every number comes from a placeholder, so balance changes can never
  leave a tooltip lying. The validator rejects any digit outside `{...}`. Write numbers that are not
  data as words ("two of them") only when they can never drift; prefer rephrasing.
- **Description = identity, tooltip = play.** The description names the thing and ties it to the real
  bug (Black Garden Ant workers, formic acid, trapdoor lids, black widow neurotoxin, stag beetle
  mandibles). The tooltip says what it does, then `Good against ...`, `Weak against ...`, then how to
  get it ("Mutate a Worker Ant in the Chitin Forge", "Requires the Evolution Spire").
- **Match the damage table.** "Good against" must agree with `data/combat/damage_table.json`:
  pierce shreds light, chitin cracks armored and buildings, acid melts buildings, poison eats light
  and medium but barely scratches armored and buildings, bite is the all-rounder.
- **Mark what is not in the game yet** as "planned" (Bees, research upgrades, fog of war, the
  Trapdoor's ambush bonus). Never describe a mechanic the sim does not run as if it worked.
- **Names in prose** are the display `name` of the thing ("Chitin Forge", not `ant_chitin_forge`).
- **Second person, present tense, short sentences.** "Place it next to a far resource field", not
  "This building can be placed ...".
- **Seconds** are written as `{cooldown}s`; distances are bare world units (`range {range}`).

## Placeholders

Syntax: `{name}` or `{name|modifier}`. The UI fills them from the same data object the text sits in.
Lookup order: the object itself, then its parent (a hero form or unlock falls back to its hero, a status
effect to its ability). An unknown name is a validation error; the game would show it raw.

**Paths.** Any dotted path into the object works: `{cost.minerals}`, `{build.workers_required}`,
`{attack.range}`, `{tunnel.capacity}`, `{forms.0.level}`, `{effects.1.min_level}`, `{attributes.agi}`.
`effects[type]` picks the first effect of that type and `effects[stat_mod:stat]` the first stat_mod of
that stat: `{effects[stat_mod:armor].add}`, `{effects[stat_mod:attack_speed].mul|pct}`.

**Aliases** (first path present wins):

| alias | resolves to |
|---|---|
| `{damage}` | `attack.dmg`, `base_stats.attack.dmg`, `effects[damage].amount` |
| `{range}` | `range`, `attack.range`, `base_stats.attack.range` |
| `{cooldown}` | `cooldown`, `attack.cooldown`, `base_stats.attack.cooldown` |
| `{splash}` | `attack.splash_radius` (also on a hero's `base_stats`) |
| `{damage_type}` / `{attack_kind}` | `attack.damage_type` / `attack.kind` |
| `{hp}` `{armor}` `{armor_type}` `{speed}` `{mana}` | the top-level field, else `base_stats.<field>` |
| `{radius}` | `radius` |
| `{duration}` | `duration`, else the first stat_mod / dot / stun / root / hot / heal_zone effect's `duration` |
| `{hps}` | `hps`, `effects[hot].hps`, `effects[heal_zone].hps` (healing per second) |
| `{threshold}` | `autocast_threshold` (autocast heals allies below this % HP) |
| `{heal}` | `effects[heal].amount` |
| `{dps}` | `dps`, `effects[dot].dps` |
| `{stun}` / `{root}` | `effects[stun].duration` / `effects[root].duration` |
| `{slow}` | `effects[stat_mod:speed].mul` with `pct` (0.7 -> "30%") |
| `{count}` | `count`, `effects[spawn_eggs].count`, `effects[summon].count` |
| `{hatch}` / `{life}` | egg `delay` / spawned unit life (`duration`) |
| `{knockback}` | `effects[knockback].distance` |
| `{time}` | `time` (mutations), `build.time` (buildings), `build_time` (units) |
| `{workers}` / `{workers_max}` | `build.workers_required` / `build.workers_max` |
| `{income}` | `income.food` |
| `{travel_time}` / `{capacity}` | `tunnel.travel_time` / `tunnel.capacity` |
| `{gather}` | `gather.amount` |
| `{cost}` | the whole cost: "40 food, 50 minerals" (zeros skipped, "free" when empty) |

**Modifiers:** `pct` turns a multiplier into a percent change (`0.7` -> `30%`, `1.12` -> `12%`), `abs`
drops the sign (`-2` -> `2`). Write the sign yourself: `-{effects[stat_mod:armor].add|abs} armor`.

**Ranks.** A value with a `<key>_per_level` sibling on an ability shows every rank, "90/145/200";
the UI passes the current rank to show one value. Hero stats before attributes (`base_stats.hp`) are not
what players see; do not quote them for heroes.

**Numbers** print without trailing zeros: `12`, `1.5`, `0.75`.

## Implementation (for the UI: Agent I)

- `client/scripts/ui/text_format.gd` is the runtime formatter. The UI must call it instead of
  printing `description`/`tooltip` raw, or players see `{damage}`:
  - `TextFormat.text(kind, id, field, rank)` for `"unit"`, `"building"`, `"mutation"`, `"hero"`,
    `"ability"` (rank 0 = every rank; pass the learned rank on the ability bar).
  - `TextFormat.form_text(hero_id, form_id, field)` for hybrid forms (hero card, "EVOLVED" notice).
  - `TextFormat.effect_text(ability_id, effect_index, field, rank)` for the buff bar; the
    `buff_applied` event's key is `<ability>#<effect index>`.
  - `TextFormat.render(template, src, rank, parent)` for anything else, e.g. an unlock's description
    with the hero's raw entry (`TextFormat.entry("hero", id)`) as parent.
  - `TextFormat.glossary(id)` / `glossary_entries()` read `data/glossary.json` for the help panel
    (`help_panel.gd` CONCEPTS can move there) and for keyword hover text.
- It reads the raw JSON once (cached) because placeholders name data fields, not sim fields. Species
  overrides are not applied yet anywhere, so text shows the base faction values.
- `tools/text_format.py` is the same resolver in Python; `tools/validate.py` uses it to prove every
  placeholder resolves and every filled text fits. Change both together;
  `tools/tests/test_text_format.py` and `client/tests/test_text_format.gd` hold the same cases.
- Mutations have no `name`; show "<from> to <to>" or the target unit's name as the title.
