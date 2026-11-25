# Neutrals: creeps, camps and mercenaries

WC3-style neutral camps: heroes farm them for XP, bounty and item drops; mercenary camps sell neutral
units to whoever stands nearby. Everything is data (`data/neutral/`); the sim rules live in
`sim/neutral.gd`, XP stays in `sim/heroes.gd` (docs/HEROES.md). Tables below are the output of
`python3 tools/neutral_report.py` (rerun it after retuning and paste).

## Data
- **Creeps**: `data/neutral/units/*.json`, ordinary units with `faction: "neutral"` plus:
  - `level` (1-10, drives XP falloff) and `xp` (WC3 creep curve 25, 40, 60, 85, 115, 150, 190, 235, 285, 340).
  - `creep {size, bounty, drops}`: `size` tiny / small / medium / large / huge, and `radius` must fit it
    (tiny 0.2-0.35, small 0.35-0.55, medium 0.55-0.8, large 0.8-1.2, huge 1.2-2.0; `tools/validate.py`).
    `bounty` is food/minerals paid to the killer's owner. `drops` is `[{item, chance %}]`, each rolled
    independently on the seeded sim RNG.
  - Day/night: tag `diurnal` or `nocturnal` (for abilities and the client), and `sleeps_at` `"day"` / `"night"`
    (same field as Agent J's day/night schema). Diurnal creeps sleep at night and nocturnal ones by day.
  - Tags `creep` and `size_<size>` for filters; `supply` matters only once hired.
- **Abilities**: `data/neutral/abilities/` (passives and auras only, so creeps need no cast AI):
  Venom Sting and Vinegar Spray (on-hit poison), Thick Carapace (+3 armor, +2 HP/s), Swarm Frenzy (+15%
  attack speed aura), Mantis Grip (on-hit 40% slow).
- **Mercenary camps**: `data/neutral/buildings/`, neutral invulnerable buildings with
  `mercenary {hire_radius, offers: [{unit, cost, stock, restock}]}`.
- **Camp presets**: `data/neutral/camp_presets/camp_presets.json` (`schema/camp_preset.schema.json`):
  `{id, name, difficulty, hero_level, units, guard_radius?, leash_radius?, respawn?}`. The editor's camp
  palette and `tools/gen_grand_meadow.py` place camps from them; maps store the result, not a reference.
- **Items** are ids only for now (`item_*`); a pickup puts the id in the hero's inventory list.

## Creeps

| creep | size | lvl | hp | armor | attack | dps | speed | radius | xp | bounty f/m | sleeps | drops |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Aphid | tiny | 1 | 120 | 0 light | melee 5/1.2s r0.6 | 4.2 | 2.2 | 0.3 | 25 | 7/1 | night | item_honeydew_drop 10% |
| Gnat Swarm | tiny | 1 | 90 | 0 light | melee 6/1.0s r0.5 | 6.0 | 3.6 | 0.3 | 25 | 7/1 | day | - |
| Fruit Fly | tiny | 2 | 150 | 0 light | melee 7/1.0s r0.6 | 7.0 | 3.6 | 0.3 | 40 | 10/2 | night | item_honeydew_drop 15% |
| Ladybug | small | 2 | 260 | 3 armored | melee 9/1.3s r0.7 | 6.9 | 2.4 | 0.45 | 40 | 10/2 | night | item_spotted_shell 12% |
| Cricket | medium | 3 | 380 | 1 medium | melee 12/1.1s r0.8 | 10.9 | 3.4 | 0.65 | 60 | 13/6 | day | item_chirp_whistle 8% |
| Earwig | small | 3 | 320 | 2 medium | melee 14/1.3s r0.8 | 10.8 | 3.0 | 0.45 | 60 | 13/3 | day | item_pincer_charm 10% |
| Mosquito | small | 3 | 220 | 0 light | ranged 12/1.4s r4.0 | 8.6 | 3.4 | 0.45 | 60 | 13/3 | day | item_blood_vial 12% |
| Ground Beetle | medium | 4 | 600 | 4 armored | melee 16/1.5s r0.9 | 10.7 | 2.2 | 0.65 | 85 | 16/8 | day | item_acid_gland 12% |
| Wasp (creep_venom_sting) | medium | 4 | 420 | 1 medium | ranged 16/1.3s r3.5 | 12.3 | 3.2 | 0.65 | 85 | 16/8 | night | item_wasp_stinger 15% |
| Hornet (creep_venom_sting) | medium | 5 | 560 | 3 medium | melee 22/1.4s r0.9 | 15.7 | 3.0 | 0.65 | 115 | 19/10 | night | item_wasp_stinger 20%, item_royal_jelly 5% |
| Mantis Nymph | medium | 5 | 450 | 1 medium | melee 26/1.6s r1.0 | 16.2 | 3.0 | 0.65 | 115 | 19/10 | night | item_mantis_claw 12% |
| Centipede (creep_venom_sting) | large | 6 | 800 | 3 medium | melee 30/1.2s r1.0 | 25.0 | 3.4 | 0.95 | 150 | 22/12 | day | item_centipede_leg 18%, item_royal_jelly 6% |
| Hornet Queen Guard (creep_venom_sting, creep_swarm_frenzy) | large | 7 | 900 | 4 armored | melee 38/1.5s r1.0 | 25.3 | 3.0 | 0.95 | 190 | 25/14 | night | item_royal_jelly 25%, item_wasp_stinger 20% |
| Stag Beetle (creep_thick_carapace) | large | 7 | 1100 | 6 armored | melee 34/1.8s r1.1 | 18.9 | 2.2 | 0.95 | 190 | 25/14 | day | item_stag_antler 20%, item_chitin_plate 15% |
| Whip Scorpion (creep_scorpion_venom) | large | 8 | 1000 | 5 armored | melee 40/1.6s r1.1 | 25.0 | 2.6 | 0.95 | 235 | 28/16 | day | item_scorpion_tail 25%, item_chitin_plate 15% |
| Giant Mantis (creep_mantis_grip) | huge | 9 | 2000 | 5 armored | melee 70/2.0s r1.4 | 35.0 | 2.8 | 1.5 | 285 | 31/18 | night | item_mantis_claw 40%, item_amber_relic 20% |
| Dragonfly Alpha (creep_swarm_frenzy) | huge | 10 | 1800 | 4 armored | ranged 55/1.6s r5.0 | 34.4 | 4.5 | 1.5 | 340 | 34/20 | night | item_glass_wing 40%, item_amber_relic 25% |
| Ancient Rhino Beetle (creep_thick_carapace) | huge | 10 | 3000 | 8 armored | melee 80/2.2s r1.5 | 36.4 | 1.8 | 1.5 | 340 | 34/20 | day | item_rhino_horn 50%, item_amber_relic 30% |

## Camps in maps
`creep_camps[]` entries (schema/map.schema.json): `guard_radius` (aggro radius), `level` (minimap colour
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
  The phase comes from `world.is_night()` once the day/night clock lands (Agent J); until then it is always
  day. Tests and tools can force it with `world.neutral.night_override` (0 day, 1 night).
- **Respawn**: when the last member dies the camp starts its respawn timer; at zero the original
  composition reappears on its home spots, unless a player unit stands inside the guard ring (retries each
  second).

## Rewards
- **XP**: unchanged hero rules: the creep's `xp` x the hero's `creep_percent` (120%), shared by the killer's
  heroes within the XP radius, minus 10% per hero level above the creep's `level`, never under 20%.
- **Bounty**: the creep's `bounty` goes to the killer's owner (also for a DoT kill; event `bounty`).
- **Drops**: each drop entry rolls once; hits become pickups on the ground (`world.neutral.pickups()`, their
  own id sequence). A hero touching one (body + 1 world unit) picks it up if it has a free slot: 2 slots plus
  one per `item_slot` unlock. The id goes into `HeroRecord.items` (survives death).

## Camp difficulty guidelines

| difficulty | creep level sum | recommended hero | guard / leash | placement | respawn |
|---|---|---|---|---|---|
| easy | 3-5 | 1-2 | 6 / 14 | 25-45 from a main, on the way to the natural | 240 s for the two closest to each main |
| medium | 9-12 | 3-4 | 7 / 16 | guarding naturals and thirds, along routes | none |
| hard | 14-18 | 5-6 | 8 / 18 | guarding far and rich expansions, bridge approaches | none |
| boss | 17-24 (one level 9-10 creep) | 7-9 | 9 / 20 | off the main paths, high ground or ponds | none |

Keep camps at least 14 apart (so links are intentional), 26 from a start and 12 from an expansion spot
(`tools/gen_grand_meadow.py` asserts these).

| camp preset | difficulty | hero lvl | creeps | creep levels | total hp | total dps | XP at rec. level | bounty f/m |
|---|---|---|---|---|---|---|---|---|
| Aphid herd | easy | 1 | 3 | 3 | 360 | 12 | 90 | 21/3 |
| Gnat cloud | easy | 1 | 3 | 4 | 330 | 19 | 108 | 24/4 |
| Ladybug pair | easy | 2 | 3 | 5 | 640 | 18 | 123 | 27/5 |
| Earwig burrow | medium | 3 | 3 | 9 | 1020 | 32 | 216 | 39/12 |
| Beetle ditch | medium | 4 | 4 | 11 | 1440 | 35 | 242 | 49/15 |
| Wasp patrol | medium | 4 | 3 | 11 | 1060 | 33 | 268 | 45/19 |
| Mantis grove | hard | 5 | 3 | 16 | 1700 | 58 | 456 | 60/32 |
| Stag hollow | hard | 5 | 3 | 15 | 2300 | 40 | 410 | 57/30 |
| Hornet nest | hard | 6 | 4 | 18 | 1960 | 56 | 410 | 70/36 |
| Scorpion pit | hard | 6 | 2 | 14 | 1800 | 50 | 462 | 50/28 |
| Mantis throne | boss | 7 | 3 | 19 | 2900 | 68 | 562 | 69/38 |
| Dragonfly pond | boss | 8 | 3 | 18 | 2640 | 59 | 530 | 66/36 |
| Rhino wallow | boss | 8 | 2 | 17 | 4100 | 55 | 613 | 59/34 |
| Hornet queen's court | boss | 9 | 4 | 24 | 2920 | 82 | 528 | 88/48 |

## XP and bounty curve
Pacing for hero_queen_ant (XP table [200, 500, 900, 1400, 2000, 2700, 3500, 4400, 5400], creep 120%, falloff 10%/lvl, min 20%):

| level reached | camps cleared | total XP | last camp |
|---|---|---|---|
| 2 | 2 | 216 | Gnat cloud |
| 3 | 5 | 585 | Ladybug pair |
| 4 | 7 | 1017 | Earwig burrow |
| 5 | 9 | 1553 | Wasp patrol |
| 6 | 11 | 2373 | Stag hollow |
| 7 | 12 | 2835 | Scorpion pit |
| 8 | 14 | 3959 | Mantis throne |
| 9 | 15 | 4572 | Rhino wallow |
| 10 | 17 | 5628 | Hornet queen's court |

A hero always clearing the hardest camp recommended for its level needs ~17 camps for level 10, and
level 6+ needs hard camps: a level 1 creep gives a level 6 hero 50% and a level 9 hero 20%. Grand Meadow has 12 camps per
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
Queries: `camps()` (id, name, pos, difficulty, hero_level, alive, respawn_left, aggro, leash, fighting),
`camp_of(e)`, `is_creep(e)`, `creep_state(e)`, `is_asleep(e)`, `is_night()`, `pickups()` (id, item,
position, source_type), `hero_items(e)`, `item_capacity(record)`, `merc_offers(building)` (unit, cost,
stock, max, restock_left), `hire_error(player, building, unit)`.

Events: `camp_aggro {camp, target, player}`, `creep_returning {id, camp}`, `creep_home {id, camp}`,
`bounty {player, victim, type_id, amounts, pos}`, `item_dropped {pickup, item, pos, source}`,
`item_picked {pickup, item, hero, player}`, `camp_cleared {camp, player, respawn_ticks}`,
`camp_respawned {camp, units}`, `hired {id, unit, building, player, cost}`,
`merc_restocked {building, unit, stock}`.

Hooks in `world.gd` are one line each: creation, `spawn_building` (merc stock), `_update_unit` (creep AI
runs after stun/windup checks), `step` (after abilities: deaths, hits, scans, respawns, pickups, restock),
`state_hash`, and TRAIN on a neutral merc camp. `map_setup.gd` registers camps before their creeps.

## Client hand-offs (Agent I)
Not drawn yet: camp markers with difficulty colour and "hero level N" on the minimap and on hover (data in
`camps()`), pickups on the ground, the hero's item list, the merc camp's hire card (`merc_offers`,
`hire_error`), sleeping "Zzz" over idle creeps (`is_asleep`), and floating bounty text (`bounty` event).

## Tests and tools
- `sim/tests/test_neutral.gd`: aggro radius, group aggro and linked camps, spell aggro, leash, return
  heal and hit immunity, sleeping, bounty, XP and falloff, drops and pickups, seeded drops, respawn (and its
  block), merc hire, stock, restock and range, a determinism hash, and that shipped maps register every camp.
- `python3 tools/neutral_report.py`: the tables above.
- `python3 tools/gen_grand_meadow.py [--seed N] [--check]`: regenerates `maps/grand_meadow.json`.
