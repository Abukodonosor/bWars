# Buildings: catalog (generated)

Generated from `data/buildings` by `python3 tools/gen_buildings_catalog.py`; do not edit by hand.
Rules and materials: [../BUILDINGS.md](../BUILDINGS.md). Briefs: the faction files in this folder.

`species` is blank for base faction content, `+x` if only species x has it, and `-x` if species x removes it.
Under *produces / mutates*, `a > b` means a worker or unit `a` mutates into `b` inside the building.
**Workers** are `build.workers_required`-`build.workers_max`; **time** is seconds with the required crew;
**cost** is food/minerals.

<!-- catalog:start -->
| id | faction | species | role | tier | workers | cost | time | requires | produces / mutates |
|---|---|---|---|---|---|---|---|---|---|
| ant_chitin_forge | ants |  | mutation | 1 | 2-4 | 0/140 | 40 | ant_hive | ant_worker > ant_soldier; ant_worker > ant_burster; ant_soldier > ant_bullet_ant |
| ant_feeder | ants |  | economy | 1 | 1-2 | 0/120 | 30 | ant_hive | - |
| ant_hive | ants |  | base | 1 | 3-6 | 0/350 | 90 | - | ant_worker |
| ant_house | ants |  | supply | 1 | 1-2 | 0/100 | 25 | ant_hive | ant_worker > ant_nurse |
| ant_royal_altar | ants |  | utility | 1 | 2-4 | 0/180 | 50 | ant_hive | hero_queen_ant; hero_carpenter_warlord; hero_wood_ant_chemist; ant_worker > ant_alate; ant_worker > ant_herald |
| ant_spitter_mound | ants |  | defense | 1 | 2-3 | 40/150 | 35 | ant_chitin_forge | - |
| ant_venom_nest | ants | -red_ants | mutation | 1 | 2-4 | 0/160 | 45 | ant_hive | ant_worker > ant_spitter |
| red_ember_nest | ants | +red_ants | mutation | 1 | 2-4 | 0/160 | 45 | ant_hive | ant_worker > red_fire_spitter |
| ant_caste_chamber | ants | -yellow_ants | mutation | 2 | 2-4 | 50/220 | 60 | ant_upgrade_spire | ant_soldier > ant_major; ant_worker > ant_jelly_carrier |
| ant_tunnel_entrance | ants | -yellow_ants | utility | 2 | 1-2 | 0/100 | 25 | ant_chitin_forge | - |
| ant_upgrade_spire | ants |  | upgrade | 2 | 3-5 | 50/150 | 45 | ant_chitin_forge | ant_worker > ant_resin_layer; ant_worker > ant_thorn_archer; ant_thorn_archer > ant_thorn_marksman; ant_thorn_archer > ant_thorn_volleyer |
| yellow_tunnel_mouth | ants | +yellow_ants | utility | 2 | 1-2 | 0/75 | 20 | yellow_tunnel_network | - |
| yellow_tunnel_network | ants | +yellow_ants | mutation | 2 | 2-4 | 50/200 | 55 | ant_upgrade_spire | ant_worker > yellow_runner; ant_worker > ant_jelly_carrier |
| ant_beetle_pen | ants |  | mutation | 3 | 2-4 | 100/320 | 80 | ant_caste_chamber | ant_worker > ant_rhino_beetle; ant_worker > ant_bombardier_beetle |
| spider_ambush_burrow | spiders |  | mutation | 1 | 2-4 | 0/160 | 45 | spider_nest | spider_spiderling > spider_trapdoor; spider_spiderling > spider_wolf |
| spider_feeder | spiders |  | economy | 1 | 1-2 | 0/120 | 30 | spider_nest | - |
| spider_house | spiders |  | supply | 1 | 1-2 | 0/130 | 30 | spider_nest | spider_spiderling > spider_silk_healer |
| spider_nest | spiders |  | base | 1 | 3-6 | 0/380 | 95 | - | spider_spiderling |
| spider_shrine | spiders |  | utility | 1 | 2-4 | 0/180 | 50 | spider_nest | hero_matriarch_spider; hero_mantis_assassin; hero_mole_cricket_digger; spider_spiderling > spider_orb_weaver |
| spider_silk_loom | spiders |  | mutation | 1 | 2-4 | 0/150 | 40 | spider_nest | spider_spiderling > spider_weaver; spider_weaver > spider_snare_weaver; spider_spiderling > spider_needle_spinner; spider_needle_spinner > spider_needle_storm |
| spider_web_spire | spiders |  | defense | 1 | 2-3 | 40/150 | 35 | spider_silk_loom | - |
| spider_web_trap | spiders |  | defense | 1 | 1-2 | 0/90 | 20 | spider_ambush_burrow | - |
| spider_silk_tunnel | spiders |  | utility | 2 | 1-2 | 0/110 | 25 | spider_silk_loom | - |
| spider_upgrade_spire | spiders |  | upgrade | 2 | 3-5 | 50/150 | 45 | spider_silk_loom | spider_spiderling > spider_cocoon_tender |
| spider_venom_den | spiders |  | mutation | 2 | 2-4 | 50/230 | 60 | spider_upgrade_spire | spider_spiderling > spider_widow; spider_spiderling > spider_balloon_bomber; spider_widow > spider_spitting_sniper |
| spider_brood_throne | spiders |  | mutation | 3 | 2-4 | 100/330 | 80 | spider_venom_den | spider_spiderling > spider_giant_tarantula; spider_spiderling > spider_silk_slinger |
| bee_hive | bees |  | base | 1 | 3-6 | 0/350 | 90 | - | bee_worker |
| bee_honeycomb | bees |  | supply | 1 | 1-2 | 0/100 | 25 | bee_hive | bee_worker > bee_royal_nurse |
| bee_nectar_feeder | bees |  | economy | 1 | 1-2 | 0/120 | 30 | bee_hive | - |
| bee_royal_cell | bees |  | utility | 1 | 2-4 | 0/180 | 50 | bee_hive | hero_queen_bee; hero_hornet_warlord |
| bee_stinger_barracks | bees |  | mutation | 1 | 2-4 | 0/150 | 45 | bee_hive | bee_worker > bee_wasp_raider; bee_worker > bee_sting_bomber |
| bee_watch_tower | bees |  | defense | 1 | 2-3 | 40/140 | 35 | bee_wax_forge | - |
| bee_wax_forge | bees |  | mutation | 1 | 2-4 | 0/140 | 40 | bee_hive | bee_worker > bee_guard; bee_worker > bee_stinger_archer |
| bee_upgrade_spire | bees |  | upgrade | 2 | 3-5 | 50/150 | 45 | bee_wax_forge | bee_worker > bee_honey_dripper; bee_worker > bee_pollen_drifter |
| bee_royal_jelly_lab | bees |  | mutation | 3 | 2-4 | 100/300 | 75 | bee_upgrade_spire | bee_wasp_raider > bee_hornet; bee_worker > bee_banner_drone; bee_worker > bee_honey_bomber; bee_worker > bee_bumblebee |
| neutral_burrow_entrance | neutral |  | utility | - | - | - | - | - | - |
| neutral_tavern | neutral |  | utility | - | - | - | - | - | hero_stag_beetle_king; hero_firefly_sage; hero_hornet_raider |
<!-- catalog:end -->
