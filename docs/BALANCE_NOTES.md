# Balance Notes (data v0)

First-pass numbers for Ants (base, Red, Yellow) and Spiders. These are starting points to playtest
against, not tuned values. The goal of v0 is that the core loop works end to end and that the two
factions feel different, not that they are balanced.

## Units and conventions
- **Distances and speed** are in sim world units (a unit is about 0.5 radius, a building about 2.0), and speed is
  in world units per second. This is WC3 scale divided by 100: speed 2.7 is "normal", melee range is
  0.9-1.5, ranged is 3.5-5.0, and ability radius is 2-9. The sim loader converts to fixed-point so the
  sim stays deterministic.
- **Times** (`build_time`, mutation `time`, `cooldown`, `duration`) are in seconds; the sim converts to ticks.
- **Armor** is assumed to work like WC3: each point reduces damage by about 6%, with diminishing returns.
  The table below uses `eHP = hp * (1 + 0.06 * armor)`.
- **Cost** is always `{food, minerals}`. A mutation's cost is paid *on top of* the source unit, so a
  Soldier really costs a Worker (50f) plus the mutation (40f/50m) = 90f/50m.
- **Food vs minerals**: workers cost food only, buildings cost mostly minerals, and fighters cost both.
  Saturating minerals builds tech; saturating food makes more bodies. Both matter, so expanding is worth it.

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
  - A worker on a nearby node brings in roughly 40-45 resources a minute (5 per trip, 2 s gather plus
    the walk at speed 2.7). So a Feeder is worth about 2/3 of a worker, pays for itself in about 4 minutes,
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
  should beat about 4 T1 units of the same cost, and it is countered by kiting (speed 2.2-2.3).
- **Ants vs Spiders.** Ant workers are cheaper and faster (50f/12s vs 60f/14s), so ants expand and replace
  losses quicker. Spider units are fewer and tougher (Trapdoor 538 eHP vs Soldier 403 eHP) and get
  ambush bonuses: Burrow doubles the first strike, Great Web reveals the area and hides allies, and
  Egg Sac hatches after a delay. Spider costs are about 15-25% higher per fighter to pay for that.
- **Red Ants** lose the Venom Nest/Spitter and get the Ember Nest/Fire Spitter: shorter range (3.5 vs 4.5)
  with a 6 DPS burn that doesn't stack. They are better at forcing fights and worse at sieging from range.
  Soldiers get +2 damage. Overall they hit harder in the early game with a weaker late-game poke.
- **Yellow Ants** have workers that carry 6 instead of 5, which is about +20% income per trip. Workers also
  move faster (3.0) but are more fragile (105 hp). Yellow loses the Major caste. Its T2 is the Tunnel
  Network with the Runner raider (3.8 speed), and the Beetle Pen requires the Tunnel Network instead.
  The +20% income is the biggest balance risk in v0. If it is too strong, reduce `carry` back to 5 and
  give a shorter `gather_time` (2.0 -> 1.8) instead.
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
- **Drops**: 5-50% per item, bigger creeps drop more and rarer things (amber relics only from bosses).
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

## Open questions
- Hard supply maximum (WC3 100, SC2 200) is a sim/match setting, not data. 100 is my suggestion.
- A third resource per faction (Silk for spiders, Nectar for bees) is out of v0 scope.
- `ant_broodling` and `spider_hatchling` are summon-only, are tagged `summoned`, and have zero cost.
- Twin Hollows still uses faction units as creeps (soldiers, widows, a rhino beetle); they have no
  creep block, so they pay no bounty and drop nothing. Swap them for `creep_*` units when it is retuned.
- Capitals win every equal-budget duel (see "Attack types"). Watch whether they need a longer gate or
  less cleave once kiting and abilities are in.
- There are no Bees in data yet; when they land they are the first air units and the first real test of
  `can_target_air` and the pierce row.
