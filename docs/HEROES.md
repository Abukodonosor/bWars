# Heroes

How heroes level, grow, evolve and unlock new things. All numbers live in `data/heroes/*.json`
(schema `schema/hero.schema.json`); the sim (`sim/heroes.gd`) only runs generic rules. Abilities, casting and
events are in `docs/ABILITIES.md`.

## Levels, XP and skill points
- Levels 1 to 10 (`max_level`). `xp.table` holds the total XP for levels 2..10; both Mothers use the WC3 curve
  200, 500, 900, 1400, 2000, 2700, 3500, 4400, 5400 (each step costs 100 more than the last).
- XP comes from kills, split evenly between the killer's heroes within `xp.radius` of the victim. A unit gives its
  `xp` field, else `unit_base + unit_per_tier * (tier - 1)`; a hero gives `hero_per_level * its level`; neutral
  creeps give `creep_percent` of that.
- Level-difference falloff: XP drops `level_falloff_percent` per level the hero is above the victim (unit level =
  its `level` field, else its tier), never below `min_percent`. With 10% and 20%, a level 10 hero farming tier 1
  creeps gets 20%, so creep camps carry a hero early, not to the cap.
- One skill point per level (10 in total). Regular abilities have 3 ranks at hero levels 1/3/5
  (`ability_level_step` 2); the ultimate has 3 ranks at 6/8/10 (`ultimate_level`). That is 12 ranks for
  10 points: every build skips two ranks, and choosing which is the build.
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
