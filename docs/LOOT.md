# Loot

There is no inventory and no equipment in Bug Wars. Loot is **pickups**: kills, cleared camps and map caches drop
them on the ground, and a unit that walks over one (or is right-clicked onto it) consumes it on the spot. Numbers
live in `data/loot/*.json` (schema `schema/pickup.schema.json`) and `data/loot_tables/*.json`
(`schema/loot_table.schema.json`); the sim is `sim/loot_defs.gd` (definitions) and `sim/loot.gd` (runtime).
`python3 tools/validate.py` checks both.

## Kinds
| kind | `amount` means | other fields | effect path |
|---|---|---|---|
| meat | HP healed (over `duration` s; instant when 0) | `food` for the picker's owner | heal-over-time buff (`hot`), so the healers' anti-sustain rules apply |
| poison | venom damage per second on each charged hit | `hits`, `duration` (charge lifetime), `hit_duration` (one hit's burn, default 3), `max_hits` | venom charge on the unit; each primary hit lays a `dot` buff |
| xp (essence) | experience | `picked_by: hero` for hero-only cores | heroes: `heroes.add_xp` (levels, unlocks, forms); other units: evolution XP (below) |
| nectar | mana | | added to mana, capped at max |
| resin | armor | `duration` | `stat_mod armor` buff |
| spore | move speed percent | `duration` | `stat_mod speed` buff |
| crystal | minerals for the owner | | |

Every pickup also has `name`, `description`, `tooltip` (`{amount}`, `{duration}`, `{food}`, `{hits}` and
`{hit_duration}` are filled in by `world.loot.tooltip(id)`), `icon`, `icon_color` (glow), `scale` (model size),
`rarity`, `weight` (default weight in pools), `despawn` (seconds on the ground, default 60) and `magnet_radius`
(world units from the picker's body, default 1).

**Buffs stack like ability buffs.** The loader turns every buff pickup into a hidden passive ability with the
pickup's id, so its effect goes through the existing buff and derived-stat path: flat armor adds, percent speed
combines with the other percent modifiers, and the same pickup again **refreshes** its buff unless the pickup
says `stacks` (then up to `max_stacks` copies). Different pickups always combine. `abilities.buffs_of(e)` lists
them (ability id = pickup id), so the buff bar needs nothing new.

**Venom** is one charge per unit. The same vial again adds `hits` (up to `max_hits`) and refreshes the time; a
different vial replaces the charge when it is at least as strong, otherwise it only refreshes the time. Each
primary hit (melee strike or projectile, not splash) spends one hit. Only units with an attack can pick poison.

**Evolution XP.** Essence picked up by a non-hero unit is banked per unit (`world.loot.evolution_xp(e)`, event
`evolution_xp`). It is the hook for the evolution system on `feat/evolution-tree`, which has no experience yet:
when it does, it should read (or take over) this counter.

## Who picks it up
Each tick, for every pickup in id order:
1. A unit sent with a right-click (`Command.pickup`) takes it once its body is within the magnet radius. Any new
   order cancels the walk.
2. Otherwise the best eligible unit within the magnet radius takes it: **preferred** units first (for essence,
   heroes below max level; for meat, wounded units), then the nearest (edge distance), then the lowest id.

Eligible = a player's live unit (not a creep), not hidden, burrowed or in a tunnel; nectar needs a unit with mana,
poison a unit with an attack, `picked_by: hero` a hero. Any player's units can grab loot, the enemy's too: fight
over it. Pickups are not entities: no footprint, no collision, not selectable or targetable.

## What drops
- **Kills:** when a unit is killed by another player's unit (creeps included as victims), its table rolls at the
  death spot. The table is the one listing the unit id, else the highest `priority` table listing one of its tags
  (`tag:x`) or its tier (`tier:n`). No killer (expiry, own kills) means no loot.
- **Camps and caches:** `world.drop_loot("camp:hard", pos)`, `world.drop_loot("cache:small", pos)` or a table id
  rolls that table.
- **Map items, triggers:** `world.spawn_pickup(id, pos)`.
- `drops` roll every entry once (`chance` percent, `count` copies), exactly like Agent M's creep `drops`
  (`{item, chance}` becomes `{pickup, chance}`). `pool` then makes `rolls` weighted picks (`weight`, default the
  pickup's own; `nothing_weight` for empty rolls). Several pickups from one roll spread on a small ring.
- All rolls use the world's seeded rng in event order: the same seed and commands give the same loot.

**Agent M merge notes.** Keep one roller, `sim/loot.gd`: remove the item roll and the pickup list from
`neutral.gd` (`_drop`, `_collect_pickups`, `hero_items`, `item_capacity`, `BASE_ITEM_SLOTS`, `HeroRecord.items`).
Tag each creep `creep_<size>` (tiny, small, medium, large, huge) so the `loot_creep_*` tables apply, or give a
creep its own table by unit id, and call `world.drop_loot("camp:<difficulty>", camp centre)` on `camp_cleared`.
Their item ids map to pickups roughly as honeydew, blood vial and royal jelly to meat and nectar; stingers, glands
and tails to poison; shells and plates to resin; wings and legs to spores; relics and horns to essence and crystal.

## Pickups
| id | name | kind | rarity | effect | weight | icon | colour | scale |
|---|---|---|---|---|---|---|---|---|
| `loot_meat_scrap` | Meat Scrap | meat | common | heals 60 over 4 s, +5 food | 40 | `icon_loot_meat_scrap` | `#c8553d` | 0.6 |
| `loot_meat_chunk` | Meat Chunk | meat | uncommon | heals 150 over 6 s, +10 food | 20 | `icon_loot_meat_chunk` | `#b03a2e` | 0.85 |
| `loot_meat_haunch` | Meat Haunch | meat | rare | heals 300 over 8 s, +20 food | 8 | `icon_loot_meat_haunch` | `#8e2a1f` | 1.2 |
| `loot_poison_vial` | Poison Vial | poison | uncommon | next 5 hits (max 10) within 20 s burn 6/s for 3 s | 12 | `icon_loot_poison_vial` | `#7dff6a` | 0.7 |
| `loot_venom_sac` | Venom Sac | poison | rare | next 10 hits (max 15) within 30 s burn 10/s for 3 s | 4 | `icon_loot_venom_sac` | `#3fd13a` | 1.0 |
| `loot_xp_mote` | Essence Mote | xp | common | +25 hero XP, or evolution XP | 30 | `icon_loot_xp_mote` | `#9ad7ff` | 0.5 |
| `loot_xp_orb` | Essence Orb | xp | uncommon | +75 hero XP, or evolution XP | 12 | `icon_loot_xp_orb` | `#5fb8ff` | 0.75 |
| `loot_xp_core` | Essence Core | xp | epic | +200 hero XP, or evolution XP (heroes only) | 2 | `icon_loot_xp_core` | `#2f7dff` | 1.0 |
| `loot_nectar_drop` | Nectar Drop | nectar | common | +50 mana | 15 | `icon_loot_nectar_drop` | `#ffd84a` | 0.55 |
| `loot_nectar_comb` | Nectar Comb | nectar | uncommon | +150 mana | 5 | `icon_loot_nectar_comb` | `#ffb300` | 0.85 |
| `loot_resin_glob` | Resin Glob | resin | uncommon | +3 armor for 20 s | 10 | `icon_loot_resin_glob` | `#ff9f1c` | 0.65 |
| `loot_spore_puff` | Spore Puff | spore | uncommon | +25% move speed for 10 s | 10 | `icon_loot_spore_puff` | `#c3e86b` | 0.6 |
| `loot_crystal_shard` | Crystal Shard | crystal | common | +15 minerals | 15 | `icon_loot_crystal_shard` | `#9fe8ff` | 0.5 |
| `loot_crystal_cluster` | Crystal Cluster | crystal | rare | +50 minerals | 4 | `icon_loot_crystal_cluster` | `#4fd6ff` | 0.9 |

## Loot tables
| table | for | priority | drops (chance %) | pool |
|---|---|---|---|---|
| `loot_army` | `tag:ground` | 0 | meat_scrap 15, xp_mote 10 | 1 roll(s), nothing 80: nectar_drop, spore_puff, crystal_shard, poison_vial |
| `loot_army_tier2` | `tier:2` | 2 | meat_chunk 20, xp_orb 10 | 1 roll(s), nothing 60: poison_vial, resin_glob, spore_puff, nectar_drop |
| `loot_cache_large` | `cache:large` | 0 | crystal_cluster 100, meat_chunk 100 | 2 roll(s), nothing 0: poison_vial, resin_glob, spore_puff, xp_orb |
| `loot_cache_small` | `cache:small` | 0 | crystal_shard 100 x2, nectar_drop 50 | - |
| `loot_camp_boss` | `camp:boss` | 0 | xp_core 100 | 4 roll(s), nothing 0: meat_chunk, xp_orb, poison_vial, venom_sac, nectar_comb, resin_glob, spore_puff, crystal_cluster |
| `loot_camp_easy` | `camp:easy` | 0 | - | 1 roll(s), nothing 0: meat_chunk, xp_orb, poison_vial, venom_sac, nectar_comb, resin_glob, spore_puff, crystal_cluster |
| `loot_camp_hard` | `camp:hard` | 0 | xp_core 25 | 3 roll(s), nothing 0: meat_chunk, xp_orb, poison_vial, venom_sac, nectar_comb, resin_glob, spore_puff, crystal_cluster |
| `loot_camp_medium` | `camp:medium` | 0 | - | 2 roll(s), nothing 0: meat_chunk, xp_orb, poison_vial, venom_sac, nectar_comb, resin_glob, spore_puff, crystal_cluster |
| `loot_capital` | `tag:capital` | 8 | meat_haunch 100, xp_orb 100, crystal_cluster 40 | - |
| `loot_creep_huge` | `tag:creep_huge` | 20 | meat_haunch 100, xp_core 50 | 3 roll(s), nothing 30: poison_vial, venom_sac, nectar_drop, nectar_comb, resin_glob, spore_puff, crystal_shard, crystal_cluster |
| `loot_creep_large` | `tag:creep_large` | 20 | meat_chunk 70, xp_orb 60 | 2 roll(s), nothing 50: poison_vial, venom_sac, nectar_drop, nectar_comb, resin_glob, spore_puff, crystal_shard, crystal_cluster |
| `loot_creep_medium` | `tag:creep_medium` | 20 | meat_chunk 40, xp_orb 30 | 1 roll(s), nothing 60: poison_vial, venom_sac, nectar_drop, nectar_comb, resin_glob, spore_puff, crystal_shard, crystal_cluster |
| `loot_creep_small` | `tag:creep_small` | 20 | meat_scrap 50, xp_mote 60 | 1 roll(s), nothing 75: poison_vial, venom_sac, nectar_drop, nectar_comb, resin_glob, spore_puff, crystal_shard, crystal_cluster |
| `loot_creep_tiny` | `tag:creep_tiny` | 20 | meat_scrap 35, xp_mote 40 | 1 roll(s), nothing 90: poison_vial, venom_sac, nectar_drop, nectar_comb, resin_glob, spore_puff, crystal_shard, crystal_cluster |
| `loot_hero` | `tag:hero` | 10 | xp_core 100, meat_haunch 60 | - |
| `loot_summoned` | `tag:summoned` | 9 | - | - |
| `loot_worker` | `tag:worker` | 5 | meat_scrap 20, crystal_shard 5 | - |

Tuning notes: meat restores roughly 10-45% of a level 1 hero (650 HP) and the anti-sustain fatigue rations it; a
mote is about a third of a tier 1 kill's XP for a hero; a poison vial adds about 90 damage over its five hits.
Line units drop rarely (15% scrap, 10% mote) so loot stays a reward for hero kills, capitals and camps.

## Client API (Agent I: no inventory UI; ground markers, cursor and floating text)
**Queries** on `world.loot`, never changing state: `pickups()` (each `id, type, position, ticks_left, source`),
`pickup(id)`, `def(type)` (name, kind, icon, icon_color, scale, amount, ...), `tooltip(type)`,
`can_pick(unit, type)` (cursor), `venom_of(unit)` (`{type, hits, ticks}` or `{}`), `evolution_xp(unit)`,
`table_for_unit(type_id)`.

**Command:** `Command.pickup(tick, player, unit_ids, pickup_id)` (`Command.Type.PICKUP`, right-click on loot).

**Events** (`world.events`; every event also has `tick`)
| type | fields |
|---|---|
| `pickup_dropped` | `pickup` (ground id), `pickup_type`, `kind`, `pos`, `source` (unit type, `camp:x`, `cache:x`, `map`), `ticks` (until despawn) |
| `pickup_consumed` | `pickup`, `pickup_type`, `kind`, `unit`, `player`, `pos`, `amount` |
| `pickup_expired` | `pickup`, `pickup_type`, `pos` |
| `venom_charged` | `id`, `pickup_type`, `hits`, `ticks` |
| `venom_hit` | `id` (attacker), `target`, `pickup_type`, `hits` (left) |
| `venom_ended` | `id`, `pickup_type`, `reason` (`spent` or `expired`) |
| `evolution_xp` | `id`, `player`, `amount`, `total` |

Buff pickups also emit the usual `buff_applied` / `buff_expired` (ability = pickup id), and meat `healed`.

## For Agent O (icons) and Agent G (small models and glow)
Every pickup has `icon` (`icon_loot_*`), a glow colour (`icon_color`) and a `scale` (1 = a small pickup about
0.4 world units across). Pickups lie on the ground, bob or pulse slightly and glow in their colour so they read at
RTS distance; rarer ones are bigger and brighter. Shapes: meat = torn red flesh (scrap, chunk, a whole haunch with
a chitin knuckle); poison = a green glass vial, or a swollen dripping sac; essence = floating blue light (mote,
orb, a crystalline core with rings); nectar = a golden drop, or a piece of dripping comb; resin = an amber glob;
spore = a pale green puffball shedding spores; crystal = a cyan shard, or a cluster.

## Known limits
- Loot is free for all; nothing reserves it for the killer's side.
- Pickups do not drift toward units (the magnet radius is the reach of a walk-over).
- Evolution XP is banked but nothing spends it until the evolution system does.
