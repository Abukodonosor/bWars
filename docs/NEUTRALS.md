# Neutrals: creeps, camps and mercenaries

WC3-style neutral camps: heroes farm them for XP, bounty and loot; mercenary camps sell neutral
units to whoever stands nearby. Neutrals are bugs and other things of the meadow (insects, arachnids,
plants, fungi, swamp and wood; no reptiles), plus structures: obstacles that block shortcuts, caches
and nests that spawn waves. Everything is data (`data/neutral/`); the sim rules live in
`sim/neutral.gd`, XP stays in `sim/heroes.gd` (docs/HEROES.md). Tables below are the output of
`python3 tools/neutral_report.py` (rerun it after retuning and paste).

## Data
- **Creeps**: `data/neutral/units/*.json`, ordinary units with `faction: "neutral"` plus:
  - `level` (1-10, drives XP falloff) and `xp` (WC3 creep curve 25, 40, 60, 85, 115, 150, 190, 235, 285, 340).
  - `creep {size, bounty, threat_class, threat_level, counter, boss?, life?, death_ability?}`: `size` tiny / small /
    medium / large / huge, and `collision.radius` must fit it
    (tiny 0.2-0.35, small 0.35-0.55, medium 0.55-0.8, large 0.8-1.2, huge 1.2-2.0; `tools/validate.py`).
    `bounty` is food/minerals paid to the killer's owner. Loot is master's (`docs/LOOT.md`): each creep is
    independently on the seeded sim RNG.
  - Day/night: tag `diurnal` or `nocturnal` (for abilities and the client), and `sleeps_at` `"day"` / `"night"`
    (same field as Agent J's day/night schema). Diurnal creeps sleep at night and nocturnal ones by day.
  - Tags `creep` and `size_<size>` for filters; `supply` matters only once hired.
- **Kinds** (tags): bugs; `plant` (rooted: `speed` 0 and tag `rooted`: flytrap, pitcher plant, thorn bush,
  sundew, thorn vine, Venus Flytrap Behemoth); `fungus` (puffball, mushroom giant); `swamp` (bog slime, mud
  elemental); `wood` (thorn vine, Ancient Stump Guardian); `night_guard` (firefly, dusk moth);
  `nature_guardian` (bosses that guard the centre and expansions).
- **Death abilities**: `creep.death_ability` names an ability whose effects fire where the creep dies
  (puffball and mushroom giant spore clouds).
- **Abilities**: `data/neutral/abilities/`, all on the existing ability system (passives, auras, autocasts):
  Venom Sting and Vinegar Spray (on-hit poison), Thick Carapace (+3 armor, +2 HP/s), Swarm Frenzy (+15%
  attack speed aura), Mantis Grip (on-hit 40% slow), Snap / Crushing Snap (on-hit stun 0.6 / 1 s),
  Sweet Lure (on-hit pull 2.5 + acid digest), Devouring Lure (boss autocast: pull everything within 7 by 4,
  30 damage), Sticky (on-hit 50% slow), Vine Grasp (on-hit root), Spore Burst / Choking Spores (death
  clouds), Call Drones (boss autocast while fighting: 3 Wasp Drones for 30 s). A pull is a `knockback`
  with a negative `distance` (it stops at the source).
- **Mercenary camps**: `data/neutral/buildings/`, neutral invulnerable buildings with
  `mercenary {hire_radius, offers: [{unit, cost, stock, restock}]}`.
- **Camp presets**: `data/neutral/camp_presets/camp_presets.json` (`schema/camp_preset.schema.json`):
  `{id, name, difficulty, hero_level, units, guard_radius?, leash_radius?, respawn?}`. The editor's camp
  palette and `tools/gen_grand_meadow.py` place camps from them; maps store the result, not a reference.
- **Neutral structures**: `data/neutral/buildings/`, neutral buildings with
  `destructible {respawn?, xp?, bounty?, loot?, spawner?, threat_class?, counter?}`, armor type `fortified`, and
  `collision.blocks_pathing` (false for caches, which units walk over)
  (pierce 40%, poison 25%, bite 60%, chitin 110%, acid 125%: bring jaws and acid, not stingers).
  Three kinds, by data:
  - **Obstacles** (`blocks_pathing`, no spawner): fallen log, boulder, thorn wall, giant web (regrows 240 s),
    dense bramble (regrows 180 s). They close a gap until destroyed; destroying one opens the shortcut.
  - **Spawners** (tag `spawner`, `spawner {unit, count, interval, max_alive}`): wasp nest, hornet hive, rogue
    ant mound, termite mound, spider egg sacs. A wave of `count` every `interval` seconds while fewer than
    `max_alive` of its spawns live; spawns join the structure's camp (and its fight). Destroying it stops it.
  - **Caches** (`blocks_pathing: false`): honey pot (300 food), wild aphid farm (400 food, spawns aphids),
    glowing crystal cache (300 minerals and `cache:large` loot).
  Player units fight obstacles and caches only on an explicit order (WC3 trees); spawners are auto-acquired
  like creeps. A calm camp's spawner keeps one wave on guard; it sends waves up to `max_alive` only while
  the camp fights. Camp presets list `structures`; in maps a structure joins a camp with `buildings[].camp`.
- **Text**: every neutral unit, structure and ability has a `description` and a placeholder `tooltip` (no hard
  numbers, docs/TEXT_STYLE.md); status effects carry their own buff-bar text.

## Creeps

| creep | class | size | lvl | hp | armor | attack | dps | speed | radius | xp | bounty f/m | sleeps |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Aphid | bug | tiny | 1 | 120 | 0 light | melee 5/1.2s r0.6 | 4.2 | 2.2 | 0.3 | 25 | 7/1 | night |
| Gnat Swarm | bug | tiny | 1 | 90 | 0 light | melee 6/1.0s r0.5 | 6.0 | 3.6 | 0.3 | 25 | 7/1 | day |
| Nematode Swarm | soil | tiny | 1 | 80 | 0 light | melee 5/1.0s r0.5 | 5.0 | 2.6 | 0.3 | 12 | 3/0 | day |
| Puffball | fungus | tiny | 1 | 110 | 0 light | melee 4/1.5s r0.6 | 2.7 | 1.2 | 0.3 | 25 | 7/1 | day |
| Wild Spiderling | bug | tiny | 1 | 100 | 0 light | melee 7/1.0s r0.6 | 7.0 | 3.4 | 0.3 | 10 | 2/0 | - |
| Wasp Drone | bug | tiny | 1 | 140 | 0 light | melee 8/1.1s r0.6 | 7.3 | 3.6 | 0.3 | 10 | 2/0 | - |
| Bog Slime (creep_sticky_dew) | swamp | small | 2 | 280 | 0 light | melee 8/1.2s r0.7 | 6.7 | 1.6 | 0.45 | 40 | 10/2 | day |
| Bombardier Beetle | bug | small | 2 | 180 | 1 medium | melee 8/1.0s r0.6 | 8.0 | 3.8 | 0.45 | 25 | 4/2 | - |
| Firefly | bug | tiny | 2 | 140 | 0 light | ranged 8/1.2s r4.0 | 6.7 | 3.6 | 0.3 | 40 | 10/2 | day |
| Fly Swarm (creep_swarm_nuisance) | parasite | small | 2 | 200 | 0 light | melee 5/1.0s r0.6 | 5.0 | 4.0 | 0.45 | 40 | 10/2 | night |
| Fruit Fly | bug | tiny | 2 | 150 | 0 light | melee 7/1.0s r0.6 | 7.0 | 3.6 | 0.3 | 40 | 10/2 | night |
| Ladybug | bug | small | 2 | 260 | 3 armored | melee 9/1.3s r0.7 | 6.9 | 2.4 | 0.45 | 40 | 10/2 | night |
| Leech (creep_blood_drain) | soil | small | 2 | 260 | 0 light | melee 6/1.2s r0.6 | 5.0 | 2.2 | 0.45 | 40 | 10/2 | - |
| Mite Swarm (creep_blood_drain) | parasite | tiny | 2 | 120 | 0 light | melee 4/1.0s r0.5 | 4.0 | 2.8 | 0.3 | 20 | 4/0 | - |
| Rogue Ant | bug | small | 2 | 260 | 1 medium | melee 11/1.2s r0.9 | 9.2 | 2.8 | 0.45 | 30 | 5/1 | - |
| Sundew (creep_sticky_dew) | plant | small | 2 | 240 | 0 light | ranged 6/1.4s r3.0 | 4.3 | 0.0 | 0.45 | 40 | 10/2 | night |
| Thorn Bush | plant | small | 2 | 300 | 3 armored | ranged 10/1.6s r4.5 | 6.2 | 0.0 | 0.45 | 40 | 10/2 | - |
| Botfly (creep_parasite_implant) | parasite | small | 3 | 260 | 0 light | melee 9/1.2s r0.6 | 7.5 | 4.4 | 0.45 | 60 | 13/3 | night |
| Bristle Worm (creep_spines) | soil | small | 3 | 320 | 2 medium | melee 12/1.3s r0.8 | 9.2 | 2.0 | 0.45 | 60 | 13/3 | day |
| Cordyceps-Infected Ant (creep_cordyceps_infection) | parasite | small | 3 | 340 | 1 medium | melee 12/1.3s r0.9 | 9.2 | 2.4 | 0.45 | 60 | 13/3 | day |
| Cricket | bug | medium | 3 | 380 | 1 medium | melee 12/1.1s r0.8 | 10.9 | 3.4 | 0.65 | 60 | 13/6 | day |
| Earwig | bug | small | 3 | 320 | 2 medium | melee 14/1.3s r0.8 | 10.8 | 3.0 | 0.45 | 60 | 13/3 | day |
| Flytrap (creep_flytrap_snap) | plant | medium | 3 | 420 | 2 medium | melee 30/2.2s r1.2 | 13.6 | 0.0 | 0.65 | 60 | 13/6 | night |
| Mosquito | bug | small | 3 | 220 | 0 light | ranged 12/1.4s r4.0 | 8.6 | 3.4 | 0.45 | 60 | 13/3 | day |
| Dusk Moth (creep_sticky_dew) | bug | small | 3 | 300 | 1 light | ranged 10/1.4s r3.5 | 7.1 | 3.4 | 0.45 | 60 | 13/3 | day |
| Raider Wasp (creep_venom_sting) | bug | small | 3 | 260 | 1 medium | melee 12/1.1s r0.7 | 10.9 | 4.2 | 0.45 | 60 | 13/3 | night |
| Rove Beetle | soil | small | 3 | 300 | 1 medium | melee 14/1.1s r0.8 | 12.7 | 3.6 | 0.45 | 60 | 13/3 | day |
| Termite Soldier | bug | small | 3 | 380 | 4 armored | melee 14/1.4s r0.8 | 10.0 | 2.2 | 0.45 | 40 | 4/3 | - |
| Thorn Vine (creep_vine_grasp) | plant | small | 3 | 340 | 2 medium | melee 14/1.3s r1.5 | 10.8 | 0.0 | 0.45 | 60 | 13/3 | - |
| Tick (creep_blood_drain) | parasite | small | 3 | 380 | 4 armored | melee 8/1.4s r0.6 | 5.7 | 1.8 | 0.45 | 60 | 13/3 | - |
| Dragonfly | predator | medium | 4 | 380 | 0 light | melee 16/0.9s r0.9 | 17.8 | 5.5 | 0.65 | 85 | 16/8 | night |
| Ground Beetle | bug | medium | 4 | 600 | 4 armored | melee 16/1.5s r0.9 | 10.7 | 2.2 | 0.65 | 85 | 16/8 | day |
| Mole Cricket | soil | medium | 4 | 520 | 3 armored | melee 18/1.4s r0.9 | 12.9 | 2.6 | 0.65 | 85 | 16/8 | day |
| Parasitoid Wasp (creep_parasite_implant) | parasite | small | 4 | 300 | 0 light | melee 10/1.2s r0.7 | 8.3 | 4.0 | 0.45 | 85 | 16/4 | night |
| Pitcher Plant (creep_pitcher_lure) | plant | medium | 4 | 520 | 1 medium | ranged 8/2.0s r4.5 | 4.0 | 0.0 | 0.65 | 85 | 16/8 | night |
| Wasp (creep_venom_sting) | bug | medium | 4 | 420 | 1 medium | ranged 16/1.3s r3.5 | 12.3 | 3.2 | 0.65 | 85 | 16/8 | night |
| Ant-lion (creep_antlion_pit) | predator | medium | 5 | 700 | 4 armored | melee 34/1.6s r1.5 | 21.2 | 0.0 | 0.65 | 115 | 19/10 | night |
| Bat (creep_sonar_screech) | predator | large | 5 | 700 | 1 medium | melee 24/1.2s r1.0 | 20.0 | 5.5 | 0.95 | 115 | 19/10 | day |
| Hornet (creep_venom_sting) | bug | medium | 5 | 560 | 3 medium | melee 22/1.4s r0.9 | 15.7 | 3.0 | 0.65 | 115 | 19/10 | night |
| Mantis Nymph | predator | medium | 5 | 450 | 1 medium | melee 26/1.6s r1.0 | 16.2 | 3.0 | 0.65 | 115 | 19/10 | night |
| Wolf Spider (creep_venom_sting) | predator | medium | 5 | 600 | 2 medium | melee 26/1.2s r1.0 | 21.7 | 4.2 | 0.65 | 115 | 19/10 | day |
| Centipede (creep_venom_sting) | bug | large | 6 | 800 | 3 medium | melee 30/1.2s r1.0 | 25.0 | 3.4 | 0.95 | 150 | 22/12 | day |
| Mud Elemental (creep_thick_carapace) | swamp | large | 6 | 1300 | 4 armored | melee 30/1.8s r1.2 | 16.7 | 1.8 | 0.95 | 150 | 22/12 | - |
| Mushroom Giant | fungus | large | 6 | 1200 | 3 medium | melee 32/1.8s r1.2 | 17.8 | 1.8 | 0.95 | 150 | 22/12 | day |
| Shrew | predator | large | 6 | 900 | 2 medium | melee 32/0.9s r1.0 | 35.6 | 5.0 | 1.0 | 150 | 22/12 | day |
| Siege Beetle | bug | large | 6 | 1500 | 6 armored | melee 45/2.0s r1.0 | 22.5 | 1.8 | 1.0 | 150 | 22/12 | - |
| Toad (creep_toad_tongue, creep_toad_leap) | predator | large | 6 | 1400 | 2 medium | melee 40/1.6s r1.2 | 25.0 | 2.0 | 1.2 | 150 | 22/12 | day |
| Heat Wave (hazard_heat) | hazard | huge | 6 | 1800 | 0 light | none 0/1s r0 | 0.0 | 0.0 | 2.0 | 60 | 22/12 | - |
| Rain Storm (hazard_downpour) | hazard | huge | 6 | 1800 | 0 light | none 0/1s r0 | 0.0 | 0.0 | 2.0 | 60 | 22/12 | - |
| Hornet Queen Guard (creep_venom_sting, creep_swarm_frenzy) | bug | large | 7 | 900 | 4 armored | melee 38/1.5s r1.0 | 25.3 | 3.0 | 0.95 | 190 | 25/14 | night |
| Stag Beetle (creep_thick_carapace) | bug | large | 7 | 1100 | 6 armored | melee 34/1.8s r1.1 | 18.9 | 2.2 | 0.95 | 190 | 25/14 | day |
| Hedgehog (creep_hedgehog_roll, creep_spines) | predator | huge | 8 | 2400 | 8 armored | melee 45/1.5s r1.3 | 30.0 | 2.8 | 1.6 | 235 | 28/16 | day |
| Mole | predator | huge | 8 | 2600 | 4 armored | melee 55/1.6s r1.4 | 34.4 | 2.4 | 1.6 | 235 | 28/16 | day |
| Ancient Stump Guardian (creep_thick_carapace, creep_vine_grasp) | plant | huge | 8 | 2400 | 7 armored | melee 50/2.0s r1.4 | 25.0 | 1.0 | 1.4 | 235 | 28/16 | - |
| Whip Scorpion (creep_scorpion_venom) | bug | large | 8 | 1000 | 5 armored | melee 40/1.6s r1.1 | 25.0 | 2.6 | 0.95 | 235 | 28/16 | day |
| Giant Earthworm (creep_worm_swallow) | soil | huge | 9 | 3500 | 2 medium | melee 60/2.0s r1.5 | 30.0 | 1.2 | 1.8 | 285 | 31/18 | day |
| Giant Mantis (creep_mantis_grip) | predator | huge | 9 | 2000 | 5 armored | melee 70/2.0s r1.4 | 35.0 | 2.8 | 1.5 | 285 | 31/18 | night |
| Spray Can (hazard_spray_mist) | hazard | huge | 9 | 2500 | 6 armored | none 0/1s r0 | 0.0 | 0.0 | 1.5 | 285 | 31/18 | - |
| Dragonfly Alpha (creep_swarm_frenzy) | predator | huge | 10 | 1800 | 4 armored | ranged 55/1.6s r5.0 | 34.4 | 4.5 | 1.5 | 340 | 34/20 | night |
| Venus Flytrap Behemoth (creep_behemoth_snap, creep_behemoth_lure) | plant | huge | 10 | 4000 | 6 armored | melee 90/2.4s r1.5 | 37.5 | 0.0 | 1.5 | 340 | 34/20 | night |
| Queen Wasp (creep_call_drones, creep_swarm_frenzy, creep_venom_sting) | bug | huge | 10 | 2600 | 5 armored | ranged 45/1.5s r4.0 | 30.0 | 3.0 | 1.5 | 340 | 34/20 | night |
| Ancient Rhino Beetle (creep_thick_carapace) | bug | huge | 10 | 3000 | 8 armored | melee 80/2.2s r1.5 | 36.4 | 1.8 | 1.5 | 340 | 34/20 | day |
| Sky Hunter (creep_bird_grab) | predator | huge | 10 | 3000 | 3 medium | melee 70/1.6s r1.5 | 43.8 | 6.0 | 2.0 | 340 | 34/20 | night |
| Giant Foot | hazard | huge | 10 | 99999 | 30 armored | none 0/1s r0 | 0.0 | 0.0 | 2.0 | 0 | 0/0 | - |
| Lawn Mower (hazard_mower_blades) | hazard | huge | 10 | 6000 | 10 armored | none 0/1s r0 | 0.0 | 6.0 | 2.0 | 340 | 34/20 | - |

## Neutral structures

| structure | kind | hp | armor | blocks | spawns | xp | bounty f/m | loot | regrows |
|---|---|---|---|---|---|---|---|---|---|
| Boulder | obstacle | 1400 | 8 fortified | yes | - | 0 | 0/0 | cache:small | - |
| Dense Bramble | obstacle | 700 | 3 fortified | yes | - | 0 | 0/0 | - | 180 |
| Fallen Log | obstacle | 600 | 2 fortified | yes | - | 0 | 0/0 | - | - |
| Giant Web | obstacle | 300 | 0 fortified | yes | - | 0 | 0/0 | - | 240 |
| Thorn Wall | obstacle | 500 | 3 fortified | yes | - | 0 | 0/0 | - | - |
| Glowing Crystal Cache | cache | 900 | 5 fortified | no | - | 0 | 0/300 | cache:large | - |
| Honey Pot Cache | cache | 500 | 2 fortified | no | - | 0 | 300/0 | cache:large | - |
| Rogue Ant Mound | spawner | 1500 | 4 fortified | yes | 2 creep_rogue_ant / 25s, max 6 | 100 | 50/40 | cache:small | - |
| Bat Roost | spawner | 2000 | 4 fortified | yes | 1 creep_bat / 45s, max 2 | 200 | 90/60 | cache:large | - |
| Bird Feeder | spawner | 3000 | 10 fortified | yes | 1 creep_dragonfly / 40s, max 2 | 250 | 150/150 | cache:large | - |
| Hornet Hive | spawner | 2400 | 6 fortified | yes | 1 creep_hornet / 30s, max 3 | 250 | 120/80 | cache:large | - |
| Mole Hill | spawner | 2400 | 6 fortified | yes | 1 creep_mole_cricket / 30s, max 3 | 200 | 100/80 | cache:large | - |
| Parasite Gall | spawner | 1000 | 2 fortified | yes | 1 creep_fly_swarm / 25s, max 3 | 120 | 60/40 | cache:small | - |
| Spider Egg Sacs | spawner | 450 | 0 fortified | yes | 3 creep_spiderling / 15s, max 9 | 60 | 30/10 | cache:small | - |
| Spore Mound | spawner | 1200 | 2 fortified | yes | 2 creep_puffball / 20s, max 6 | 120 | 60/30 | cache:small | - |
| Termite Mound | spawner | 2800 | 9 fortified | yes | 1 creep_termite_soldier / 20s, max 4 | 150 | 40/200 | cache:large | - |
| Wasp Nest | spawner | 1200 | 3 fortified | yes | 2 creep_wasp_drone / 20s, max 6 | 120 | 60/30 | cache:small | - |
| Worm Castings | spawner | 1600 | 4 fortified | yes | 3 creep_nematode_swarm / 20s, max 9 | 150 | 80/40 | cache:small | - |
| Wild Aphid Farm | spawner | 800 | 2 fortified | no | 1 creep_aphid / 30s, max 4 | 0 | 400/0 | cache:small | - |

## Bosses (nature guardians)
| boss | where (Grand Meadow) | abilities | trophy |
|---|---|---|---|
| Venus Flytrap Behemoth (L10, rooted, 4000 HP) | guards each rich centre patch | Crushing Snap (stun on bite), Devouring Lure (pull all within 7) | boss loot (`creep_huge`, `camp:boss`) |
| Queen Wasp (L10, 2600 HP, ranged) with a Hornet Hive | high ground between centre and east bridge | Call Drones, Swarm Frenzy, Venom Sting | boss loot (`creep_huge`, `camp:boss`) |
| Ancient Stump Guardian (L8, 2400 HP) | above the pond stream | Thick Carapace, Vine Grasp (root on hit) | boss loot (`creep_huge`, `camp:boss`) |
| Giant Mantis, Ancient Rhino Beetle, Dragonfly Alpha, Hornet Queen Guards | presets for other maps | see the creep table | relics, horns, wings |

Boss presets respawn after 600 s; bosses also pay the biggest bounty and XP (340 x 120% at level 10).
The Flytrap Behemoth and Queen Wasp sleep at night (plants close, wasps rest), so a night raid on a boss
must start the fight on purpose.

## Day and night
Diurnal creeps (tag `diurnal`, `sleeps_at: night`): most bugs of the day, all carnivorous plants (they
close at night), the Queen Wasp. Nocturnal (`sleeps_at: day`): earwigs, crickets, ground and stag
beetles, centipedes, scorpions, fungi, bog slimes, and the night guards (fireflies and dusk moths, which
only guard at night). Thorn bushes, thorn vines, the mud elemental and the Stump Guardian never sleep.

## Threat classes
Neutrals are the real enemies of insects. Each class has its own behaviour and one clear counter. Big
animals are bosses or events, never common creeps. Reptiles stay out of the playable factions; amphibians
(the toad) may appear as neutral predators. Every creep's data carries `creep.threat_class`,
`threat_level` (1-5), `counter`, `tooltip`, `boss`, size class and collision radius.

| class | what | behaviour | counter |
|---|---|---|---|
| bug | wasps, hornets, beetles, mantises, ants gone rogue | camps, nests and raids | any army; towers at home |
| plant | flytraps, pitchers, sundews, thorn bushes and vines | rooted; stun, pull, slow, root; close at night | stay out of reach, ranged |
| fungus | puffballs, mushroom giants, cordyceps | spore clouds on death; infection | fire (acid), spread out |
| swamp | bog slimes, mud elementals, leeches | slow and drain by the water | ranged focus, healers |
| soil | earthworms, nematodes, bristle worms, rove beetles, mole crickets | night raids, swarms, worker hunters, the giant earthworm boss | towers and splash; burrowed units are not swallowed |
| predator | birds, bats, toads, shrews, moles, hedgehogs, wolf spiders, dragonflies, ant-lions, mantises | hunt stragglers; sky and night raids | anti-air vs birds and bats, group up, burrow from birds |
| parasite | parasitoid wasps, cordyceps ants, mites, ticks, fly swarms, botflies | drains, long burns, debuffs | healers (cleanse is an engine need), anti-air |
| hazard | foot stomp, lawn mower, spray can, rain storm, heat wave | rare raid events with a warning | move out of the shadow or lane, burrow, destroy the can |

| threat | class | size | lvl | difficulty | threat | active | counter | abilities |
|---|---|---|---|---|---|---|---|---|
| Aphid | bug | tiny | 1 | easy | 1/5 | day (sleeps at night) | Any army; heroes farm them. | - |
| Gnat Swarm | bug | tiny | 1 | easy | 1/5 | night (sleeps by day) | Any army; heroes farm them. | - |
| Wasp Drone | bug | tiny | 1 | easy | 1/5 | always | Any army; heroes farm them. | - |
| Wild Spiderling | bug | tiny | 1 | easy | 1/5 | always | Any army; heroes farm them. | - |
| Bombardier Beetle | bug | small | 2 | easy | 2/5 | always | Kill from range before it arrives; spread out. | creep_bombardier_blast (death) |
| Firefly | bug | tiny | 2 | easy | 2/5 | night (sleeps by day) | Any army; heroes farm them. | - |
| Fruit Fly | bug | tiny | 2 | easy | 2/5 | day (sleeps at night) | Any army; heroes farm them. | - |
| Ladybug | bug | small | 2 | easy | 2/5 | day (sleeps at night) | Any army; heroes farm them. | - |
| Rogue Ant | bug | small | 2 | easy | 2/5 | always | Any army; heroes farm them. | - |
| Cricket | bug | medium | 3 | medium | 2/5 | night (sleeps by day) | Any army; heroes farm them. | - |
| Dusk Moth | bug | small | 3 | medium | 2/5 | night (sleeps by day) | Any army; heroes farm them. | creep_sticky_dew |
| Earwig | bug | small | 3 | medium | 2/5 | night (sleeps by day) | Any army; heroes farm them. | - |
| Mosquito | bug | small | 3 | medium | 2/5 | night (sleeps by day) | Any army; heroes farm them. | - |
| Raider Wasp | bug | small | 3 | medium | 2/5 | day (sleeps at night) | Anti-air: spitters, weavers, spitter mounds. | creep_venom_sting |
| Termite Soldier | bug | small | 3 | medium | 2/5 | always | Any army; heroes farm them. | - |
| Ground Beetle | bug | medium | 4 | medium | 3/5 | night (sleeps by day) | Any army; heroes farm them. | - |
| Wasp | bug | medium | 4 | medium | 3/5 | day (sleeps at night) | Any army; heroes farm them. | creep_venom_sting |
| Hornet | bug | medium | 5 | medium | 3/5 | day (sleeps at night) | Any army; heroes farm them. | creep_venom_sting |
| Centipede | bug | large | 6 | hard | 4/5 | night (sleeps by day) | Any army; heroes farm them. | creep_venom_sting |
| Siege Beetle | bug | large | 6 | hard | 4/5 | always | Kill it before it reaches walls: acid, chitin, focus fire. | - |
| Hornet Queen Guard | bug | large | 7 | hard | 4/5 | day (sleeps at night) | Any army; heroes farm them. | creep_venom_sting, creep_swarm_frenzy |
| Stag Beetle | bug | large | 7 | hard | 4/5 | night (sleeps by day) | Any army; heroes farm them. | creep_thick_carapace |
| Whip Scorpion | bug | large | 8 | hard | 5/5 | night (sleeps by day) | Any army; heroes farm them. | creep_scorpion_venom |
| Ancient Rhino Beetle | bug | huge | 10 | boss / event | 5/5 | night (sleeps by day) | Any army; heroes farm them. | creep_thick_carapace |
| Queen Wasp | bug | huge | 10 | boss / event | 5/5 | day (sleeps at night) | Any army; heroes farm them. | creep_call_drones, creep_swarm_frenzy, creep_venom_sting |
| Sundew | plant | small | 2 | easy | 2/5 | day (sleeps at night) | Stay out of reach or kill from range; rooted. | creep_sticky_dew |
| Thorn Bush | plant | small | 2 | easy | 2/5 | always | Stay out of reach or kill from range; rooted. | - |
| Flytrap | plant | medium | 3 | medium | 2/5 | day (sleeps at night) | Stay out of reach or kill from range; rooted. | creep_flytrap_snap |
| Thorn Vine | plant | small | 3 | medium | 2/5 | always | Stay out of reach or kill from range; rooted. | creep_vine_grasp |
| Pitcher Plant | plant | medium | 4 | medium | 3/5 | day (sleeps at night) | Stay out of reach or kill from range; rooted. | creep_pitcher_lure |
| Ancient Stump Guardian | plant | huge | 8 | boss / event | 5/5 | always | Stay out of reach or kill from range; rooted. | creep_thick_carapace, creep_vine_grasp |
| Venus Flytrap Behemoth | plant | huge | 10 | boss / event | 5/5 | day (sleeps at night) | Stay out of reach or kill from range; rooted. | creep_behemoth_snap, creep_behemoth_lure |
| Puffball | fungus | tiny | 1 | easy | 1/5 | night (sleeps by day) | Fire (acid) and spreading out vs spore clouds. | creep_spore_burst (death) |
| Mushroom Giant | fungus | large | 6 | hard | 4/5 | night (sleeps by day) | Fire (acid) and spreading out vs spore clouds. | creep_spore_burst_large (death) |
| Bog Slime | swamp | small | 2 | easy | 2/5 | night (sleeps by day) | Ranged focus; avoid the slow. | creep_sticky_dew |
| Mud Elemental | swamp | large | 6 | hard | 4/5 | always | Ranged focus; avoid the slow. | creep_thick_carapace |
| Nematode Swarm | soil | tiny | 1 | easy | 1/5 | night (sleeps by day) | Splash and towers; any army. | - |
| Leech | soil | small | 2 | easy | 2/5 | always | Healers; kill it fast. | creep_blood_drain |
| Bristle Worm | soil | small | 3 | medium | 2/5 | night (sleeps by day) | Ranged units: do not trade melee hits. | creep_spines |
| Rove Beetle | soil | small | 3 | medium | 2/5 | night (sleeps by day) | Keep a few fighters near the workers. | - |
| Mole Cricket | soil | medium | 4 | medium | 3/5 | night (sleeps by day) | Towers and melee at home. | - |
| Giant Earthworm | soil | huge | 9 | boss / event | 5/5 | night (sleeps by day) | Spread out, focus fire with ranged; burrowed units are not swallowed. | creep_worm_swallow |
| Dragonfly | predator | medium | 4 | medium | 3/5 | day (sleeps at night) | Anti-air; it is fragile. | - |
| Ant-lion | predator | medium | 5 | medium | 3/5 | day (sleeps at night) | Ranged from beyond 5, or avoid the pit. | creep_antlion_pit |
| Bat | predator | large | 5 | medium | 3/5 | night (sleeps by day) | Anti-air at home at night. | creep_sonar_screech |
| Mantis Nymph | predator | medium | 5 | medium | 3/5 | day (sleeps at night) | Group up and focus. | - |
| Wolf Spider | predator | medium | 5 | medium | 3/5 | night (sleeps by day) | Group up; slows and stuns. | creep_venom_sting |
| Shrew | predator | large | 6 | hard | 4/5 | night (sleeps by day) | Do not leave units alone; towers at expansions. | - |
| Toad | predator | large | 6 | hard | 4/5 | night (sleeps by day) | Kill it from range in a group; do not straggle near ponds. | creep_toad_tongue, creep_toad_leap |
| Hedgehog | predator | huge | 8 | boss / event | 5/5 | night (sleeps by day) | Acid and chitin; keep melee off it. | creep_hedgehog_roll, creep_spines |
| Mole | predator | huge | 8 | boss / event | 5/5 | night (sleeps by day) | Spread out; ranged focus. | - |
| Giant Mantis | predator | huge | 9 | boss / event | 5/5 | day (sleeps at night) | Group up and focus. | creep_mantis_grip |
| Dragonfly Alpha | predator | huge | 10 | boss / event | 5/5 | day (sleeps at night) | Group up and focus. | creep_swarm_frenzy |
| Sky Hunter | predator | huge | 10 | boss / event | 5/5 | day (sleeps at night) | Anti-air (spitters, weavers, towers); burrow to hide. | creep_bird_grab |
| Fly Swarm | parasite | small | 2 | easy | 2/5 | day (sleeps at night) | Anti-air and splash. | creep_swarm_nuisance |
| Mite Swarm | parasite | tiny | 2 | easy | 2/5 | always | Healers and splash. | creep_blood_drain |
| Botfly | parasite | small | 3 | medium | 2/5 | day (sleeps at night) | Anti-air; healers. | creep_parasite_implant |
| Cordyceps-Infected Ant | parasite | small | 3 | medium | 2/5 | night (sleeps by day) | Fire (acid) and healers; kill from range. | creep_cordyceps_infection, creep_spore_burst (death) |
| Tick | parasite | small | 3 | medium | 2/5 | always | Acid and chitin; healers. | creep_blood_drain |
| Parasitoid Wasp | parasite | small | 4 | medium | 3/5 | day (sleeps at night) | Healers cleanse (engine need) and heal; anti-air. | creep_parasite_implant |
| Heat Wave | hazard | huge | 6 | hard | 3/5 | always | Healers; move out; anti-air breaks the heat haze. | hazard_heat |
| Rain Storm | hazard | huge | 6 | hard | 3/5 | always | Anti-air disperses it; wait it out burrowed. | hazard_downpour |
| Spray Can | hazard | huge | 9 | boss / event | 5/5 | always | Destroy the can fast; pull units out of the cloud; healers. | hazard_spray_mist |
| Giant Foot | hazard | huge | 10 | hard | 5/5 | always | Move out of the shadow; burrow. | hazard_stomp_impact (death) |
| Lawn Mower | hazard | huge | 10 | boss / event | 5/5 | always | Get out of the lane, burrow, or bring everything you have. | hazard_mower_blades |

### Engine needs (not built; documented so the sim is not rewritten ad hoc)
Approximations on the existing effects are in place; these effect types would make the threats exact:
- `surface_attack` / burrow AI: the earthworm and mole travel underground and surface under a target
  (now: a slow walk plus Swallow = damage + stun). `leave_tunnel`: a worm leaves a temporary tunnel pair.
- `carry`: a bird lifts a unit and drops it elsewhere (now: damage + stun + an 8 knockback).
- `implant` / `on_kill_spawn`: parasitoid larvae hatch as hostile units from a victim that dies infected
  (now: a 6 s burn).
- `charm`: cordyceps-infected units fight for the neutrals for a while (now: -30% damage, -20% speed).
- `cleanse`: healers remove parasites and infections (feat/healers).
- `lifesteal`: leeches, mites and ticks heal on hit (now: drain is a dot).
- `thorns`: hedgehog spines hurt melee attackers (now: on-hit poison).
- Terrain effects for weather: `flood` (rain turns ground to mud for a while), `douse` (rain puts out fire),
  and a weather layer for drought (now: hazard units with auras).
- Shadow and screech cues: the sky hunter and foot stomp warnings carry `kind` sky / hazard so the client can
  draw a ground shadow and play a screech; nothing else is needed from the sim.
- Air rules match Agent Z's feat/air-bees (`movement: air`, tag `air`; defenders need `can_target_air`).

## Raids and pressure
The meadow never leaves you alone. Raid nests (structures tagged `raid_nest`) send waves at your bases on a
schedule, roaming hunters prowl between camps, and rare hazard events hit your base. You cannot just boom:
keep towers, an army and healers at home, and clear nests to buy quiet (each pays a big bounty).

**Schedule** (`data/neutral/raids/raids.json`, schema `schema/raid_rules.schema.json`, sim `sim/raids.gd`):
- Every player has its own raid clock. The first raid leaves at **3.5 minutes** (Normal), then every
  **2-3 minutes** (rolled on the seeded world rng).
- **Warning**: 18 s before a wave leaves its nest (or lands, for hazards), event `raid_warning` with `text`
  ("Wasp raid incoming from the east"), `direction` (8-way compass from the target to the source), `from`,
  `target`, `target_pos`, `eta_ticks`, `kind`, `level`, `boss` and the planned `units`. The client shows the
  text and pings the minimap with a ring on the target and an arrow from the source.
- **Target**: an expansion first (the one nearest a living nest), else the main base, else any building.
  Raiders attack-move there and re-aim at the player's nearest building as buildings fall.
- **Wave level** = 1 + 1 per 4 minutes + 1 per 6 living raid nests (at most +2) + 1 at night from a
  nocturnal nest + 1 when the target is within 50 of the map centre (raids on central expansions also come
  20% sooner). Units per entry = `count + per_level x (level - 1)`, then the pressure size percent.
- **Composition**: the wave table filters by time of day (day raids come from diurnal nests, night raids from
  nocturnal ones), minute window, minimum level and available nest, then picks by weight. Kinds: ground,
  flying (anti-air needed), siege (beetles that wreck buildings), kamikaze (bombardier beetles and puffballs
  that blow up on contact), boss (one is due every 10 minutes), sky (the bird, from the map edge or a bird
  feeder) and hazard (lands on the target: foot stomp, spray can, rain, heat; or drives through: mower).
- **Nests**: a destroyed nest cancels its pending raid (`raid_cancelled`) and never raids again; spawner
  nests also keep feeding their camp. Hazard and sky waves without sources still come.
- **Rewards**: every raider pays its creep bounty and hero XP when killed (`bounty`); a raid is over when all
  its raiders die (`raid_defeated`).
- **Recognising raiders**: `world.neutral.is_raider(e)`, `world.neutral.raids.raids()` (id, player, wave,
  kind, level, source, target, raiders), `pending(player)` and `next_raid_in(player)` for bots and the UI.
  Events: `raid_warning`, `raid_launched`, `raid_cancelled`, `raid_defeated`, `kamikaze`.

**Pressure setting**: `world.rules.pressure`, set by the game mode (Classic low, Survival normal, Combat Sim
high, Sandbox off; `--rules` can override). Raids also need a map, so bare test worlds stay quiet:

| pressure | first raid | interval | wave size |
|---|---|---|---|
| Off | none | | |
| Low | 150% (5.25 min) | 150% | 60% |
| Normal | 3.5 min | 2-3 min | 100% |
| High | 85% | 75% | 130% |
| Brutal | 70% | 55% | 170% |

**Roaming hunters**: camps with a `patrol` loop walk it while calm (leash and return follow the pack);
`hunt` camps only aggro on stragglers (no friend within 6) and workers more than 12 from their own
buildings. Nocturnal creeps see 50% further at night. Grand Meadow has hunting mantises, hornet scouts and a
shrew on each side.

**Tuning target**: the first raid (2-4 small units at level 1-2) falls to the starting workers plus one or two
Soldiers or a tower; by minute 8-10 raids bring flyers, siege beetles and kamikazes, and the first boss wave
comes at 10 minutes, so you need anti-air, towers and healers at home while your army is out.

| raid nest | class | active | spawns | raids | counter |
|---|---|---|---|---|---|
| Rogue Ant Mound | bug | day | 2 creep_rogue_ant / 25 s | Rogue ant raid, Beetle siege, Bombardier swarm | Destroy it to stop its raids (big bounty); towers and an army at home meanwhile. |
| Bat Roost | predator | night | 1 creep_bat / 45 s | Bat raid | Anti-air. |
| Bird Feeder | predator | day | 1 creep_dragonfly / 40 s | Birds from the feeder | Destroy it to stop the birds; anti-air. |
| Hornet Hive | bug | day | 1 creep_hornet / 30 s | Wasp air raid, Hornet raid, Hornet queen's warband | Destroy it to stop its raids (big bounty); towers and an army at home meanwhile. |
| Mole Hill | predator | night | 1 creep_mole_cricket / 30 s | Mole hunt, The giant earthworm rises | Towers at expansions. |
| Parasite Gall | parasite | day | 1 creep_fly_swarm / 25 s | Parasite swarm | Anti-air and healers. |
| Spider Egg Sacs | bug | night | 3 creep_spiderling / 15 s | Spiderling swarm | Destroy it to stop its raids (big bounty); towers and an army at home meanwhile. |
| Spore Mound | fungus | night | 2 creep_puffball / 20 s | Bombardier swarm, Spore raid | Fire and acid. |
| Termite Mound | bug | night | 1 creep_termite_soldier / 20 s | Beetle siege, Termite raid, Bombardier swarm | Destroy it to stop its raids (big bounty); towers and an army at home meanwhile. |
| Wasp Nest | bug | day | 2 creep_wasp_drone / 20 s | Wasp raid, Wasp air raid, Hornet queen's warband | Destroy it to stop its raids (big bounty); towers and an army at home meanwhile. |
| Worm Castings | soil | night | 3 creep_nematode_swarm / 20 s | Worm raid, The giant earthworm rises | Towers and splash. |

| wave | kind | spawn | time | from minute | sources | level 1 units (+ per level) |
|---|---|---|---|---|---|---|
| Wasp raid | ground | nest | day | 0 | neutral_wasp_nest | 2 creep_wasp_drone (+1), 0 creep_wasp (+0.5) |
| Wasp air raid | flying | nest | day | 6 | neutral_wasp_nest, neutral_hornet_hive | 2 creep_raider_wasp (+0.7) |
| Hornet raid | ground | nest | day | 0 | neutral_hornet_hive | 1 creep_hornet (+0.5), 2 creep_wasp_drone (+1) |
| Rogue ant raid | ground | nest | day | 0 | neutral_ant_mound | 2 creep_rogue_ant (+1) |
| Beetle siege | siege | nest | any | 8 | neutral_termite_mound, neutral_ant_mound | 1 creep_siege_beetle (+0.34), 1 creep_termite_soldier (+0.5) |
| Termite raid | ground | nest | night | 0 | neutral_termite_mound | 2 creep_termite_soldier (+0.7) |
| Spiderling swarm | ground | nest | night | 0 | neutral_spider_egg_sacs | 3 creep_spiderling (+1.5) |
| Bombardier swarm | kamikaze | nest | any | 7 | neutral_ant_mound, neutral_termite_mound, neutral_spore_mound | 2 creep_bombardier_beetle (+0.7) |
| Spore raid | kamikaze | nest | night | 0 | neutral_spore_mound | 3 creep_puffball (+1) |
| Worm raid | ground | nest | night | 0 | neutral_worm_castings | 3 creep_nematode_swarm (+1.5), 0 creep_bristle_worm (+0.5) |
| Mole hunt | ground | nest | night | 6 | neutral_mole_hill | 1 creep_shrew (+0.25), 1 creep_mole_cricket (+0.5) |
| Bat raid | flying | nest | night | 5 | neutral_bat_roost | 1 creep_bat (+0.4) |
| Parasite swarm | flying | nest | any | 5 | neutral_parasite_gall | 1 creep_parasitoid_wasp (+0.5), 1 creep_fly_swarm (+0.5) |
| Hornet queen's warband | boss | nest | day | 10 | neutral_hornet_hive, neutral_wasp_nest | 1 creep_hornet_guard, 2 creep_hornet (+0.5) |
| The giant earthworm rises | boss | nest | night | 10 | neutral_worm_castings, neutral_mole_hill | 1 creep_giant_earthworm, 2 creep_nematode_swarm (+1) |
| A bird circles overhead | sky | edge | day | 12 | - | 1 creep_sky_hunter |
| A giant foot is coming down | hazard | target | day | 9 | - | 1 hazard_foot_stomp |
| A lawn mower roars across the meadow | hazard | edge | day | 15 | - | 1 hazard_lawn_mower |
| Poison spray incoming | hazard | target | any | 12 | - | 1 hazard_spray_can |
| A rain storm rolls in | hazard | target | any | 6 | - | 1 hazard_rain_cloud |
| Drought and heat | hazard | target | day | 8 | - | 1 hazard_heat_wave |
| Birds from the feeder | sky | nest | day | 8 | neutral_bird_feeder | 1 creep_sky_hunter |

## Loot
Merged with master's loot: `neutral.gd` no longer rolls items. Creeps carry `creep_<size>` tags for the
`loot_creep_*` tables, cleared camps call `world.drop_loot("camp:<difficulty>", centre)`, and structures name a
`loot` table (`cache:small` / `cache:large`).

## Camps in maps
A camp may mix bugs, plants and structures. `creep_camps[]` entries (schema/map.schema.json): `guard_radius` (aggro radius), `level` (minimap colour
1-3), and new optional `difficulty`, `hero_level` (recommended, for the UI), `preset`, `leash_radius`
(default by difficulty: easy 14, medium 16, hard 18, boss 20; at least the guard radius) and `respawn`
(seconds, 0 or absent = never). Creeps are `units[]` with `owner: -1` and `camp: <id>`; each one's spawn
point is its home spot and must lie inside the guard ring (`tools/validate_maps.py`).

## Creep AI (sim/neutral.gd)
Per creep: **IDLE** at home, **FIGHT**, **RETURN**.
- **Aggro**: every 5 ticks (staggered per camp) a calm, awake camp looks for the nearest visible player unit
  inside its guard radius that a member can hit. Any hit on a member (attack or spell) also alerts it.
- **Group aggro (pulling)**: an alert sets every member of the camp to FIGHT on the intruder, and calls
  camps whose centres are within 8 world units. Pull a camp by hitting one creep from range and walking away.
- **Fight**: a creep keeps its target while the target stays inside the leash circle, else takes the
  camp's target or the best enemy it can see (normal acquire rules); with nothing left it returns.
- **Leash and return**: a creep further than `leash_radius` from the camp centre turns home. Returning creeps
  ignore hits, regenerate 10% of max HP per second and are fully healed on arrival. A creep that gets home
  while its camp-mates still fight something in reach rejoins.
- **Sleep**: an idle creep sleeps during its `sleeps_at` phase. Sleepers do not aggro on intruders and are not
  auto-acquired by player units (WC3: sleeping camps are only fought on purpose); a hit wakes the whole camp.
  The phase and `e.sleeping` come from master's day/night clock (`world.day_night`); a camp alert wakes every
  member. Tests and tools can force it with `world.neutral.night_override` (0 day, 1 night).
- **Rooted creeps** (plants, speed 0) only take targets inside their attack reach and simply stand down
  when nothing is in reach (no return walk).
- **Structures in a camp**: a hit on one alerts the camp; spawner waves join the camp (and an ongoing
  fight). The camp counts as cleared once its creeps and its structures are gone.
- **Respawn**: when the last member (creep or structure) dies the camp starts its respawn timer; at zero the original
  composition reappears on its home spots, unless a player unit stands inside the guard ring (retries each
  second).

## Rewards
- **XP**: unchanged hero rules: the creep's `xp` x the hero's `creep_percent` (120%), shared by the killer's
  heroes within the XP radius, minus 10% per hero level above the creep's `level`, never under 20%.
- **Bounty**: the creep's `bounty` goes to the killer's owner (also for a DoT kill; event `bounty`).
- **Structures** pay their `bounty`, share their `xp` between the killer's heroes in XP range (no falloff),
  and roll their `loot` table (`world.drop_loot`). Obstacles outside camps regrow after `respawn` seconds (waiting while a
  unit stands on the spot); structures inside a camp come back with the camp instead.
- **Loot**: kills roll `loot_creep_<size>` by tag in `sim/loot.gd`; a player clearing a camp rolls
  `camp:<difficulty>` at its centre; structures roll their `loot`. Pickups follow docs/LOOT.md.

## Camp difficulty guidelines

| difficulty | creep level sum | recommended hero | guard / leash | placement | respawn |
|---|---|---|---|---|---|
| easy | 3-5 | 1-2 | 6 / 14 | 25-45 from a main, on the way to the natural | 240 s for the two closest to each main |
| medium | 9-12 | 3-4 | 7 / 16 | guarding naturals and thirds, along routes | none |
| hard | 14-18 | 5-6 | 8 / 18 | guarding far and rich expansions, bridge approaches | none |
| boss | 17-24 (one level 9-10 creep) | 7-9 | 9 / 20 | off the main paths, high ground or ponds | none |

Keep camps at least 14 apart (so links are intentional), 26 from a start and 12 from an expansion spot
(`tools/gen_grand_meadow.py` asserts these).

| camp preset | difficulty | hero lvl | creeps | structures | creep levels | total hp | total dps | XP at rec. level | bounty f/m | respawn |
|---|---|---|---|---|---|---|---|---|---|---|
| Aphid farm | easy | 1 | 2 | Wild Aphid Farm | 2 | 1040 | 8 | 60 | 414/2 | - |
| Aphid herd | easy | 1 | 3 | - | 3 | 360 | 12 | 90 | 21/3 | - |
| Gnat cloud | easy | 1 | 3 | - | 4 | 330 | 19 | 108 | 24/4 | - |
| Ladybug pair | easy | 2 | 3 | - | 5 | 640 | 18 | 123 | 27/5 | - |
| Spider egg sacs | easy | 2 | 3 | Spider Egg Sacs | 3 | 750 | 21 | 90 | 36/10 | - |
| Spore patch | easy | 2 | 4 | - | 5 | 610 | 15 | 129 | 31/5 | - |
| Carnivorous garden | medium | 3 | 3 | - | 7 | 960 | 24 | 158 | 33/10 | - |
| Earwig burrow | medium | 3 | 3 | - | 9 | 1020 | 32 | 216 | 39/12 | - |
| Honey cache | medium | 3 | 2 | Honey Pot Cache | 9 | 1480 | 28 | 240 | 335/18 | - |
| Night lights | medium | 3 | 4 | - | 10 | 880 | 28 | 230 | 46/10 | - |
| Beetle ditch | medium | 4 | 4 | - | 11 | 1440 | 35 | 242 | 49/15 | - |
| Rogue ant mound | medium | 4 | 3 | Rogue Ant Mound | 6 | 2280 | 28 | 184 | 65/43 | - |
| Wasp nest | medium | 4 | 3 | Wasp Nest | 6 | 1900 | 27 | 238 | 80/38 | - |
| Wasp patrol | medium | 4 | 3 | - | 11 | 1060 | 33 | 268 | 45/19 | - |
| Sunken bog | hard | 5 | 4 | - | 11 | 1970 | 33 | 264 | 49/17 | - |
| Crystal cache | hard | 5 | 3 | Glowing Crystal Cache | 9 | 1940 | 24 | 181 | 39/313 | - |
| Fungus ring | hard | 5 | 4 | - | 9 | 1530 | 26 | 234 | 43/15 | - |
| Mantis grove | hard | 5 | 3 | - | 16 | 1700 | 58 | 456 | 60/32 | - |
| Pitcher marsh | hard | 5 | 4 | - | 13 | 1620 | 23 | 272 | 55/21 | - |
| Stag hollow | hard | 5 | 3 | - | 15 | 2300 | 40 | 410 | 57/30 | - |
| Hornet nest | hard | 6 | 4 | - | 18 | 1960 | 56 | 410 | 70/36 | - |
| Scorpion pit | hard | 6 | 2 | - | 14 | 1800 | 50 | 462 | 50/28 | - |
| Termite mound | hard | 6 | 3 | Termite Mound | 10 | 4160 | 31 | 297 | 64/214 | - |
| Mantis throne | boss | 7 | 3 | - | 19 | 2900 | 68 | 562 | 69/38 | 600 |
| Stump guardian grove | boss | 7 | 4 | - | 16 | 3320 | 51 | 392 | 64/24 | 600 |
| Dragonfly pond | boss | 8 | 3 | - | 18 | 2640 | 59 | 530 | 66/36 | 600 |
| Rhino wallow | boss | 8 | 2 | - | 17 | 4100 | 55 | 613 | 59/34 | 600 |
| Behemoth's maw | boss | 9 | 4 | - | 20 | 5200 | 63 | 515 | 76/34 | 600 |
| Hornet queen's court | boss | 9 | 4 | - | 24 | 2920 | 82 | 528 | 88/48 | 600 |
| Queen Wasp's hive | boss | 9 | 3 | Hornet Hive | 20 | 6120 | 61 | 822 | 192/120 | 600 |

## XP and bounty curve
Pacing for hero_queen_ant (XP table [200, 500, 900, 1400, 2000, 2700, 3500, 4400, 5400], creep 120%, falloff 10%/lvl, min 20%):

| level reached | camps cleared | total XP | last camp |
|---|---|---|---|
| 2 | 2 | 216 | Gnat cloud |
| 3 | 5 | 603 | Spore patch |
| 4 | 7 | 1063 | Night lights |
| 5 | 9 | 1599 | Wasp patrol |
| 6 | 10 | 2009 | Stag hollow |
| 7 | 13 | 2900 | Termite mound |
| 8 | 15 | 3684 | Stump guardian grove |
| 9 | 17 | 4910 | Rhino wallow |
| 10 | 18 | 5732 | Queen Wasp's hive |

A hero always clearing the hardest camp recommended for its level needs ~18 camps for level 10 (structure XP included), and
level 6+ needs hard camps: a level 1 creep gives a level 6 hero 50% and a level 9 hero 20%. Grand Meadow has 16 camps per
side, so the last levels come from contested camps and hero kills, not from farming one half. Bounty is
small next to mining (an easy camp pays about half a Soldier mutation's food); it rewards clearing a
route, it is not an economy.

## Mercenary camps
Neutral buildings with a `mercenary` block. Any player with a unit within `hire_radius` of the camp's edge
hires with `Command.train(tick, player, camp_id, unit_id)`: it checks the stock, cost and supply, pays, and
spawns the unit for that player at the camp (event `hired`). A hired creep is a normal player unit. Each
offer restocks one unit every `restock` seconds up to `stock` (event `merc_restocked`).

| camp | offers (cost food/minerals, stock, restock) |
|---|---|
| Wasp Mercenary Nest | Mosquito 60/30 x3 40 s, Wasp 110/60 x2 60 s, Hornet 160/100 x1 90 s |
| Beetle Mercenary Den | Earwig 70/40 x3 40 s, Ground Beetle 120/80 x2 60 s, Stag Beetle 240/180 x1 120 s |

## Sim API and events (`world.neutral`)
Queries: `structures()` (id, type_id, camp, spawned, next_wave), `is_structure(e)`, `only_on_order(e)`,
`camps()` (id, name, pos, difficulty, hero_level, alive, respawn_left, aggro, leash, fighting),
`camp_of(e)`, `is_creep(e)`, `creep_state(e)`, `is_asleep(e)`, `is_night()`, `merc_offers(building)` (unit, cost,
stock, max, restock_left), `hire_error(player, building, unit)`.

Events: `camp_aggro {camp, target, player}`, `creep_returning {id, camp}`, `creep_home {id, camp}`,
`bounty {player, victim, type_id, amounts, pos}`, `camp_cleared {camp, player, respawn_ticks}`,
`camp_respawned {camp, units}`, `death_burst {id, ability, pos, radius}`,
`structure_spawned {id, units}`, `structure_destroyed {id, type_id, player, pos, opens_path}`,
`structure_regrown {id, type_id, pos}`, `hired {id, unit, building, player, cost}`,
`merc_restocked {building, unit, stock}`.

Hooks in `world.gd` are one line each: creation, `spawn_building` (merc stock), `_update_unit` (creep AI
runs after stun/windup checks), `step` (after abilities: deaths, hits, scans, respawns, pickups, restock),
`state_hash`, and TRAIN on a neutral merc camp. `map_setup.gd` registers camps before their creeps.

## Client hand-offs (Agent I)
Not drawn yet: camp markers with difficulty colour and "hero level N" on the minimap and on hover (data in
`camps()`), pickups on the ground, the hero's item list, the merc camp's hire card (`merc_offers`,
`hire_error`), structure HP bars and "spawns in N s" (`structures()`), a crack/fall effect on
`structure_destroyed` (with `opens_path`), a spore cloud on `death_burst`, sleeping "Zzz" over idle creeps (`is_asleep`), and floating bounty text (`bounty` event).

## Tests and tools
- `sim/tests/test_raids.gd` (written, not run: user order): raid schedule and warning text, both players raided,
  escalation and boss waves, nest-count levels, expansions first and retargeting, nest destruction,
  pressure scaling, raider bounty and XP, kamikazes, the foot stomp, determinism, first-wave defence, roaming
  hunters and night aggro.
- `sim/tests/test_neutral_structures.gd`: plants closing at night and night guards waking, spawner waves
  and caps, nest hits alerting the camp, obstacles not auto-attacked, path opening (a walled gap, and the real
  ford log on Grand Meadow), caches, structure XP/bounty, boss trophy, spore bursts, pitcher pulls, rooted
  plants, Queen Wasp's drones, bramble regrowth, camps with structures, and a determinism hash.
- `sim/tests/test_neutral.gd`: aggro radius, group aggro and linked camps, spell aggro, leash, return
  heal and hit immunity, sleeping, bounty, XP and falloff, camp loot (seeded), respawn (and its
  block), merc hire, stock, restock and range, a determinism hash, and that shipped maps register every camp.
- `python3 tools/neutral_report.py`: the tables above.
- `python3 tools/gen_grand_meadow.py [--seed N] [--check]`: regenerates `maps/grand_meadow.json`.
