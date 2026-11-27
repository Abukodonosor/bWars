# Spider buildings

Catalog for the Spider faction. Rules and material language: docs/BUILDINGS.md. Table: `python3 tools/building_catalog.py spiders`.

<!-- catalog:start -->
| id | faction | species | role | tier | workers | cost | time | requires | produces / mutates |
|---|---|---|---|---|---|---|---|---|---|
| spider_ambush_burrow | spiders |  | mutation | 1 | 2-4 | 0/160 | 45 | spider_nest | spider_spiderling > spider_trapdoor; spider_spiderling > spider_wolf |
| spider_feeder | spiders |  | economy | 1 | 1-2 | 0/120 | 30 | spider_nest | - |
| spider_house | spiders |  | supply | 1 | 1-2 | 0/130 | 30 | spider_nest | spider_spiderling > spider_silk_healer |
| spider_mutation_tower | spiders |  | mutation | 1 | 2-4 | 50/160 | 45 | spider_silk_loom | spider_spiderling > spider_cocoon_tender; spider_weaver > spider_snare_weaver; spider_needle_spinner > spider_needle_storm; spider_widow > spider_spitting_sniper |
| spider_nest | spiders |  | base | 1 | 3-6 | 0/380 | 95 | - | spider_spiderling |
| spider_shrine | spiders |  | utility | 1 | 2-4 | 0/180 | 50 | spider_nest | hero_matriarch_spider; hero_mantis_assassin; hero_mole_cricket_digger; spider_spiderling > spider_orb_weaver |
| spider_silk_loom | spiders |  | mutation | 1 | 2-4 | 0/150 | 40 | spider_nest | spider_spiderling > spider_weaver; spider_spiderling > spider_needle_spinner |
| spider_web_spire | spiders |  | defense | 1 | 2-3 | 40/150 | 35 | spider_silk_loom | - |
| spider_web_trap | spiders |  | defense | 1 | 1-2 | 0/90 | 20 | spider_ambush_burrow | - |
| spider_silk_tunnel | spiders |  | utility | 2 | 1-2 | 0/110 | 25 | spider_silk_loom | - |
| spider_upgrade_spire | spiders |  | upgrade | 2 | 3-5 | 50/150 | 45 | spider_silk_loom | - |
| spider_venom_den | spiders |  | mutation | 2 | 2-4 | 50/230 | 60 | spider_upgrade_spire | spider_spiderling > spider_widow; spider_spiderling > spider_balloon_bomber |
| spider_brood_throne | spiders |  | mutation | 3 | 2-4 | 100/330 | 80 | spider_venom_den | spider_spiderling > spider_giant_tarantula; spider_spiderling > spider_silk_slinger |
<!-- catalog:end -->

## Purpose and visual brief

| id | name | purpose (why it exists) | visual brief: silhouette / materials / glow |
|---|---|---|---|
| spider_nest | Nest | Town hall. Trains spiderlings, is the main drop-off, +10 supply. | The largest spider structure: a tall inverted funnel web anchored on four dark basalt pillars, with layered silk sheets and guy-lines to the ground. Violet glow from deep in the funnel throat. Team-colour silk banners on the pillars. |
| spider_house | Cocoon Larder | Supply: +10 cap. Fewer, bigger houses than the ants. | An arch frame of bone-white struts with a cluster of hanging cocoons of different sizes, swaying slightly. Soft teal glow inside the cocoons. Vertical and hanging, the opposite of the flat Fungus Garden. |
| spider_feeder | Feeder | Economy: a second drop-off, plus +25 food a minute. | A wide horizontal sheet web stretched between four leaning posts, with wrapped prey bundles caught in it. Faint teal dewdrops glint on the threads. Low and wide but airy, not a mound. |
| spider_silk_loom | Silk Loom | Mutation, ranged support: Spiderling -> Weaver. | A vertical loom: two tall bone posts with taut silk strands strung between them like a harp. The strands glow silk teal, and team colour runs on the cross-thread. |
| spider_ambush_burrow | Ambush Burrow | Mutation, ambusher: Spiderling -> Trapdoor Spider. | Almost flat: a round trapdoor lid hinged half open over a silk-lined pit, with a few trip-lines fanning out. Dim violet glow from the pit. Low profile, so it reads as "hidden". |
| spider_shrine | Matriarch Shrine | Utility: trains and revives the Matriarch hero. | Eight black obsidian standing stones leaning inward like spider legs around a central altar web. Violet glow at the centre. Ritual and radial. |
| spider_web_trap | Web Trap | Defense: a cheap close-range poison burst on ground enemies, re-arming every 4 s. | Ground-hugging and nearly invisible: a radial web flat on the ground (radius 1.0) with a few beaded venom-green droplets. No height, so it reads as a hazard rather than a structure. |
| spider_upgrade_spire | Evolution Spire | **Upgrade tower**: researches armor, melee, ranged, speed and ability (mana) upgrades in three levels, and is the tier-2 gate (Venom Den). 3 workers. | The tallest spider structure: a thin black needle spire with silk spiralling up it and a violet crystal hanging from a thread at the top, pulsing slowly. |
| spider_mutation_tower | Mutation Tower | **Mutation tower**: spiderlings and warriors are rewoven into rarer kinds; its tier (1-3, by research) unlocks the higher mutations. | A hanging cocoon tower: three bone struts lashed together like a tripod, with a vertical chain of large cocoons (one more glowing per tier). Silk-teal glow inside the cocoons. |
| spider_silk_tunnel | Silk Tunnel | Utility: a tunnel pair (3 s, 4 at a time) for moving ambushers. | A small burrow mouth under a tented silk dome collar held up by three bone pegs. Teal glow inside. |
| spider_venom_den | Venom Den | Mutation, T2 ranged poison: Spiderling -> Widow. | A hunched dark-rock den with swollen venom sacs on its roof that drip into a basin at the door. Venom-green glow from the sacs. |
| spider_brood_throne | Brood Throne | Mutation, capital T3: Spiderling -> Giant Tarantula. | A massive rock throne flanked by arching leg-like spires, with giant egg sacs heaped at its base. Strong violet glow from the egg sacs. The widest spider building after the Nest. |
| spider_web_spire | Web Spire | Defense: anti-air only, sticky strands at flyers. | A silk-wrapped black stone spike, wider at the base, with strands streaming from its tip like a windsock. Silk-teal glow at the tip. |

## Key towers

| tower | id | what it does |
|---|---|---|
| Upgrade tower | `spider_upgrade_spire` (Evolution Spire) | Research in three levels: `spider_upgrade_chitin` (armor), `spider_upgrade_fangs` (melee damage), `spider_upgrade_venom_sacs` (ranged damage), `spider_upgrade_silk_legs` (speed), `spider_upgrade_ritual_silk` (ability mana). Level 2 needs the Mutation Tower, level 3 the Brood Throne. |
| Mutation tower | `spider_mutation_tower` | Mutations by tier; the tier is research at the tower: `spider_mutation_tower_tiers`. |

| tower tier | how to reach it | mutations it unlocks |
|---|---|---|
| 1 | build it (needs Silk Loom) | Spiderling -> Cocoon Tender |
| 2 | research tier 2 (needs Evolution Spire) | Weaver -> Snare Weaver |
| 3 | research tier 3 (needs Brood Throne) | Needle Spinner -> Needle Storm, Widow -> Spitting Sniper |

**Tech requirements:** Nest -> Silk Loom -> {Mutation Tower, Evolution Spire} -> Venom Den -> Brood Throne.

**New ids** (models: Agents G, AD; icons: Agent O): building `spider_mutation_tower`; icons for the five
`spider_upgrade_*` lines, `spider_mutation_tower_tiers` and trait `trait_cocoon_hardening`.
