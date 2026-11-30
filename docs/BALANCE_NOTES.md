# Balance Notes (data v0)

First-pass numbers for Ants (base, Red, Yellow) and Spiders. These are starting points to playtest
against, not tuned values. The goal of v0 is that the core loop works end to end and that the two
factions feel different, not that they are balanced.

## Units and conventions
- **Distances and speed** are in sim world units (a unit is about 0.5 radius, a building about 2.0), and speed is
  in world units per *game* second. This is WC3 scale divided by 100: speed 3.0 is "normal", melee range is
  0.9-1.5, ranged is 3.5-5.0, and ability radius is 2-9. The sim loader converts to fixed-point so the
  sim stays deterministic.
- **Times** (`build_time`, mutation `time`, `cooldown`, `duration`) are in seconds; the sim converts to ticks.
- **Armor** is assumed to work like WC3: each point reduces damage by about 6%, with diminishing returns.
  The table below uses `eHP = hp * (1 + 0.06 * armor)`.
- **Cost** is always `{food, minerals}`. A mutation's cost is paid *on top of* the source unit, so a
  Soldier really costs a Worker (50f) plus the mutation (40f/50m) = 90f/50m.
- **Food vs minerals**: workers cost food only, buildings cost mostly minerals, and fighters cost both.
  Saturating minerals builds tech; saturating food makes more bodies. Both matter, so expanding is worth it.

## Game speed and pace (v1, SC2 "Faster" feel)
**Time base.** Every time in data (`build_time`, mutation `time`, `cooldown`, gather `time`) and every
speed is in *game* seconds. The sim always steps 20 ticks per game second. The game speed setting only
changes how fast game time runs against real time, using SC2's ratios:

| setting | game s per real s | sim ticks per real s | real time of 60 game s |
|---|---|---|---|
| Slow | 0.8 | 16 | 75 s |
| Normal | 1.0 | 20 | 60 s |
| Fast | 1.2 | 24 | 50 s |
| **Faster** (default) | 1.4 | 28 | 43 s |

Because the sim never sees the setting, results, replays and lockstep hashes are identical at every speed.
The client reads it from `user://settings.cfg` (`[game] speed="faster"`) or `--speed=`. In a networked match it
is a match setting. Code: `sim/game_speed.gd`, `client/scripts/settings.gd`. All "real" numbers below are at Faster.

**Targets and what the data does now.**
- *Light units cross a small screen in a few seconds.* A screen is roughly 25-30 world units. Workers are 3.0
  (4.2 real u/s, so about 6-7 s per screen), line fighters 3.0-3.15, the Runner raider 4.4 (6.2 real u/s, about
  4.5 s), heavy T2 2.9-3.0, capitals 2.5-2.6 (3.5-3.6 real u/s: kitable but not crippled). These sit next to SC2's
  game-time speeds (SCV 2.81, Marine 2.25, Zergling 2.95, Ultralisk 2.95), a little faster because our maps
  are ~128 units across.
- *Fighters reach contact fast.* Acceleration and turn rate are now per unit. Light units use 45 u/s² and
  1440 °/s (top speed in under 0.1 s, so they feel instant like SC2). Medium units use 30 u/s² and 1080 °/s.
  Capitals use 12 u/s² and 360 °/s, so their weight shows when they start, stop and turn.
- *Fights resolve at SC2 pace, not WC3 pace.* Before this pass a Soldier duel took 38 game s (27 real s),
  which is the WC3 feel. Now attack cooldowns are ×0.8 and unit/hero HP is ×0.5, so the same duel takes 15 game s
  (11 real s). Other duels: Trapdoor vs Soldier 8 s, Spitter vs Spiderling 4 s, Widow vs Major 16 s,
  Beetle vs Tarantula 34 s. Buildings keep their HP, so a 10-Soldier push razes a Hive in about 11 real s
  (SC2: 10 Marines kill a CC in about 16 s). Every unit's DPS×eHP drops by the same factor (0.625), so
  **relative balance (the power/cost² column) is unchanged**; only the clock moved.
- *Production 15-60 real s for normal things.* Workers 12-13 game s (9 real s; an SCV is 12 real s).
  T1 mutations 18-24 game s (13-17 real s), T2 28-32 (20-23 real s), capitals 70-75 (50-54 real s). Buildings
  20-80 game s (14-57 real s), town halls 90-95 (64-68 real s, like an SC2 CC/Hatchery at 71 s).
- *Economy.* Gather time is now 1.5 s, down from 2.0. One trip to a node about 8 units from the hive is
  1.5 s + 2 × 8 / 3.0 ≈ 6.8 game s for 5 resources, about 44 per game minute per worker (31 per real
  minute). That is the same order as an SC2 worker (about 40 minerals per real minute).
- *Match length 10-15 real minutes.* Using the production times above and a 16-20 worker economy, a first
  fighter wave is out around 2 real minutes, T2 around 5-6 minutes, and the first capital around 8-9 minutes.
  A 1v1 that ends on a capital push therefore lands at about 10-13 minutes. This is an estimate, not
  measured: the editor's skirmish AI does not play a full game yet. Re-check it once a 1v1 AI exists.

| unit | speed (was) | accel / turn | cooldown (was) | hp (was) |
|---|---|---|---|---|
| ant_worker | 3.0 (2.7) | 45 / 1440 | 1.2 (1.5) | 60 (120) |
| spider_spiderling | 2.85 (2.5) | 45 / 1440 | 1.1 (1.4) | 75 (150) |
| ant_soldier | 3.15 (2.8) | 45 / 1440 | 0.95 (1.2) | 180 (360) |
| ant_spitter | 3.0 (2.7) | 45 / 1440 | 1.3 (1.6) | 120 (240) |
| red_fire_spitter | 3.0 (2.8) | 45 / 1440 | 1.1 (1.4) | 120 (240) |
| yellow_runner | 4.4 (3.8) | 45 / 1440 | 0.8 (1.0) | 150 (300) |
| ant_broodling / spider_hatchling | 3.4 / 3.3 (3.0 / 2.9) | 45 / 1440 | 0.8 / 0.95 | 75 / 60 |
| ant_major | 2.9 (2.6) | 30 / 1080 | 1.2 (1.5) | 390 (780) |
| spider_trapdoor | 3.15 (2.9) | 30 / 1080 | 1.3 (1.6) | 240 (480) |
| spider_weaver | 2.95 (2.7) | 30 / 1080 | 1.35 (1.7) | 150 (300) |
| spider_widow | 3.0 (2.8) | 30 / 1080 | 1.45 (1.8) | 260 (520) |
| ant_rhino_beetle | 2.5 (2.2) | 12 / 360 | 2.0 (2.5) | 1100 (2200) |
| spider_giant_tarantula | 2.6 (2.3) | 12 / 360 | 1.9 (2.4) | 1300 (2600) |
| heroes (Queen / Matriarch) | 3.15 / 3.0 (2.9 / 2.8) | default | ×0.8 | ×0.5, per level ×0.5 |

Yellow Ants' worker override follows the same scaling: hp 55 (was 105) and speed 3.3 (was 3.0), still faster and
more fragile than the base worker.

## Supply
`unit.supply` is the supply a unit uses, and `building.supply` is the cap a building provides. Every unit
sets it explicitly so the editor shows it.

| | Ants | Spiders |
|---|---|---|
| worker | 1 | 1 |
| T1 fighters | Soldier 1, Spitter 1, Fire Spitter 1 | Weaver 2, Trapdoor 2 |
| T2 | Major 2, Runner 1 | Widow 3 |
| capital | Rhino Beetle 6 | Giant Tarantula 7 |
| summons (Broodling, Hatchling) | 0 | 0 |
| town hall | Hive +10 | Nest +10 |
| supply building | Fungus Garden +8 (100m, 25 s) | Cocoon Larder +10 (130m, 30 s) |

- **Ants have cheap, small supply** (12.5 minerals per supply). Every ant fighter is 1 supply except the
  Major and the Beetle, so ants fill a supply cap with bodies.
- **Spiders spend 2-3 supply per fighter.** At the same supply, a spider army is smaller but each unit is
  tougher, which fits "fewer, tougher". The Larder costs about the same per supply (13 minerals).
- **Higher tiers pack more power into each supply.** This is the same trade-off as the mutation economy:
  with a supply cap, a Major (2) beats two Soldiers (2) on value per supply even though it costs more.
- **Summons use 0 supply**, as in WC3, so the Queen and Matriarch summons never block production.
- **Heroes use 4 supply**, slightly less than WC3's 5 food, because our caps are smaller (Hive 10).
- **Upkeep**: there is no upkeep yet. With a supply cap, WC3-style upkeep tiers (income penalty above
  X supply) can be added later as a sim rule without data changes.

## Feeder and Evolution Spire (requested by Agent C for the HUD)
- **Feeder** (`ant_feeder`, `spider_feeder`): tier 1, 120 minerals, 30 s, requires the town hall. It is a
  second `dropoff` (put it next to far resource nodes), and it gives passive `income` every 60 s:
  ants +30 food, spiders +25 food.
  - A worker on a nearby node brings in roughly 40-45 resources a game minute (5 per trip, 1.5 s gather
    plus the walk at speed 3.0). So a Feeder is worth about 2/3 of a worker, pays for itself in about 4 minutes,
    and uses no supply.
  - It softens the mutation economy without replacing it: income lost by mutating a worker into a fighter
    can be partly bought back with minerals, but not fully. Keep Feeder income well below one worker's
    income, or worker trades stop mattering.
  - Ants get more income because they are the economy faction.
- **Evolution Spire** (`ant_upgrade_spire`, `spider_upgrade_spire`; formerly `*_evolution_tower`): tier 2,
  50 food and 150 minerals, 45 s, 3 workers. It requires the first tech building (Chitin Forge or Silk
  Loom) and is tagged `upgrade`. It is the tier-2 gate: the Caste Chamber, Tunnel Network and Venom Den
  require it. It will also hold research once there is an upgrade data type.

## Tunnels, burrow and air (requested by Agent C)
- **Yellow Ants have the best tunnels**, because speed is Yellow's identity and tunnels are part of the "living
  map" pillar. Every faction can now tunnel (see "Building roster"), but slower and narrower. The Tunnel Network (the tech building) is also an entrance. The Tunnel Mouth
  (`yellow_tunnel_mouth`) is a cheap extra entrance: 75 minerals, 20 s, tier 2, requires the Network.
  Both use `tunnel {travel_time: 2, capacity: 6}`.
  - Capacity is units in transit per network link at once. Extra units queue at the entrance in order
    (FIFO), and the HUD shows "n/6 in transit". Any friendly ground unit can use a tunnel; air units never can.
  - Capacity is 6 instead of unlimited on purpose. A 2-second trip anywhere on the map with no limit
    would let a whole army jump into a base with no counterplay. With 6 at a time, Runners can raid and
    an army can be moved, but it trickles out and can be caught at the exit. Raise it if it feels bad.
- **`digger`** is on `ant_worker` (inherited by all ant species) and `spider_spiderling`. It means the unit
  can dig (build) tunnel entrances, i.e. buildings with a `tunnel` object.
- **`burrow`** is on `spider_trapdoor`. There is one way to burrow: the tag is the capability (the sim's
  hidden state: underground, can't attack or be attacked), and the `spider_burrow` ability is the toggle
  command that enters and leaves that state (agreed with Agent C). The sim allows it, and the HUD shows
  its button, only on units with the tag. Its extra effect is the ambush bonus: double damage on the first
  attack after unburrowing. The sim reads that from the ability's effects once combat lands (M3).
- **Air**: there are no flying units in v0, so nothing has `movement: "air"` yet. The ranged units
  (Spitter, Fire Spitter, Weaver, Widow) and the Matriarch already have `attack.can_target_air: true`,
  so both factions have anti-air ready for Bees. Melee units stay ground only.

- **Neutral map tunnels** (`neutral_burrow_entrance`, added for Agent E's skirmish map): faction `neutral`,
  placed by the map in linked pairs, so players can't build it. `travel_time: 3`, `capacity: 0` (unlimited).
  Unlimited is fine here, unlike Yellow's tunnels: both exits are fixed, visible on the map and the same
  for both players, so an army coming through can be scouted and camped. Yellow's tunnels can be dug
  anywhere, which is why they are capped at 6. It is tagged `invulnerable` so map tunnels can't be
  destroyed. hp 800 / armor 5 only apply if the sim doesn't support that tag.

## Layout and ids
- One entity per file, and the filename equals the `id`. All ids are global and lowercase snake_case.
  The file's type comes from its nearest folder (`units/`, `buildings/`, `mutations/`, `heroes/`,
  `abilities/`, `factions/`, `species/`), following Agent A's validator (`tools/validate.py`).
- Base faction content starts with the faction (`ant_`, `spider_`). Species content starts with the
  species (`red_`, `yellow_`). Heroes start with `hero_`, mutations with `mut_`, and hero abilities with
  the hero name (`queen_`, `matriarch_`).
- `data/factions/<faction>.json` has only the name, resources, worker, heroes and start state. The roster
  comes from each entity's `faction` field, and the capital is the unit tagged `capital`.
- `data/factions/species/<species>.json` is an overlay with `faction`, `color`, `add`, `remove` and
  `override`. Apply `remove`, then `add`, then `override`. A building whose `mutates[]` points at a removed
  mutation drops that entry. Overrides deep-merge objects and replace arrays and scalars, so
  `attack: {dmg: 15}` alone is a valid patch.
- Species-only content (e.g. `red_fire_spitter`, `yellow_tunnel_network`) is defined in the normal folders
  with the base `faction`. Being listed in a species' `add` is what makes it species-only (rule agreed with
  Agent A). There is no per-entity marker.
- Hero ultimates have `"ultimate": true` on the ability, and the ultimate is always the 4th entry in
  `abilities` (unlocks at hero level 6). Ability scaling uses flat effect parameters: `<param>_per_level`
  is added for each level above 1 (e.g. `amount: 90, amount_per_level: 55`).

## Fields beyond the architecture sketch (agreed with Agent A, in schema/)
- `attack.can_target_ground` / `attack.can_target_air` (defaults true / false): Bees are air, and Web Snare
  grounds flyers. The older `attack.targets` list still loads but is deprecated.
- `attack.kind`, `windup`, `projectile_speed`, `homing`, `splash_radius`, `min_range`, `damage_type`,
  `bonus_vs`, and `armor_type` on units/buildings/heroes: see "Attack types" below and docs/COMBAT.md.
- `unit.gather {resources?, amount, time}` on workers. Our 5 per 2.0 s is deliberate; the sim's 1.0 s is
  only a fallback for when `gather` is missing.
- ability `max_level`, `target` (`unit`|`point`|`self`), `target_filter`, `trigger` (`on_attack`), `toggle`.
- `building.produces` may list hero ids (altars train heroes).
- faction `start {resources, buildings[], units[{id,count}]}`. Town halls carry `tags: ["dropoff"]`,
  which the sim reads.
- Builders: any unit tagged `builder` can build any building in its resolved faction, so overlays don't
  need to patch a build list.

`python3 tools/validate.py --data data` (Agent A's branch) passes on this data.

## Core loop (checked)
A scratch checker resolved every variant (ants, red_ants, yellow_ants, spiders) and confirmed that:
all references resolve; the worker gathers food and minerals; a `dropoff` exists at the start; every
fighter, the hero and the single `capital` can be reached from the start state through `requires` and
mutation chains; and no overlay leaves a dangling reference.

Ant tech: Hive -> Chitin Forge (Worker -> Soldier), Venom Nest (Worker -> Spitter), Royal Altar (Queen)
-> Evolution Spire -> T2 Caste Chamber (Soldier -> Major) -> T3 Beetle Pen (Worker -> Rhino Beetle).
Spider tech: Nest -> Silk Loom (-> Weaver), Ambush Burrow (-> Trapdoor), Shrine (Matriarch)
-> Evolution Spire -> T2 Venom Den (-> Widow) -> T3 Brood Throne (-> Giant Tarantula).
The full per-building catalog (ids, roles, looks) is docs/BUILDINGS.md.

## Snapshot
Pre-roster numbers (data v0). Every unit's current stats and power/cost² are in docs/UNIT_ROSTER.md
("Balance matrix and cost efficiency"); several base units changed in the roster pass (see "Unit roster
and the balance matrix").

`power/cost²` = DPS × eHP / total_cost². It is a crude Lanchester-style efficiency score that ignores
range, abilities and splash.

`time` is game seconds from scratch (worker plus mutations), with real seconds at Faster in brackets. Every
score is 0.625× its v0 value (see "Game speed and pace"), so the comparisons below still hold.

| variant | unit | T | food | min | time | DPS | eHP | power/cost² ×100 |
|---|---|---|---|---|---|---|---|---|
| ants | ant_worker | 1 | 50 | 0 | 12 (9) | 4.2 | 60 | 10.00 |
| ants | ant_soldier | 1 | 90 | 50 | 32 (23) | 13.7 | 202 | 14.08 |
| ants | ant_spitter | 1 | 90 | 70 | 33 (24) | 11.5 | 120 | 5.41 |
| ants | ant_major | 2 | 150 | 170 | 60 (43) | 23.3 | 484 | 11.02 |
| ants | ant_rhino_beetle | 3 | 250 | 350 | 82 (59) | 35.0 | 1496 | 14.54 |
| red_ants | ant_soldier | 1 | 90 | 50 | 32 (23) | 15.8 | 202 | 16.24 |
| red_ants | red_fire_spitter | 1 | 95 | 70 | 33 (24) | 10.9 (+6 burn) | 120 | 4.81 |
| yellow_ants | ant_worker | 1 | 50 | 0 | 12 (9) | 4.2 | 55 | 9.17 |
| yellow_ants | yellow_runner | 2 | 100 | 60 | 30 (21) | 15.0 | 159 | 9.32 |
| spiders | spider_spiderling | 1 | 60 | 0 | 13 (9) | 5.5 | 75 | 11.36 |
| spiders | spider_weaver | 1 | 110 | 70 | 35 (25) | 10.4 | 159 | 5.09 |
| spiders | spider_trapdoor | 1 | 120 | 80 | 37 (26) | 16.9 | 269 | 11.37 |
| spiders | spider_widow | 2 | 140 | 140 | 45 (32) | 22.1 (+8 dot) | 276 | 7.76 |
| spiders | spider_giant_tarantula | 3 | 280 | 380 | 88 (63) | 42.1 | 1690 | 16.34 |

Heroes: Queen Ant has 325 hp and 17.8 DPS at L1 and 640 hp and 37.8 DPS at L10. Matriarch Spider has
290 hp and 17.9 DPS at L1 and 560 hp and 36.6 DPS at L10.

## Reasoning
- **Ranged units score low on purpose.** A ranged unit standing behind melee effectively adds 50-100%
  to its value, and the score doesn't count that. Spitter and Weaver at about 5 are about where they should be
  next to a Soldier at 14. The Weaver's Web Shot slow is its real value.
- **Higher tiers buy power density, not efficiency.** The Major is less cost-efficient than the Soldier
  (11.0 vs 14.1), but it packs more power into one body and one worker. That matters because every
  fighter used to be a worker, so a worker spent is income lost. This is the main mutation-economy
  trade-off. The Major mutates from a Soldier instead of a Worker, so upgrading doesn't cost a second worker.
- **Capitals are the most efficient units in the table, but they are gated.** They need the whole T3
  chain plus about 600-660 resources and 82-88 game s of production (about a minute real). One Rhino Beetle or
  Tarantula should beat about 4 T1 units of the same cost, and it is countered by kiting (speed 2.5-2.6 against
  3.0+ for line units, and slow acceleration and turning).
- **Ants vs Spiders.** Ant workers are cheaper and faster (50f/12s and speed 3.0 vs 60f/13s and 2.85), so ants
  expand and replace losses quicker. Spider units are fewer and tougher (Trapdoor 269 eHP vs Soldier 202 eHP) and get
  ambush bonuses: Burrow doubles the first strike, Great Web reveals the area and hides allies, and
  Egg Sac hatches after a delay. Spider costs are about 15-25% higher per fighter to pay for that.
- **Red Ants** lose the Venom Nest/Spitter and get the Ember Nest/Fire Spitter: shorter range (3.5 vs 4.5)
  with a 6 DPS burn that doesn't stack. They are better at forcing fights and worse at sieging from range.
  Soldiers get +2 damage. Overall they hit harder in the early game with a weaker late-game poke.
- **Yellow Ants** have workers that carry 6 instead of 5, which is about +20% income per trip. Workers also
  move faster (3.3) but are more fragile (55 hp). Yellow loses the Major caste. Its T2 is the Tunnel
  Network with the Runner raider (4.4 speed), and the Beetle Pen requires the Tunnel Network instead.
  The +20% income is the biggest balance risk in v0. If it is too strong, reduce `carry` back to 5 and
  give a shorter gather `time` (1.5 -> 1.35) instead.
- **Heroes** cost 150f/300m. That is roughly 3-4 T1 fighters, the same ratio as WC3. Each hero has
  3 abilities with 3 levels each and an ultimate at level 6. Queen: summon, nuke plus armor shred,
  heal, and an army-wide frenzy ult. Her aura gives +1/2/3 armor. Matriarch: root that also grounds flyers
  (a counter to Bees), poison plus slow, delayed summon, and a zone ult. Her aura gives +10/15/20% damage.

## Attack types (combat v1, Agent J)
Every unit now has `attack.kind` (`melee` or `ranged`), a `windup`, a `damage_type`, and an `armor_type`.
Ranged attacks fire projectiles that travel (`projectile_speed`) and can miss. See docs/COMBAT.md for the
exact rules. Numbers come from `godot --headless --path client -s res://sim/tests/balance_report.gd`,
and `sim/tests/test_balance.gd` keeps loose limits on them.

**Damage table** (`data/combat/damage_table.json`, percent of `dmg` before armor points):

| damage \ armor | light | medium | armored | hero | structure |
|---|---|---|---|---|---|
| pierce (stingers, darts) | 125 | 100 | **60** | 90 | 50 |
| chitin (crushing jaws, horns) | 90 | 100 | 125 | 100 | 125 |
| acid (spit) | 100 | 100 | 110 | 90 | **150** |
| poison (venom) | 125 | 110 | 75 | 100 | 25 |
| bite (plain jaws) | 100 | 110 | 85 | 100 | 70 |

The table is kept narrow (25-150%) so types shape matchups without hard counters. Pierce is weak against
armored beetles, acid is the anti-building spit, poison melts light units and does almost nothing to
buildings, chitin is the heavy-hitter type that capitals and Majors use, and bite is the all-rounder.

**Who is what:**

| unit | kind | damage | armor type | windup | notes |
|---|---|---|---|---|---|
| Worker, Spiderling, Broodling, Hatchling | melee | bite | light | 0.3 | |
| Soldier, Trapdoor | melee | bite | medium | 0.35 / 0.4 | Trapdoor `bonus_vs {ranged: 125}`: it ambushes backlines |
| Runner | melee | bite | light | 0.3 | raider, fragile |
| Major | melee | chitin | armored | 0.5 | |
| Rhino Beetle, Giant Tarantula | melee | chitin | armored | 0.8 / 0.7 | cleave `splash_radius` 1.5 / 1.25 |
| Spitter | ranged, ballistic | acid | light | 0.4 | speed 9, splash 0.6: lobbed, can be sidestepped |
| Fire Spitter (Red) | ranged, ballistic | acid | light | 0.35 | speed 10, splash 1.0: wider splash makes up for the shorter range |
| Weaver | ranged, homing | pierce | light | 0.4 | speed 14: reliable, poor vs armored |
| Widow | ranged, homing | poison | medium | 0.5 | speed 11 |
| Queen Ant (hero) | melee | bite | hero | 0.4 | |
| Matriarch (hero) | ranged, homing | poison | hero | 0.45 | speed 12 |

`dmg`, `range` and `cooldown` did not change, so the Snapshot DPS column still holds (the cooldown runs
from one attack start to the next, so a windup doesn't lower DPS). Air targeting moved from
`targets` to `can_target_air` with the same values. Nothing has `min_range` yet. It is there for a future
artillery unit.

**Equal-budget duels** (600 resources a side, pure armies on open ground, from the report):
- Capitals beat every T1/T2 army for the same money with 57-94% of their HP left, and the Tarantula
  beats the Beetle. That matches "a capital beats about 4 T1 units", but the margins are big. Cleave is
  part of it, so it is the first thing to reduce if capitals feel oppressive.
- The Major beats every T1 army. Soldier and Spitter trade evenly: the Spitter wins with 6% HP left.
- The Weaver loses every pure-army duel. That is expected for a backline unit whose value is Web Shot
  (not simulated yet) and a frontline in front of it. Revisit after abilities land, and buff it if it still
  loses alongside Soldiers/Trapdoors.
- Ranged support decides even melee fights (sim test `test_ranged_support_wins_an_even_melee_fight`).

## Healing (Agent K)
Every faction gets two healer kinds: a **single-target** healer (strong, focused) and an **area** healer
(less per target, more in total). Healers mutate from the faction's worker, single-target at a tier 1
building and area at a tier 2 one. They have no attack, are light-armored and mana limited, so the
counterplay is to focus them, out-trade their mana, or burst targets through the anti-sustain rules.
I found no halved HP in the data, so these numbers are against the current HP (worker 120, soldier 360,
spitter 240, major 780).

Workers heal at 40-60% of their faction's single-target healer (the pattern and the test that enforces
it: docs/HEALING.md). Per resource a worker looks efficient because it is cheap, but its healing only
refills while it is not mining, so every heal is income not made.

HPS = healing per second. Burst = back to back on cooldown (mana permitting); sustained = mana or energy
regen bound. Per 100 resources uses the full cost (worker + mutation).

| healer | kind | total cost | heal per cast | cooldown | burst HPS | sustained HPS | burst / 100 res | sustained / 100 res |
|---|---|---|---|---|---|---|---|---|
| Worker Ant (Healing Spit) | single, energy | 50f | 20 + 5/s x 5 s = 45 | 5 s | 9.0 (48% of Nurse) | 3.0 (idle only, 50%) | 18.0 | 6.0 |
| Spiderling (Silk Patch) | single HoT, energy | 60f | 5/s x 8 s = 40 | 5 s | 8.0 (53% of Silk Healer) | 2.7 (idle only, 53%) | 13.3 | 4.4 |
| Nurse Ant (Nurse Spit) | single | 90f / 60m | 45 + 6/s x 5 s = 75 | 4 s | 18.8 | 6.0 | 12.5 | 4.0 |
| Silk Healer (Silk Wrap) | single, +1 armor | 110f / 70m | 35 + 8/s x 5 s = 75 | 5 s | 15.0 | 5.0 | 8.3 | 2.8 |
| Jelly Carrier (Jelly Pulse) | area r4 | 120f / 110m | 20 + 4/s x 5 s = 40 each | 10 s | 4.0 each, 20 on 5 | 1.7 each, 8.3 on 5 | 1.7 each, 8.7 on 5 | 0.7 each, 3.6 on 5 |
| Cocoon Tender (Regen Cocoon) | zone r3, 8 s | 140f / 120m | 6/s x 8 s = 48 each | 16 s | 3.0 each, 15 on 5 | 1.5 each, 7.5 on 5 | 1.2 each, 5.8 on 5 | 0.6 each, 2.9 on 5 |

Read: area healers heal about a tenth of a single-target healer per target but catch up on five
clumped units, which is exactly when splash punishes the clump. A Nurse's sustained 6 HPS is half a
Spitter's 9.4 DPS, so two Spitters out-damage a Nurse on one target, and focusing the healer wins.

**Anti-sustain rules** (`data/healing/healing_rules.json`, applied to every heal, instant, over time
and zones): each 100 HP healed on a unit makes further healing on it 15% weaker, capped at 60% weaker
and recovering 10% per second; a unit damaged in the last 2 s heals at 70%. Heals never exceed max
HP and the `healed` event counts only HP actually restored. So stacking every healer on one tank gives
diminishing returns, and healing a unit under focus fire is less efficient than healing it after.
Autocast heals only allies below the ability's threshold (60-70%), heroes first then the most hurt, and
never interrupts gathering, building or mutating.

Follow-ups (factions without a data pack yet, see docs/FACTIONS.md): Beetle Dominion (Alchemist Beetle
brew, Resin Weeper mist with armor), Hollow Swarm (Symbiote Medic drain-to-heal, Lacewing Seraph air
pulse). The ant species (Red, Yellow) share the Colony healers; a species-specific healer (for example
a Red Ant acid-cauterize heal) is a later option.

## Cooperative building and the building roster (Agent J)
Buildings now differ in how they are built, not just in stats. `build {workers_required, workers_max, time,
speedup, cancel_refund}` replaces `build_time` (still read as a one-worker build for old data). Below
`workers_required` workers on site, construction waits. Each extra worker up to `workers_max` adds
`speedup/k` percent (the k-th extra worker), so crews have diminishing returns. `time` is the build time with
exactly the required crew. Cancelling refunds 75% by default (WC3). The rules and client events are in
docs/CONSTRUCTION.md.

| role | crew (required-max) | speedup | rate with a full crew |
|---|---|---|---|
| house (Fungus Garden, Cocoon Larder), Tunnel Mouth/Entrance, Silk Tunnel, Web Trap | 1-2 | 50 | 1.5x |
| feeder | 1-2 | 40 | 1.4x |
| mutation buildings, altars, Spitter Mound | 2-4 (Mound 2-3) | 35 (Mound 40) | 1.52x (Mound 1.40x) |
| Evolution Spire | 3-5 | 30 | 1.45x |
| town hall (Hive, Nest) | 3-6 | 30 | 1.55x |

- **Why crews:** a crew is mining time spent. A Forge (2 workers, 40 s) costs about 80 worker-seconds,
  roughly 60 resources of lost income on top of its price. An Evolution Spire or an expansion Hive takes
  3 workers off the line. Big tech and expansions should be a visible commitment, and a raid that kills
  one builder stalls the whole site.
- **Times did not change.** Multi-worker buildings are therefore more expensive in practice than before.
  If tech timings feel slow in playtests, lower `time` on the 2- and 3-crew buildings by about 15-20%
  before touching the crew sizes.
- **Diminishing returns** (k-th extra worker adds speedup/k) keep "throw all workers at it" useful but
  not optimal. The fifth and sixth Hive builders add only 15% and 10%.

**Roster per faction** (each slot is a distinct mechanic):

| slot | Ants | Spiders |
|---|---|---|
| town hall (drop-off, trains workers, 3 crew) | Hive | Nest |
| house (supply) | Fungus Garden +8 | Cocoon Larder +10 |
| feeder (drop-off + passive food) | Feeder | Feeder |
| mutation: frontline | Chitin Forge (Soldier) | Ambush Burrow (Trapdoor, burrows) |
| mutation: ranged | Venom Nest (Spitter); Red: Ember Nest | Silk Loom (Weaver) |
| mutation: T2 elite | Caste Chamber (Major); Yellow: Tunnel Network (Runner) | Venom Den (Widow) |
| mutation: T3 capital | Beetle Pen | Brood Throne |
| hero altar | Royal Altar | Shrine |
| upgrade (T2 gate) | Evolution Spire | Evolution Spire |
| defense | **Spitter Mound** (new) | **Web Trap** (new) |
| tunnel | **Tunnel Entrance** (new); Yellow: Tunnel Network + Mouth | **Silk Tunnel** (new) |

New buildings:
- **`ant_spitter_mound`**: ranged tower, 600 hp / 3 armor, 40f/150m, crew 2-3, 35 s, requires the
  Chitin Forge (not the Venom Nest, which Red Ants lose). It fires homing acid every 1.8 s for 18 damage
  (10 DPS, 15 vs buildings), range 6, and hits air. That is about one Spitter's damage from a tougher,
  immobile body that outranges Spitters (4.5) and Weavers (5.0). It holds a choke, but it can't move,
  so it doesn't win fights.
- **`spider_web_trap`**: trap, 300 hp / 1 armor, 90m, crew 1-2, 20 s, requires the Ambush Burrow. It
  makes a poison melee burst every 4 s for 45 damage with a 2.0 splash, ground only, and reaches only 1.0.
  It is cheap and fragile and only hurts what walks onto it. Poison melts light workers and raiders, and
  it does little to armored capitals (75%). This fits the spider ambush identity. Fog of war will later
  hide it.
- **`ant_tunnel_entrance`**: 100m, crew 1-2, 25 s, tier 2, requires the Chitin Forge, `tunnel {4 s, 3}`.
  It is the slow, narrow version of Yellow's network (2 s, 6). Yellow removes it in its overlay, so its
  own tunnels stay the identity.
- **`spider_silk_tunnel`**: 110m, crew 1-2, 25 s, tier 2, requires the Silk Loom, `tunnel {3 s, 4}`.
  It sits between the base ant and Yellow tunnels, for moving ambushers around.

## Neutrals and Grand Meadow (Agent M)
Rules, the creep and camp tables and the XP pacing are in docs/NEUTRALS.md (`tools/neutral_report.py`).
- **Creep stats** follow level, not faction tiers: HP roughly 120 x level for small bodies and up to
  300 x level for the armored bosses, DPS 4-7 at levels 1-2, ~11 at 3-4, 16 at 5, 25 at 6-8, 35 at 9-10.
  A level 1 Queen (650 HP, ~14 DPS) clears an easy camp alone with about half her HP left; medium camps
  want her plus 3-4 Soldiers; hard camps a level 5 hero and a squad; bosses a level 7+ hero and an army.
- **XP** uses the WC3 creep curve (25 ... 340) and the existing 120% creep bonus and 10%/level falloff:
  ~17 camps to level 10 when always fighting the hardest suitable camp; level 5 after ~9.
- **Bounty** is 4 + 3 x level food and level (small bodies) or 2 x level (medium and up) minerals per creep.
  An easy camp pays ~25 food, a boss camp ~60 food and ~35 minerals: a route reward, not an income.
- **Loot** comes from master's loot tables: creeps roll `loot_creep_<size>` by tag, cleared camps
  `camp:<difficulty>`, destructible structures their `loot` table (docs/LOOT.md).
- **Mercenaries** cost about 1.5x a comparable mutation and come with limited stock, so they top up an army
  after a fight rather than replace production.
- **Grand Meadow** (128x128 cells, 4x Twin Hollows): per side a main (2 food 2000, 2 minerals 1500), a
  natural (2500 + 1500 food, 2500 minerals), a flank third (2500 food, 2500 + 1500 minerals), a far fourth
  (3000 + 3000) and a rich centre patch (4000 + 4000) near the creek; 16 camps (v2), 2 merc camps; three
  leaf bridges and three tunnel pairs. Base-to-base walk is roughly 260 world units (about 90 s for a
  Soldier), so rushes are slower than on Twin Hollows and expanding is the norm.
- **Non-bug neutrals and structures**: plants are rooted turrets with control (stun, pull, slow, root),
  so they punish melee walking in and reward ranged heroes; fungi punish clumping with death clouds.
  Structures use the new `fortified` armor (pierce 40%, poison 25%, bite 60%, chitin 110%, acid 125%), so
  spitters and capitals open paths, stingers do not. Caches pay 300-400 of one resource, about one
  mutation and a half: worth a detour with an army, not a hero alone. Spawners give 60-250 XP and keep a camp
  growing until they fall, so leaving a nest standing costs you later.
- **Grand Meadow v2**: 16 camps per side mixing bugs, plants and structures, with three nature guardians
  per side, five obstacles per side (the ford log closes a pond-stream shortcut) and two caches per side.
- **Raids and pressure** (docs/NEUTRALS.md): first raid 3.5 min, then every 2-3 min, levels +1 per 4 min, per
  6 living nests (max +2), at night from nocturnal nests and on central targets. The first wave is 2-4
  wasp drones or rogue ants (~140-260 HP each): five workers and two Soldiers beat it. Not yet measured in a
  sim run (tests were not run on this pass); the first-wave defence test is written and waiting.
- **Threat classes**: big animals (bird, mole, hedgehog, earthworm) are bosses or events at level 8-10 with
  2400-3500 HP; parasites and soil swarms are many and small; hazards are rare (weight 1-2) and late (minute 6+).
- **Perf** (headless `sim/tests/bench_map.gd`, this branch): idle Grand Meadow 4.5 ms/tick (Twin Hollows
  1.0); 40 units + hero per side attack-moving across it 39 ms/tick avg, 100 ms worst (Twin Hollows 15 / 42).
  The cost is O(units x entities) scans in acquire, steering and auras; auto-acquire now box-rejects far
  entities first (8.3 -> 1.4 ms/tick for ten idle units on Grand Meadow). Agent H's spatial index is the
  real fix.
  Grand Meadow v2 (32 camps, 106 creeps, 34 neutral buildings): idle 5.6 ms/tick, armies 50 ms/tick avg,
  71 ms worst, i.e. at the 50 ms budget. Calm spawners keep only one wave standing (filled nests made it
  7.9 / 67). The remaining cost is per-unit ability upkeep (about 2.8 ms idle, which Agent H's branch
  trims) and O(units x entities) scans; merge H's spatial index before shipping armies this size here. Agent H's A* (feat/sim-pace-perf) on Grand Meadow: 6.0 ms per plan on average, 66 ms worst
  (a base-to-base search around the creek), against 1.6 / 18 ms on Twin Hollows. A region graph over the
  bridges and tunnels (hierarchical A*) or cached bridge-to-bridge legs would cut the worst case.

## Day and night (Agent J)
An 8-minute cycle: 5 minutes of day (the last 30 s is dusk) and 3 minutes of night (the last 30 s is
dawn). A match starts one minute after sunrise. Rules and the client API are in docs/DAYNIGHT.md.

| bugs | tag | by day | at night | sight day / night |
|---|---|---|---|---|
| ant fighters (Soldier, Spitter, Fire Spitter, Major, Runner, Broodling) | diurnal | +10% damage, +10% speed | -10% damage, -10% speed | 8 / 5 |
| Rhino Beetle | diurnal | +10% damage and armor, +5% speed | -10% damage and armor, -5% speed | 8 / 5 |
| ant Worker | diurnal | +5% speed | -5% speed | 8 / 5 |
| spider fighters (Weaver, Trapdoor, Widow, Hatchling) | nocturnal | -10% damage, -5% speed | +10% damage, +10% speed | 6 / 9 |
| Giant Tarantula | nocturnal | -10% damage and armor, -5% speed | +10% damage and armor, +5% speed | 6 / 9 |
| Spiderling | nocturnal | -5% speed | +5% speed | 7 / 9 |
| Queen Ant (hero) | diurnal | +8% damage, +15% regen | -8% damage, -15% regen | 9 / 6 |
| Matriarch (hero) | nocturnal | -8% damage, -15% regen | +8% damage, +15% regen | 6 / 9 |

Dusk and dawn use the midpoint, so ant fighters are at 0% at twilight.

**Why these numbers**
- **Strategy, not a coin flip.** A swing of 10% each way (20% between noon and midnight) decides close
  fights and leaves clear ones alone. In the report's equal-budget duels, Soldier vs Trapdoor flips
  (ants win by day with 36% HP left, spiders win at night with 45%). Spitter vs Weaver stays an ant win
  either way (66% by day, 56% at night), and so does Major vs Widow. Tarantula vs Beetle stays a spider
  win (7% left by day, 45% at night). Run
  `godot --headless --path client -s res://sim/tests/balance_report.gd` for the current table.
- **Sight is the bigger lever.** At night ants only notice enemies at 5, just past Spitter range (4.5),
  while spiders see at 9. Spiders can engage first and pick fights at night. Ants should push in
  daylight and turtle at night. Spitter range (4.5) and Weaver range (5.0) still fit inside their
  faction's worst sight, so no ranged unit loses its range.
- **Workers barely change.** ±5% speed means about ±2-3% income from walking time. That is enough to
  notice and too little to dictate when to expand.
- **The day is longer than the night** (5 vs 3 minutes), which offsets the spider ambush identity.
  Spiders get shorter, sharper windows.
- **Creep camps sleep in their weak phase.** Ant creeps sleep at night and spider creeps by day, so a
  creeping route depends on the clock. Hitting a sleeper wakes its whole camp, so sleeping only gives
  you the first strike, never a free kill.
- **Heroes** get a smaller damage swing (8%) and a regen swing (15%), so a hero can't be farmed down
  just by waiting for the wrong phase.
- **Balance tooling** (`sim/balance.gd` duels and `test_balance.gd`) runs with the clock off by default,
  so the efficiency limits measure base stats. Pass `"day"` or `"night"` to compare.

## Unit roster and the balance matrix (Agent Q)
The full army roster (9 combat types per faction plus capital and healers, docs/UNIT_ROSTER.md) is
tuned against `sim/tests/balance_matrix.gd`, a deterministic harness that fails when balance breaks:

    godot --headless --path client -s res://sim/tests/balance_matrix.gd            # full, ~8 min
    godot --headless --path client -s res://sim/tests/balance_matrix.gd -- quick   # one budget, ~3 min
    godot --headless --path client -s res://sim/tests/balance_matrix.gd -- only=counters

**What it checks.** (1) Every roster unit fielded as half an army (supports, healers and kamikazes as a
quarter) next to its faction's T1 escort (Soldier + Spitter, Trapdoor + Weaver), against every other
unit fielded the same way, at 800, 1200 and 1600 resources: its win rate must stay within 30-70%.
(2) The counter rules in docs/UNIT_ROSTER.md hold (none inverted). (3) Colony vs Silk Court mixed armies
by tier (T1, T2, T3 compositions), with the clock off, by day and by night, at 1400 and 2000 resources:
35-65%. (4) Red vs Yellow Ants and each vs the Silk Court (species overrides applied), by day and by
night: 30-70%. Armies are equal cost within one cheap unit (`roster_battle.gd` fills each army to the
budget), spawn in a line (melee in front, ranged behind, siege at the back) and attack-move with a
simple scripted AI: autocast abilities fire by themselves, every other ability is used when it
obviously applies (charges on the nearest enemy in range, self bursts when enemies hug the caster,
ground effects on the nearest enemy), and unarmed healers follow the army.

**Why an escort.** Pure duels make every support unit lose and every air unit win against melee, which
says nothing about whether they are worth their cost in an army. Half an army is how a unit is fielded,
and the escort is the same for every unit of a faction, so the matrix compares units, while the faction
check compares the escorts and compositions.

**Tuning rounds** (quick matrix unless noted; "rate" = win rate against the average equal-cost army):

| round | change | result |
|---|---|---|
| 1 | design numbers from the roster doc | Colony won 89% of faction games; capitals 96%, Alate 88%; Silk Court support and siege 4-24%. Causes: the spider T1 core was ~20% weaker per cost than the ant core, the Spitter's autocast Acid Arc (30 spell damage in an area every 12 s), and rounding in the harness. |
| 2-3 | Trapdoor 180 total (hp 270, dmg 24), Weaver 150 total (hp 175, dmg 17); capitals -18% hp; Alate dmg 12 -> 10; Acid Arc 30 -> 20 damage, 12 -> 16 s | overshoot: Silk Court 78% |
| 4 | harness: the escort buys whatever the unit under test leaves (equal army costs); supports fielded at a quarter. Burster, Bullet Ant, Bombardier and Resin Layer cheaper; Jelly Carrier cheaper and stronger | faction 44% Colony |
| 5 | counter checks reworded to what the rule means: a kamikaze army always dies, so it is judged on the value it destroys (>= 70% of a clump, <= 50% of the same army spread out); traps are judged as the same army with and without its ground effects laid; capital cleave 1.5 -> 1.0 / 0.9 | |
| 6 | harness bug: unarmed healers attack-moved straight through the enemy line; they now follow the army. Web trap and pool cooldowns 1-2 s (charges are the mana pool); pools last 12 / 8 s so they are still there when chasers arrive | healer checks pass |
| 7-8 | Burster 140 total, 38 damage, splash 2.0; Bombardier medium armor, 240 hp, spray 16 s; kamikazes fielded at a quarter; Yellow's faster Soldier override removed (it reached the enemy ahead of its Spitters and lost) | all counters pass |
| 9 | harness: `army()` fills each army to the budget (rounding had made one side up to 6% cheaper); Soldier hp 190, Major 420, Runner 190/14 | faction 33% |
| 10-11 | Bullet Ant, Fire Spitter, capitals and Weaver down; Widow, Neurotoxin, spider healers, Burster and resin up; Orb Web 20/20% -> 15/15%; Silk Snare root 1.2 -> 1.0 s; Nurse Spit 60 / 3.5 s; faction games at two budgets | faction 56% |
| 12-13 | Spitter dmg 15 -> 14; Rhino 550 hp; spider healers and Orb Weaver cheaper; Spitting Spider 240 hp, 66 damage | faction 50%, counters pass; full matrix 8 failures |
| 14 | full mode at three budgets (800/1200/1600): two budgets left unit rates swinging 50 points on a 20-resource change | 7 failures |
| 15 | Major 400 hp, Widow 35 + 8/s, Jelly Carrier 150 total, Runner 200/15, Yellow Alate 160 hp, Spitting Spider 70 / 2.8 s, Balloon Bomber 70 hp | 4 failures |
| 16 | capitals priced up instead of cut further (Rhino 300/420, Tarantula 320/430 total; 600 hp each) so a capital still wins its 1-vs-4 duel (test_balance) but buys less escort; Trapdoor 255 hp; Major 25 damage; Widow 33; Jelly Pulse 40 mana, 5 s | 2 failures |
| 17-19 | Rhino 720 -> 760 total and 570 hp, Tarantula 700 total, Major 370 total; Weaver 15 damage; Fire Spitter 135 hp; Widow 32; Jelly Carrier 130 total | **balance matrix: ok** (full mode, 480 s) |
| 20 | **Ballistic pass** (user design): catapults now lob ballistic shells (`trajectory: ballistic`, arc 4, flight time = distance / 8) for 80 acid / 85 chitin, splash 2.2 with 50% at the edge, +30% vs structures, range 10, min range 3.5, 5 s reload; 200 / 190 hp, speed 2.4 / 2.3. Archer line added (Thorn Archer, Thorn Marksman, Thorn Volleyer, Needle Spinner, Needle Storm), so the matrix now has 32 units. New counter checks: catapults lose to Runners, Wolves, Alates and Balloon Bombers (<= 30% value left on average); catapults shell holding clumps untouched; rapid archers shoot down Alates; volleys hurt clumps more than spread lines | catapults 82% / 71% inside combined arms, spider archers 27% / 18%; 6 failures |
| 21 | catapults priced up (Bombardier 360, Slinger 380 total) instead of hitting softer; Needle Spinner 150 hp, 9 damage, range 6; Needle Storm 270 total, 200 hp, barrage 32; Thorn Marksman cheaper; Yellow's T3 mix fields a Herald (it has the Royal Altar) instead of an Alate | 2 failures |
| 22-23 | Rhino 540 hp; Thorn Marksman 220 total, 66 per shot; Widow 31 | round 22: 1 failure (Widow 72%); Colony wins 44% of faction games; species and every counter check pass. Round 23 (Widow 31) is **not verified**: the run was stopped when all test runs were halted |

**Result before the ballistic pass** (round 19): every roster unit between 32% (ant_bullet_ant) and 68% (ant_bombardier_beetle);
all counter checks hold; Colony wins 39% of mixed-army games vs Silk Court (35-65%); Red vs Yellow, Red vs Silk Court and Yellow vs Silk Court
within 30-70%. The full win-rate matrix and the per-unit cost-efficiency table are in docs/UNIT_ROSTER.md
("Balance matrix and cost efficiency"); `balance_report.gd` prints the per-unit DPS / eHP / power/cost²
table and the duel matrix for all units, including the new ones.

**What the numbers say.**
- The Colony wins 44% of the mixed-army games (39% before the ballistic pass; inside the 35-65% band, leaning Silk Court). By tier it
  is lopsided: ants win T1 (cheap line) except at night, T3 is split, and **the Silk Court wins all six T2
  games** (control: snares, cocoons, Orb Web against Bursters, Resin Layers and the Jelly Carrier). The
  aggregate check passes; T2 is the next thing to tune, ideally with a per-tier band in the harness.
- Healers are worth about their cost in these short fights at the halved-HP pace (two Nurses heal about
  400 HP in a 1600-resource fight, roughly the HP of the two Soldiers they replace). Single-target healers
  punish damage spread over the line and lose most of their worth when ranged units focus them.
- Kamikazes destroy 90-100% of a clumped army's value and under half of the same army spread out.
- Capitals win every pure 1-vs-T1 duel at 600 resources but no longer decide a mixed fight by themselves.
- The matrix is deterministic but each cell is still one battle per budget: a single change can move a
  borderline unit a few points. Re-run the full mode after any balance change.

### Ballistic siege and archers
Catapults (Bombardier Beetle, Silk Slinger) are devastating where the shell lands and helpless
everywhere else. One shell kills workers and spiderlings (80 acid / 85 chitin against 60-75 hp) and
splashes a 2.2 circle (full damage in the inner half, 50% at the edge). Buildings take acid's 150% or
chitin's 125%, then another +30%. But the shell takes about a second to arrive (distance / 8), lands on
the ground point the target stood on (anything that keeps moving dodges it), never hits flyers, and
cannot be fired inside 3.5. With 190-200 hp and 2.3-2.4 speed, the catapults die to anything fast that
reaches them. The harness checks exactly that: Runners, Wolves, Alates and Balloon Bombers leave them at
most 30% of their value on average, while a clump holding its ground (Weavers, Spitters, Majors) or a
Spitter Mound is shelled without loss. The catapults are priced (360 / 380) so that inside a mixed army
they stay within the 30-70% band rather than deciding every fight.

Archers: rapid archers (Thorn Archer, Needle Spinner) shoot fast straight shots with double damage
against air and are the dedicated anti-air. Heavy archers (Thorn Marksman, and the Spitting Spider on the
spider side) fire one big slow shot at long range. Volley archers (Thorn Volleyer, Needle Storm) loose a
barrage of 6-7 ballistic shells over a 2.5 radius. A volley takes 60% of a holding clump's value in its
first 5 s, against 8-34% of the same army spread out. Balloon Bombers still beat clumped archers: a
kamikaze is the answer to a clump of light units, and Spitters and Alates are the answer to Balloons.
## Heroes: roster v1 (Agent W)

Eleven heroes (3 Colony, 3 Silk Court, 2 Centipede pending their faction, 3 mercenaries). Full tables in
docs/HEROES.md (Roster reference). Desk numbers, not yet measured: the user stopped every test and balance run
while this branch was made, so the duel matrix (`sim/tests/hero_matrix.gd`, band 35-65%) has **not** been run.

Budgets used, so every hero sits near the Queen and the Matriarch:
- **Level 1 body**: 500-725 HP (STR heroes high, INT and AGI low), 22-29 damage, 3.6-6.3 armor. Level 10 apex:
  1000-1750 HP, 47-70 damage, at most about 14 base armor (agility growth was cut from ~3 to ~2.2 per level and
  the apex agility bonus to 6 so agility heroes still die to focus fire).
- **Single-target nuke**: 50-80 damage at rank 1, +30-40 per rank (WC3 Storm Bolt scale), 7-12 s cooldown.
  Area nukes the same per target with a 2.2-2.5 radius.
- **Disables on heroes**: stun 0.5-1.0 s at rank 1, +0.15-0.25 per rank; channeled holds (Titan's Grip,
  Thousand Cuts) 2.2-2.6 s but they lock the caster too.
- **Ultimates**: 90-150 s cooldown, -10 to -15 s per rank; burst ultimates 220/330/440 (Guillotine) and
  damage-over-time ultimates 270/390/510 (Death Sting) stay below a level 6 hero's HP, so a kill needs a follow-up.
- **Auras**: +1 armor / +8-10% damage or attack speed / +1-1.5 HP per second at rank 1, like the Queen's.
- **Mercenaries** cost 200 food, 350 minerals (Queen 150/300) and revive at 50% (Queen 40%), paying for instant
  hire and for being any faction's answer.
- **Hero count**: the second and third heroes need tier 2 and tier 3 buildings and split XP three ways, so
  three heroes is a late-game commitment, not a rush.

Watch when the matrix runs: healers (Symbiote Mother, Firefly Sage) in pure duels, the Mantis burst at level 10,
and the Hornet, which flies low and so takes melee hits today.

## Open questions
- Hard supply maximum (WC3 100, SC2 200) is a sim/match setting, not data. 100 is my suggestion.
- A third resource per faction (Silk for spiders, Nectar for bees) is out of v0 scope.
- `ant_broodling` and `spider_hatchling` are summon-only, are tagged `summoned`, and have zero cost.
- Twin Hollows still uses faction units as creeps (soldiers, widows, a rhino beetle); they have no
  creep block, so they pay no bounty and drop nothing. Swap them for `creep_*` units when it is retuned.
- Capitals win every equal-budget duel (see "Attack types"). Watch whether they need a longer gate or
  less cleave once kiting and abilities are in.
  Neutral creeps will reuse the unit data later.
- Capitals win every equal-budget duel against T1 units (see "Attack types"); since the roster pass they
  are priced so that they no longer win mixed fights alone (see "Unit roster and the balance matrix").
- There are no Bees in data yet; when they land they are the first air units and the first real test of
  `can_target_air` and the pierce row.

<!-- building-hp-pass:start -->

### Building HP pace pass (tools/scale_building_hp.py)

Squad = 8 average tier-2 fighters of the race (effective DPS on the building). Targets: walls/traps 12.5 s, defenses 35 s, production 25 s, main base 67.5 s; factor clamped 40-100 %, hp >= 150; production armor capped at 3.

| race | squad DPS (mean) | kind | mean factor | buildings |
|---|---|---|---|---|
| ants | 78 | base | 1.00 | 1 |
| ants | 88 | defense | 1.00 | 2 |
| ants | 89 | production | 1.00 | 16 |
| bees | 21 | base | 1.00 | 1 |
| bees | 23 | defense | 1.00 | 1 |
| bees | 23 | production | 0.84 | 7 |
| centipedes | 78 | base | 1.00 | 1 |
| centipedes | 86 | defense | 1.00 | 1 |
| centipedes | 88 | production | 1.00 | 14 |
| centipedes | 75 | wall | 1.00 | 1 |
| parasites | 60 | base | 1.00 | 1 |
| parasites | 66 | defense | 1.00 | 1 |
| parasites | 69 | production | 1.00 | 12 |
| parasites | 60 | wall | 0.75 | 1 |
| spiders | 48 | base | 1.00 | 1 |
| spiders | 57 | defense | 1.00 | 1 |
| spiders | 55 | production | 1.00 | 13 |
| spiders | 58 | wall | 1.00 | 2 |
| termites | 55 | base | 1.00 | 3 |
| termites | 59 | defense | 1.00 | 1 |
| termites | 65 | production | 0.99 | 12 |
| termites | 52 | wall | 0.40 | 1 |
| wasps | 40 | base | 1.00 | 1 |
| wasps | 42 | defense | 1.00 | 1 |
| wasps | 42 | production | 0.99 | 12 |
| wasps | 38 | wall | 0.60 | 1 |

| building | hp old -> new | armor |
|---|---|---|
| ant_beetle_pen | 1020 -> 1020 | 5 -> 3 |
| ant_caste_chamber | 760 -> 760 | 4 -> 3 |
| bee_royal_cell | 750 -> 540 | 3 |
| bee_royal_jelly_lab | 1000 -> 540 | 4 -> 3 |
| bee_stinger_barracks | 600 -> 570 | 2 |
| bee_upgrade_spire | 700 -> 570 | 2 |
| bee_wax_forge | 650 -> 570 | 2 |
| centipede_deep_nest | 960 -> 960 | 5 -> 3 |
| parasite_engorgement_sac | 1200 -> 1200 | 5 -> 3 |
| parasite_tissue_wall | 1000 -> 750 | 5 |
| spider_brood_throne | 940 -> 940 | 4 -> 3 |
| termite_acid_cannon_mound | 1330 -> 1330 | 5 -> 3 |
| termite_acid_vault | 1260 -> 1260 | 5 -> 3 |
| termite_clay_chamber | 980 -> 980 | 5 -> 3 |
| termite_cocoon_chamber | 1330 -> 1330 | 5 -> 3 |
| termite_fungus_farm | 840 -> 840 | 4 -> 3 |
| termite_mud_wall | 1680 -> 670 | 8 |
| termite_mutation_tower | 1260 -> 1260 | 5 -> 3 |
| termite_nuptial_spire | 1190 -> 1190 | 5 -> 3 |
| termite_nursery | 1190 -> 1190 | 5 -> 3 |
| termite_royal_cell | 1960 -> 1630 | 7 -> 3 |
| termite_soldier_gallery | 1400 -> 1400 | 6 -> 3 |
| termite_upgrade_spire | 1190 -> 1190 | 5 -> 3 |
| termite_ventilation_shaft | 1000 -> 1000 | 4 -> 3 |
| wasp_hornet_throne | 1120 -> 1010 | 4 -> 3 |
| wasp_paper_wall | 800 -> 480 | 4 |

<!-- building-hp-pass:end -->

<!-- damage-pass:start -->

### Damage pass (tools/scale_damage.py)

Attack dmg x1.15 (attacks under 10: at least +1) for units, heroes, creeps, towers and species overrides; damage-dealing ability and zone effects x1.1 (damage, barrage, dot, plague, attach, burning zones). Healing, shields, slows and durations unchanged. Same factors for every race. Changed: 239 attacks, 289 effect values in 427 files.

<!-- damage-pass:end -->

Damage pass sanity (1v1 basic soldiers, from 12 units apart, seconds incl. the walk-in; before -> after):
ants v ants 16.3 -> 14.4, ants v spiders 9.0 -> 7.9, spiders v spiders 11.2 -> 10.8, centipedes mirror 12.7 -> 11.2,
wasps mirror 8.9 -> 8.0, termites mirror 24.6 -> 22.4, parasites mirror 16.4 (latch, unchanged). A basic soldier kills an
enemy worker in 2.4-10 s (ants 5.0-7.8, termites 6.2-10.1). DPS per 100 cost rises 13-15 % for every race (ants 7.3,
spiders 8.0, centipedes 7.4, termites 6.5, wasps 5.4, parasites 5.5). Re-tuned with it: element ring water->fire 130 -> 115,
metal->earth 110 -> 120 (test_element_balance window 60-75 %). Wasp yellowjackets still cannot reach termite and spider
workers or termite soldiers in a 1v1 (timeouts, not damage): open item.

<!-- speed-pass:start -->

### Speed pass (tools/scale_speed.py)

Bugs move faster. Movement speed: ground units and heroes x1.3 (hero per-level speed and form speed bonuses too), workers x1.25, flyers x1.2; acceleration and turn rate scale with the unit's speed factor where data sets them (the code defaults, 20 u/s² and 720 °/s, already reach top speed in a few ticks and are unchanged). Projectile speeds x1.15 (attack projectile_speed, barrage effects). Flat evolution speed bonuses x1.3. Attack speeds, slows and haste percents are unchanged. Changed: 586 movement values and 79 projectile speeds in 246 files.

Movement stays stable at the higher speeds (sim/move_step.gd): a ground step longer than 3/4 of the smallest unit collision radius in the data is split into sub-steps, each checked against footprints and terrain (no tunnelling through thin footprints); the build-slot arrival tolerance grows with the per-tick step; surround slots and the final leg still land exactly on the goal (no overshoot).

<!-- speed-pass:end -->
