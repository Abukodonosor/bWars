# Buildings: catalog (generated)

Generated from `data/buildings` by `python3 tools/gen_buildings_catalog.py`; do not edit by hand.
Rules and materials: [../BUILDINGS.md](../BUILDINGS.md). Briefs: the faction files in this folder.

`species` is blank for base faction content, `+x` if only species x has it, and `-x` if species x removes it.
Under *produces / mutates*, `a > b` means a worker or unit `a` mutates into `b` inside the building.
**Workers** are `build.workers_required`-`build.workers_max`; **time** is seconds with the required crew;
**cost** is food/minerals.

<!-- catalog:start -->
| id | faction | species | role | slot | tier | workers | cost | time | requires | produces / mutates |
|---|---|---|---|---|---|---|---|---|---|---|
| ant_chitin_forge | ants |  | mutation | melee_tank | 1 | 1-6 | 0/135 | 30 | ant_hive | ant_worker > ant_soldier; ant_worker > ant_burster; ant_soldier > ant_bullet_ant |
| ant_feeder | ants |  | economy | feeder | 1 | 1-6 | 0/115 | 22 | ant_hive | - |
| ant_hive | ants |  | base | base | 1 | 2-8 | 0/335 | 68 | - | ant_worker |
| ant_house | ants |  | supply | house | 1 | 1-6 | 0/95 | 19 | ant_hive | ant_worker > ant_nurse |
| ant_mutation_tower | ants |  | mutation | mutation_tower | 1 | 1-6 | 50/155 | 34 | ant_chitin_forge | ant_worker > ant_thorn_archer; ant_worker > ant_resin_layer; ant_thorn_archer > ant_thorn_marksman; ant_thorn_archer > ant_thorn_volleyer |
| ant_royal_altar | ants |  | utility | flyer_special | 1 | 1-6 | 0/170 | 38 | ant_hive | hero_queen_ant; hero_carpenter_warlord; hero_wood_ant_chemist; hero_dung_beetle_forager; ant_worker > ant_alate; ant_worker > ant_herald |
| ant_satellite_hill | ants |  | economy | utility | 1 | 1-6 | 0/160 | 30 | ant_tunnel_entrance | - |
| ant_spitter_mound | ants |  | defense | defense | 1 | 1-6 | 40/145 | 26 | ant_chitin_forge | - |
| ant_tunnel_entrance | ants | -yellow_ants | utility | utility | 1 | 1-6 | 0/95 | 19 | ant_hive | - |
| ant_venom_nest | ants | -red_ants | mutation | ranged | 1 | 1-6 | 0/155 | 34 | ant_hive | ant_worker > ant_spitter |
| red_ember_nest | ants | +red_ants | mutation | ranged | 1 | 1-6 | 0/155 | 34 | ant_hive | ant_worker > red_fire_spitter |
| ant_caste_chamber | ants | -yellow_ants | mutation | skirmisher | 2 | 1-6 | 50/210 | 45 | ant_upgrade_spire | ant_soldier > ant_major; ant_worker > ant_jelly_carrier |
| ant_great_mound | ants |  | base | base | 2 | 2-8 | 150/200 | 60 | ant_hive | ant_worker |
| ant_healing_den | ants |  | utility | healer | 2 | 1-6 | 25/135 | 30 | ant_house | - |
| ant_siege_workshop | ants |  | mutation | siege | 2 | 1-6 | 70/190 | 41 | ant_upgrade_spire | ant_worker > ant_catapult_beetle |
| ant_skyguard_tower | ants |  | defense | defense | 2 | 1-6 | 40/155 | 26 | ant_upgrade_spire | - |
| ant_upgrade_spire | ants |  | upgrade | upgrade_tower | 2 | 1-6 | 50/145 | 34 | ant_chitin_forge | - |
| yellow_tunnel_mouth | ants | +yellow_ants | utility | utility | 2 | 1-6 | 0/70 | 15 | yellow_tunnel_network | - |
| yellow_tunnel_network | ants | +yellow_ants | mutation | skirmisher | 2 | 1-6 | 50/190 | 41 | ant_upgrade_spire | ant_worker > yellow_runner; ant_worker > ant_jelly_carrier |
| ant_beetle_pen | ants |  | mutation | capital | 3 | 1-6 | 95/305 | 60 | ant_caste_chamber | ant_worker > ant_rhino_beetle; ant_worker > ant_bombardier_beetle |
| spider_ambush_burrow | spiders |  | mutation | skirmisher | 1 | 1-3 | 0/155 | 31 | spider_nest | spider_spiderling > spider_trapdoor; spider_spiderling > spider_wolf |
| spider_house | spiders |  | supply | house | 1 | 1-3 | 0/125 | 21 | spider_nest | spider_spiderling > spider_silk_healer |
| spider_mutation_tower | spiders |  | mutation | mutation_tower | 1 | 1-3 | 50/155 | 31 | spider_silk_loom | spider_spiderling > spider_cocoon_tender; spider_weaver > spider_snare_weaver; spider_needle_spinner > spider_needle_storm; spider_widow > spider_spitting_sniper |
| spider_nest | spiders |  | base | base | 1 | 2-4 | 0/365 | 66 | - | spider_spiderling |
| spider_shrine | spiders |  | utility | flyer_special | 1 | 1-3 | 0/175 | 35 | spider_nest | hero_matriarch_spider; hero_mantis_assassin; hero_mole_cricket_digger; hero_dung_beetle_forager; spider_spiderling > spider_orb_weaver |
| spider_silk_loom | spiders |  | mutation | trap_layer | 1 | 1-3 | 0/145 | 28 | spider_nest | spider_spiderling > spider_weaver; spider_spiderling > spider_needle_spinner |
| spider_snare_line | spiders |  | defense | defense | 1 | 1-3 | 0/55 | 20 | spider_silk_loom | - |
| spider_web_hub | spiders |  | utility | utility | 1 | 1-3 | 0/65 | 20 | spider_nest | - |
| spider_web_larder | spiders |  | economy | feeder | 1 | 1-3 | 0/115 | 30 | spider_nest | - |
| spider_web_spire | spiders |  | defense | defense | 1 | 1-3 | 40/145 | 24 | spider_silk_loom | - |
| spider_web_trap | spiders |  | defense | defense | 1 | 1-3 | 0/85 | 14 | spider_ambush_burrow | - |
| spider_healing_cocoon | spiders |  | utility | healer | 2 | 1-3 | 25/145 | 28 | spider_house | - |
| spider_high_citadel | spiders |  | base | base | 2 | 2-4 | 150/200 | 60 | spider_nest | spider_spiderling |
| spider_siege_loom | spiders |  | mutation | siege | 2 | 1-3 | 70/200 | 38 | spider_upgrade_spire | spider_spiderling > spider_silk_slinger |
| spider_silk_tunnel | spiders |  | utility | utility | 2 | 1-3 | 0/105 | 18 | spider_silk_loom | - |
| spider_upgrade_spire | spiders |  | upgrade | upgrade_tower | 2 | 1-3 | 50/145 | 31 | spider_silk_loom | - |
| spider_venom_den | spiders |  | mutation | ranged | 2 | 1-3 | 50/220 | 42 | spider_upgrade_spire | spider_spiderling > spider_widow; spider_spiderling > spider_balloon_bomber |
| spider_brood_throne | spiders |  | mutation | capital | 3 | 1-3 | 95/320 | 56 | spider_venom_den | spider_spiderling > spider_giant_tarantula |
| bee_hive | bees |  | base | - | 1 | 3-6 | 0/350 | 90 | - | bee_worker |
| bee_honeycomb | bees |  | supply | - | 1 | 1-2 | 0/100 | 25 | bee_hive | bee_worker > bee_royal_nurse |
| bee_nectar_feeder | bees |  | economy | - | 1 | 1-2 | 0/120 | 30 | bee_hive | - |
| bee_royal_cell | bees |  | utility | - | 1 | 2-4 | 0/180 | 45 | bee_hive | hero_queen_bee; hero_dung_beetle_forager |
| bee_stinger_barracks | bees |  | mutation | - | 1 | 2-4 | 0/150 | 45 | bee_hive | bee_worker > bee_wasp_raider; bee_worker > bee_sting_bomber |
| bee_watch_tower | bees |  | defense | - | 1 | 2-3 | 40/140 | 35 | bee_wax_forge | - |
| bee_wax_forge | bees |  | mutation | - | 1 | 2-4 | 0/140 | 40 | bee_hive | bee_worker > bee_guard; bee_worker > bee_stinger_archer |
| bee_upgrade_spire | bees |  | upgrade | - | 2 | 3-5 | 50/150 | 45 | bee_wax_forge | bee_worker > bee_honey_dripper; bee_worker > bee_pollen_drifter |
| bee_royal_jelly_lab | bees |  | mutation | - | 3 | 2-4 | 100/300 | 75 | bee_upgrade_spire | bee_wasp_raider > bee_hornet; bee_worker > bee_banner_drone; bee_worker > bee_honey_bomber; bee_worker > bee_bumblebee |
| neutral_burrow_entrance | neutral |  | utility | - | - | - | - | - | - | - |
| neutral_tavern | neutral |  | utility | - | - | - | - | - | - | hero_stag_beetle_king; hero_firefly_sage; hero_hornet_raider |
| centipede_altar | centipedes |  | utility | utility | 1 | 1-3 | 0/175 | 42 | centipede_hollow | hero_centipede_warlord; hero_house_centipede_bladedancer; hero_stag_beetle_king; hero_firefly_sage; hero_dragonfly_skyhunter; hero_ladybug_warden; hero_earwig_duelist; hero_dung_beetle_forager |
| centipede_burrow_hatch | centipedes |  | utility | utility | 1 | 1-3 | 0/65 | 30 | centipede_hollow | - |
| centipede_chitin_palisade | centipedes |  | defense | defense | 1 | 1-3 | 0/60 | 13 | centipede_hollow | - |
| centipede_feeder | centipedes |  | economy | feeder | 1 | 1-3 | 0/115 | 26 | centipede_hollow | - |
| centipede_glow_spring | centipedes |  | utility | healer | 1 | 1-3 | 20/105 | 40 | centipede_molting_pit | - |
| centipede_hollow | centipedes |  | base | base | 1 | 2-5 | 0/345 | 78 | - | centipede_grub |
| centipede_house | centipedes |  | supply | house | 1 | 1-3 | 0/105 | 22 | centipede_hollow | centipede_grub > centipede_symbiote_medic |
| centipede_millipede_den | centipedes |  | mutation | melee_tank | 1 | 1-3 | 0/155 | 51 | centipede_hollow | centipede_grub > centipede_bloat_millipede; centipede_grub > centipede_armored_millipede |
| centipede_molting_pit | centipedes |  | mutation | skirmisher | 1 | 1-3 | 0/135 | 34 | centipede_hollow | centipede_grub > centipede_redhead; centipede_grub > centipede_scutigera |
| centipede_mutation_tower | centipedes |  | mutation | mutation_tower | 1 | 1-3 | 50/155 | 38 | centipede_molting_pit | centipede_redhead > centipede_lithobius; centipede_grub > centipede_brood_carrier |
| centipede_spore_pod | centipedes |  | defense | defense | 1 | 1-3 | 40/135 | 30 | centipede_molting_pit | - |
| centipede_venom_cistern | centipedes |  | mutation | ranged | 1 | 1-3 | 0/150 | 37 | centipede_hollow | centipede_grub > centipede_venom_spitter |
| parasite_blood_pool | parasites |  | economy | feeder | 1 | 1-2 | 0/120 | 30 | parasite_host_mound | - |
| parasite_egg_clutch | parasites |  | supply | house | 1 | 1-2 | 0/100 | 24 | parasite_host_mound | parasite_louse > parasite_transfuser |
| parasite_flea_pit | parasites |  | mutation | ranged | 1 | 2-3 | 0/150 | 40 | parasite_host_mound | parasite_louse > parasite_dart_flea |
| parasite_host_mound | parasites |  | base | base | 1 | 3-6 | 0/360 | 92 | - | parasite_louse |
| parasite_louse_warren | parasites |  | mutation | skirmisher | 1 | 2-3 | 0/130 | 38 | parasite_host_mound | parasite_louse > parasite_biting_louse |
| parasite_molting_cyst | parasites |  | mutation | mutation_tower | 1 | 2-3 | 50/160 | 45 | parasite_tick_nursery | parasite_seed_tick > parasite_tick_nymph; parasite_biting_louse > parasite_bed_bug |
| parasite_mosquito_mire | parasites |  | utility | utility | 1 | 2-3 | 0/180 | 45 | parasite_host_mound | hero_tick_matriarch; hero_flea_prince; hero_stag_beetle_king; hero_firefly_sage; hero_dragonfly_skyhunter; hero_ladybug_warden; hero_earwig_duelist; hero_dung_beetle_forager; parasite_louse > parasite_giant_mosquito |
| parasite_saliva_spitter | parasites |  | defense | defense | 1 | 1-3 | 40/140 | 35 | parasite_louse_warren | - |
| parasite_tick_nursery | parasites |  | mutation | melee_tank | 1 | 2-3 | 0/160 | 42 | parasite_host_mound | parasite_louse > parasite_seed_tick; parasite_seed_tick > parasite_burst_tick |
| parasite_tissue_wall | parasites |  | defense | defense | 1 | 1-2 | 0/55 | 15 | parasite_host_mound | - |
| termite_acid_vault | termites |  | mutation | ranged | 1 | 2-4 | 0/135 | 63 | termite_soldier_gallery | termite_worker > termite_nasute |
| termite_clay_chamber | termites |  | supply | base | 1 | 2-4 | 0/100 | 42 | termite_mound_cathedral | termite_worker > termite_nurse |
| termite_fungus_farm | termites |  | economy | feeder | 1 | 2-4 | 0/110 | 42 | termite_mound_cathedral | - |
| termite_mound_cathedral | termites |  | base | base | 1 | 3-5 | 0/340 | 140 | - | termite_worker |
| termite_mud_wall | termites |  | defense | defense | 1 | 1-3 | 0/50 | 21 | termite_mound_cathedral | - |
| termite_mutation_tower | termites |  | mutation | mutation_tower | 1 | 2-4 | 45/135 | 63 | termite_nursery | termite_worker > termite_earthworm; termite_nasute > termite_bombardier |
| termite_nuptial_spire | termites |  | utility | flyer_special | 1 | 2-4 | 0/155 | 45 | termite_mound_cathedral | hero_termite_queen; hero_mound_architect; hero_bloodworm_matriarch; hero_dung_beetle_forager; termite_worker > termite_alate |
| termite_nursery | termites |  | mutation | trap_layer | 1 | 2-4 | 15/120 | 56 | termite_mound_cathedral | termite_worker > termite_bloodworm; termite_worker > termite_spine_caterpillar; termite_bloodworm + termite_worker > termite_maggot |
| termite_soldier_gallery | termites |  | mutation | melee_tank | 1 | 2-4 | 0/130 | 56 | termite_mound_cathedral | termite_worker > termite_soldier; termite_worker > termite_mud_mason |
| termite_spine_tower | termites |  | defense | defense | 1 | 2-4 | 25/120 | 49 | termite_soldier_gallery | - |
| wasp_guard_comb | wasps |  | mutation | melee_tank | 1 | 2-6 | 0/155 | 28 | wasp_paper_nest | wasp_worker > wasp_paper_guard |
| wasp_mutation_tower | wasps |  | mutation | mutation_tower | 1 | 2-6 | 50/165 | 31 | wasp_raider_comb | wasp_yellowjacket > wasp_martyr; wasp_larva > wasp_pupa_spider_hunter |
| wasp_nectar_cache | wasps |  | economy | feeder | 1 | 2-6 | 0/130 | 21 | wasp_paper_nest | - |
| wasp_paper_cell | wasps |  | supply | house | 1 | 2-6 | 0/115 | 18 | wasp_paper_nest | wasp_worker > wasp_comb_nurse |
| wasp_paper_nest | wasps |  | base | base | 1 | 3-8 | 0/390 | 66 | - | wasp_worker |
| wasp_paper_wall | wasps |  | defense | defense | 1 | 1-6 | 0/50 | 8 | wasp_paper_nest | - |
| wasp_raider_comb | wasps |  | mutation | skirmisher | 1 | 2-6 | 0/155 | 28 | wasp_paper_nest | wasp_worker > wasp_yellowjacket |
| wasp_royal_comb | wasps |  | utility | flyer_special | 1 | 2-6 | 0/185 | 35 | wasp_paper_nest | hero_wasp_queen; hero_hornet_warlord; hero_stag_beetle_king; hero_firefly_sage; hero_dragonfly_skyhunter; hero_ladybug_warden; hero_earwig_duelist; hero_dung_beetle_forager; wasp_worker > wasp_larva |
| wasp_sting_gallery | wasps |  | mutation | ranged | 1 | 2-6 | 0/160 | 29 | wasp_paper_nest | wasp_worker > wasp_sting_lancer |
| wasp_sting_turret | wasps |  | defense | defense | 1 | 2-6 | 30/145 | 24 | wasp_guard_comb | - |
| centipede_deep_hollow | centipedes |  | base | base | 2 | 2-5 | 150/200 | 60 | centipede_hollow | centipede_grub |
| centipede_mortar_warren | centipedes |  | mutation | defense | 2 | 1-3 | 70/195 | 47 | centipede_upgrade_spire, centipede_venom_cistern | centipede_venom_spitter > centipede_spore_mortar |
| centipede_slime_grotto | centipedes |  | mutation | trap_layer | 2 | 1-3 | 50/200 | 49 | centipede_upgrade_spire | centipede_grub > centipede_velvet_worm |
| centipede_symbiont_bath | centipedes |  | utility | healer | 2 | 1-3 | 25/145 | 34 | centipede_house | centipede_grub > centipede_lacewing |
| centipede_upgrade_spire | centipedes |  | upgrade | upgrade_tower | 2 | 1-3 | 50/145 | 38 | centipede_molting_pit | - |
| parasite_bile_cyst | parasites |  | mutation | siege | 2 | 2-3 | 75/200 | 48 | parasite_gland_spire, parasite_tick_nursery | parasite_seed_tick > parasite_bloated_tick |
| parasite_gland_spire | parasites |  | upgrade | upgrade_tower | 2 | 3-3 | 50/150 | 45 | parasite_louse_warren | - |
| parasite_host_colony | parasites |  | base | base | 2 | 3-6 | 150/200 | 60 | parasite_host_mound | parasite_louse |
| parasite_leech_bog | parasites |  | mutation | trap_layer | 2 | 2-3 | 50/210 | 45 | parasite_gland_spire | parasite_louse > parasite_bile_leech |
| parasite_transfusion_sac | parasites |  | utility | healer | 2 | 2-3 | 25/150 | 40 | parasite_egg_clutch | parasite_dart_flea > parasite_plague_doctor |
| termite_acid_cannon_mound | termites |  | mutation | siege | 2 | 2-4 | 65/180 | 77 | termite_upgrade_spire, termite_acid_vault | termite_worker + termite_nasute > termite_acid_sprayer |
| termite_cathedral_nave | termites |  | base | base | 2 | 2-4 | 150/200 | 60 | termite_mound_cathedral | termite_worker |
| termite_cocoon_chamber | termites |  | mutation | skirmisher | 2 | 2-4 | 50/170 | 77 | termite_upgrade_spire, termite_nursery | termite_bloodworm > termite_pupa_wasp; termite_spine_caterpillar > termite_chrysalis; termite_maggot > termite_pupa_beetle |
| termite_upgrade_spire | termites |  | upgrade | upgrade_tower | 2 | 2-4 | 45/135 | 63 | termite_soldier_gallery | - |
| termite_ventilation_shaft | termites |  | utility | healer | 2 | 2-4 | 20/135 | 30 | termite_mound_cathedral | - |
| wasp_hornet_loft | wasps |  | mutation | skirmisher | 2 | 2-6 | 50/195 | 40 | wasp_paper_spire | wasp_larva > wasp_pupa_hornet |
| wasp_mud_kiln | wasps |  | mutation | siege | 2 | 2-6 | 75/205 | 38 | wasp_paper_spire, wasp_sting_gallery | wasp_worker > wasp_mud_dauber; wasp_worker > wasp_potter |
| wasp_nectar_hall | wasps |  | utility | healer | 2 | 2-6 | 25/155 | 28 | wasp_paper_cell | wasp_worker > wasp_nectar_tender |
| wasp_paper_palace | wasps |  | base | base | 2 | 3-8 | 150/200 | 60 | wasp_paper_nest | wasp_worker |
| wasp_paper_spire | wasps |  | upgrade | upgrade_tower | 2 | 2-6 | 50/165 | 31 | wasp_guard_comb | - |
| centipede_deep_nest | centipedes |  | mutation | capital | 3 | 1-3 | 95/320 | 68 | centipede_millipede_den | centipede_grub > centipede_leviathan |
| parasite_engorgement_sac | parasites |  | mutation | capital | 3 | 3-3 | 100/330 | 80 | parasite_molting_cyst, parasite_tick_nursery | parasite_armoured_tick + parasite_louse > parasite_behemoth_tick |
| termite_cathedral_crown | termites |  | base | base | 3 | 2-4 | 85/170 | 100 | termite_cocoon_chamber | termite_worker |
| termite_royal_cell | termites |  | mutation | capital | 3 | 2-4 | 85/290 | 112 | termite_cocoon_chamber | termite_soldier + termite_worker > termite_queens_guard |
| wasp_hornet_throne | wasps |  | mutation | capital | 3 | 2-6 | 105/350 | 56 | wasp_royal_comb, wasp_paper_spire | wasp_hornet > wasp_giant_hornet |
<!-- catalog:end -->

## Roster per race

| race | core (6) | soldier (5-7) | defense / utility (2-3) | total (14-18) |
|---|---|---|---|---|
| ants (base) | 7 | 6 | 4 | 17 |
| red_ants | 7 | 6 | 4 | 17 |
| yellow_ants | 7 | 6 | 4 | 17 |
| spiders (base) | 7 | 6 | 5 | 18 |

## Soldier buildings: what each makes

| race | building | fighter class | makes |
|---|---|---|---|
| ants | Chitin Forge (`ant_chitin_forge`) | melee_tank | Soldier Ant, Burster, Bullet Ant |
| ants | Caste Chamber (`ant_caste_chamber`) | skirmisher | Major Ant, Jelly Carrier |
| ants | Venom Nest (`ant_venom_nest`) | ranged | Spitter |
| ants | Sapper Pit (`ant_siege_workshop`) | siege | Catapult Beetle |
| ants | Royal Altar (`ant_royal_altar`) | flyer_special | Queen Ant, Carpenter Warlord, Wood Ant Chemist, Dung Beetle Forager, Alate, Herald |
| ants | Beetle Pen (`ant_beetle_pen`) | capital | Rhino Beetle, Bombardier Beetle |
| spiders | Ambush Burrow (`spider_ambush_burrow`) | skirmisher | Trapdoor Spider, Wolf Spider |
| spiders | Venom Den (`spider_venom_den`) | ranged | Widow, Balloon Bomber |
| spiders | Siege Loom (`spider_siege_loom`) | siege | Silk Slinger |
| spiders | Silk Loom (`spider_silk_loom`) | trap_layer | Silk Weaver, Needle Spinner |
| spiders | Matriarch Shrine (`spider_shrine`) | flyer_special | Matriarch Spider, Praying Mantis Assassin, Mole Cricket Digger, Dung Beetle Forager, Orb Weaver |
| spiders | Brood Throne (`spider_brood_throne`) | capital | Giant Tarantula |
