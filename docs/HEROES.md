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
