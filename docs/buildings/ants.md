# Ant buildings

Catalog for the Ant faction (base, Red, Yellow). Rules and material language: docs/BUILDINGS.md.
Regenerate the table with `python3 tools/building_catalog.py ants`; `tools/tests/test_buildings_doc.py`
checks it against data.

<!-- catalog:start -->
| id | faction | species | role | tier | workers | cost | time | requires | produces / mutates |
|---|---|---|---|---|---|---|---|---|---|
| ant_chitin_forge | ants |  | mutation | 1 | 2-4 | 0/140 | 40 | ant_hive | ant_worker > ant_soldier; ant_worker > ant_burster; ant_soldier > ant_bullet_ant |
| ant_feeder | ants |  | economy | 1 | 1-2 | 0/120 | 30 | ant_hive | - |
| ant_granary | ants |  | economy | 1 | 1-2 | 0/140 | 35 | ant_feeder | - |
| ant_hive | ants |  | base | 1 | 3-6 | 0/350 | 90 | - | ant_worker |
| ant_house | ants |  | supply | 1 | 1-2 | 0/100 | 25 | ant_hive | ant_worker > ant_nurse |
| ant_mutation_tower | ants |  | mutation | 1 | 2-4 | 50/160 | 45 | ant_chitin_forge | ant_worker > ant_thorn_archer; ant_worker > ant_resin_layer; ant_thorn_archer > ant_thorn_marksman; ant_thorn_archer > ant_thorn_volleyer |
| ant_nursery | ants |  | economy | 1 | 2-3 | 0/150 | 40 | ant_hive | ant_worker |
| ant_royal_altar | ants |  | utility | 1 | 2-4 | 0/180 | 50 | ant_hive | hero_queen_ant; hero_carpenter_warlord; hero_wood_ant_chemist; ant_worker > ant_alate; ant_worker > ant_herald |
| ant_scout_post | ants |  | utility | 1 | 1-1 | 0/50 | 15 | ant_hive | - |
| ant_spitter_mound | ants |  | defense | 1 | 2-3 | 40/150 | 35 | ant_chitin_forge | - |
| ant_thorn_gate | ants |  | defense | 1 | 1-2 | 0/60 | 15 | ant_hive | - |
| ant_thorn_wall | ants |  | defense | 1 | 1-1 | 0/25 | 8 | ant_hive | - |
| ant_venom_nest | ants | -red_ants | mutation | 1 | 2-4 | 0/160 | 45 | ant_hive | ant_worker > ant_spitter |
| ant_watch_tower | ants |  | defense | 1 | 1-2 | 25/110 | 30 | ant_hive | - |
| red_ember_nest | ants | +red_ants | mutation | 1 | 2-4 | 0/160 | 45 | ant_hive | ant_worker > red_fire_spitter |
| ant_caste_chamber | ants | -yellow_ants | mutation | 2 | 2-4 | 50/220 | 60 | ant_upgrade_spire | ant_soldier > ant_major; ant_worker > ant_jelly_carrier |
| ant_fungus_farm | ants |  | economy | 2 | 2-3 | 0/200 | 45 | ant_granary | - |
| ant_healing_den | ants |  | utility | 2 | 2-3 | 25/140 | 40 | ant_house | - |
| ant_pheromone_spire | ants |  | utility | 2 | 2-3 | 50/180 | 45 | ant_upgrade_spire | - |
| ant_siege_workshop | ants |  | mutation | 2 | 2-4 | 75/200 | 55 | ant_upgrade_spire | ant_worker > ant_catapult_beetle |
| ant_skyguard_tower | ants |  | defense | 2 | 2-3 | 40/160 | 35 | ant_upgrade_spire | - |
| ant_tunnel_entrance | ants | -yellow_ants | utility | 2 | 1-2 | 0/100 | 25 | ant_chitin_forge | - |
| ant_upgrade_spire | ants |  | upgrade | 2 | 3-5 | 50/150 | 45 | ant_chitin_forge | - |
| yellow_tunnel_mouth | ants | +yellow_ants | utility | 2 | 1-2 | 0/75 | 20 | yellow_tunnel_network | - |
| yellow_tunnel_network | ants | +yellow_ants | mutation | 2 | 2-4 | 50/200 | 55 | ant_upgrade_spire | ant_worker > yellow_runner; ant_worker > ant_jelly_carrier |
| ant_beetle_pen | ants |  | mutation | 3 | 2-4 | 100/320 | 80 | ant_caste_chamber | ant_worker > ant_rhino_beetle; ant_worker > ant_bombardier_beetle |
<!-- catalog:end -->

## Key towers

| tower | id | role | what it does |
|---|---|---|---|
| Upgrade tower | `ant_upgrade_spire` (Evolution Spire) | upgrade | Research in three levels: `ant_upgrade_carapace` (armor), `ant_upgrade_mandibles` (melee damage), `ant_upgrade_acid_glands` (ranged damage), `ant_upgrade_swift_legs` (speed), `ant_upgrade_royal_glands` (ability mana). Level 2 needs the Mutation Tower, level 3 the Beetle Pen. |
| Mutation tower | `ant_mutation_tower` | mutation | Mutations by tower tier (below). The tier is research at the tower itself: `ant_mutation_tower_tiers`. |

| tower tier | how to reach it | mutations it unlocks (input rule below) |
|---|---|---|
| 1 | build it (needs Chitin Forge) | Worker -> Thorn Archer, Worker -> Resin Layer |
| 2 | research tier 2 (needs Evolution Spire) | Thorn Archer -> Thorn Marksman |
| 3 | research tier 3 (needs Beetle Pen) | Thorn Archer -> Thorn Volleyer |

**Tech requirements:** Hive -> Chitin Forge -> {Mutation Tower, Evolution Spire} -> Caste Chamber (Yellow:
Tunnel Network) -> Beetle Pen. The Siege Workshop, Skyguard Tower and Pheromone Spire need the Evolution Spire.

## Mutation input rules

Each mutation output has its own input rule: worker only (Soldier and Spitter lines, support castes),
warrior only (veteran ranks) or a worker AND a warrior fused (elite and capital units). Format: Agent S's
`inputs` / `outputs` / `combine` (docs/evolution/FUSION.md, branch feat/evolution-tree at f205e25; `match`
may also be `worker`, `fighter`, `ranged`, `melee` or a tag). The mutation files switch to it once that
branch is on master; until then the engine takes `from_unit` only.

| building | output | inputs (`inputs: [{match, count}]`, Agent S format) | rule |
|---|---|---|---|
| ant_chitin_forge | ant_soldier | `[{match: "ant_worker", count: 1}]` | worker only |
| ant_chitin_forge | ant_burster | `[{match: "ant_worker", count: 1}]` | worker only |
| ant_chitin_forge | ant_bullet_ant | `[{match: "ant_soldier", count: 1}]` | warrior only (veteran) |
| ant_venom_nest | ant_spitter | `[{match: "ant_worker", count: 1}]` | worker only |
| red_ember_nest | red_fire_spitter | `[{match: "ant_worker", count: 1}]` | worker only |
| yellow_tunnel_network | yellow_runner | `[{match: "ant_worker", count: 1}]` | worker only |
| yellow_tunnel_network | ant_jelly_carrier | `[{match: "ant_worker", count: 1}, {match: "ant_nurse", count: 1}]` | fusion (elite support) |
| ant_caste_chamber | ant_major | `[{match: "ant_soldier", count: 1}]` | warrior only (veteran) |
| ant_caste_chamber | ant_jelly_carrier | `[{match: "ant_worker", count: 1}, {match: "ant_nurse", count: 1}]` | fusion (elite support) |
| ant_mutation_tower | ant_thorn_archer | `[{match: "ant_worker", count: 1}]` | worker only |
| ant_mutation_tower | ant_resin_layer | `[{match: "ant_worker", count: 1}]` | worker only |
| ant_mutation_tower | ant_thorn_marksman | `[{match: "ant_thorn_archer", count: 1}]` | warrior only (veteran) |
| ant_mutation_tower | ant_thorn_volleyer | `[{match: "ant_thorn_archer", count: 1}]` | warrior only (veteran) |
| ant_house | ant_nurse | `[{match: "ant_worker", count: 1}]` | worker only |
| ant_royal_altar | ant_alate | `[{match: "ant_worker", count: 1}]` | worker only |
| ant_royal_altar | ant_herald | `[{match: "ant_worker", count: 1}, {match: "ant_alate", count: 1}]` | fusion (elite) |
| ant_siege_workshop | ant_catapult_beetle | `[{match: "ant_worker", count: 1}, {match: "ant_soldier", count: 1}]` | fusion (elite siege) |
| ant_beetle_pen | ant_rhino_beetle | `[{match: "ant_worker", count: 1}, {match: "ant_major", count: 1}]` | fusion (capital) |
| ant_beetle_pen | ant_bombardier_beetle | `[{match: "ant_worker", count: 1}, {match: "ant_spitter", count: 1}]` | fusion (capital siege) |

## Purpose and visual brief

| id | name | purpose (why it exists) | visual brief: silhouette / materials / glow |
|---|---|---|---|
| ant_hive | Hive | Town hall. Trains workers, is the main drop-off, +10 supply. Losing every hall loses the game. | The largest ant structure: a stepped dome mound in three tiers with a ring of six entrance holes at the base. Resin-glazed crown with team-colour chitin plates. Amber light spills from every entrance. |
| ant_house | Fungus Garden | Supply: +8 cap, cheap and quick (1 worker). Ants fill supply with many small bodies. | Low, wide, flat mound (knee height), covered in pale mushroom caps of mixed sizes. Soft cream-white fungal glow on the caps, no amber holes. Reads as "farm", not "fortress". |
| ant_feeder | Feeder | Economy: a second drop-off for far fields, plus +30 food a minute passively. | Small rounded mound topped by an open trough of glossy amber nectar, with seed and leaf piles leaning on its sides. The nectar pool glows honey-amber. |
| ant_chitin_forge | Chitin Forge | Mutation, frontline: Worker -> Soldier. The first army building. | Squat, wide, armoured: a mound roofed with ribbed team-colour chitin plates like a shield wall, with a central vent chimney. Hot orange glow and sparks from the vent (plates being hardened). |
| ant_venom_nest | Venom Nest | Mutation, ranged: Worker -> Spitter (acid). | A tall narrow spout mound like a chimney or termite stack, with green acid dripping down grooves on its sides. Acid-green glow at the spout mouth. The tallest *thin* T1 ant building. |
| red_ember_nest | Ember Nest | Red Ants' ranged mutation: Worker -> Fire Spitter. Replaces the Venom Nest. | A cracked kiln-like cone of scorched clay with ember fissures and a thin smoke plume. Ember red-orange glow through the cracks. Same height as the Venom Nest but cone-shaped and charred, not dripping. |
| ant_royal_altar | Royal Altar | Utility: trains and revives the Queen Ant hero. | Raised terrace of honeycomb wax tiles with a carved resin crown or queen effigy on a pedestal at the centre. Gold-amber glow from the crown. Ceremonial and symmetrical, the only ant building with straight terraces. |
| ant_spitter_mound | Spitter Mound | Defense: a stationary acid tower (range 6, hits air) that holds a choke. | Compact round mound with a crenellated rim and three spout holes facing outward, with spitter heads peeking out. Acid-green muzzle glow in the holes. Smaller footprint (radius 1.5). |
| ant_upgrade_spire | Evolution Spire | **Upgrade tower**: researches armor, melee, ranged, speed and ability (mana) upgrades in three levels, and is the tier-2 gate. 3 workers. | The tallest ant structure: a slender twisted earthen spire wrapped in stacked resin rings, with a glowing amber orb at the tip that pulses slowly. Visible from across the map as "this player teched". |
| ant_mutation_tower | Mutation Tower | **Mutation tower**: workers and warriors mutate into specialist castes; its own tier (1-3, by research) unlocks the higher mutations. | A squat, broad brood tower of stacked clay rings, each ring a band of glowing egg cells (one more lit band per tier), with a wide open hatch at the base. Amber-orange glow; never thin like the spire. |
| ant_tunnel_entrance | Tunnel Entrance | Utility: a plain tunnel pair (4 s, 3 at a time) that any ant colony can dig. | Minimal: a low dirt ring around a dark round hole, with two small spoil heaps beside it. Only a faint amber glow deep inside. Deliberately humble next to Yellow's tunnels. |
| ant_caste_chamber | Caste Chamber | Mutation, elite T2: Soldier -> Major. | A domed chamber ringed by a colonnade of standing chitin pillars, with team-colour plates on the pillar tops. Amber light inside the arches. Reads as a barracks or temple for elites. |
| yellow_tunnel_network | Tunnel Network | Yellow's T2 mutation (Worker -> Runner) and a fast tunnel hub (2 s, 6 at a time). | A broad ring-mound hub with three tunnel arches radiating outward, each sealed with yellow wax rings. Sulphur-yellow glow from every arch. |
| yellow_tunnel_mouth | Tunnel Mouth | Yellow utility: a cheap extra entrance on the network. | A single reinforced shaft with a raised wax-ringed collar and a small glowing lantern beetle perched on the rim. Sulphur-yellow glow. Clearly a "network node", tidier than the plain Tunnel Entrance. |
| ant_beetle_pen | Beetle Pen | Mutation, capital T3: Worker -> Rhino Beetle. | A big open corral of curved horn-like ribs arching over a sunken pit, heavy and low. Deep amber glow rising from the pit. The widest ant building after the Hive. |
| ant_nursery | Nursery | Economy: a second worker trainer that trains faster, with a warmth aura that heals nearby ants. | Low, wide warm dome with egg cells visible through translucent resin windows, nurse ants carrying white eggs. Soft peach-amber glow. |
| ant_healing_den | Healing Den | Utility: up to 6 ground units shelter inside and heal. | A sunken burrow mouth under a dew-wet canopy of moss and leaves, mist inside. Soft green-teal glow. Low and damp. |
| ant_siege_workshop | Siege Workshop | Mutation, fusion siege: Worker + Soldier -> Catapult Beetle (T2, earlier and cheaper than the Bombardier). | Horseshoe mound with pebble piles, seed husks and a big curved sling arm of bent grass stalk. Dusty brown, faint amber pit. |
| ant_skyguard_tower | Skyguard Tower | Defense: anti-air only, homing thorn darts. | Very thin, tall spire with a crown of upward thorns and guard ants on top. Pale sky-blue tips glow. Never confused with the squat Spitter Mound. |
| ant_watch_tower | Watch Tower | Defense: detector (reveals burrowed and hidden), long sight, light ground darts. | Medium lookout mound with one eye-like opening and an antenna mast, a sentry turning inside. Pale yellow lantern glow from the eye. |
| ant_thorn_wall | Thorn Wall | Defense: cheap wall segment that blocks every unit. | Low, thick earthen berm (2x2 cells) bristling with dark thorns, team-colour chitin caps on its posts. No glow. Tiles seamlessly. |
| ant_thorn_gate | Thorn Gate | Defense: wall segment the owner's units pass and enemies cannot. | The wall berm with two folding thorn door leaves in team colour and a small amber scent lamp above. Leaves open for own units. |
| ant_granary | Granary | Economy: drop-off where every load is worth 10% more. | Cluster of three squat clay silos sealed with glossy amber resin lids, seed heaps around. Warm glow at the lids. |
| ant_fungus_farm | Fungus Farm | Economy: pure food income (60 a minute), no drop-off, no supply. | Terraced, stepped beds of cut green leaves with fluffy white fungus and leaf-cutters hauling leaf scraps. Faint cyan-white mycelium glow. Terraces, not the Fungus Garden's mushroom caps. |
| ant_pheromone_spire | Pheromone Spire | Utility: aura, nearby ants move and attack faster. | A twisted resin chimney exhaling slow rings of pink-violet scent haze. Magenta glow. Much smaller than the Evolution Spire. |
| ant_scout_post | Scout Post | Utility: very long sight, cheap, fragile, no attack. | One tall grass stalk (1x1) with a lookout ant clinging to the top and a tiny team-colour leaf flag. No glow. |

## New in this pass (for models: Agent G, Agent AD; icons: Agent O)

- Buildings: `ant_mutation_tower`, `ant_nursery`, `ant_healing_den`, `ant_siege_workshop`, `ant_skyguard_tower`,
  `ant_watch_tower`, `ant_thorn_wall`, `ant_thorn_gate`, `ant_granary`, `ant_fungus_farm`,
  `ant_pheromone_spire`, `ant_scout_post`.
- Unit: `ant_catapult_beetle` (broad beetle with a pebble sling on its back; lighter than the Bombardier).
- Icons only: abilities `ant_nursery_warmth`, `ant_pheromone_haste`; upgrades `ant_upgrade_carapace`,
  `ant_upgrade_mandibles`, `ant_upgrade_acid_glands`, `ant_upgrade_swift_legs`, `ant_upgrade_royal_glands`,
  `ant_mutation_tower_tiers`; traits `trait_siege_bracing`, `trait_brood_tempering`.
- Removed before merge: `ant_chitin_lab` (the Evolution Spire took over research).
- Not done: Trap Workshop (the trap/pool units are free summons, so it needs a trap unit type first),
  Alate Nest (air already comes from the Royal Altar).

## Mechanics status

Work in the sim now: production, mutation, drop-off, income, sight, detection, tower attacks.
**Data only until the sim supports them** (schema fields exist, the loader ignores them): `aura`,
`researches` and `data/upgrades`, `garrison`, `wall` / `gate`, `deposit_bonus_pct`, `train_speed_pct`.
