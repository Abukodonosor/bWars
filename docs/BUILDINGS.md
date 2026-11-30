# Buildings: design catalog

The source of truth for what every building is for and how it should look. Agent G models from this
document. `data/buildings/` holds the numbers; the files in [buildings/](buildings/) hold the rest, and
`tools/tests/test_buildings_doc.py` fails if they drift from the data.

**Rules**
- **Ids are role-based and stable.** Once an id is listed here, it never changes. Rename the display
  `name` instead. Base content starts with the faction (`ant_`, `spider_`), species content with the
  species (`red_`, `yellow_`).
- **Every building has one unique purpose.** No two buildings in a faction's roster share a role and a
  look. The same role in two factions (each has a `*_house`) must look completely different, in that
  faction's material language.
- **`role` in data** is one of `base`, `supply`, `economy`, `mutation`, `upgrade`, `defense`, `utility`.
  See the schema for what each means.
- **Roster per race (user rule): 12-18 buildings, ants and spiders 15-18.** About six core (base,
  house, feeder, mutation tower, upgrade tower, healer), 5-7 mutation / soldier buildings that each make a
  different fighter class (one of them siege), and 2-3 defense or utility buildings (at least 2 defense).
  `slot` in data says which; the catalog counts them per race. Today: ants 16 (+3 species), spiders 17, termites 17, centipedes 17, wasps 15, each with its own
  rule and composition ([building_identity.md](building_identity.md)); full tech costs about 3100 for every race.
- **Two key towers:** the upgrade tower (`*_upgrade_spire`, research in levels) and the mutation tower
  (`*_mutation_tower`, mutations unlocked by its tier). See [buildings/towers.md](buildings/towers.md).
- **Workers** are `build.workers_required`-`build.workers_max` (docs/CONSTRUCTION.md). **Time** is in
  seconds with the required crew. **Cost** is food/minerals.

## Where things are

- [buildings/catalog.md](buildings/catalog.md): every building's numbers (faction, role, tier, workers,
  cost, time, requires, produces / mutates), generated from data by `python3 tools/gen_buildings_catalog.py`.
- [buildings/towers.md](buildings/towers.md): upgrade and mutation towers, tiers, soldier inputs.
- Client hooks per id: model (`client/scripts/models/model_registry.gd`, else a spec row in
  `models/buildings/procedural_specs.gd`, shape by role), icon (`python3 tools/icons/generate.py`, role
  glyph fallback), build hotkey (`client/scripts/ui/hotkeys.gd`, unique per race).
- Per race (rule, drawback, purpose): [ants](buildings/ants.md), [spiders](buildings/spiders.md),
  [termites](buildings/termites.md), [centipedes](buildings/centipedes.md), [wasps](buildings/wasps.md), [parasites](buildings/parasites.md),
  [bees](buildings/bees.md), [neutral](buildings/neutral.md). One-line looks: [buildings/looks.md](buildings/looks.md).
- Race rules and what each race replaces: [building_identity.md](building_identity.md). Race models:
  `models/buildings/race_shapes_<race>.gd`; race icons: `tools/icons/glyphs_race_buildings.py`.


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
- **Bees: wax, paper, honey.** Hexagonal wax comb and grey chewed-paper shells, hanging or stacked in
  layers; team colour on the paper bands. Base glow is **honey gold `#ffc23a`**.

## Uniqueness check (per faction roster)

Pre-identity table for ants, spiders and bees; current names and looks are in
[buildings/looks.md](buildings/looks.md).

| role | Ants | Spiders | Bees |
|---|---|---|---|
| base | Hive (tiered dome) | Nest (anchored funnel) | Hive (hanging comb) |
| supply | Fungus Garden (flat mushroom farm) | Cocoon Larder (hanging cocoons) | Honeycomb House (open cells) |
| economy | Feeder (nectar trough mound) | Feeder (prey sheet web) | Nectar Feeder (wax cup) |
| mutation | Forge (plated vent), Venom/Ember Nest (spout / kiln), Caste Chamber (colonnade dome), Tunnel Network (Yellow, arch hub), Beetle Pen (horn corral), Mutation Tower (ringed brood tower), Siege Workshop (sling horseshoe) | Silk Loom (harp frame), Ambush Burrow (trapdoor pit), Venom Den (sac den), Brood Throne (rock throne), Mutation Tower (cocoon tripod), Siege Loom (A-frame sling) | Wax Forge (wax kiln), Stinger Barracks (paper nest), Royal Jelly Lab (jelly vats) |
| upgrade | Evolution Spire (earthen ringed spire) | Evolution Spire (silk-wrapped needle) | Upgrade Spire (twisted comb) |
| defense | Spitter Mound (crenellated spout tower), Skyguard Tower (thin thorn spire) | Web Trap (flat ground web), Web Spire (anti-air spike) | Watch Tower (comb pillar) |
| utility | Royal Altar (wax terrace), Tunnel Entrance (dirt hole), Tunnel Mouth (Yellow, wax shaft), Healing Den (mossy sunken burrow) | Shrine (standing stones), Silk Tunnel (silk dome hole), Healing Cocoon (single hanging cocoon) | Royal Cell (upright royal cell) |

Each mutation building turns a different unit into a different role (frontline, ranged, elite, raider,
capital), so even within the `mutation` role no two buildings share a purpose.

## Main base tiers (T1, T2)

Every race has one in-place base upgrade (workers build the next level over the base; it cannot train meanwhile;
cancel refunds and reverts): +10 supply, more HP and armor, bigger sight, a defensive spit, and it unlocks tier 2.
Buildings with `requires_base_tier` 2 (every tier 2+ building and the mutation tower) and mutations into tier 2+
units wait for it; the second hero and Ascension too. Termites: Mound Cathedral is T1, Cathedral Nave is T2, Crown
Cathedral is a T2+ level (more supply and HP, nothing more to unlock). T2 costs 150 food / 200 minerals and 60 s for
every race. The top bar shows T1 / T2 beside the supply.

| race | T1 base | T2 base | needs T2 |
|---|---|---|---|
| ants | Queen's Mound | Queen's Great Mound | Acid Flak Mound, Beetle Pen, Brood Spire, Caste Chamber, Nurse Gallery, Resin Spire, Sapper Pit, Tunnel Mouth, Tunnel Network |
| spiders | Web Citadel | High Web Citadel | Brood Throne, Healing Cocoon, Siege Loom, Silk Crucible, Silk Obelisk, Silk Zipline, Venom Den |
| termites | Mound Cathedral | Cathedral Nave | Acid Cannon Mound, Cocoon Chamber, Metamorph Kiln, Royal Cell, Saliva Spire, Ventilation Shaft |
| centipedes | Hollow | Deep Hollow | Lantern Shaft, Leviathan Deep, Molt Tower, Mortar Warren, Slime Grotto, Symbiont Bath |
| wasps | Paper Nest | Paper Palace | Hornet Loft, Hornet Throne, Metamorph Comb, Mud Kiln, Nectar Hall, Paper Spire |
| parasites | Host Mound | Swollen Host Mound | Bile Cyst, Engorgement Sac, Gland Spire, Leech Bog, Molting Cyst, Transfusion Sac |

<!-- building_guide:begin (python3 tools/building_guide.py) -->

## What each building is for

Generated from data; the same sentence is the build tooltip and the selection panel's line.
Do not edit by hand: change data (or a building's `purpose`) and run the tool.

### Ants

| Building | Id | Tag | What it does | Cost |
|---|---|---|---|---|
| Acid Flak Mound | `ant_skyguard_tower` | DEF | Attacks enemies in range. | 40 food, 155 minerals |
| Aphid Pasture | `ant_feeder` | ECO | Takes in food and minerals, makes 30 food per minute. | 115 minerals |
| Beetle Pen | `ant_beetle_pen` | MUT | Mutates Worker Ant into Bombardier Beetle or Rhino Beetle. | 95 food, 305 minerals |
| Brood Spire | `ant_mutation_tower` | MUT | Mutates Thorn Archer into Thorn Marksman or Thorn Volleyer and Worker Ant into Resin Layer or Thorn Archer, researches Brood Spire Tiers. | 50 food, 155 minerals |
| Caste Chamber | `ant_caste_chamber` | MUT | Mutates Soldier Ant into Major Ant and Worker Ant into Jelly Carrier; unlocks Beetle Pen. | 50 food, 210 minerals |
| Chitin Forge | `ant_chitin_forge` | MUT | Mutates Soldier Ant into Bullet Ant and Worker Ant into Burster or Soldier Ant; unlocks Brood Spire, Spitter Mound and Resin Spire. | 135 minerals |
| Ember Nest | `red_ember_nest` | MUT | Mutates Worker Ant into Fire Spitter. | 155 minerals |
| Fungus Garden | `ant_house` | SUPL | Mutates Worker Ant into Nurse Ant, +8 supply; unlocks Nurse Gallery. | 95 minerals |
| Nurse Gallery | `ant_healing_den` | UTL | Meant to shelter and heal wounded units (not in the game yet). | 25 food, 135 minerals |
| Queen's Great Mound | `ant_great_mound` | BASE | Summons and revives heroes, trains Worker Ant, +20 supply, takes in food and minerals, attacks enemies in range. | 150 food, 200 minerals |
| Queen's Mound | `ant_hive` | BASE | Summons and revives heroes, trains Worker Ant, +10 supply, takes in food and minerals; unlocks Chitin Forge, Aphid Pasture, Fungus Garden and 4 more. | 335 minerals |
| Resin Spire | `ant_upgrade_spire` | UPG | Researches Potent Acid Glands, Hardened Carapace, Sharpened Mandibles and 2 more; unlocks Caste Chamber, Sapper Pit, Acid Flak Mound and 1 more. | 50 food, 145 minerals |
| Royal Altar | `ant_royal_altar` | HERO | Summons and revives heroes, mutates Worker Ant into Alate or Herald, researches Ascension, Hero Aura, Hero Mastery and 3 more. | 170 minerals |
| Sapper Pit | `ant_siege_workshop` | MUT | Mutates Worker Ant into Catapult Beetle. | 70 food, 190 minerals |
| Satellite Hill | `ant_satellite_hill` | ECO | +4 supply, takes in food and minerals, moves ground units through linked tunnels. | 160 minerals |
| Spitter Mound | `ant_spitter_mound` | DEF | Attacks enemies in range. | 40 food, 145 minerals |
| Tunnel Entrance | `ant_tunnel_entrance` | UTL | Moves ground units through linked tunnels; unlocks Satellite Hill. | 95 minerals |
| Tunnel Mouth | `yellow_tunnel_mouth` | UTL | Moves ground units through linked tunnels. | 70 minerals |
| Tunnel Network | `yellow_tunnel_network` | MUT | Mutates Worker Ant into Jelly Carrier or Runner Ant, moves ground units through linked tunnels; unlocks Tunnel Mouth. | 50 food, 190 minerals |
| Venom Nest | `ant_venom_nest` | MUT | Mutates Worker Ant into Spitter. | 155 minerals |

### Bees

| Building | Id | Tag | What it does | Cost |
|---|---|---|---|---|
| Hive | `bee_hive` | BASE | Trains Worker Bee, +10 supply, takes in food and minerals; unlocks Honeycomb House, Nectar Feeder, Royal Cell and 2 more. | 350 minerals |
| Honeycomb House | `bee_honeycomb` | SUPL | Mutates Worker Bee into Royal Jelly Nurse, +8 supply. | 100 minerals |
| Nectar Feeder | `bee_nectar_feeder` | ECO | Takes in food and minerals, makes 30 food per minute. | 120 minerals |
| Royal Cell | `bee_royal_cell` | HERO | Summons and revives heroes. | 180 minerals |
| Royal Jelly Lab | `bee_royal_jelly_lab` | MUT | Mutates Wasp Raider into Hornet and Worker Bee into Banner Drone or Bumblebee or Honey Bomber. | 100 food, 300 minerals |
| Stinger Barracks | `bee_stinger_barracks` | MUT | Mutates Worker Bee into Sting Bomber or Wasp Raider. | 150 minerals |
| Upgrade Spire | `bee_upgrade_spire` | UPG | Mutates Worker Bee into Honey Dripper or Pollen Drifter; unlocks Royal Jelly Lab. | 50 food, 150 minerals |
| Watch Tower | `bee_watch_tower` | DEF | Attacks enemies in range. | 40 food, 140 minerals |
| Wax Forge | `bee_wax_forge` | MUT | Mutates Worker Bee into Guard Bee or Stinger Archer; unlocks Upgrade Spire and Watch Tower. | 140 minerals |

### Centipedes

| Building | Id | Tag | What it does | Cost |
|---|---|---|---|---|
| Ancestor Coil | `centipede_altar` | HERO | Summons and revives heroes, researches Ascension, Hero Aura, Hero Mastery and 3 more. | 175 minerals |
| Burrow Hatch | `centipede_burrow_hatch` | UTL | Moves ground units through linked tunnels. | 65 minerals |
| Carrion Pit | `centipede_feeder` | ECO | Takes in food and minerals, makes 20 food per minute. | 115 minerals |
| Chitin Palisade | `centipede_chitin_palisade` | DEF | Attacks enemies in range, blocks enemy paths. | 60 minerals |
| Deep Hollow | `centipede_deep_hollow` | BASE | Summons and revives heroes, trains Symbiote Grub, +20 supply, takes in food and minerals, attacks enemies in range. | 150 food, 200 minerals |
| Glowworm Spring | `centipede_glow_spring` | UTL | Meant to shelter and heal wounded units (not in the game yet). | 20 food, 105 minerals |
| Hollow | `centipede_hollow` | BASE | Summons and revives heroes, trains Symbiote Grub, +10 supply, takes in food and minerals; unlocks Ancestor Coil, Burrow Hatch, Chitin Palisade and 5 more. | 345 minerals |
| Lantern Shaft | `centipede_upgrade_spire` | UPG | Researches Chitin Rings, Forcipules, Many Legs and 2 more; unlocks Mortar Warren and Slime Grotto. | 50 food, 145 minerals |
| Leviathan Deep | `centipede_deep_nest` | MUT | Mutates Symbiote Grub into Leviathan. | 95 food, 320 minerals |
| Millipede Den | `centipede_millipede_den` | MUT | Mutates Symbiote Grub into Armored Millipede or Bloat Millipede; unlocks Leviathan Deep. | 155 minerals |
| Molt Tower | `centipede_mutation_tower` | MUT | Mutates Symbiote Grub into Brood Carrier and Giant Redhead into Stone Centipede, researches Mutation Tower Tiers. | 50 food, 155 minerals |
| Molting Pit | `centipede_molting_pit` | MUT | Mutates Symbiote Grub into Kite Centipede or Giant Redhead or House Centipede; unlocks Glowworm Spring, Molt Tower, Spore Pod and 1 more. | 135 minerals |
| Mortar Warren | `centipede_mortar_warren` | MUT | Mutates Venom Spitter into Rot Mortar, attacks enemies in range. | 70 food, 195 minerals |
| Slime Grotto | `centipede_slime_grotto` | MUT | Mutates Symbiote Grub into Velvet Worm. | 50 food, 200 minerals |
| Spore Pod | `centipede_spore_pod` | DEF | Attacks enemies in range. | 40 food, 135 minerals |
| Symbiont Bath | `centipede_symbiont_bath` | UTL | Mutates Symbiote Grub into Lacewing. | 25 food, 145 minerals |
| Symbiont Garden | `centipede_house` | SUPL | Mutates Symbiote Grub into Symbiote Medic, +9 supply, makes 10 food per minute; unlocks Symbiont Bath. | 105 minerals |
| Venom Cistern | `centipede_venom_cistern` | MUT | Mutates Symbiote Grub into Venom Spitter; unlocks Mortar Warren. | 150 minerals |

### Neutral

| Building | Id | Tag | What it does | Cost |
|---|---|---|---|---|
| Bat Roost | `neutral_bat_roost` | UTL | Sends raids at nearby bases until destroyed. | free |
| Beetle Mercenary Den | `neutral_beetle_merc_den` | UTL | Hires out neutral fighters for food and minerals. | free |
| Bird Feeder | `neutral_bird_feeder` | UTL | Sends raids at nearby bases until destroyed. | free |
| Boulder | `neutral_boulder` | UTL | Blocks the way until destroyed. | free |
| Burrow Entrance | `neutral_burrow_entrance` | UTL | Moves ground units through linked tunnels. | free |
| Dense Bramble | `neutral_bramble` | UTL | Blocks the way until destroyed. | free |
| Fallen Log | `neutral_fallen_log` | UTL | Blocks the way until destroyed. | free |
| Giant Web | `neutral_giant_web` | UTL | Blocks the way until destroyed. | free |
| Glowing Crystal Cache | `neutral_crystal_cache` | UTL | Pays a bounty when broken. | free |
| Honey Pot Cache | `neutral_honey_pot` | UTL | Pays a bounty when broken. | free |
| Hornet Hive | `neutral_hornet_hive` | UTL | Sends raids at nearby bases until destroyed. | free |
| Mole Hill | `neutral_mole_hill` | UTL | Sends raids at nearby bases until destroyed. | free |
| Parasite Gall | `neutral_parasite_gall` | UTL | Sends raids at nearby bases until destroyed. | free |
| Rogue Ant Mound | `neutral_ant_mound` | UTL | Sends raids at nearby bases until destroyed. | free |
| Rotting Log Tavern | `neutral_tavern` | HERO | Summons and revives heroes. | free |
| Spider Egg Sacs | `neutral_spider_egg_sacs` | UTL | Sends raids at nearby bases until destroyed. | free |
| Spore Mound | `neutral_spore_mound` | UTL | Sends raids at nearby bases until destroyed. | free |
| Termite Mound | `neutral_termite_mound` | UTL | Sends raids at nearby bases until destroyed. | free |
| Thorn Wall | `neutral_thorn_wall` | UTL | Blocks the way until destroyed. | free |
| Wasp Mercenary Nest | `neutral_wasp_merc_nest` | UTL | Hires out neutral fighters for food and minerals. | free |
| Wasp Nest | `neutral_wasp_nest` | UTL | Sends raids at nearby bases until destroyed. | free |
| Wild Aphid Farm | `neutral_aphid_farm` | UTL | Spawns aphids and pays a lot of food when broken. | free |
| Worm Castings | `neutral_worm_castings` | UTL | Sends raids at nearby bases until destroyed. | free |

### Parasites

| Building | Id | Tag | What it does | Cost |
|---|---|---|---|---|
| Bile Cyst | `parasite_bile_cyst` | MUT | Mutates Seed Tick into Bloated Tick. | 75 food, 200 minerals |
| Blood Pool | `parasite_blood_pool` | ECO | Takes in food and minerals, makes 20 food per minute. | 120 minerals |
| Egg Clutch | `parasite_egg_clutch` | SUPL | Mutates Lice Worker into Transfuser, +9 supply, makes 10 food per minute; unlocks Transfusion Sac. | 100 minerals |
| Engorgement Sac | `parasite_engorgement_sac` | MUT | Mutates 2 Armoured Tick + Lice Worker into Behemoth Engorged Tick. | 100 food, 330 minerals |
| Flea Pit | `parasite_flea_pit` | MUT | Mutates Lice Worker into Dart Flea. | 150 minerals |
| Gland Spire | `parasite_gland_spire` | UPG | Researches Blood Glands, Hard Chitin, Spring Legs and 2 more; unlocks Bile Cyst and Leech Bog. | 50 food, 150 minerals |
| Host Mound | `parasite_host_mound` | BASE | Summons and revives heroes, trains Lice Worker, +10 supply, takes in food and minerals; unlocks Blood Pool, Egg Clutch, Flea Pit and 4 more. | 360 minerals |
| Leech Bog | `parasite_leech_bog` | MUT | Mutates Lice Worker into Bile Leech. | 50 food, 210 minerals |
| Louse Warren | `parasite_louse_warren` | MUT | Mutates Lice Worker into Biting Louse; unlocks Gland Spire and Saliva Spitter. | 130 minerals |
| Molting Cyst | `parasite_molting_cyst` | MUT | Mutates Biting Louse into Bed Bug Stalker and Seed Tick into Tick Nymph, researches Molting Cyst Tiers; unlocks Engorgement Sac. | 50 food, 160 minerals |
| Mosquito Mire | `parasite_mosquito_mire` | HERO | Summons and revives heroes, mutates Lice Worker into Giant Mosquito, researches Ascension, Hero Aura, Hero Mastery and 3 more. | 180 minerals |
| Saliva Spitter | `parasite_saliva_spitter` | DEF | Attacks enemies in range. | 40 food, 140 minerals |
| Swollen Host Mound | `parasite_host_colony` | BASE | Summons and revives heroes, trains Lice Worker, +20 supply, takes in food and minerals, attacks enemies in range. | 150 food, 200 minerals |
| Tick Nursery | `parasite_tick_nursery` | MUT | Mutates Lice Worker into Seed Tick and Seed Tick into Burst Tick; unlocks Bile Cyst, Engorgement Sac and Molting Cyst. | 160 minerals |
| Tissue Wall | `parasite_tissue_wall` | DEF | Attacks enemies in range, blocks enemy paths. | 55 minerals |
| Transfusion Sac | `parasite_transfusion_sac` | UTL | Mutates Dart Flea into Plague Doctor Flea. | 25 food, 150 minerals |

### Spiders

| Building | Id | Tag | What it does | Cost |
|---|---|---|---|---|
| Ambush Burrow | `spider_ambush_burrow` | MUT | Mutates Spiderling into Trapdoor Spider or Wolf Spider; unlocks Web Trap. | 155 minerals |
| Brood Throne | `spider_brood_throne` | MUT | Mutates Spiderling into Giant Tarantula. | 95 food, 320 minerals |
| Egg Sac Cluster | `spider_house` | SUPL | Mutates Spiderling into Silk Healer, +10 supply; unlocks Healing Cocoon. | 125 minerals |
| Healing Cocoon | `spider_healing_cocoon` | UTL | Meant to shelter and heal wounded units (not in the game yet). | 25 food, 145 minerals |
| High Web Citadel | `spider_high_citadel` | BASE | Summons and revives heroes, trains Spiderling, +20 supply, takes in food and minerals, attacks enemies in range. | 150 food, 200 minerals |
| Matriarch Shrine | `spider_shrine` | HERO | Summons and revives heroes, mutates Spiderling into Orb Weaver, researches Ascension, Hero Aura, Hero Mastery and 3 more. | 175 minerals |
| Siege Loom | `spider_siege_loom` | MUT | Mutates Spiderling into Silk Slinger. | 70 food, 200 minerals |
| Silk Crucible | `spider_mutation_tower` | MUT | Mutates Needle Spinner into Needle Storm, Spiderling into Cocoon Tender, Silk Weaver into Snare Weaver and 1 more, researches Silk Crucible Tiers. | 50 food, 155 minerals |
| Silk Loom | `spider_silk_loom` | MUT | Mutates Spiderling into Ballooning Spider or Needle Spinner or Silk Weaver; unlocks Silk Crucible, Silk Zipline, Snare Line and 2 more. | 145 minerals |
| Silk Obelisk | `spider_upgrade_spire` | UPG | Researches Obsidian Chitin, Hooked Fangs, Ritual Silk and 2 more; unlocks Siege Loom and Venom Den. | 50 food, 145 minerals |
| Silk Zipline | `spider_silk_tunnel` | UTL | Moves ground units through linked tunnels. | 105 minerals |
| Snare Line | `spider_snare_line` | DEF | Attacks enemies in range, blocks enemy paths. | 55 minerals |
| Venom Den | `spider_venom_den` | MUT | Mutates Spiderling into Balloon Bomber or Widow; unlocks Brood Throne. | 50 food, 220 minerals |
| Web Citadel | `spider_nest` | BASE | Summons and revives heroes, trains Spiderling, +10 supply, takes in food and minerals; unlocks Ambush Burrow, Egg Sac Cluster, Matriarch Shrine and 3 more. | 365 minerals |
| Web Hub | `spider_web_hub` | UTL | Extends the web that other spider buildings must be built next to. | 65 minerals |
| Web Larder | `spider_web_larder` | ECO | Makes 45 food per minute. | 115 minerals |
| Web Spire | `spider_web_spire` | DEF | Attacks enemies in range. | 40 food, 145 minerals |
| Web Trap | `spider_web_trap` | DEF | Attacks enemies in range. | 85 minerals |

### Termites

| Building | Id | Tag | What it does | Cost |
|---|---|---|---|---|
| Acid Cannon Mound | `termite_acid_cannon_mound` | MUT | Mutates Termite Worker + Nasute into Acid Sprayer. | 65 food, 180 minerals |
| Acid Vault | `termite_acid_vault` | MUT | Mutates Termite Worker into Nasute; unlocks Acid Cannon Mound. | 135 minerals |
| Cathedral Nave | `termite_cathedral_nave` | BASE | Summons and revives heroes, trains Termite Worker, +20 supply, takes in food and minerals, attacks enemies in range. | 150 food, 200 minerals |
| Clay Chamber | `termite_clay_chamber` | SUPL | Mutates Termite Worker into Saliva Nurse, +8 supply, takes in food and minerals. | 100 minerals |
| Cocoon Chamber | `termite_cocoon_chamber` | MUT | Mutates Bloodworm into Wasp Pupa, Flesh Maggot into Beetle Pupa and Spine Caterpillar into Moth Chrysalis; unlocks Crown Cathedral and Royal Cell. | 50 food, 170 minerals |
| Crown Cathedral | `termite_cathedral_crown` | BASE | Summons and revives heroes, trains Termite Worker, +28 supply, takes in food and minerals. | 85 food, 170 minerals |
| Fungus Farm | `termite_fungus_farm` | ECO | Takes in food and minerals, makes 30 food per minute. | 110 minerals |
| Metamorph Kiln | `termite_mutation_tower` | MUT | Mutates Nasute into Bombardier Termite and Termite Worker into Burrow Worm, researches Metamorph Kiln Tiers. | 45 food, 135 minerals |
| Mound Cathedral | `termite_mound_cathedral` | BASE | Summons and revives heroes, trains Termite Worker, +10 supply, takes in food and minerals; unlocks Clay Chamber, Fungus Farm, Mud Wall and 4 more. | 340 minerals |
| Mud Wall | `termite_mud_wall` | DEF | Attacks enemies in range, blocks enemy paths. | 50 minerals |
| Nuptial Spire | `termite_nuptial_spire` | HERO | Summons and revives heroes, mutates Termite Worker into Alate, researches Ascension, Hero Aura, Hero Mastery and 3 more. | 155 minerals |
| Nursery | `termite_nursery` | MUT | Mutates Bloodworm + Termite Worker into Flesh Maggot and Termite Worker into Bloodworm or Spine Caterpillar; unlocks Cocoon Chamber and Metamorph Kiln. | 15 food, 120 minerals |
| Royal Cell | `termite_royal_cell` | MUT | Mutates 2 Soldier Termite + Termite Worker into Queen's Guard. | 85 food, 290 minerals |
| Saliva Spire | `termite_upgrade_spire` | UPG | Researches Acid Glands, Blood Hunger, Clay Carapace and 2 more; unlocks Acid Cannon Mound and Cocoon Chamber. | 45 food, 135 minerals |
| Soldier Gallery | `termite_soldier_gallery` | MUT | Mutates Termite Worker into Mud Mason or Soldier Termite; unlocks Acid Vault, Spine Tower and Saliva Spire. | 130 minerals |
| Spine Tower | `termite_spine_tower` | DEF | Attacks enemies in range. | 25 food, 120 minerals |
| Ventilation Shaft | `termite_ventilation_shaft` | UTL | Meant to shelter and heal wounded units (not in the game yet). | 20 food, 135 minerals |

### Wasps

| Building | Id | Tag | What it does | Cost |
|---|---|---|---|---|
| Guard Comb | `wasp_guard_comb` | MUT | Mutates Paper Drudge into Paper Guard; unlocks Paper Spire and Sting Turret. | 155 minerals |
| Hornet Loft | `wasp_hornet_loft` | MUT | Mutates Parasitoid Grub into Hornet Pupa. | 50 food, 195 minerals |
| Hornet Throne | `wasp_hornet_throne` | MUT | Mutates 2 Hornet into Giant Hornet. | 105 food, 350 minerals |
| Metamorph Comb | `wasp_mutation_tower` | MUT | Mutates Parasitoid Grub into Hunter Pupa and Yellowjacket into Sting Martyr, researches Metamorph Comb Tiers. | 50 food, 165 minerals |
| Mud Kiln | `wasp_mud_kiln` | MUT | Mutates Paper Drudge into Mud Dauber or Potter Wasp. | 75 food, 205 minerals |
| Nectar Cache | `wasp_nectar_cache` | ECO | Takes in food and minerals, makes 30 food per minute. | 130 minerals |
| Nectar Hall | `wasp_nectar_hall` | UTL | Mutates Paper Drudge into Nectar Tender. | 25 food, 155 minerals |
| Paper Cell | `wasp_paper_cell` | SUPL | Mutates Paper Drudge into Comb Nurse, +10 supply; unlocks Nectar Hall. | 115 minerals |
| Paper Nest | `wasp_paper_nest` | BASE | Summons and revives heroes, trains Paper Drudge, +10 supply, takes in food and minerals; unlocks Guard Comb, Nectar Cache, Paper Cell and 4 more. | 390 minerals |
| Paper Palace | `wasp_paper_palace` | BASE | Summons and revives heroes, trains Paper Drudge, +20 supply, takes in food and minerals, attacks enemies in range. | 150 food, 200 minerals |
| Paper Spire | `wasp_paper_spire` | UPG | Researches Royal Brood, Paper Armour, Barbed Stingers and 2 more; unlocks Hornet Loft, Hornet Throne and Mud Kiln. | 50 food, 165 minerals |
| Paper Wall | `wasp_paper_wall` | DEF | Attacks enemies in range, blocks enemy paths. | 50 minerals |
| Raider Comb | `wasp_raider_comb` | MUT | Mutates Paper Drudge into Yellowjacket; unlocks Metamorph Comb. | 155 minerals |
| Royal Comb | `wasp_royal_comb` | HERO | Summons and revives heroes, mutates Paper Drudge into Parasitoid Grub, researches Ascension, Hero Aura, Hero Mastery and 3 more; unlocks Hornet Throne. | 185 minerals |
| Sting Gallery | `wasp_sting_gallery` | MUT | Mutates Paper Drudge into Sting Lancer; unlocks Mud Kiln. | 160 minerals |
| Sting Turret | `wasp_sting_turret` | DEF | Attacks enemies in range. | 30 food, 145 minerals |

<!-- building_guide:end -->
