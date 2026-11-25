# Buildings: design catalog

The source of truth for what every building is for and how it should look. Agent G models from this
document. `data/buildings/` holds the numbers, and `tools/tests/test_buildings_doc.py` fails if the
table below drifts from the data.

**Rules**
- **Ids are role-based and stable.** Once an id is listed here, it never changes. Rename the display
  `name` instead. Base content starts with the faction (`ant_`, `spider_`), species content with the
  species (`red_`, `yellow_`).
- **Every building has one unique purpose.** No two buildings in a faction's roster share a role and a
  look. The same role in two factions (each has a `*_house`) must look completely different, in that
  faction's material language.
- **`role` in data** is one of `base`, `supply`, `economy`, `mutation`, `upgrade`, `defense`, `utility`.
  See the schema for what each means.
- **Workers** are `build.workers_required`-`build.workers_max` (docs/CONSTRUCTION.md). **Time** is in
  seconds with the required crew. **Cost** is food/minerals.

## Catalog

`species` is blank for base faction content, `+x` if only species x has it, and `-x` if species x removes it.
Under *produces / mutates*, `a > b` means a worker or unit `a` mutates into `b` inside the building.

<!-- catalog:start -->
| id | faction | species | role | tier | workers | cost | time | requires | produces / mutates |
|---|---|---|---|---|---|---|---|---|---|
| ant_hive | ants | | base | 1 | 3-6 | 0/350 | 90 | - | ant_worker |
| ant_house | ants | | supply | 1 | 1-2 | 0/100 | 25 | ant_hive | - |
| ant_feeder | ants | | economy | 1 | 1-2 | 0/120 | 30 | ant_hive | - |
| ant_chitin_forge | ants | | mutation | 1 | 2-4 | 0/140 | 40 | ant_hive | ant_worker > ant_soldier |
| ant_venom_nest | ants | -red_ants | mutation | 1 | 2-4 | 0/160 | 45 | ant_hive | ant_worker > ant_spitter |
| red_ember_nest | ants | +red_ants | mutation | 1 | 2-4 | 0/160 | 45 | ant_hive | ant_worker > red_fire_spitter |
| ant_royal_altar | ants | | utility | 1 | 2-4 | 0/180 | 50 | ant_hive | hero_queen_ant |
| ant_spitter_mound | ants | | defense | 1 | 2-3 | 40/150 | 35 | ant_chitin_forge | - |
| ant_upgrade_spire | ants | | upgrade | 2 | 3-5 | 50/150 | 45 | ant_chitin_forge | - |
| ant_tunnel_entrance | ants | -yellow_ants | utility | 2 | 1-2 | 0/100 | 25 | ant_chitin_forge | - |
| ant_caste_chamber | ants | -yellow_ants | mutation | 2 | 2-4 | 50/220 | 60 | ant_upgrade_spire | ant_soldier > ant_major |
| yellow_tunnel_network | ants | +yellow_ants | mutation | 2 | 2-4 | 50/200 | 55 | ant_upgrade_spire | ant_worker > yellow_runner |
| yellow_tunnel_mouth | ants | +yellow_ants | utility | 2 | 1-2 | 0/75 | 20 | yellow_tunnel_network | - |
| ant_beetle_pen | ants | | mutation | 3 | 2-4 | 100/320 | 80 | ant_caste_chamber | ant_worker > ant_rhino_beetle |
| ant_trading_post | ants | | utility | 1 | 1-3 | 0/120 | 35 | ant_hive | - |
| spider_nest | spiders | | base | 1 | 3-6 | 0/380 | 95 | - | spider_spiderling |
| spider_house | spiders | | supply | 1 | 1-2 | 0/130 | 30 | spider_nest | - |
| spider_feeder | spiders | | economy | 1 | 1-2 | 0/120 | 30 | spider_nest | - |
| spider_silk_loom | spiders | | mutation | 1 | 2-4 | 0/150 | 40 | spider_nest | spider_spiderling > spider_weaver |
| spider_ambush_burrow | spiders | | mutation | 1 | 2-4 | 0/160 | 45 | spider_nest | spider_spiderling > spider_trapdoor |
| spider_shrine | spiders | | utility | 1 | 2-4 | 0/180 | 50 | spider_nest | hero_matriarch_spider |
| spider_web_trap | spiders | | defense | 1 | 1-2 | 0/90 | 20 | spider_ambush_burrow | - |
| spider_upgrade_spire | spiders | | upgrade | 2 | 3-5 | 50/150 | 45 | spider_silk_loom | - |
| spider_silk_tunnel | spiders | | utility | 2 | 1-2 | 0/110 | 25 | spider_silk_loom | - |
| spider_venom_den | spiders | | mutation | 2 | 2-4 | 50/230 | 60 | spider_upgrade_spire | spider_spiderling > spider_widow |
| spider_brood_throne | spiders | | mutation | 3 | 2-4 | 100/330 | 80 | spider_venom_den | spider_spiderling > spider_giant_tarantula |
| spider_trading_post | spiders | | utility | 1 | 1-3 | 0/120 | 35 | spider_nest | - |
| neutral_burrow_entrance | neutral | | utility | - | - | - | - | - | - |
| neutral_merchant_stand | neutral | | utility | - | - | - | - | - | - |
<!-- catalog:end -->

**Renamed ids** (changed once, before this catalog existed; G's model registry should map the new ids):
`ant_fungus_garden` -> `ant_house`, `ant_evolution_tower` -> `ant_upgrade_spire`,
`spider_cocoon_larder` -> `spider_house`, `spider_evolution_tower` -> `spider_upgrade_spire`.

## Faction material language

**Ants: earth, resin, armour.** Packed red-brown earth and clay shaped into rounded mounds and domes,
glazed with amber resin. Openings are dark round holes with a warm glow. Structural parts are overlapping
chitin plates, and **team colour goes on the chitin plates**. Forms are low, wide, heavy and organic.
Base glow is **warm amber `#ffb347`**.
- *Red Ants* add scorched clay, soot and ember-cracked surfaces, glowing **ember red-orange `#ff5a1f`**.
- *Yellow Ants* add sandy ochre earth and wax-sealed ring collars around tunnels, glowing **sulphur
  yellow `#ffd84a`**.

**Spiders: silk, stone, bone.** Dark basalt and obsidian anchor stones, pale bone-white struts and taut
silk sheets and guy-lines. Forms are tall, angular, tented and suspended, the opposite of the ant mounds.
**Team colour goes on silk banners and thread accents.** Base glow is **cold violet `#9b7bff`**, with
**silk teal `#4fe3d0`** for silk-working buildings and **venom green `#7dff6a`** for poison.

## Ants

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
| ant_upgrade_spire | Evolution Spire | Upgrade: the tier-2 gate (unlocks the Caste Chamber and Tunnel Network), and future research. 3 workers. | The tallest ant structure: a slender twisted earthen spire wrapped in stacked resin rings, with a glowing amber orb at the tip that pulses slowly. Visible from across the map as "this player teched". |
| ant_tunnel_entrance | Tunnel Entrance | Utility: a plain tunnel pair (4 s, 3 at a time) that any ant colony can dig. | Minimal: a low dirt ring around a dark round hole, with two small spoil heaps beside it. Only a faint amber glow deep inside. Deliberately humble next to Yellow's tunnels. |
| ant_caste_chamber | Caste Chamber | Mutation, elite T2: Soldier -> Major. | A domed chamber ringed by a colonnade of standing chitin pillars, with team-colour plates on the pillar tops. Amber light inside the arches. Reads as a barracks or temple for elites. |
| yellow_tunnel_network | Tunnel Network | Yellow's T2 mutation (Worker -> Runner) and a fast tunnel hub (2 s, 6 at a time). | A broad ring-mound hub with three tunnel arches radiating outward, each sealed with yellow wax rings. Sulphur-yellow glow from every arch. |
| yellow_tunnel_mouth | Tunnel Mouth | Yellow utility: a cheap extra entrance on the network. | A single reinforced shaft with a raised wax-ringed collar and a small glowing lantern beetle perched on the rim. Sulphur-yellow glow. Clearly a "network node", tidier than the plain Tunnel Entrance. |
| ant_beetle_pen | Beetle Pen | Mutation, capital T3: Worker -> Rhino Beetle. | A big open corral of curved horn-like ribs arching over a sunken pit, heavy and low. Deep amber glow rising from the pit. The widest ant building after the Hive. |
| ant_trading_post | Aphid Market | Utility: the Queen's item shop (honeydew, dew beads and basic gear, more after the Spire); buys items back at half price. | A low mound with an open-fronted counter of resin-glazed leaf, a pen of fat green aphids behind it and amber honeydew jars on shelves. Honey-amber glow from the jars, team-colour chitin plates on the counter. |

## Spiders

| id | name | purpose (why it exists) | visual brief: silhouette / materials / glow |
|---|---|---|---|
| spider_nest | Nest | Town hall. Trains spiderlings, is the main drop-off, +10 supply. | The largest spider structure: a tall inverted funnel web anchored on four dark basalt pillars, with layered silk sheets and guy-lines to the ground. Violet glow from deep in the funnel throat. Team-colour silk banners on the pillars. |
| spider_house | Cocoon Larder | Supply: +10 cap. Fewer, bigger houses than the ants. | An arch frame of bone-white struts with a cluster of hanging cocoons of different sizes, swaying slightly. Soft teal glow inside the cocoons. Vertical and hanging, the opposite of the flat Fungus Garden. |
| spider_feeder | Feeder | Economy: a second drop-off, plus +25 food a minute. | A wide horizontal sheet web stretched between four leaning posts, with wrapped prey bundles caught in it. Faint teal dewdrops glint on the threads. Low and wide but airy, not a mound. |
| spider_silk_loom | Silk Loom | Mutation, ranged support: Spiderling -> Weaver. | A vertical loom: two tall bone posts with taut silk strands strung between them like a harp. The strands glow silk teal, and team colour runs on the cross-thread. |
| spider_ambush_burrow | Ambush Burrow | Mutation, ambusher: Spiderling -> Trapdoor Spider. | Almost flat: a round trapdoor lid hinged half open over a silk-lined pit, with a few trip-lines fanning out. Dim violet glow from the pit. Low profile, so it reads as "hidden". |
| spider_shrine | Matriarch Shrine | Utility: trains and revives the Matriarch hero. | Eight black obsidian standing stones leaning inward like spider legs around a central altar web. Violet glow at the centre. Ritual and radial. |
| spider_web_trap | Web Trap | Defense: a cheap close-range poison burst on ground enemies, re-arming every 4 s. | Ground-hugging and nearly invisible: a radial web flat on the ground (radius 1.0) with a few beaded venom-green droplets. No height, so it reads as a hazard rather than a structure. |
| spider_upgrade_spire | Evolution Spire | Upgrade: the tier-2 gate (unlocks the Venom Den), and future research. 3 workers. | The tallest spider structure: a thin black needle spire with silk spiralling up it and a violet crystal hanging from a thread at the top, pulsing slowly. Angular and wrapped, never confused with the ant spire's earthen rings. |
| spider_silk_tunnel | Silk Tunnel | Utility: a tunnel pair (3 s, 4 at a time) for moving ambushers. | A small burrow mouth under a tented silk dome collar held up by three bone pegs. Teal glow inside. |
| spider_venom_den | Venom Den | Mutation, T2 ranged poison: Spiderling -> Widow. | A hunched dark-rock den with swollen venom sacs on its roof that drip into a basin at the door. Venom-green glow from the sacs. |
| spider_brood_throne | Brood Throne | Mutation, capital T3: Spiderling -> Giant Tarantula. | A massive rock throne flanked by arching leg-like spires, with giant egg sacs heaped at its base. Strong violet glow from the egg sacs. The widest spider building after the Nest. |
| spider_trading_post | Silk Bazaar | Utility: the Matriarch's item shop (potions and basic gear, more after the Spire); buys items back at half price. | A tented stall of silk sheets stretched over three bone poles, with wrapped bundles and glinting trinkets hanging from guy-lines. Teal lantern glow under the tent, team-colour silk pennant on top. |

## Neutral

| id | name | purpose | visual brief |
|---|---|---|---|
| neutral_burrow_entrance | Burrow Entrance | Map structure: linked tunnel pairs open to everyone, invulnerable, cannot be built. | An ancient stone-ringed burrow mouth with moss, roots and weathered carvings. No faction colour or team colour, and a neutral dim light inside. |
| neutral_merchant_stand | Beetle Merchant | Map structure: a neutral item shop (docs/ITEMS.md) open to every hero; invulnerable, cannot be built. | A dung beetle parked beside a two-wheeled cart heaped with trinkets: amber chunks, leaf scrolls, glowing jars and dangling charms under a patched leaf awning. Warm lantern-yellow glow from a firefly jar on a pole. No team colour. |

## Uniqueness check (per faction roster)

| role | Ants | Spiders |
|---|---|---|
| base | Hive (tiered dome) | Nest (anchored funnel) |
| supply | Fungus Garden (flat mushroom farm) | Cocoon Larder (hanging cocoons) |
| economy | Feeder (nectar trough mound) | Feeder (prey sheet web) |
| mutation | Forge (plated vent), Venom/Ember Nest (spout / kiln), Caste Chamber (colonnade dome), Tunnel Network (Yellow, arch hub), Beetle Pen (horn corral) | Silk Loom (harp frame), Ambush Burrow (trapdoor pit), Venom Den (sac den), Brood Throne (rock throne) |
| upgrade | Evolution Spire (earthen ringed spire) | Evolution Spire (silk-wrapped needle) |
| defense | Spitter Mound (crenellated spout tower) | Web Trap (flat ground web) |
| utility | Royal Altar (wax terrace), Tunnel Entrance (dirt hole), Tunnel Mouth (Yellow, wax shaft), Aphid Market (leaf counter) | Shrine (standing stones), Silk Tunnel (silk dome hole), Silk Bazaar (silk tent stall) |

Each mutation building turns a different unit into a different role (frontline, ranged, elite, raider,
capital), so even within the `mutation` role no two buildings share a purpose.
