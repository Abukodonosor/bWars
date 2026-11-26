# Hive of the Meadow (Bees): faction design (Agent Z)

Faction id `bees`. The air faction: most of the army flies, so it ignores terrain, walls and chokes, picks
its fights and leaves before the enemy's slow ground army arrives. Air layer rules: docs/AIR.md.

## Identity

- **Mobile air armies, hit and run.** Seven of the nine combat types fly. They cross water, cliffs and
  walls in a straight line and cannot be touched by ground melee. They also block nothing.
- **Auras and swarm buffs.** The Banner Drone, the Queen Bee and the Royal Nurse make a swarm that sticks
  together much stronger than the same bees spread out.
- **Fragile but fast and flexible.** Light armour, low HP, the fastest units in the game. Bees win by
  choosing where to fight, not by trading head-on.
- **Weak to anti-air.** Spitter Mounds and Web Spires, Thorn Archers, Weavers, Widows, Alates. Spider webs
  (Web Spire, Silk Snare, the Matriarch's Web Snare) pull flyers down to the ground, where ground melee
  can kill them.
- **Diurnal.** By day bees get +10% damage and speed and see 8; at night they get -10% and see 5
  (`circadian`, same shape as the ants). Bumblebees are cold-hardy: they lose less at night.
- **Low hover frontline.** The Guard Bee and the Bumblebee fly so low that they stay on the **ground**
  layer (`hover`: drawn at a flight height but ground for collision and targeting). They are the anchor
  that ground melee can reach, so a bee army is never untouchable.

## Economy (same resource ids, themed names)

The sim keeps `food` and `minerals`, so every rule, map and UI works unchanged. The bee UI should show
them as **Nectar** (food) and **Wax** (minerals): engine need, see docs/AIR.md "Engine needs".

- **Worker Bee** (`bee_worker`): a flying worker. It gathers nectar and wax straight over any terrain,
  builds (tag `builder`: flyers cannot build without it), and dabs nectar on wounded allies
  (`bee_nectar_dab`, energy, 40-60% of the Royal Nurse like every worker heal). Flying workers cannot be
  raided by ground melee. Ranged harass and anti-air towers are the answer.

## Buildings

| id | name | role | tier | crew (min/max) | what it does |
|---|---|---|---|---|---|
| `bee_hive` | Hive | base | 1 | 3/6 | Town hall: trains Worker Bees, takes in nectar and wax, supply 10. |
| `bee_honeycomb` | Honeycomb House | supply | 1 | 1/2 | Supply 8; mutates the Royal Jelly Nurse. |
| `bee_nectar_feeder` | Nectar Feeder | economy | 1 | 1/2 | Dropoff with a small nectar trickle. |
| `bee_wax_forge` | Wax Forge | mutation | 1 | 2/4 | Worker -> Guard Bee, Worker -> Stinger Archer. |
| `bee_stinger_barracks` | Stinger Barracks | mutation | 1 | 2/4 | Worker -> Wasp Raider, Worker -> Sting Bomber (T2). |
| `bee_royal_cell` | Royal Cell | utility (altar) | 1 | 2/4 | Hero altar: Queen Bee, Hornet Warlord (and the Firefly Sage once Agent W ships it). |
| `bee_watch_tower` | Watch Tower | defense | 1 | 2/3 | Stinger tower: hits air and ground. |
| `bee_upgrade_spire` | Upgrade Spire | upgrade (T2 gate) | 2 | 3/5 | Worker -> Honey Dripper, Worker -> Pollen Drifter. |
| `bee_royal_jelly_lab` | Royal Jelly Lab | mutation (T3 gate) | 3 | 2/4 | Wasp -> Hornet, Worker -> Banner Drone, Honey Bomber, Bumblebee. |

## Roster

Costs are totals (worker plus every mutation). Air = flies, hover = low flight on the ground layer.
Final numbers are in `data/`; the balance results are in "Balance" below.

| id | name | role | tier | layer | building | from | idea |
|---|---|---|---|---|---|---|---|
| `bee_worker` | Worker Bee | worker, heals | 1 | air | `bee_hive` | - | Gathers, builds, heals with energy. |
| `bee_guard` | Guard Bee | melee frontline | 1 | hover | `bee_wax_forge` | worker | The hive door guard: tough for a bee, cheap, hits ground only. |
| `bee_stinger_archer` | Stinger Archer | ranged, anti-air | 1 | air | `bee_wax_forge` | worker | Shoots thorn darts at air and ground. |
| `bee_wasp_raider` | Wasp Raider | skirmisher | 1 | air | `bee_stinger_barracks` | worker | Fastest unit: melee hits on workers and casters, Wasp Dart burst of speed to get away. |
| `bee_sting_bomber` | Sting Bomber | kamikaze (dive) | 2 | air | `bee_stinger_barracks` | worker | Dives onto the target and bursts with its stinger sac. Shot down, it still bursts. |
| `bee_honey_dripper` | Honey Dripper | trapper | 2 | air | `bee_upgrade_spire` | worker | Drops sticky honey pools that slow ground enemies, then darts in. |
| `bee_pollen_drifter` | Pollen Drifter | area healer | 2 | air | `bee_upgrade_spire` | worker | Pollen Cloud: area heal pulse around it. |
| `bee_royal_nurse` | Royal Jelly Nurse | single healer | 1 | air | `bee_honeycomb` | worker | Royal Jelly: strong single-target heal. |
| `bee_banner_drone` | Banner Drone | support, aura | 3 | air | `bee_royal_jelly_lab` | worker | Pheromone Banner: allies around fly faster and sting faster. |
| `bee_hornet` | Hornet | air elite | 3 | air | `bee_royal_jelly_lab` | `bee_wasp_raider` | Heavy flyer that fights air and ground, Stinger Burst. |
| `bee_honey_bomber` | Honey Bomber | siege | 3 | air | `bee_royal_jelly_lab` | worker | Drops ballistic honey bombs (min range, splash, acid vs buildings). Cannot hit air. |
| `bee_bumblebee` | Bumblebee | capital tank | 3 | hover | `bee_royal_jelly_lab` | worker | Huge furry tank, splash slam, Buzz Shield. |

Summoned ground effect: `bee_honey_pool` (Honey Pool: ground enemies inside -45% speed, -20% attack speed).

## Heroes

| id | name | primary | idea |
|---|---|---|---|
| `hero_queen_bee` | Queen Bee | INT | Aura and summon hero: Hive Aura (allies regen and attack faster), Call the Swarm (summons worker-sized swarm bees), Royal Decree (heal + haste burst). Flies. |
| `hero_hornet_warlord` | Hornet Warlord | AGI | Fighter: Venom Lunge (dash and strike), Stinger Burst, Predator Wings (passive evasion of slows). Flies. |
| `hero_firefly_sage` | Firefly Sage | INT | **Owned by Agent W** (feat/heroes-roster, tavern mercenary). The bee altar lists it once that data lands. Bees ship no copy, so the ids stay unique. |

The bee hero ability ids use `bee_queen_*` and `bee_warlord_*` so they never collide with the tavern's
`hornet_*` (Hornet Raider) and `firefly_*` ids.

## Species overlays

| id | name | change |
|---|---|---|
| `honeybee_hive` | Honeybees | Economy: Worker Bees carry more, Nurses heal more. |
| `bumblebee_hive` | Bumblebees | Cold-hardy and tough: more HP on Guards and Bumblebees, smaller night penalty, slower flyers. |
| `hornet_hive` | Hornets | Aggression: Wasp Raiders and Hornets hit harder, Sting Bombers cheaper; no Pollen Drifter. |

## Counters

| bees are good against | bees are bad against |
|---|---|
| melee-only armies (most of them cannot hit air) | anti-air towers (Spitter Mound, Web Spire, Watch Tower) |
| slow siege and catapults (catapults cannot hit air) | massed ranged anti-air (Weavers, Widows, Thorn Archers, Spitters) |
| undefended workers and expansions (raids over walls) | webs: Web Spire, Silk Snare and Web Snare ground them for melee |
| static armies (they choose the fight) | splash anti-air on a clump (Spitter acid arc) |

What bees must keep true (balance matrix, "7b"): bee air beats melee-only armies (Wasp Raiders vs Soldiers
and Trapdoors). The archer lines with +60% vs air (Thorn Archer, Needle Spinner) beat Wasp Raiders and
Stinger Archers. Stinger Archers beat Balloon Bombers, and Hornets beat Alates. Plain Spitters and
Weavers are **not** enough on their own against a wasp dive (equal-cost arithmetic: the wasps close in
about a second and out-damage them). Ants and spiders answer bees with archers, towers and webs.

## Ids for Agent G (models) and Agent O (icons)

Units: `bee_worker`, `bee_guard`, `bee_stinger_archer`, `bee_wasp_raider`, `bee_sting_bomber`,
`bee_honey_dripper`, `bee_pollen_drifter`, `bee_royal_nurse`, `bee_banner_drone`, `bee_hornet`,
`bee_honey_bomber`, `bee_bumblebee`, `bee_honey_pool` (ground effect), `bee_swarmling` (Queen summon),
`bee_super_sky_hornet` (Elemental Apex super form, flies). Traits: `trait_wax_armor`, `trait_barbed_stinger`,
`trait_royal_growth`, `trait_hive_resonance`; super form `super_bees`.
Buildings: `bee_hive`, `bee_honeycomb`, `bee_nectar_feeder`, `bee_wax_forge`, `bee_stinger_barracks`,
`bee_royal_cell`, `bee_watch_tower`, `bee_upgrade_spire`, `bee_royal_jelly_lab`; plus the spider anti-air
tower `spider_web_spire`.
Heroes: `hero_queen_bee`, `hero_hornet_warlord`.

**Look.** Team colour on the abdomen stripes. Palette: honey gold `#f2b632`, wax cream `#f6e7b0`, black
`#1c1a17`, wing glass blue-white. Glows: amber honey `#ffb347`, pollen yellow `#ffe066`. Flyers float at
`flight_height` with a blurred-wing shimmer and a soft ground shadow (the client draws the shadow at the
unit's x/y and the body at flight height). Hover units (`bee_guard`, `bee_bumblebee`) skim low, at about
0.6 to 0.8 world units.

| id | brief |
|---|---|
| bee_worker | Small fuzzy honeybee with pollen baskets on its hind legs; carries a nectar droplet or a wax flake. |
| bee_guard | Stocky bee standing upright on its wings, with a short barbed stinger held forward like a spear and wax-plate shoulder guards. |
| bee_stinger_archer | Slim bee holding a bundle of thorn darts; its abdomen arches forward like a crossbow. |
| bee_wasp_raider | Lean yellow-black wasp with a pinched waist, swept-back wings and long legs dangling; aggressive angles. |
| bee_sting_bomber | Bee with a hugely swollen, glowing amber venom sac; it trembles in flight and its glow pulses faster as it dives. |
| bee_honey_dripper | Round bee carrying a dripping honeycomb cell under its body; a trail of honey drops behind it. Effect: a glossy amber honey puddle with bubbles. |
| bee_pollen_drifter | Fluffy, pollen-dusted bee wrapped in a slowly turning cloud of yellow motes. |
| bee_royal_nurse | Pale cream-gold bee carrying a glowing royal-jelly bead between its forelegs. |
| bee_banner_drone | Big-eyed drone carrying a petal banner on a stalk, scattering pheromone sparkles. |
| bee_hornet | Large red-brown and yellow hornet with a broad head and heavy mandibles; its stinger glows. |
| bee_honey_bomber | Heavy bee slung under a wax bomb pod full of honey; its wings beat hard under the load. |
| bee_bumblebee | Huge round furry bumblebee in black and gold bands with tiny wings, low and slow like a flying boulder. |
| bee_hive | A hanging wax-and-paper hive on a short stump, with hexagonal comb visible at the entrance. |
| bee_watch_tower | A tall, thin comb pillar topped by a lookout cell with stinger spikes. |
| spider_web_spire | A silk-wrapped stone spike with a radial web stretched across the top that shoots strands up at flyers. |

## Balance

**Status: not measured.** The user stopped all test and balance runs on this branch, so the numbers are a
first pass set by equal-cost arithmetic against the shipped roster:
- T1 bees cost what the T1 ants cost (Guard Bee = Soldier 90/50, Stinger Archer 95/65, Wasp Raider
  100/60). The Guard Bee is a Soldier with a poison sting instead of a charge.
- Air units have about 20% less HP per cost than their ground peers, paid for by speed (3.6 to 4.5) and
  by being out of reach of ground melee.
- The healers sit on the ant pattern: Royal Jelly is about Nurse Spit, Pollen Cloud a little less than
  Jelly Pulse. The Worker Bee's Nectar Dab is 43% (burst) and 45% (sustained) of the Royal Nurse, which
  passes the 40-60% worker-heal rule.
- The capital and siege mirror the Rhino Beetle and the Bombardier, with less range and HP on the siege
  because it flies over walls.

`sim/tests/balance_matrix.gd` now includes bees: the unit matrix (30-70% per unit), mixed-army series
bees vs ants and bees vs spiders (35-65%), and the air counters. **Run it before merging**:
`godot --headless --path client -s res://sim/tests/balance_matrix.gd`. Expected risk: the ant and spider
melee rows (Soldier, Bullet Ant, Wolf, Trapdoor) lose most games against bee air, so the Bullet Ant (32%
before bees) may drop under 30%. Likely fixes: lower Wasp Raider HP, or give the Guard Bee more of the
bee escort.

## Coordination

- **Agent W (heroes, feat/heroes-roster):** owns `hero_firefly_sage` (tavern mercenary) and
  `hero_hornet_raider` (its level 10 form is now "Hornet Marauder", so it is not confused with the bee
  Hornet Warlord). When that branch lands, `bees.json` gets `"max_heroes": 3`, `"hero_tiers": [1, 2, 3]`
  and `hero_firefly_sage` in `heroes`, and `bee_royal_cell.produces` lists it too. The bee heroes then
  need `affinity` {element, time} with a level 1 `affinity_<element>` unlock (Queen Bee: earth/diurnal,
  Hornet Warlord: metal/diurnal), and `max_level` 4 on regular abilities and 3 on the ultimate (already
  so).
- **Resource names:** the HUD shows food and minerals. "Nectar" and "Wax" need the engine change in
  docs/AIR.md.
