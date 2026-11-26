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

The Mantis is not a spider: it is an allied hunter the Silk Court calls from its Matriarch Shrine. It
trains, levels and revives like a faction hero; the flag only drives text and the hero card ("Allied hero").

### Centipede Swarm (Hollow Swarm), altar `centipede_altar` (on `feat/centipede-faction`)

| hero | id | bug | primary | element / time | role |
|---|---|---|---|---|---|
| Centipede Warlord | `hero_centipede_warlord` | *Scolopendra* | AGI | (Agent R) | lives on `feat/centipede-faction` |
| House Centipede Blade-dancer | `hero_house_centipede_bladedancer` | *Scutigera coleoptrata* | AGI | water / nocturnal | fastest hero: flicker strike, leg whirl, thousand cuts |
| Symbiote Mother | `hero_symbiote_mother` | fungus-symbiote broodmother | INT | earth / nocturnal | healer: life transfer, spore bloom, parasite leech |

**Depends on the centipede faction.** `feat/centipede-faction` is not merged, so the two new heroes ship
here as `data/heroes/*.json` with `"pending_faction": true`: the validator accepts their missing faction
file and nothing produces them yet. When the faction merges: drop the flag, add both ids to
`data/factions/centipedes.json` `heroes` and to `centipede_altar` `produces`, set `max_heroes` 3 and
`hero_tiers`, and give them the Warlord's `circadian` block style (see Day and night below).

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
