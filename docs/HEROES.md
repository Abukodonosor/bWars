# Heroes

How heroes level, grow, evolve and unlock new things. All numbers live in `data/heroes/*.json`
(schema `schema/hero.schema.json`); the sim (`sim/heroes.gd`) only runs generic rules. Abilities, casting and
events are in `docs/ABILITIES.md`.

## Levels, XP and skill points
- Levels 1 to 10 (`max_level`). `xp.table` holds the total XP for levels 2..10; both Mothers use the WC3 curve
  200, 500, 900, 1400, 2000, 2700, 3500, 4400, 5400 (each step costs 100 more than the last).
- XP comes from kills, split evenly between the killer's heroes within `xp.radius` of the victim. A unit gives its
  `xp` field, else `unit_base + unit_per_tier * (tier - 1)`; a hero gives `hero_per_level * its level`; neutral
  creeps give `creep_percent` of that.
- Level-difference falloff: XP drops `level_falloff_percent` per level the hero is above the victim (unit level =
  its `level` field, else its tier), never below `min_percent`. With 10% and 20%, a level 10 hero farming tier 1
  creeps gets 20%, so creep camps carry a hero early, not to the cap.
- One skill point per level (10 in total). Regular abilities have 3 ranks at hero levels 1/3/5
  (`ability_level_step` 2); the ultimate has 3 ranks at 6/8/10 (`ultimate_level`). That is 12 ranks for
  10 points: every build skips two ranks, and choosing which is the build.
- The aura is innate and ranks up with level (1/3/5).

## Attributes (WC3 style)
`attributes` gives Strength, Agility and Intelligence a `base` and a `per_level` gain, plus a `primary`.
`attribute_rules` says what a point is worth (WC3 defaults):

| attribute | gives per point |
|---|---|
| Strength | 25 HP, 0.05 HP/s regen |
| Agility | 0.3 armor, 1% attack speed |
| Intelligence | 15 mana, 0.05 mana/s regen |
| primary | +1 attack damage |

`per_level.speed` adds a little move speed each level. With attributes, `base_stats` hp / mana / armor /
attack.dmg are the values *before* attributes.

One place derives everything: `GameData.HeroDef.derived(level, form_bonus)` (integer milli math). The loader bakes
level 1 into the hero's unit definition, so panels, the editor and balance tools see the real level 1 hero, and
`heroes.stats(e)` adds the growth since level 1 plus the current form's bonus. Level-ups and transformations
therefore apply instantly; current HP and mana grow by the same amount as the maximum.

| | primary | level 1 | per level |
|---|---|---|---|
| Queen Ant | Strength | 650 HP, 300 mana, 3 armor, 24 dmg (str 22, agi 12, int 18) | str +2.7, agi +1.5, int +2.0 |
| Matriarch Spider | Intelligence | 575 HP, 330 mana, 3 armor, 26 dmg (str 19, agi 13, int 22) | str +2.0, agi +1.6, int +3.0 |

## Hybrid forms (levels 5 and 10)
`forms` lists transformations by level. Each form is its own unit id (model, size): the hero entity switches
`type_id` in place when its level reaches the form, which the client turns into a transform effect. A form may set
`radius`, `speed_bonus` and `attack` (merged over the base attack: range, splash, kind), relative to the base hero.
Its `attributes` are the bonus while in that form (not stacked across forms, so the apex lists what it keeps),
and its `abilities` are granted for good without skill points. A revived hero comes back in its current form.
Event: `hero_transformed {id, player, from_type, to_type, form, level}`. Form units carry no cost (never trained)
and the tags `hero` and `hero_form`.

| | level 5 | level 10 |
|---|---|---|
| Queen Ant | **Winged Queen** (`hero_queen_ant_hybrid`): +2 str, +6 agi, +0.4 speed, body 0.9; Wing Buffet (hits slow) | **Empress of the Colony** (`hero_queen_ant_apex`): +14 str, +6 agi, +4 int, +0.5 speed, body 1.1; Empress Roar (AoE damage + stun) |
| Matriarch Spider | **Silk Matriarch** (`hero_matriarch_spider_hybrid`): +4 agi, +6 int, range 5, +0.2 speed; Silk Venom (hits poison) | **Brood Mother** (`hero_matriarch_spider_apex`): +10 str, +4 agi, +10 int, range 5 with splash, body 1.2; Cocoon (stun + drain) |

The Queen leans toward a fast, tough frontline Mother; the Matriarch toward a long-reach caster.

## Unlocks (new possibilities, not just numbers)
`unlocks` lists what each level opens. Kinds:

| kind | effect |
|---|---|
| `ability` | a new command or passive, granted for good at rank 1 (no skill point) |
| `choice` | `options`: the player picks one with the learn button, free and final |
| `aura_radius` | `radius_bonus` added to the hero's aura |
| `mutation_speed` | own buildings within `radius` mutate `percent` faster (strongest nearby hero counts) |
| `item_slot` | one more item slot on top of the hero's base `item_slots` (6 at most; docs/ITEMS.md) |
| `revive` | `cost_percent` / `time_percent` added to the revive cost and time (negative = cheaper / faster) |

Queen Ant: the brood mother. Her path is more eggs, a bigger brood and faster mutations.

| level | unlock |
|---|---|
| 2 | Royal Succession: revive 20% cheaper, 25% faster |
| 3 | Soldier Egg: lays an egg that hatches a Soldier Ant |
| 4 | Wider Brood Aura (+2 radius) |
| 5 | **Winged Queen** form; Spitter Egg |
| 6 | Royal Nursery: mutations within 10 finish 30% faster |
| 7 | choice: Regal Carapace (her own +4 armor, +3 HP/s) or Pheromone Trail (allies +12% speed) |
| 8 | Elite Egg: hatches a Major Ant |
| 9 | Royal Satchel: sixth item slot (she starts with 5) |
| 10 | **Empress of the Colony** form; Undying Line: revive another 20% cheaper, 25% faster |

Matriarch Spider: the ambusher. Her path is a wider ambush, hidden broods and a quick return.

| level | unlock |
|---|---|
| 2 | Wider Ambush (+1.5 aura radius) |
| 3 | Trapdoor Sac: hatches a Trapdoor Spider |
| 4 | Silk Pouch: fifth item slot (she starts with 4) |
| 5 | **Silk Matriarch** form; Cocoon Rebirth: revive 40% faster |
| 6 | choice: Web Skin (her own +3 armor, +2 HP/s) or Hunting Call (allies +10% attack speed) |
| 7 | Brood Chamber: mutations within 10 finish 25% faster |
| 8 | Widow Sac: hatches a Black Widow |
| 9 | Silk Pouch II: sixth item slot |
| 10 | **Brood Mother** form; Web of the Apex (+2 aura radius) |

## Client
- Ability bar: the hero's whole path in a fixed order (its 4 abilities, then form and unlock abilities by level,
  then the aura). Locked entries are greyed with "Lv N" and an "Unlocks at level N" tooltip; choice options show
  a free "+" while the pick is open. Hotkeys go to castable slots only: Q W E R are the hero's own four, then
  T D F Z C Y.
- Hero card: form name, level, HP / mana / XP bars, STR / AGI / INT (primary in gold), unspent points, item
  slots and the next unlock.
- `hero_level_up {id, player, level, points, unlocks: [{kind, name}]}` drives the level-up notice and floating
  "Unlocked: ..." text; `hero_transformed` drives "EVOLVED: <form>".

## Sim API (`world.heroes`)
`stats(e)` (attributes and every derived number), `form_of(r)`, `form_type(r)`, `granted_abilities(e)`,
`bar_order(e)`, `unlock_level(e, ability)`, `unlock_path(e)`, `aura_radius_bonus(e)`, `item_slots(r)` (base + unlocks; items: docs/ITEMS.md),
`xp_scale_pct(hero_def, hero_level, victim_level)`, plus the level, learn and revive queries listed in
`docs/ABILITIES.md`. Choices are picked with `Command.learn` (free when the ability is a choice option).
