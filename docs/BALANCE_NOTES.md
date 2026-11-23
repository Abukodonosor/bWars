# Balance Notes (data v0)

First-pass numbers for Ants (base, Red, Yellow) and Spiders. These are starting points to playtest
against, not tuned values. The goal of v0 is that the core loop works end to end and that the two
factions feel different, not that they are balanced.

## Units and conventions
- **Distances and speed** use WC3-style world units: 270 speed is "normal", melee range is 90-150,
  ranged is 350-500. The sim loader should convert to fixed-point on load so the sim stays deterministic.
- **Times** (`build_time`, mutation `time`, `cooldown`, `duration`) are in seconds; the sim converts to ticks.
- **Armor** is assumed to work like WC3: each point reduces damage by about 6%, with diminishing returns.
  The table below uses `eHP = hp * (1 + 0.06 * armor)`.
- **Cost** is always `{food, minerals}`. A mutation's cost is paid *on top of* the source unit, so a
  Soldier really costs a Worker (50f) plus the mutation (40f/50m) = 90f/50m.
- **Food vs minerals**: workers cost food only, buildings cost mostly minerals, and fighters cost both.
  Saturating minerals builds tech; saturating food makes more bodies. Both matter, so expanding is worth it.

## Layout and ids
- One entity per file, and the filename equals the `id`. All ids are global and lowercase snake_case.
- Base faction content starts with the faction (`ant_`, `spider_`). Species content starts with the
  species (`red_`, `yellow_`). Heroes start with `hero_`, mutations with `mut_`, and hero abilities with
  the hero name (`queen_`, `matriarch_`).
- `data/factions/<faction>.json` is the roster. It lists `units`, `buildings`, `mutations`, `heroes`, the
  `worker`, the `capital`, the start state and the available `species`.
- `data/factions/species/<species>.json` is an overlay with `extends`, `add`, `remove` and `override`.
  Overlay semantics (proposal for the loader): apply `remove`, then `add`, then `override`. In
  `override`, objects deep-merge and arrays and scalars replace. After the overlay, any building whose
  `mutates[]` points at a removed mutation drops that entry.

## Fields beyond the architecture sketch (for Agent A / schema/)
These were needed to make the loop playable. Please include them in the schemas or flag the ones to drop:
- unit: `name`, `tier` (1-3), `abilities[]`, optional `species`, optional
  `gather {resources[], carry, gather_time}` (workers only), and `attack.targets[]` (`ground`/`air`).
  Bees will be air, so this is needed now.
- building: `name`, `tier`, `hp`, `armor`, `cost`, `build_time`, `tags[]` (`townhall`, `dropoff`,
  `altar`), and optional `species`. `produces[]` may list unit ids or hero ids.
- hero: `name`, `cost`, `build_time`, `max_level` (10), `ultimate_level` (6), and `tags[]`.
  `abilities` is exactly 4 entries and the last one is the ultimate. `aura` is an ability id with `kind: aura`.
  `per_level` has `hp`, `mana`, `dmg` and `armor`.
- ability: `name`, `target` (`unit` | `point` | `self`, only for `kind: target`), `target_filter[]`,
  `trigger` (`on_attack` for passives), `range`, `radius`, `max_level`, and `toggle`.
  Effects are objects with a `type` (`damage`, `heal`, `dot`, `stat_mod`, `summon`, `root`, `stun`,
  `dash`, `reveal`, `stealth`, `burrow`, `ground_flyer`) plus `affects` (`ally`/`enemy`), `duration`,
  and `per_level` (a value added for each level above 1).
- faction: `name`, `description`, `resources`, `worker`, `capital`, `start`, the roster lists, `heroes` and `species`.
- Builders: any unit tagged `builder` can build any building in its resolved faction roster, so species
  overlays don't need to patch the worker's build list.

## Core loop (checked)
A scratch checker resolved every variant (ants, red_ants, yellow_ants, spiders) and confirmed that:
all references resolve; the worker gathers food and minerals; a `dropoff` exists at the start; every
fighter, the hero and the single `capital` can be reached from the start state through `requires` and
mutation chains; and no overlay leaves a dangling reference.

Ant tech: Hive -> Chitin Forge (Worker -> Soldier), Venom Nest (Worker -> Spitter), Royal Altar (Queen)
-> T2 Caste Chamber (Soldier -> Major) -> T3 Beetle Pen (Worker -> Rhino Beetle).
Spider tech: Nest -> Silk Loom (-> Weaver), Ambush Burrow (-> Trapdoor), Shrine (Matriarch)
-> T2 Venom Den (-> Widow) -> T3 Brood Throne (-> Giant Tarantula).

## Snapshot
`power/cost²` = DPS × eHP / total_cost². It is a crude Lanchester-style efficiency score that ignores
range, abilities and splash.

| variant | unit | T | food | min | time | DPS | eHP | power/cost² ×100 |
|---|---|---|---|---|---|---|---|---|
| ants | ant_worker | 1 | 50 | 0 | 12 | 3.3 | 120 | 16.0 |
| ants | ant_soldier | 1 | 90 | 50 | 28 | 10.8 | 403 | 22.29 |
| ants | ant_spitter | 1 | 90 | 70 | 30 | 9.4 | 240 | 8.79 |
| ants | ant_major | 2 | 150 | 170 | 53 | 18.7 | 967 | 17.63 |
| ants | ant_rhino_beetle | 3 | 250 | 350 | 72 | 28.0 | 2992 | 23.27 |
| red_ants | ant_soldier | 1 | 90 | 50 | 28 | 12.5 | 403 | 25.71 |
| red_ants | red_fire_spitter | 1 | 95 | 70 | 30 | 8.6 (+6 burn) | 240 | 7.56 |
| yellow_ants | ant_worker | 1 | 50 | 0 | 12 | 3.3 | 105 | 14.0 |
| yellow_ants | yellow_runner | 2 | 100 | 60 | 27 | 12.0 | 318 | 14.91 |
| spiders | spider_spiderling | 1 | 60 | 0 | 14 | 4.3 | 150 | 17.86 |
| spiders | spider_weaver | 1 | 110 | 70 | 34 | 8.2 | 318 | 8.08 |
| spiders | spider_trapdoor | 1 | 120 | 80 | 36 | 13.8 | 538 | 18.48 |
| spiders | spider_widow | 2 | 140 | 140 | 42 | 17.8 (+8 dot) | 551 | 12.5 |
| spiders | spider_giant_tarantula | 3 | 280 | 380 | 79 | 33.3 | 3380 | 25.86 |

Heroes: Queen Ant has 650 hp and 14.1 DPS at L1 and 1280 hp and 30 DPS at L10. Matriarch Spider has
575 hp and 14.4 DPS at L1 and 1115 hp and 29.4 DPS at L10.

## Reasoning
- **Ranged units score low on purpose.** A ranged unit standing behind melee effectively adds 50-100%
  to its value, and the score doesn't count that. Spitter and Weaver at 8-9 are about where they should be
  next to a Soldier at 22. The Weaver's Web Shot slow is its real value.
- **Higher tiers buy power density, not efficiency.** The Major is less cost-efficient than the Soldier
  (17.6 vs 22.3), but it packs more power into one body and one worker. That matters because every
  fighter used to be a worker, so a worker spent is income lost. This is the main mutation-economy
  trade-off. The Major mutates from a Soldier instead of a Worker, so upgrading doesn't cost a second worker.
- **Capitals are the most efficient units in the table, but they are gated.** They need the whole T3
  chain plus about 600-660 resources and more than 70 s of production. One Rhino Beetle or Tarantula
  should beat about 4 T1 units of the same cost, and it is countered by kiting (speed 220-230).
- **Ants vs Spiders.** Ant workers are cheaper and faster (50f/12s vs 60f/14s), so ants expand and replace
  losses quicker. Spider units are fewer and tougher (Trapdoor 538 eHP vs Soldier 403 eHP) and get
  ambush bonuses: Burrow doubles the first strike, Great Web reveals the area and hides allies, and
  Egg Sac hatches after a delay. Spider costs are about 15-25% higher per fighter to pay for that.
- **Red Ants** lose the Venom Nest/Spitter and get the Ember Nest/Fire Spitter: shorter range (350 vs 450)
  with a 6 DPS burn that doesn't stack. They are better at forcing fights and worse at sieging from range.
  Soldiers get +2 damage. Overall they hit harder in the early game with a weaker late-game poke.
- **Yellow Ants** have workers that carry 6 instead of 5, which is about +20% income per trip. Workers also
  move faster (300) but are more fragile (105 hp). Yellow loses the Major caste. Its T2 is the Tunnel
  Network with the Runner raider (380 speed), and the Beetle Pen requires the Tunnel Network instead.
  The +20% income is the biggest balance risk in v0. If it is too strong, reduce `carry` back to 5 and
  give a shorter `gather_time` (2.0 -> 1.8) instead.
- **Heroes** cost 150f/300m. That is roughly 3-4 T1 fighters, the same ratio as WC3. Each hero has
  3 abilities with 3 levels each and an ultimate at level 6. Queen: summon, nuke plus armor shred,
  heal, and an army-wide frenzy ult. Her aura gives +1/2/3 armor. Matriarch: root that also grounds flyers
  (a counter to Bees), poison plus slow, delayed summon, and a zone ult. Her aura gives +10/15/20% damage.

## Open questions
- Upkeep and supply. WC3 upkeep is a design pillar, but "Food" is already a resource. We need a
  separate cap (e.g. "Colony size") before balancing army size.
- A third resource per faction (Silk for spiders, Nectar for bees) is out of v0 scope.
- `ant_broodling` and `spider_hatchling` are summon-only, are tagged `summoned`, and have zero cost.
  Neutral creeps will reuse the unit data later.
- There are no damage/armor types yet (pierce vs normal, etc.). The `armored` and `siege` tags are there so they can be added later.
