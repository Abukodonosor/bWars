# Heroes

How heroes level, grow, evolve and unlock new things. All numbers live in `data/heroes/*.json`
(schema `schema/hero.schema.json`); the sim (`sim/heroes.gd`) only runs generic rules. Abilities, casting and
events are in `docs/ABILITIES.md`.

## Roster (WC3 style: three hero choices per faction)

Every playable faction offers three heroes, each a specific named bug with its own playstyle. A player
owns at most `max_heroes` heroes (the faction's hero limit, 3) and at most one of each hero. The first hero
is summoned at the altar as soon as it stands; the second needs a finished tier 2 building and the third a
finished tier 3 building (`hero_tiers` on the faction, `[1, 2, 3]`). Heroes in training, alive, dead or being
revived all count. A mercenary hired at a tavern takes one of the same slots.

Every hero has 3 regular abilities with **4 ranks** (hero levels 1/3/5/7), an ultimate with 3 ranks
(6/8/10), an innate aura (or self passive) that ranks up with level, an **element affinity** passive at
level 1, two hybrid forms (levels 5 and 10) and a per-level unlock table. Ten skill points buy 10 of the
15 ranks, so every build leaves five ranks behind: which ones is the build.

### Colony (ants), altar `ant_royal_altar`

| hero | id | bug | primary | element / time | role |
|---|---|---|---|---|---|
| Queen Mother | `hero_queen_ant` | queen ant | STR | earth / diurnal | egg layer, brood aura, long fights |
| Carpenter Warlord | `hero_carpenter_warlord` | *Camponotus* carpenter ant | STR | metal / nocturnal | tank and siege: stun, bore charge, wall-breaker jaws |
| Wood Ant Chemist | `hero_wood_ant_chemist` | *Formica rufa* red wood ant | INT | fire / diurnal | formic acid caster: area denial, acid fog, armor shred |

### Silk Court (spiders), altar `spider_shrine`

| hero | id | bug | primary | element / time | role |
|---|---|---|---|---|---|
| Matriarch Spider | `hero_matriarch_spider` | spider matriarch | INT | water / nocturnal | web control, brood |
| Praying Mantis Assassin | `hero_mantis_assassin` | *Mantis religiosa* | AGI | metal / diurnal | **allied hero** (`"allied": true`): ambush strike, camouflage, blade flurry |
| Mole Cricket Digger | `hero_mole_cricket_digger` | *Gryllotalpa* mole cricket | STR (high AGI growth) | earth / nocturnal | burrow, undermine, earthquake |

### Termite Mound (termites), altar `termite_nuptial_spire` (docs/TERMITES.md)

| hero | id | bug | primary | element / time | role |
|---|---|---|---|---|---|
| Termite Queen | `hero_termite_queen` | physogastric termite queen | STR | earth / nocturnal | egg layer (Bloodworms, Soldier and Beetle eggs), brood aura, Nuptial Swarm of Alates |
| Mound Architect | `hero_mound_architect` | builder caste | INT | earth / nocturnal | builder and siege: Clay Mortar, Mud Bulwark, Rebuild, Mound Collapse |
| Bloodworm Matriarch | `hero_bloodworm_matriarch` | carnivorous bloodworm | AGI | water / nocturnal | larva lord: Blood Drain, Spawn Larvae, Bleeding Bite, Crimson Tide |

Forms: Swollen Queen / Cathedral Empress, Clay Colossus / Grand Architect, Leech Matriarch / Crimson Worm
Queen (`<hero>_hybrid` at 5, `<hero>_apex` at 10). Ability ids: `tq_*`, `ma_*`, `bm_*`.

The Mantis is not a spider: it is an allied hunter the Silk Court calls from its Matriarch Shrine. It
trains, levels and revives like a faction hero; the flag only drives text and the hero card ("Allied hero").

### Centipede Swarm (centipedes), altar `centipede_altar` (docs/CENTIPEDES.md)

| hero | id | bug | primary | element / time | role |
|---|---|---|---|---|---|
| Centipede Warlord | `hero_centipede_warlord` | *Scolopendra* | STR | (Agent R) | venom lunge, shed segments, regrowth, Thousand Legs |
| House Centipede Blade-dancer | `hero_house_centipede_bladedancer` | *Scutigera coleoptrata* | AGI | water / nocturnal | fastest hero: flicker strike, leg whirl, thousand cuts |

Two unique heroes plus the shared pool (below). The Symbiote Mother, Venom Lord, Millipede Bulwark and Stone
Burrower stay in data as extras (not on the altar).

### Paper Wasps (wasps), altar `wasp_royal_comb` (docs/WASPS.md)

| hero | id | bug | primary | element / time | role |
|---|---|---|---|---|---|
| Wasp Queen | `hero_wasp_queen` | *Polistes* foundress | INT | water / diurnal | Call Grubs (summons larvae), Paper Shield, Venom Spray, Hornet Swarm; Comb Aura |
| Hornet Warlord | `hero_hornet_warlord` | *Vespa* hornet | AGI | (bees data) | flying skirmisher; moved here from the parked bees |

Forms: Comb Matriarch / Paper Empress (`wq_*` abilities), the Warlord keeps its own.

### Shared hero pool (`hero_pool: "shared"`, `faction: "any"`)

Five generic heroes every race may summon at its own altar: `hero_stag_beetle_king` (STR),
`hero_earwig_duelist` (STR), `hero_dragonfly_skyhunter` (AGI), `hero_firefly_sage` (INT),
`hero_ladybug_warden` (INT). They keep their tavern or camp `hire` block (a tavern still offers them as
mercenaries). How a race opts in: list the five ids after its unique heroes in the faction's `heroes` and in
its altar's `produces`; `sim/heroes.gd` needs nothing more (the altar's hero choice list is its
`produces`, the limit is `max_heroes`). `tools/validate.py` checks that a shared hero has faction `any`
and the reverse. Applied to the centipedes and the wasps.

**Retrofit plan (ants, spiders, termites; not done yet).** 1) Append the five ids to `heroes` in
`data/factions/<race>.json` and to `produces` of `ant_royal_altar`, `spider_shrine` and
`termite_nuptial_spire`. 2) Keep `max_heroes` 3: three unique heroes plus five shared ones is eight
choices for three slots; if the menu feels long, cut each race to two uniques like the new races and move
the third to the extras. 3) Add the shared ids to each race's bot plan `hero_skills` only if the bot should
pick them (it picks the first altar hero today). 4) Update the altar tooltips ("and the shared heroes").
5) Regenerate the tech maps (`tools/gen_techmap_doc.py`).

### Mercenaries (neutral tavern `neutral_tavern`)

Any faction may hire **one** mercenary per game at a neutral tavern on the map (a unit of yours must stand
within the tavern's `hire_radius`). Hiring is instant and costs more than an altar hero; the mercenary
counts toward the hero limit and tier gating, and revives at any of your altars.

| hero | id | bug | primary | element / time | role |
|---|---|---|---|---|---|
| Stag Beetle King | `hero_stag_beetle_king` | *Lucanus cervus* | STR | metal / nocturnal | bruiser: mandible throw, great cleave, titan's grip |
| Firefly Sage | `hero_firefly_sage` | *Lampyris noctiluca* | INT | fire / nocturnal | light: blinding flash, glow heals, lantern aura |
| Hornet Raider | `hero_hornet_raider` | *Vespa crabro* | AGI | metal / diurnal | flying skirmisher: venom sting, hit and run, death sting |

### Planned (later factions, no data yet)

| faction | hero | id (reserved) | sketch |
|---|---|---|---|
| Beetle Dominion | Stag Beetle King | `hero_stag_beetle_king` | the mercenary above joins the Beetle altar when the faction lands (the tavern keeps it) |
| Beetle Dominion | Rhino Beetle Breaker | `hero_rhino_beetle_breaker` | STR, earth: charge, knockback, horn toss, wall breaker |
| Beetle Dominion | Ground Beetle Alchemist | `hero_ground_beetle_alchemist` | INT, fire: bombardier spray, acid bombs, healing brew |
| Hollow Swarm | Lacewing Seraph | `hero_lacewing_seraph` | INT, water, flying healer: golden pulse, glass wings |
| Hollow Swarm | Leech Mother | `hero_leech_mother` | STR, water: drain, blood pools, strongest on water maps |

### Abilities, forms and unlocks (ids)

Columns: Q W E (4 ranks), R ultimate (3 ranks), innate aura, level 5 form + the ability it grants, level 10
form + the ability it grants, level 7 choice, level 8 command.

| hero | Q | W | E | R | aura | L5 form / grant | L10 form / grant | choice (L7; Matriarch L6) | L8 command |
|---|---|---|---|---|---|---|---|---|---|
| Queen Mother | `queen_lay_eggs` | `queen_formic_spray` | `queen_royal_jelly` | `queen_swarm_call` | `queen_colony_aura` | `hero_queen_ant_hybrid` / `queen_wing_buffet` | `hero_queen_ant_apex` / `queen_empress_roar` | `queen_regal_carapace` / `queen_pheromone_trail` | `queen_elite_egg` |
| Carpenter Warlord | `carpenter_mandible_crush` | `carpenter_bore_charge` | `carpenter_siege_jaws` | `carpenter_rampage` | `carpenter_bulwark_aura` | `hero_carpenter_warlord_hybrid` / `carpenter_wood_bore` | `hero_carpenter_warlord_apex` / `carpenter_gallery_collapse` | `carpenter_heartwood_shell` / `carpenter_sapper_drill` | `carpenter_major_egg` |
| Wood Ant Chemist | `chemist_acid_volley` | `chemist_acid_fog` | `chemist_caustic_glands` | `chemist_acid_rain` | `chemist_formic_miasma` | `hero_wood_ant_chemist_hybrid` / `chemist_neutralizing_spray` | `hero_wood_ant_chemist_apex` / `chemist_fuming_cloud` | `chemist_volatile_reserves` / `chemist_dome_mound` | `chemist_fire_spitter_egg` |
| Matriarch Spider | `matriarch_web_snare` | `matriarch_venom_fang` | `matriarch_egg_sac` | `matriarch_great_web` | `matriarch_ambush_aura` | `hero_matriarch_spider_hybrid` / `matriarch_silk_venom` | `hero_matriarch_spider_apex` / `matriarch_cocoon` | `matriarch_web_skin` / `matriarch_hunting_call` | `matriarch_widow_sac` |
| Mantis Assassin | `mantis_ambush_strike` | `mantis_camouflage` | `mantis_blade_flurry` | `mantis_guillotine` | `mantis_raptorial_reflexes` | `hero_mantis_assassin_hybrid` / `mantis_raptorial_grip` | `hero_mantis_assassin_apex` / `mantis_threat_display` | `mantis_patient_stalker` / `mantis_hunting_pair` | `mantis_predator_sense` |
| Mole Cricket Digger | `cricket_undermine` | `cricket_burrow` | `cricket_shovel_claws` | `cricket_earthquake` | `cricket_burrow_chorus` | `hero_mole_cricket_digger_hybrid` / `cricket_tunnel_rush` | `hero_mole_cricket_digger_apex` / `cricket_seismic_chirp` | `cricket_deep_hide` / `cricket_loose_soil` | `cricket_trapdoor_brood` |
| Blade-dancer | `bladedancer_flicker_strike` | `bladedancer_leg_whirl` | `bladedancer_shed_leg` | `bladedancer_thousand_cuts` | `bladedancer_many_legs` | `hero_house_centipede_bladedancer_hybrid` / `bladedancer_venom_edge` | `hero_house_centipede_bladedancer_apex` / `bladedancer_tempest` | `bladedancer_quickened` / `bladedancer_hunting_feint` | `bladedancer_skitter` |
| Symbiote Mother | `symbiote_life_transfer` | `symbiote_spore_bloom` | `symbiote_parasite_leech` | `symbiote_mothers_embrace` | `symbiote_symbiosis` | `hero_symbiote_mother_hybrid` / `symbiote_spore_cloud` | `hero_symbiote_mother_apex` / `symbiote_mind_spores` | `symbiote_deep_roots` / `symbiote_shared_vitality` | `symbiote_graft` |
| Stag Beetle King | `stag_mandible_throw` | `stag_great_cleave` | `stag_lordly_bellow` | `stag_titans_grip` | `stag_command_aura` | `hero_stag_beetle_king_hybrid` / `stag_horn_guard` | `hero_stag_beetle_king_apex` / `stag_ground_slam` | `stag_royal_hide` / `stag_war_banner` | `stag_challenge` |
| Firefly Sage | `firefly_flash` | `firefly_glow_mend` | `firefly_lantern_bolt` | `firefly_synchronous_flash` | `firefly_lantern_light` | `hero_firefly_sage_hybrid` / `firefly_beacon` | `hero_firefly_sage_apex` / `firefly_cold_fire` | `firefly_bright_lure` / `firefly_soft_glow` | `firefly_mating_signal` |
| Hornet Raider | `hornet_venom_sting` | `hornet_hit_and_run` | `hornet_pheromone_mark` | `hornet_death_sting` | `hornet_hunter_wings` | `hero_hornet_raider_hybrid` / `hornet_mandible_rend` | `hero_hornet_raider_apex` / `hornet_raid_call` | `hornet_thin_wings` / `hornet_barbed_stinger` | `hornet_alarm_pheromone` |

Element affinity passives (granted at level 1, shared by element): `affinity_fire` (Ember Blood: hits
burn), `affinity_water` (Dew Shell: HP regen), `affinity_earth` (Loam Hide: armor), `affinity_metal`
(Iron Edge: hits shred armor, stacking).

## Roster reference (generated from data)

### Stats (level 1 and level 10 in the apex form, from data)

| hero | primary | level 1 | level 10 | attack | speed | sight | collision radius / mass | cost, time |
|---|---|---|---|---|---|---|---|---|
| Queen Ant | STR (str 22+2.7, agi 12+1.5, int 18+2.0) | 650 HP, 300 mana, 3.6 armor, 24 dmg | 1600 HP, 630 mana, 9.3 armor, 62 dmg | melee 1.0 bite, 1.35 s | 3.15 | 8 | 1.0 / 10 | 150 food, 300 minerals; 55 s at the altar |
| Carpenter Warlord | STR (str 24+3.0, agi 12+1.2, int 14+1.6) | 700 HP, 210 mana, 4.6 armor, 29 dmg | 1625 HP, 450 mana, 8.8 armor, 66 dmg | melee 1.1 chitin, 1.5 s | 2.9 | 8.0 | 1.0 / 12 | 150 food, 300 minerals; 55 s at the altar |
| Wood Ant Chemist | INT (str 17+1.9, agi 14+1.4, int 23+3.2) | 525 HP, 345 mana, 4.2 armor, 26 dmg | 1050 HP, 945 mana, 9.0 armor, 66 dmg | ranged 4.5 acid, 1.5 s | 3.0 | 9.5 | 0.9 / 8 | 150 food, 300 minerals; 55 s at the altar |
| Matriarch Spider | INT (str 19+2.0, agi 13+1.6, int 22+3.0) | 575 HP, 330 mana, 3.9 armor, 26 dmg | 1275 HP, 885 mana, 9.3 armor, 63 dmg | ranged 4.0 poison, 1.45 s | 3.0 | 8 | 1.2 / 12 | 150 food, 300 minerals; 55 s at the altar |
| Praying Mantis Assassin | AGI (str 18+2.2, agi 20+2.2, int 14+1.5) | 550 HP, 210 mana, 6.0 armor, 22 dmg | 1175 HP, 465 mana, 13.5 armor, 47 dmg | melee 1.2 pierce, 1.3 s | 3.3 | 10.0 | 0.9 / 9 | 150 food, 300 minerals; 55 s at the altar |
| Mole Cricket Digger | STR (str 22+2.6, agi 17+2.2, int 13+1.4) | 650 HP, 195 mana, 5.1 armor, 25 dmg | 1525 HP, 375 mana, 13.2 armor, 60 dmg | melee 1.0 bite, 1.4 s | 3.0 | 8.0 | 1.0 / 11 | 150 food, 300 minerals; 55 s at the altar |
| House Centipede Blade-dancer | AGI (str 16+2.0, agi 21+2.3, int 14+1.4) | 500 HP, 210 mana, 6.3 armor, 22 dmg | 1100 HP, 420 mana, 14.1 armor, 48 dmg | melee 1.1 pierce, 1.2 s | 3.6 | 9.0 | 0.8 / 7 | 150 food, 300 minerals; 55 s at the altar |
| Symbiote Mother | INT (str 18+2.0, agi 12+1.2, int 24+3.2) | 550 HP, 360 mana, 3.6 armor, 27 dmg | 1150 HP, 960 mana, 7.2 armor, 67 dmg | ranged 4.5 poison, 1.6 s | 2.95 | 9.0 | 1.0 / 10 | 150 food, 300 minerals; 55 s at the altar |
| Stag Beetle King | STR (str 25+3.0, agi 11+1.3, int 13+1.5) | 725 HP, 195 mana, 4.3 armor, 29 dmg | 1750 HP, 420 mana, 8.8 armor, 70 dmg | melee 1.2 chitin, 1.6 s | 2.9 | 8.0 | 1.2 / 14 | 200 food, 350 minerals; hire, instant |
| Firefly Sage | INT (str 16+1.8, agi 15+1.5, int 24+3.3) | 500 HP, 360 mana, 4.5 armor, 26 dmg | 1000 HP, 975 mana, 9.6 armor, 67 dmg | ranged 5.0 pierce, 1.5 s | 3.0 | 10.0 | 0.8 / 7 | 200 food, 350 minerals; hire, instant |
| Hornet Raider | AGI (str 17+2.0, agi 20+2.2, int 14+1.5) | 525 HP, 210 mana, 6.0 armor, 22 dmg | 1125 HP, 435 mana, 13.5 armor, 47 dmg | ranged 2.5 pierce, 1.25 s | 3.5 | 11.0 | 0.8 / 6 (air, flies low) | 200 food, 350 minerals; hire, instant |

Revive: faction heroes pay 40% of their cost + 10% per level above 1 and wait 20 s + 5 s per level; mercenaries 50% + 10% and 25 s + 5 s. Unlocks of kind `revive` cut both.

### Hybrid forms

| hero | level 5 form (grant) | level 10 form (grant) |
|---|---|---|
| Queen Ant | **Winged Queen** `hero_queen_ant_hybrid` (Wing Buffet) | **Empress of the Colony** `hero_queen_ant_apex` (Empress Roar) |
| Carpenter Warlord | **Major Carpenter** `hero_carpenter_warlord_hybrid` (Wood-Bore) | **Heartwood Colossus** `hero_carpenter_warlord_apex` (Gallery Collapse) |
| Wood Ant Chemist | **Mound Alchemist** `hero_wood_ant_chemist_hybrid` (Neutralizing Spray) | **Formic Archon** `hero_wood_ant_chemist_apex` (Fuming Cloud) |
| Matriarch Spider | **Silk Matriarch** `hero_matriarch_spider_hybrid` (Silk Venom) | **Brood Mother** `hero_matriarch_spider_apex` (Cocoon) |
| Praying Mantis Assassin | **Ghost Mantis** `hero_mantis_assassin_hybrid` (Raptorial Grip) | **Devil's Flower Mantis** `hero_mantis_assassin_apex` (Threat Display) |
| Mole Cricket Digger | **Tunnel Cricket** `hero_mole_cricket_digger_hybrid` (Tunnel Rush) | **Earthshaker** `hero_mole_cricket_digger_apex` (Seismic Chirp) |
| House Centipede Blade-dancer | **Long-legged Dancer** `hero_house_centipede_bladedancer_hybrid` (Venom Edge) | **Thousand-leg Tempest** `hero_house_centipede_bladedancer_apex` (Tempest) |
| Symbiote Mother | **Mycelial Mother** `hero_symbiote_mother_hybrid` (Spore Cloud) | **Hive Symbiont** `hero_symbiote_mother_apex` (Mind Spores) |
| Stag Beetle King | **Antlered Lord** `hero_stag_beetle_king_hybrid` (Horn Guard) | **Lucanus Rex** `hero_stag_beetle_king_apex` (Ground Slam) |
| Firefly Sage | **Lampyris Sage** `hero_firefly_sage_hybrid` (Beacon) | **Aurora Sage** `hero_firefly_sage_apex` (Cold Fire) |
| Hornet Raider | **Giant Hornet** `hero_hornet_raider_hybrid` (Mandible Rend) | **Hornet Marauder** `hero_hornet_raider_apex` (Raid Call) |

### Unlock tables (new heroes; Queen and Matriarch above)

| hero | L1 | L2 | L3 | L4 | L5 | L6 | L7 | L8 | L9 | L10 |
|---|---|---|---|---|---|---|---|---|---|---|
| Carpenter Warlord | Iron Edge | Hardened Line (revive cost -15%) | Wider Bulwark (+1.5 aura) | Wood Satchel (item slot) | form: Major Carpenter | Master Builders (mutations +20%) | choice: Heartwood Shell / Sapper Drill | Major Brood | Wood Satchel II (item slot) | form: Heartwood Colossus; Unbroken Caste (revive cost -15%) |
| Wood Ant Chemist | Ember Blood | Thicker Miasma (+1.0 aura) | Mound Records (revive time -20%) | Acid Flask (item slot) | form: Mound Alchemist | Acid Brewing (mutations +25%) | choice: Volatile Reserves / Dome Mound | Ember Brood | Acid Flask II (item slot) | form: Formic Archon; Choking Miasma (+1.5 aura) |
| Praying Mantis Assassin | Iron Edge | Molt Again (revive time -25%) | - | Silk Bindings (item slot) | form: Ghost Mantis | Hired Blade (revive cost -15%) | choice: Patient Stalker / Hunting Pair | Predator Sense | Silk Bindings II (item slot) | form: Devil's Flower Mantis; Legend of the Court (revive cost -20%) |
| Mole Cricket Digger | Loam Hide | Deep Den (revive time -25%) | Louder Chorus (+1.5 aura) | Soil Pouch (item slot) | form: Tunnel Cricket | Deep Galleries (mutations +20%) | choice: Deep Hide / Loose Soil | Trapdoor Brood | Soil Pouch II (item slot) | form: Earthshaker; Endless Burrows (revive cost -20%) |
| House Centipede Blade-dancer | Dew Shell | Regrowth (revive time -25%) | Leg Wraps (item slot) | Molting Rhythm (mutations +15%) | form: Long-legged Dancer | Swift Return (revive cost -15%) | choice: Quickened / Hunting Feint | Skitter | Leg Wraps II (item slot) | form: Thousand-leg Tempest; Endless Legs (revive time -25%) |
| Symbiote Mother | Loam Hide | Wider Mycelium (+1.5 aura) | Symbiotic Molting (mutations +25%) | Spore Sac (item slot) | form: Mycelial Mother | Regrown Body (revive cost -20%) | choice: Deep Roots / Shared Vitality | Graft | Spore Sac II (item slot) | form: Hive Symbiont; Mycelial Web (+2.0 aura) |
| Stag Beetle King | Iron Edge | Old Oak (revive time -20%) | Wider Command (+1.5 aura) | Bark Pouch (item slot) | form: Antlered Lord | Loyal Retinue (revive cost -15%) | choice: Royal Hide / War Banner | Royal Challenge | Bark Pouch II (item slot) | form: Lucanus Rex; King of the Oak (+2.0 aura) |
| Firefly Sage | Ember Blood | Brighter Lantern (+1.5 aura) | Glow Pouch (item slot) | Bright Brood (mutations +20%) | form: Lampyris Sage | Rekindled (revive time -25%) | choice: Bright Lure / Soft Glow | Mating Signal | Glow Pouch II (item slot) | form: Aurora Sage; Aurora (+2.0 aura) |
| Hornet Raider | Iron Edge | Paper Nest (revive time -20%) | Venom Sac (item slot) | Paid in Advance (revive cost -15%) | form: Giant Hornet | - | choice: Thin Wings / Barbed Stinger | Alarm Pheromone | Venom Sac II (item slot) | form: Hornet Marauder; Swarm Memory (revive time -25%) |

### Model ids (Agent G): base, hybrid (level 5), apex (level 10)

| hero | base | hybrid | apex |
|---|---|---|---|
| Queen Ant | `hero_queen_ant` | `hero_queen_ant_hybrid` | `hero_queen_ant_apex` |
| Carpenter Warlord | `hero_carpenter_warlord` | `hero_carpenter_warlord_hybrid` | `hero_carpenter_warlord_apex` |
| Wood Ant Chemist | `hero_wood_ant_chemist` | `hero_wood_ant_chemist_hybrid` | `hero_wood_ant_chemist_apex` |
| Matriarch Spider | `hero_matriarch_spider` | `hero_matriarch_spider_hybrid` | `hero_matriarch_spider_apex` |
| Praying Mantis Assassin | `hero_mantis_assassin` | `hero_mantis_assassin_hybrid` | `hero_mantis_assassin_apex` |
| Mole Cricket Digger | `hero_mole_cricket_digger` | `hero_mole_cricket_digger_hybrid` | `hero_mole_cricket_digger_apex` |
| House Centipede Blade-dancer | `hero_house_centipede_bladedancer` | `hero_house_centipede_bladedancer_hybrid` | `hero_house_centipede_bladedancer_apex` |
| Symbiote Mother | `hero_symbiote_mother` | `hero_symbiote_mother_hybrid` | `hero_symbiote_mother_apex` |
| Stag Beetle King | `hero_stag_beetle_king` | `hero_stag_beetle_king_hybrid` | `hero_stag_beetle_king_apex` |
| Firefly Sage | `hero_firefly_sage` | `hero_firefly_sage_hybrid` | `hero_firefly_sage_apex` |
| Hornet Raider | `hero_hornet_raider` | `hero_hornet_raider_hybrid` | `hero_hornet_raider_apex` |

New models needed: every row except the Queen Ant and the Matriarch Spider (27 models). The Hornet Raider is the first flying hero.

### Icon ids (Agent O)

Hero portraits (kind `heroes`, one per form): `hero_carpenter_warlord`, `hero_carpenter_warlord_hybrid`, `hero_carpenter_warlord_apex`, `hero_wood_ant_chemist`, `hero_wood_ant_chemist_hybrid`, `hero_wood_ant_chemist_apex`, `hero_mantis_assassin`, `hero_mantis_assassin_hybrid`, `hero_mantis_assassin_apex`, `hero_mole_cricket_digger`, `hero_mole_cricket_digger_hybrid`, `hero_mole_cricket_digger_apex`, `hero_house_centipede_bladedancer`, `hero_house_centipede_bladedancer_hybrid`, `hero_house_centipede_bladedancer_apex`, `hero_symbiote_mother`, `hero_symbiote_mother_hybrid`, `hero_symbiote_mother_apex`, `hero_stag_beetle_king`, `hero_stag_beetle_king_hybrid`, `hero_stag_beetle_king_apex`, `hero_firefly_sage`, `hero_firefly_sage_hybrid`, `hero_firefly_sage_apex`, `hero_hornet_raider`, `hero_hornet_raider_hybrid`, `hero_hornet_raider_apex`.

Abilities (kind `abilities`), new in this branch:

- Carpenter Warlord: `carpenter_mandible_crush`, `carpenter_bore_charge`, `carpenter_siege_jaws`, `carpenter_rampage`, `carpenter_bulwark_aura`, `carpenter_wood_bore`, `carpenter_gallery_collapse`, `carpenter_heartwood_shell`, `carpenter_sapper_drill`, `carpenter_major_egg`
- Wood Ant Chemist: `chemist_acid_volley`, `chemist_acid_fog`, `chemist_caustic_glands`, `chemist_acid_rain`, `chemist_formic_miasma`, `chemist_neutralizing_spray`, `chemist_fuming_cloud`, `chemist_volatile_reserves`, `chemist_dome_mound`, `chemist_fire_spitter_egg`
- Praying Mantis Assassin: `mantis_ambush_strike`, `mantis_camouflage`, `mantis_blade_flurry`, `mantis_guillotine`, `mantis_raptorial_reflexes`, `mantis_raptorial_grip`, `mantis_threat_display`, `mantis_patient_stalker`, `mantis_hunting_pair`, `mantis_predator_sense`
- Mole Cricket Digger: `cricket_undermine`, `cricket_burrow`, `cricket_shovel_claws`, `cricket_earthquake`, `cricket_burrow_chorus`, `cricket_tunnel_rush`, `cricket_seismic_chirp`, `cricket_deep_hide`, `cricket_loose_soil`, `cricket_trapdoor_brood`
- House Centipede Blade-dancer: `bladedancer_flicker_strike`, `bladedancer_leg_whirl`, `bladedancer_shed_leg`, `bladedancer_thousand_cuts`, `bladedancer_many_legs`, `bladedancer_venom_edge`, `bladedancer_tempest`, `bladedancer_quickened`, `bladedancer_hunting_feint`, `bladedancer_skitter`
- Symbiote Mother: `symbiote_life_transfer`, `symbiote_spore_bloom`, `symbiote_parasite_leech`, `symbiote_mothers_embrace`, `symbiote_symbiosis`, `symbiote_spore_cloud`, `symbiote_mind_spores`, `symbiote_deep_roots`, `symbiote_shared_vitality`, `symbiote_graft`
- Stag Beetle King: `stag_mandible_throw`, `stag_great_cleave`, `stag_lordly_bellow`, `stag_titans_grip`, `stag_command_aura`, `stag_horn_guard`, `stag_ground_slam`, `stag_royal_hide`, `stag_war_banner`, `stag_challenge`
- Firefly Sage: `firefly_flash`, `firefly_glow_mend`, `firefly_lantern_bolt`, `firefly_synchronous_flash`, `firefly_lantern_light`, `firefly_beacon`, `firefly_cold_fire`, `firefly_bright_lure`, `firefly_soft_glow`, `firefly_mating_signal`
- Hornet Raider: `hornet_venom_sting`, `hornet_hit_and_run`, `hornet_pheromone_mark`, `hornet_death_sting`, `hornet_hunter_wings`, `hornet_mandible_rend`, `hornet_raid_call`, `hornet_thin_wings`, `hornet_barbed_stinger`, `hornet_alarm_pheromone`
- Element affinities (shared): `affinity_fire`, `affinity_water`, `affinity_earth`, `affinity_metal`

Building: `neutral_tavern` (kind `buildings`).

### Playstyles in one line

- **Queen Mother**: stays behind the army, lays eggs, heals, swarms the late fight. Win with numbers.
- **Carpenter Warlord**: walks in first. Stun, Bore Charge into the backline, Rampage when surrounded; Siege Jaws
  turns him into a wall-breaker (chitin bites crack buildings). Dies to kiting casters.
- **Wood Ant Chemist**: zone control. Acid Fog on the choke, Acid Volley on the clump, Acid Rain to deny an area for
  five seconds; her Miasma aura melts armor so the army hits harder. Fragile: protect her.
- **Matriarch Spider**: catches armies with webs for the ambush.
- **Praying Mantis Assassin**: waits in Camouflage, Ambush Strike plus Guillotine kills a caster; Blade Flurry for
  crowds. Glass cannon: a stun or focus fire kills her.
- **Mole Cricket Digger**: Burrow to heal and dodge, Undermine to scatter, Earthquake to hold a whole army in place
  (he must channel, so he is exposed while it shakes).
- **House Centipede Blade-dancer**: fastest hero. Flicker in, Leg Whirl, Shed Leg out; Thousand Cuts pins a hero.
- **Symbiote Mother**: the Swarm's healer. Life Transfer and Spore Bloom keep the line up, Parasite Leech drains;
  Mother's Embrace resets a losing fight.
- **Stag Beetle King** (mercenary): bruiser with Great Cleave, throws a target into your army, Titan's Grip holds a
  hero helpless for seconds.
- **Firefly Sage** (mercenary): support for any faction: heals, mana aura, blinding Flash, Synchronous Flash.
- **Hornet Raider** (mercenary): fast skirmisher. Pheromone Mark for focus fire, Venom Sting and Death Sting, Hit
  and Run to kite.

## Several heroes per player (sim rules)

| rule | where |
|---|---|
| Hero limit: faction `max_heroes` (3 for ants and spiders); without a faction file, 1 | `heroes.max_heroes(player, hero)` |
| One of each hero: alive, dead, reviving or queued all count | `heroes.train_error` ("you already have this hero") |
| Tier gating: the k-th hero needs a finished building of tier `hero_tiers[k-1]` (default `[1, 2, 3]`; the first hero needs nothing beyond the altar) | `heroes.tier_for_slot`, `heroes.player_tier` ("requires a tier N building") |
| A player's faction is that of their oldest non-neutral building (else oldest unit); mercenaries use it for the limit and tiers | `heroes.player_faction(player)` |
| Summon at the altar: `Command.train(tick, player, altar_id, hero)`; cost and `build_time` from the hero file | `world._apply_train` |
| Revive: `Command.revive(tick, player, altar_id, hero)`; cost and time grow with level; faction heroes at an altar that produces them, mercenaries at any own altar | `heroes.apply_revive` |
| Tavern hire: `Command.hire(tick, player, tavern_id, hero)`; a unit of yours within `tavern.hire_radius`; `hires_per_player` per game (counted over all taverns); instant; counts toward limit and tiers; event `hero_hired {id, player, hero, tavern}` | `heroes.apply_hire`, `heroes.hire_error` |

**XP sharing.** A kill's XP is split evenly between all of the killer's living, visible heroes within their XP
radius (12) of the victim, mercenaries included; then each share is scaled by that hero's level falloff. Dead
heroes and heroes outside the radius get nothing. A lone hero therefore levels fastest; three heroes fighting
together level a third as fast each, so a third hero is a real trade-off, not a free bonus.

**Hero select hotkeys.** The avatar column (Agent I) shows the player's heroes in summon order; F1, F2, F3 select
the first, second and third hero, pressed twice they centre the camera, as in WC3. `hero_list(player)[i]["hotkey"]`
carries the key. A dead hero's avatar shows its revive cost and, while reviving, the time left.

### Provider functions for the hero avatar column (Agent I)

- `world.heroes.hero_list(player) -> Array[Dictionary]` in summon order: `hero`, `name`, `entity_id` (-1 while
  dead), `level`, `xp`, `xp_next` (-1 at max), `points`, `dead`, `reviving`, `revive_left` (ticks), `revive_cost`,
  `form` (current unit type id: picks the portrait), `hotkey` (`F1`..`F3`), `mercenary`, `allied`.
- `world.heroes.hero_choices(building, player = owner) -> Array[Dictionary]`, for an altar or a tavern, one per
  offered hero in data order: `hero`, `name`, `cost`, `build_time` (ticks, 0 = instant hire), `available`,
  `reason` (why not), `tier` (tier the next hero slot needs), `mercenary`. For a tavern pass the viewing player.
- `world.heroes.player_tier(player)`, `world.heroes.owned_types(player)`, `world.heroes.HERO_HOTKEYS`.

## Element affinity

`affinity.element` gives every hero a level 1 passive (shared per element):

| element | passive | effect |
|---|---|---|
| fire | Ember Blood `affinity_fire` | hits burn 4 damage per second for 3 s |
| water | Dew Shell `affinity_water` | +1.5 HP per second |
| earth | Loam Hide `affinity_earth` | +1.5 armor |
| metal | Iron Edge `affinity_metal` | hits remove 1 armor for 4 s, up to 3 stacks |

Element matrix (`data/evolution/element_matrix.json` on `feat/evolution-tree`, not merged): water > fire > metal >
earth > water. When it lands, a hero's basic attack and body use `affinity.element` for the matrix (e.g. the
Chemist's fire bolts deal 125% to the metal Carpenter and 70% to the water Matriarch), and the matrix hooks
(steam burst etc.) apply to heroes like to evolved units. Heroes also help evolution: `mutation_speed` unlocks
(Master Builders, Acid Brewing, Deep Galleries, Molting Rhythm, Symbiotic Molting, Bright Brood) speed up nearby
mutations.

## Day and night (planned circadian blocks)

`feat/day-night` is not merged, so heroes only carry `affinity.time`. When it merges, add a `circadian` block to
each hero (and the tag `diurnal` / `nocturnal`); the planned numbers, kept small because heroes swing fights:

| time | heroes | in their phase | in the other phase |
|---|---|---|---|
| diurnal | Queen, Chemist, Mantis, Hornet | `damage_pct` +6, `regen_pct` +10, `vision` +1 | `damage_pct` -6, `regen_pct` -10, `vision` -2 |
| nocturnal | Carpenter, Matriarch, Mole Cricket, Blade-dancer, Symbiote Mother, Stag King, Firefly | `damage_pct` +6, `regen_pct` +10, `vision` +1 | `damage_pct` -6, `regen_pct` -10, `vision` -2 |

The Centipede Warlord on `feat/centipede-faction` already uses +-8 damage; settle on one value when both merge.

## Engine needs (listed, not built; data approximates them today)

| need | used by | today |
|---|---|---|
| Damage zone over time (like `heal_zone`, for enemies) | Acid Fog, Spore Cloud, Earthquake | a DoT on whoever is in the area at cast, or a channel |
| Blink / dash to a point (no target unit) | Bore Charge, Tunnel Rush, Shed Leg | dash to a target unit only |
| Spell damage to buildings | Siege Jaws, Gallery Collapse, Earthquake (wall-breaker) | his chitin basic attack cracks buildings |
| Tunnel digging by a hero (place a linked pair) | Mole Cricket, Carpenter Wood-Bore | Burrow toggle |
| Real stealth with break-on-attack and a first-strike bonus | Camouflage, Shed Leg | `stealth` (client only until fog of war) + a damage buff |
| Miss chance (blind) | Blinding Flash, Synchronous Flash | damage multiplier down |
| Low flight (air pathing, still hittable by melee) | Hornet Raider | air unit with a permanent `ground_flyer` aura, so it moves like a ground unit |
| Lifesteal / drain that heals by damage dealt | Parasite Leech | a DoT plus a self heal over time |
| Proc chance / per-hit cooldown on passives | Raptorial Grip, Shovel Claws | small effects on every hit |
| Cleanse / dispel | Neutralizing Spray | heal and heal over time |
| Taunt | Carpenter's Rampage, Royal Challenge | knockback / armor mark |

## Balance

Heroes must matter (an aura, a burst or a disable that turns a fight) and still die to focus fire: no hero has
more than about 14 base armor at level 10, disables are short (stuns 0.5-1.75 s, the 2.2-2.6 s holds are
channeled ultimates that lock the caster too), and revive cost and time grow with level so a dead level 10 hero is
a real loss. Every regular ability has 4 ranks, so a level 10 hero still lacks 5 ranks.

The duel matrix `sim/tests/hero_matrix.gd` plays every hero pair at levels 1, 5 and 10, as a pure duel and with a
mirrored escort of 3 Soldier Ants and 2 Spitters per side (equal cost), from both sides of the field, under a
scripted deterministic cast policy. It fails when any hero scores above 65% or below 35% overall:

```
godot --headless --path client -s res://sim/tests/hero_matrix.gd            # full matrix
godot --headless --path client -s res://sim/tests/hero_matrix.gd -- quick   # duels only, one side
godot --headless --path client -s res://sim/tests/hero_matrix.gd -- only=hero_mantis_assassin
```

**Status: the matrix has not been run yet** (the user stopped all test and balance runs while this branch was
made). The numbers above are desk-tuned against the Queen and Matriarch (similar HP, damage and spell budgets per
rank); run the matrix before merging and record the table in docs/BALANCE_NOTES.md (Heroes). Expected weak spots
to watch: the healers (Symbiote Mother, Firefly) in pure duels, and the Mantis burst at level 10.

## Levels, XP and skill points
- Levels 1 to 10 (`max_level`). `xp.table` holds the total XP for levels 2..10; both Mothers use the WC3 curve
  200, 500, 900, 1400, 2000, 2700, 3500, 4400, 5400 (each step costs 100 more than the last).
- XP comes from kills, split evenly between the killer's heroes within `xp.radius` of the victim. A unit gives its
  `xp` field, else `unit_base + unit_per_tier * (tier - 1)`; a hero gives `hero_per_level * its level`; neutral
  creeps give `creep_percent` of that.
- Level-difference falloff: XP drops `level_falloff_percent` per level the hero is above the victim (unit level =
  its `level` field, else its tier), never below `min_percent`. With 10% and 20%, a level 10 hero farming tier 1
  creeps gets 20%, so creep camps carry a hero early, not to the cap.
- One skill point per level (10 in total). Regular abilities have 4 ranks at hero levels 1/3/5/7
  (`ability_level_step` 2, `max_level` 4 on the ability); the ultimate has 3 ranks at 6/8/10
  (`ultimate_level`). That is 15 ranks for 10 points: every build leaves five ranks behind, and choosing
  which is the build.
- The aura is innate and ranks up with level (1/3/5).

## Attributes (WC3 style)
`attributes` gives Strength, Agility and Intelligence a `base` and a `per_level` gain, plus a `primary`.
`attribute_rules` says what a point is worth (WC3 defaults):

| attribute | gives per point |
|---|---|
| Strength | 25 HP, 0.05 HP/s regen |
| Agility | 0.3 armor, 1% attack speed |
| Intelligence | 15 mana, 0.05 mana/s regen |
| primary | +1 attack damage |

`per_level.speed` adds a little move speed each level. With attributes, `base_stats` hp / mana / armor /
attack.dmg are the values *before* attributes.

One place derives everything: `GameData.HeroDef.derived(level, form_bonus)` (integer milli math). The loader bakes
level 1 into the hero's unit definition, so panels, the editor and balance tools see the real level 1 hero, and
`heroes.stats(e)` adds the growth since level 1 plus the current form's bonus. Level-ups and transformations
therefore apply instantly; current HP and mana grow by the same amount as the maximum.

| | primary | level 1 | per level |
|---|---|---|---|
| Queen Ant | Strength | 650 HP, 300 mana, 3 armor, 24 dmg (str 22, agi 12, int 18) | str +2.7, agi +1.5, int +2.0 |
| Matriarch Spider | Intelligence | 575 HP, 330 mana, 3 armor, 26 dmg (str 19, agi 13, int 22) | str +2.0, agi +1.6, int +3.0 |

## Hybrid forms (levels 5 and 10)
`forms` lists transformations by level. Each form is its own unit id (model, size): the hero entity switches
`type_id` in place when its level reaches the form, which the client turns into a transform effect. A form may set
`radius`, `speed_bonus` and `attack` (merged over the base attack: range, splash, kind), relative to the base hero.
Its `attributes` are the bonus while in that form (not stacked across forms, so the apex lists what it keeps),
and its `abilities` are granted for good without skill points. A revived hero comes back in its current form.
Event: `hero_transformed {id, player, from_type, to_type, form, level}`. Form units carry no cost (never trained)
and the tags `hero` and `hero_form`.

| | level 5 | level 10 |
|---|---|---|
| Queen Ant | **Winged Queen** (`hero_queen_ant_hybrid`): +2 str, +6 agi, +0.4 speed, body 0.9; Wing Buffet (hits slow) | **Empress of the Colony** (`hero_queen_ant_apex`): +14 str, +6 agi, +4 int, +0.5 speed, body 1.1; Empress Roar (AoE damage + stun) |
| Matriarch Spider | **Silk Matriarch** (`hero_matriarch_spider_hybrid`): +4 agi, +6 int, range 5, +0.2 speed; Silk Venom (hits poison) | **Brood Mother** (`hero_matriarch_spider_apex`): +10 str, +4 agi, +10 int, range 5 with splash, body 1.2; Cocoon (stun + drain) |

The Queen leans toward a fast, tough frontline Mother; the Matriarch toward a long-reach caster.

## Unlocks (new possibilities, not just numbers)
`unlocks` lists what each level opens. Kinds:

| kind | effect |
|---|---|
| `ability` | a new command or passive, granted for good at rank 1 (no skill point) |
| `choice` | `options`: the player picks one with the learn button, free and final |
| `aura_radius` | `radius_bonus` added to the hero's aura |
| `mutation_speed` | own buildings within `radius` mutate `percent` faster (strongest nearby hero counts) |
| `item_slot` | one more item slot (shown on the hero card, ready for the item system) |
| `revive` | `cost_percent` / `time_percent` added to the revive cost and time (negative = cheaper / faster) |

Queen Ant: the brood mother. Her path is more eggs, a bigger brood and faster mutations.

| level | unlock |
|---|---|
| 2 | Royal Succession: revive 20% cheaper, 25% faster |
| 3 | Soldier Egg: lays an egg that hatches a Soldier Ant |
| 4 | Wider Brood Aura (+2 radius) |
| 5 | **Winged Queen** form; Spitter Egg |
| 6 | Royal Nursery: mutations within 10 finish 30% faster |
| 7 | choice: Regal Carapace (her own +4 armor, +3 HP/s) or Pheromone Trail (allies +12% speed) |
| 8 | Elite Egg: hatches a Major Ant |
| 9 | Royal Satchel: item slot |
| 10 | **Empress of the Colony** form; Undying Line: revive another 20% cheaper, 25% faster |

Matriarch Spider: the ambusher. Her path is a wider ambush, hidden broods and a quick return.

| level | unlock |
|---|---|
| 2 | Wider Ambush (+1.5 aura radius) |
| 3 | Trapdoor Sac: hatches a Trapdoor Spider |
| 4 | Silk Pouch: item slot |
| 5 | **Silk Matriarch** form; Cocoon Rebirth: revive 40% faster |
| 6 | choice: Web Skin (her own +3 armor, +2 HP/s) or Hunting Call (allies +10% attack speed) |
| 7 | Brood Chamber: mutations within 10 finish 25% faster |
| 8 | Widow Sac: hatches a Black Widow |
| 9 | Silk Pouch II: item slot |
| 10 | **Brood Mother** form; Web of the Apex (+2 aura radius) |

## Client
- Ability bar: the hero's whole path in a fixed order (its 4 abilities, then form and unlock abilities by level,
  then the aura). Locked entries are greyed with "Lv N" and an "Unlocks at level N" tooltip; choice options show
  a free "+" while the pick is open. Hotkeys go to castable slots only: Q W E R are the hero's own four, then
  T D F Z C Y.
- Hero card: form name, level, HP / mana / XP bars, STR / AGI / INT (primary in gold), unspent points, item
  slots and the next unlock.
- `hero_level_up {id, player, level, points, unlocks: [{kind, name}]}` drives the level-up notice and floating
  "Unlocked: ..." text; `hero_transformed` drives "EVOLVED: <form>".

## Sim API (`world.heroes`)
`stats(e)` (attributes and every derived number), `form_of(r)`, `form_type(r)`, `granted_abilities(e)`,
`bar_order(e)`, `unlock_level(e, ability)`, `unlock_path(e)`, `aura_radius_bonus(e)`, `item_slots(r)`,
`xp_scale_pct(hero_def, hero_level, victim_level)`, plus the level, learn and revive queries listed in
`docs/ABILITIES.md`. Choices are picked with `Command.learn` (free when the ability is a choice option).
## Extra heroes (Agent AC, feat/heroes-extra)

The user wants more heroes: every faction gets a pool of 5-6 heroes with different roles, the player picks up to 3
per game (`max_heroes` per faction), and new heroes open by tech tier. This section adds 3 heroes for each of ants,
spiders, centipedes, bees and beetles, plus 3 tavern mercenaries and 3 camp bosses: 21 heroes in all, in
`data/heroes/` with their abilities in `data/abilities/`. It does not repeat Agent W's roster (feat/heroes-roster) or
Agent Z's and Agent AA's first bee and beetle heroes. When this was written, none of those branches had commits.

### Rules shared by every extra hero
- **Attributes.** STR, AGI and INT with one primary. Templates (base / per level): STR heroes 23/2.8, 13/1.5, 16/1.8;
  AGI heroes 18/2.0, 22/2.9, 14/1.5; INT heroes 18/2.0, 14/1.5, 22/3.0. `base_stats` holds the pre-attribute values
  (HP 100, small attack), as the Mothers do.
- **Ranks.** 3 regular abilities with **4 ranks** each (hero levels 1/3/5/7 with `ability_level_step` 2, `max_level` 4)
  plus the ultimate with 3 ranks (6/8/10). That is 15 ranks for 10 points, so the build is a real choice. The aura is
  innate and ranks 1-4 with level. The sim already supports this: `learn_error` checks each ability's `max_level`.
- **Forms.** A hybrid form at level 5 and an apex form at level 10. Each is its own unit id with an `element`
  (fire, water, earth or metal, the evolution ring of feat/evolution-tree). The level 5 form grants an on-hit
  passive or a self passive; the apex grants a strong active or a self passive.
- **Unlock rhythm.** L2 revive -20% cost / -25% time, L3 aura +1.5 radius, L4 item slot, L6 Field Nursery (mutations
  within 10 finish 20% faster; mercenaries and duelists get a third item slot instead), L7 a choice between two of
  the shared options, L9 aura +1.5 radius, L10 revive again. The shared L7 options are one file each, reused by all heroes:
  `hero_choice_hardened_carapace` (+4 armor, +3 HP/s), `hero_choice_swift_legs` (+12% speed, +10% attack speed),
  `hero_choice_deep_reserves` (+2 mana/s), `hero_choice_killer_instinct` (+15% damage), `hero_choice_rally_pheromone`
  (allies within 8 move 10% faster).
- **Tier unlock.** New hero fields `unlock_tier` (1-3) and `requires` (building ids, on top of the altar). Ants: T2
  `ant_upgrade_spire`, T3 `ant_beetle_pen`. Spiders: T2 `spider_upgrade_spire`, T3 `spider_brood_throne`. Centipedes: T2
  `centipede_upgrade_spire`, T3 `centipede_deep_nest`. Bees and beetles leave `requires` empty until their building
  ids exist.
- **Cost.** Faction heroes cost 150 food / 300 minerals, take 55 s and use 4 supply (like the Mothers). Neutral heroes cost
  175 / 325 and take 30 s.
- **Vision.** Default hero sight. The day and night bias is listed per hero below (see Circadian).
- **Collision.** Ground layer, radius 1.0-1.3 by size class, mass 10-16. Forms grow `radius`.

### New data fields (schema/hero.schema.json, checked by tools/validate.py)
| field | meaning |
|---|---|
| `unlock_tier` | 1-3: the tech tier that opens the hero |
| `requires` | building ids needed to train it (validated as building refs) |
| `depends_on` | faction ids on unmerged branches (`bees`, `beetles`, `centipedes`). While such a faction is missing, the validator skips this hero's faction and `requires` refs instead of failing |
| `hire` | neutral heroes only: `source` `tavern` or `boss_camp`; `boss_level` (the level the boss spawns at in its camp); `free_hire_on_kill` (the killer may hire it once for free). A neutral hero without `hire` is an error, and so is a faction hero with one |
| `forms[].element` | fire, water, earth, metal: element affinity of the form (the sim ignores it today) |

**depends_on:** the bee heroes depend on `bees` (feat/air-bees, Agent Z), the beetle heroes on `beetles`
(feat/beetle-faction, Agent AA) and the centipede heroes on `centipedes` (feat/centipede-faction). When a faction
lands, add the heroes to its faction file's `heroes` list and to its altar's `produces`, and fill `requires` for bees
and beetles. The ant and spider heroes are on master already: add them to `ants.json`, `spiders.json` and the altars
when merging with Agent W, because those files are where his branch adds his heroes too.

### Colony (ants)
Already designed elsewhere: Queen Ant (master), Carpenter Warlord and Wood Ant Chemist (Agent W, feat/heroes-roster).

| hero (id) | role | primary | tier / unlock | abilities (Q W E; ult R) | aura | L5 form (element) | L10 form (element) | circadian |
|---|---|---|---|---|---|---|---|---|
| **Bullet Ant Berserker** (`hero_bullet_ant`) | melee carry, duelist | AGI | T1 | Agony Sting (nuke + stun + burn), Rage (self haste), Lingering Venom (stacking poison on hit); ult Paraponera Frenzy | Pain Chorus | Stinging Fury (`hero_bullet_ant_hybrid`, fire) | Agony Incarnate (`hero_bullet_ant_apex`, fire) | nocturnal: night damage +10%, day speed -5% |
| **Leafcutter Quartermaster** (`hero_leafcutter_quartermaster`) | support healer | INT | T2: ant_upgrade_spire | Fungus Garden (heal zone), Leaf Shield (armor + HoT), Supply Drop (mana + damage); ult Great Harvest | Provision Aura | Leaf Mantle (`hero_leafcutter_quartermaster_hybrid`, earth) | Queen of the Gardens (`hero_leafcutter_quartermaster_apex`, earth) | diurnal: day regen +20%, night speed -5% |
| **Army Ant Marshal** (`hero_army_ant_marshal`) | summoner, frontline general | STR | T3: ant_beetle_pen | Raid Column (summon broodlings), Living Bivouac (ally armor), Mandible Sweep (AoE + knockback); ult Swarm Raid | Marching Aura | Soldier of the Column (`hero_army_ant_marshal_hybrid`, metal) | Lord of the Endless March (`hero_army_ant_marshal_apex`, metal) | diurnal: day damage +5%, night sight -2 |

### Silk Court (spiders)
Already designed elsewhere: Matriarch Spider (master), Praying Mantis Assassin and Mole Cricket Digger (Agent W).

| hero (id) | role | primary | tier / unlock | abilities (Q W E; ult R) | aura | L5 form (element) | L10 form (element) | circadian |
|---|---|---|---|---|---|---|---|---|
| **Trapdoor Ambusher** (`hero_trapdoor_ambusher`) | assassin, burrow ambusher | AGI | T1 | Hidden Door (burrow toggle, ambush bonus), Ambush Lunge (dash + root), Tripwire Silk (area root + dot); ult Death from Below | Lurker Aura | Silk Door Hunter (`hero_trapdoor_ambusher_hybrid`, earth) | Abyssal Ambusher (`hero_trapdoor_ambusher_apex`, earth) | nocturnal: night damage +10%, night sight +2 |
| **Orb Weaver Enchantress** (`hero_orb_weaver_enchantress`) | control caster | INT | T2: spider_upgrade_spire | Orb Web (area slow), Silk Bind (root + ground + armor shred), Dew Drop Lens (nuke); ult Great Wheel | Silk Sense | Golden Weaver (`hero_orb_weaver_enchantress_hybrid`, water) | Queen of the Wheel (`hero_orb_weaver_enchantress_apex`, water) | diurnal: day mana regen bias via regen +15%, night armor -5% |
| **Tarantula Champion** (`hero_tarantula_champion`) | tank, initiator | STR | T3: spider_brood_throne | Ground Slam (AoE stun), Urticating Hairs (area damage-down + dot), Thick Hide (self armor/regen); ult Goliath Charge | Champion's Presence | Goliath Bird-Eater (`hero_tarantula_champion_hybrid`, metal) | Tarantula Titan (`hero_tarantula_champion_apex`, metal) | nocturnal: night armor +10%, day speed -5% |

### Hollow Swarm (centipedes)
Already designed elsewhere: Centipede Warlord (feat/centipede-faction), House Centipede Blade-dancer and Symbiote Mother (Agent W).

| hero (id) | role | primary | tier / unlock | abilities (Q W E; ult R) | aura | L5 form (element) | L10 form (element) | circadian |
|---|---|---|---|---|---|---|---|---|
| **Giant Redhead Venom Lord** (`hero_venom_lord`) | poison caster, damage over time | INT | T3: centipede_deep_nest | Venom Spit (nuke + stacking dot), Toxic Cloud (area dot + slow), Forcipule Venom (stacking poison on hit); ult Venom Tide | Miasma | Scarlet Scolopendra (`hero_venom_lord_hybrid`, fire) | Venom Sovereign (`hero_venom_lord_apex`, fire) | nocturnal: night damage +10%, day regen -10% |
| **Millipede Bulwark** (`hero_millipede_bulwark`) | tank, rolling charge | STR | T2: centipede_upgrade_spire | Rolling Charge (dash + stun + knockback), Defensive Coil (self armor), Cyanide Glands (area dot + damage-down); ult Iron Procession | Segment Wall | Armoured Millipede (`hero_millipede_bulwark_hybrid`, metal) | Colossal Millipede (`hero_millipede_bulwark_apex`, metal) | nocturnal: night armor +10%, day speed -5% |
| **Stone Centipede Burrower** (`hero_stone_burrower`) | ambusher, skirmisher | AGI | T1 | Undermine (burrow toggle), Ambush Bite (dash + poison + slow), Rockslide (area stun); ult Stone Storm | Tremor Sense | Stone Lithobius (`hero_stone_burrower_hybrid`, earth) | Bedrock Burrower (`hero_stone_burrower_apex`, earth) | nocturnal: night speed +10%, day damage -5% |

### Hive (bees)
Already designed elsewhere: Queen Bee and Hornet Warlord (Agent Z, feat/air-bees).

| hero (id) | role | primary | tier / unlock | abilities (Q W E; ult R) | aura | L5 form (element) | L10 form (element) | circadian |
|---|---|---|---|---|---|---|---|---|
| **Bumblebee Bruiser** (`hero_bumblebee_bruiser`) | tank, disabler | STR | T1 | Body Slam (dash + stun), Thorax Thrum (AoE knockback + slow), Fur Coat (self armor); ult Heavy Drone | Warm Hive | Pollen Brute (`hero_bumblebee_bruiser_hybrid`, earth) | Great Bumble (`hero_bumblebee_bruiser_apex`, earth) | diurnal: day damage +10%, night speed -10% |
| **Royal Jelly Priestess** (`hero_royal_jelly_priestess`) | healer, support | INT | T2 | Royal Jelly (heal + HoT), Honey Trap (area root + slow), Waggle Dance (ally haste); ult Nectar Rain | Hive Mind | Wax Acolyte (`hero_royal_jelly_priestess_hybrid`, water) | Royal Priestess (`hero_royal_jelly_priestess_apex`, water) | diurnal: day regen +20%, night damage -10% |
| **Wasp Executioner** (`hero_wasp_executioner`) | hero hunter, burst | AGI | T3 | Execution Sting (nuke), Strafing Run (dash + slow), Paralysing Venom (stacking attack-speed sap); ult Death Mark | Predator's Aura | Paper Hunter (`hero_wasp_executioner_hybrid`, fire) | Headsman Wasp (`hero_wasp_executioner_apex`, fire) | diurnal: day speed +10%, night damage -10% |

### Beetle Dominion (beetles)
Already designed elsewhere: first heroes by Agent AA (feat/beetle-faction). The Stag Beetle King is Agent W's tavern mercenary, so it is not repeated here.

| hero (id) | role | primary | tier / unlock | abilities (Q W E; ult R) | aura | L5 form (element) | L10 form (element) | circadian |
|---|---|---|---|---|---|---|---|---|
| **Scarab Sorcerer** (`hero_scarab_sorcerer`) | caster, sustain (resurrection planned) | INT | T2 | Rolling Sun (area nuke + burn), Sacred Ward (ally armor + HoT), Sun Flare (AoE stun + blind); ult Rebirth of the Sun | Solar Aura | Gilded Scarab (`hero_scarab_sorcerer_hybrid`, fire) | Sun God Scarab (`hero_scarab_sorcerer_apex`, fire) | diurnal: day damage +10%, night regen -10% |
| **Bombardier Artillerist** (`hero_bombardier_artillerist`) | ranged carry, artillery | AGI | T1 | Boiling Blast (area nuke + armor shred), Smoke Screen (knockback + slow), Scalding Shells (burn on hit); ult Chemical Barrage | Gunner's Eye | Siege Bombardier (`hero_bombardier_artillerist_hybrid`, water) | Grand Bombardier (`hero_bombardier_artillerist_apex`, water) | nocturnal: night damage +10%, day sight -1 |
| **Hercules Beetle Titan** (`hero_hercules_titan`) | bruiser, initiator | STR | T3 | Horn Toss (stun + throw), Titan Stomp (AoE slow), Strength of Hercules (self buff); ult Titan's Charge | Titan's Bulk | Horned Titan (`hero_hercules_titan_hybrid`, metal) | Hercules Colossus (`hero_hercules_titan_apex`, metal) | nocturnal: night damage +10%, day speed -5% |

### Neutral (tavern and camp bosses)
Already designed elsewhere: Stag Beetle King, Firefly Sage and Hornet Raider (Agent W's tavern).

| hero (id) | role | primary | tier / unlock | abilities (Q W E; ult R) | aura | L5 form (element) | L10 form (element) | circadian |
|---|---|---|---|---|---|---|---|---|
| **Dragonfly Skyhunter** (`hero_dragonfly_skyhunter`) | mercenary skirmisher | AGI | tavern, T1 | Hawking Dive (dash + slow), Compound Eyes (reveal + ally damage), Wing Blur (self haste); ult Aerial Massacre | Hunter's Wind | Emperor Darter (`hero_dragonfly_skyhunter_hybrid`, water) | Meganeura (`hero_dragonfly_skyhunter_apex`, water) | diurnal: day speed +10%, night sight -3 |
| **Earwig Duelist** (`hero_earwig_duelist`) | mercenary bruiser | STR | tavern, T1 | Pincer Grip (nuke + root), Riposte Stance (self armor + damage), Stink Gland (area damage-down + slow); ult Forceps Frenzy | Brood Guardian | Forked Duelist (`hero_earwig_duelist_hybrid`, metal) | Earwig Warmaster (`hero_earwig_duelist_apex`, metal) | nocturnal: night damage +10%, day sight -2 |
| **Ladybug Warden** (`hero_ladybug_warden`) | mercenary healer | INT | tavern, T2 | Aphid Feast (heal + HoT), Reflex Bleed (AoE dot + slow), Spotted Shell (ally armor); ult Swarm of Luck | Good Omen | Seven-Spot Matron (`hero_ladybug_warden_hybrid`, water) | Harlequin Matriarch (`hero_ladybug_warden_apex`, water) | diurnal: day regen +20%, night speed -10% |
| **Moth Illusionist** (`hero_moth_illusionist`) | camp boss, control caster | INT | camp boss L4, free hire once on kill | Blinding Scales (area damage-down), Eye Spots (AoE stun), Dust Veil (stealth + speed); ult Moonlit Mirage | Lunar Glow | Luna Phantom (`hero_moth_illusionist_hybrid`, water) | Atlas Specter (`hero_moth_illusionist_apex`, water) | nocturnal: night damage +15%, day damage -10% |
| **Giant Wasp Queen** (`hero_giant_wasp_queen`) | camp boss, bruiser | STR | camp boss L7, free hire once on kill | Brood Sting (nuke + stun), Nest Call (ally attack speed + damage), Paper Armor (self armor); ult Queen's Wrath | Royal Pheromone | Hornet Empress (`hero_giant_wasp_queen_hybrid`, fire) | Vespa Mandarinia Rex (`hero_giant_wasp_queen_apex`, fire) | diurnal: day damage +10%, night speed -10% |
| **Antlion Trapper** (`hero_antlion_trapper`) | camp boss, trapper | STR | camp boss L6, free hire once on kill | Sand Pit (area root + ground flyers), Sand Flick (nuke + slow), Buried (burrow toggle); ult Death Funnel | Pit Dread | Pit Tyrant (`hero_antlion_trapper_hybrid`, earth) | Antlion Imago (`hero_antlion_trapper_apex`, earth) | diurnal: day damage +10%, night armor -5% |

### Circadian bias (waits for feat/day-night)
The table above gives each hero's day and night bias in words. When feat/day-night merges, write it as the hero's
`circadian` block plus a `diurnal` or `nocturnal` tag (that branch adds both to the hero schema). For example, the
Bullet Ant becomes `"tags": ["nocturnal"], "circadian": {"night": {"damage_pct": 10}, "day": {"speed_pct": -5}}`.
The values are not in the data yet, because master's schema rejects those fields.

### Model and icon ids (for Agents O and G)
Each hero needs three models: the base and its two forms. Icons follow the feat/icons layout:
`units/<hero or form id>` for portraits and `abilities/<ability id>` for every ability below.

| hero | model ids (base, L5, L10) | ability icon ids |
|---|---|---|
| Bullet Ant Berserker | `hero_bullet_ant`, `hero_bullet_ant_hybrid`, `hero_bullet_ant_apex` | `bullet_agony_sting`, `bullet_rage`, `bullet_lingering_venom`, `bullet_paraponera_frenzy`, `bullet_pain_chorus`, `bullet_shattering_sting`, `bullet_agony_howl` |
| Leafcutter Quartermaster | `hero_leafcutter_quartermaster`, `hero_leafcutter_quartermaster_hybrid`, `hero_leafcutter_quartermaster_apex` | `leafcutter_fungus_garden`, `leafcutter_leaf_shield`, `leafcutter_supply_drop`, `leafcutter_great_harvest`, `leafcutter_provision_aura`, `leafcutter_cutting_jaws`, `leafcutter_garden_bloom` |
| Army Ant Marshal | `hero_army_ant_marshal`, `hero_army_ant_marshal_hybrid`, `hero_army_ant_marshal_apex` | `marshal_raid_column`, `marshal_bivouac`, `marshal_mandible_sweep`, `marshal_swarm_raid`, `marshal_marching_aura`, `marshal_sickle_jaws`, `marshal_endless_column` |
| Trapdoor Ambusher | `hero_trapdoor_ambusher`, `hero_trapdoor_ambusher_hybrid`, `hero_trapdoor_ambusher_apex` | `trapdoor_hidden_door`, `trapdoor_lunge`, `trapdoor_tripwire`, `trapdoor_death_from_below`, `trapdoor_lurker_aura`, `trapdoor_paralytic_fangs`, `trapdoor_living_trap` |
| Orb Weaver Enchantress | `hero_orb_weaver_enchantress`, `hero_orb_weaver_enchantress_hybrid`, `hero_orb_weaver_enchantress_apex` | `orbweaver_orb_web`, `orbweaver_silk_bind`, `orbweaver_dew_drop`, `orbweaver_great_wheel`, `orbweaver_silk_sense`, `orbweaver_sticky_bolts`, `orbweaver_web_of_fate` |
| Tarantula Champion | `hero_tarantula_champion`, `hero_tarantula_champion_hybrid`, `hero_tarantula_champion_apex` | `tarantula_ground_slam`, `tarantula_urticating_hairs`, `tarantula_thick_hide`, `tarantula_goliath_charge`, `tarantula_champions_presence`, `tarantula_crushing_fangs`, `tarantula_titan_hide` |
| Giant Redhead Venom Lord | `hero_venom_lord`, `hero_venom_lord_hybrid`, `hero_venom_lord_apex` | `venomlord_venom_spit`, `venomlord_toxic_cloud`, `venomlord_forcipule_venom`, `venomlord_venom_tide`, `venomlord_miasma`, `venomlord_corroding_bite`, `venomlord_lethal_dose` |
| Millipede Bulwark | `hero_millipede_bulwark`, `hero_millipede_bulwark_hybrid`, `hero_millipede_bulwark_apex` | `bulwark_rolling_charge`, `bulwark_coil`, `bulwark_cyanide_glands`, `bulwark_iron_procession`, `bulwark_segment_wall`, `bulwark_plated_rings`, `bulwark_thousand_legs` |
| Stone Centipede Burrower | `hero_stone_burrower`, `hero_stone_burrower_hybrid`, `hero_stone_burrower_apex` | `stoneburrower_undermine`, `stoneburrower_ambush_bite`, `stoneburrower_rockslide`, `stoneburrower_stone_storm`, `stoneburrower_tremor_sense`, `stoneburrower_gravel_fangs`, `stoneburrower_earthquake` |
| Bumblebee Bruiser | `hero_bumblebee_bruiser`, `hero_bumblebee_bruiser_hybrid`, `hero_bumblebee_bruiser_apex` | `bumblebee_body_slam`, `bumblebee_buzz_thrum`, `bumblebee_fur_coat`, `bumblebee_heavy_drone`, `bumblebee_warm_hive`, `bumblebee_pollen_dust`, `bumblebee_queen_fat` |
| Royal Jelly Priestess | `hero_royal_jelly_priestess`, `hero_royal_jelly_priestess_hybrid`, `hero_royal_jelly_priestess_apex` | `jellypriestess_royal_jelly`, `jellypriestess_honey_trap`, `jellypriestess_waggle_dance`, `jellypriestess_nectar_rain`, `jellypriestess_hive_mind`, `jellypriestess_wax_sting`, `jellypriestess_queens_blessing` |
| Wasp Executioner | `hero_wasp_executioner`, `hero_wasp_executioner_hybrid`, `hero_wasp_executioner_apex` | `executioner_execute`, `executioner_strafing_run`, `executioner_paralysing_venom`, `executioner_death_mark`, `executioner_predator_aura`, `executioner_barbed_sting`, `executioner_apex_predator` |
| Scarab Sorcerer | `hero_scarab_sorcerer`, `hero_scarab_sorcerer_hybrid`, `hero_scarab_sorcerer_apex` | `scarab_rolling_sun`, `scarab_sacred_ward`, `scarab_sun_flare`, `scarab_rebirth`, `scarab_solar_aura`, `scarab_sun_scorch`, `scarab_solar_flare` |
| Bombardier Artillerist | `hero_bombardier_artillerist`, `hero_bombardier_artillerist_hybrid`, `hero_bombardier_artillerist_apex` | `bombardier_boiling_blast`, `bombardier_smoke_screen`, `bombardier_scalding_shells`, `bombardier_barrage`, `bombardier_gunners_eye`, `bombardier_splash_shells`, `bombardier_twin_glands` |
| Hercules Beetle Titan | `hero_hercules_titan`, `hero_hercules_titan_hybrid`, `hero_hercules_titan_apex` | `hercules_horn_toss`, `hercules_titan_stomp`, `hercules_lift_strength`, `hercules_titan_charge`, `hercules_titan_aura`, `hercules_horn_crush`, `hercules_colossus` |
| Dragonfly Skyhunter | `hero_dragonfly_skyhunter`, `hero_dragonfly_skyhunter_hybrid`, `hero_dragonfly_skyhunter_apex` | `skyhunter_dive`, `skyhunter_compound_eyes`, `skyhunter_wing_blur`, `skyhunter_aerial_massacre`, `skyhunter_hunters_wind`, `skyhunter_raptor_grip`, `skyhunter_sky_sovereign` |
| Earwig Duelist | `hero_earwig_duelist`, `hero_earwig_duelist_hybrid`, `hero_earwig_duelist_apex` | `earwig_pincer_grip`, `earwig_riposte`, `earwig_stink_gland`, `earwig_forceps_frenzy`, `earwig_brood_guardian`, `earwig_serrated_forceps`, `earwig_old_scars` |
| Ladybug Warden | `hero_ladybug_warden`, `hero_ladybug_warden_hybrid`, `hero_ladybug_warden_apex` | `ladybug_aphid_feast`, `ladybug_reflex_bleed`, `ladybug_spotted_shell`, `ladybug_swarm_of_luck`, `ladybug_good_omen`, `ladybug_bitter_shell`, `ladybug_grand_blessing` |
| Moth Illusionist | `hero_moth_illusionist`, `hero_moth_illusionist_hybrid`, `hero_moth_illusionist_apex` | `moth_blinding_scales`, `moth_eye_spots`, `moth_dust_veil`, `moth_moonlit_mirage`, `moth_lunar_glow`, `moth_drowsy_dust`, `moth_night_terror` |
| Giant Wasp Queen | `hero_giant_wasp_queen`, `hero_giant_wasp_queen_hybrid`, `hero_giant_wasp_queen_apex` | `waspqueen_brood_sting`, `waspqueen_nest_call`, `waspqueen_paper_armor`, `waspqueen_queens_wrath`, `waspqueen_royal_pheromone`, `waspqueen_venom_sac`, `waspqueen_empress_carapace` |
| Antlion Trapper | `hero_antlion_trapper`, `hero_antlion_trapper_hybrid`, `hero_antlion_trapper_apex` | `antlion_sand_pit`, `antlion_sand_flick`, `antlion_buried`, `antlion_death_funnel`, `antlion_pit_dread`, `antlion_sickle_jaws`, `antlion_lacewing_adult` |
| shared L7 choices | - | `hero_choice_hardened_carapace`, `hero_choice_swift_legs`, `hero_choice_deep_reserves`, `hero_choice_killer_instinct`, `hero_choice_rally_pheromone` |

### Engine needs (extra)
All the extra abilities use only existing effect types (damage, heal, dot, hot, heal_zone, stat_mod, stun, root,
knockback, dash, burrow, ground_flyer, reveal, stealth, mana, summon). Doing the designs fully needs:
1. **Hero tier gate.** `heroes.train_error` should check `requires` (and `unlock_tier`) the way buildings check theirs.
2. **Tavern and boss camps.** A neutral tavern building that `produces` the `hire.source == tavern` heroes for any
   faction. Camp spawning of `boss_camp` heroes at `boss_level` (owner -1, creep XP rules), and a per-player
   free-hire token when a player kills a boss with `free_hire_on_kill`.
3. **Flying heroes.** The bee heroes and the Dragonfly Skyhunter should fly, but the validator forces heroes onto the
   ground collision layer. They need hero `movement: air` (Agent Z may add it).
4. **Resurrection.** The Scarab Sorcerer's Rebirth of the Sun is meant to raise recently fallen allies. It is a
   channelled area heal plus armor until a `resurrect` effect exists (unit corpses remembered for N seconds).
5. **Illusions.** The Moth Illusionist's Moonlit Mirage is meant to make mirror images. It is a channelled confusing
   area (damage, slow, damage down) until a `summon_illusion` effect exists (copies of a unit that deal and take
   a percentage of normal damage).
6. **Element and circadian.** Evolution has to read `forms[].element`, and day-night has to read the circadian blocks
   above.
7. **Proc chance and stacking on-hit.** On-hit passives fire on every hit. A `chance` field would let crits and
   bashes be designed. Stacking dots already work through `stacks` / `max_stacks`.
8. **Fog of war.** `reveal` and `stealth` (Compound Eyes, Death Mark, Dust Veil) stay client-only until fog exists.

### Balance
`sim/tests/hero_matrix_extra.gd` is a round-robin harness written for this pool, since Agent W's
`sim/tests/hero_matrix.gd` did not exist yet. It runs duels and equal-cost hero-plus-army fights (1500 per side, the
hero plus a mirrored ant soldier and spitter army) at levels 1, 5 and 10, with both sides swapped. Heroes spend
their points (ultimate first, then the lowest rank) and cast whatever is ready. It exits 1 if an extra hero
is below 35% or above 65% win rate in any cell. Run it with
`godot --headless --path client -s res://sim/tests/hero_matrix_extra.gd [-- --levels 5 --modes duel --only <id>]`.

**Status: not tuned yet.** The user asked for no more test or balance runs because they overload the machine, so the
matrix has only ever produced one cell: the Bullet Ant at 79.5% in level 5 duels. Based on that cell alone, the
agility melee heroes (Bullet Ant, Trapdoor Ambusher, Stone Burrower and Wasp Executioner) got a weaker base attack
(2 damage every 1.3 s). The Bullet Ant also got a smaller Agony Sting, Rage and Lingering Venom. The rest is
tuned by budget only: the same attribute templates, about 60-90 nuke damage per rank-1 regular ability, and
ultimates of 100-150 s. Run the matrix when the machine is free and tune the out-of-band heroes.

## Hero house (stage 1)

- **Roles.** Every hero has `hero_role` (eco, tank, fighter, assassin, support, caster, summoner, builder) and a
  one-line `role_text`; `tools/hero_roles.py` proposes missing ones and `--check` fails when a race's hero building
  lacks an eco hero or offers only one role. The summon buttons, the avatar column and the portrait show the role
  badge (client/scripts/ui/hero_role_badge.gd); F12 help has the legend. Summon tooltips list the three key spells.
- **Early heroes.** The hero building is tier 1, cheap and quick (45 s at most); the first hero is summoned at tier 1,
  the second needs tier 2 (faction `hero_tiers` [1, 2]); at most 2 heroes (`max_heroes` 2, Rules `hero_limit` 2).
  First hero about 450 resources (3 to 4 basic soldiers), 45 to 55 s; revive scales with level and is never lost.
- **Eco hero.** The shared Dung Beetle Forager (tier 1) is offered by every race's hero building: Bounty Aura (+20 %
  gathering and building, +5 % per rank, stats `gather` and `build`), Packed Dung (heals units and repairs
  buildings), Dung Ball (damage and knockback: push foes into fire or a surround), Rich Soil, Great Haul (ultimate).
- **Hero research** (data/upgrades `<race>_hero_*`, at the hero building, sim/research.gd): Vigor (HP, regen), Might
  (damage, armor), Mastery (cooldowns), Recall (revive cost and time), Aura (radius), Ascension. Ascension I opens
  the level 5 hybrid form, Ascension II the level 10 apex form; both need the base at tier 2 (`base_tier_2`). A hero
  that reaches a form level without it waits ("Needs Ascension I") and evolves when the research finishes.
- **First hero at the main base.** Every race's main base (T1 and T2) lists its heroes and has a Summon Hero page
  (H on the base card): the first hero needs no altar. The second hero needs base tier 2 and is summoned at the hero
  building (decision: the base summons only the first, `heroes.summon_error`). Heroes revive at the base or the hero
  building; hero research stays at the hero building. The bot summons its first hero at its base.
