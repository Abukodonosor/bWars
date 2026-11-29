# Unit roster: Colony and Silk Court (Agent Q)

The full fighting roster for the two implemented factions. Agent G models from the visual briefs, Agent O
draws icons from the id lists at the end, and `data/` holds the numbers. Ids are stable once listed
here; rename the display `name` instead.

**Rules this roster follows**
- **Mutation is how fighters are made.** A worker (or an existing fighter, for chain mutations) walks
  into a building and comes out as the new unit (`data/mutations/`). The building decides the path; a
  mutation's `requires` gates its tier.
- **WC3-style variety.** Each faction has **9 combat types** (T1: 2, T2: 4, T3: 3) plus a capital, two
  healers (Agent K) and a worker that heals. Every type has a mechanic of its own, not just stats.
- **Pace.** All numbers are on the halved-HP, x0.8 cooldown pace in docs/BALANCE_NOTES.md ("Game speed and
  pace"). Costs are totals: worker plus every mutation on the way.
- **Identity.** Colony is a cheap swarm with chain mutations (1-2 supply, many bodies, Soldiers become
  Majors or Bullet Ants). Silk Court has fewer, pricier units (2-3 supply) that control the fight with
  slows, roots, traps and ambush.
- **Day and night.** Ants are diurnal (+10% damage and speed by day, -10% at night) and spiders nocturnal
  (the reverse), using the `circadian` block from feat/day-night (merged into this branch).

## Siege first: catapult units (priority for Agent G)

The catapults are the first units to model. Their ids are fixed. Both are in data now with their
mutation buildings, and the third is reserved for a faction that has no data pack yet.

| id | faction | status | mutates in | from | total cost | tier | what it is |
|---|---|---|---|---|---|---|---|
| `ant_bombardier_beetle` | Colony | in data | `ant_beetle_pen` | `ant_worker` | 140/140 | 3 | The ant acid catapult beetle. It lobs a shell of boiling acid in a high arc: 80 acid with a 2.2 splash (full damage in the core, 50% at the edge), +30% against structures on top of acid's 150%. Range 10, min range 3.5, 5 s reload. One shell kills workers and spiderlings. Slow (2.4) and fragile (200 hp, no armor). |
| `spider_silk_slinger` | Silk Court | in data | `spider_brood_throne` | `spider_spiderling` | 170/170 | 3 | The silk-sling catapult. It slings silk-wrapped stone in a high arc: 85 chitin with a 2.2 splash (50% at the edge), +30% against structures, and the hit area is slowed 15% for 2 s. Range 10, min range 3.5, 5 s reload. Slow (2.3) and fragile (190 hp). |
| `hollow_centipede_mortar` | Hollow Swarm | **reserved id, design only** | (Hollow Swarm pack) | (Hollow Swarm worker) | - | 3 | Later: a long centipede with a mortar segment that shells from range. No data until the Hollow Swarm faction pack exists. Model it only once that is scheduled. |
| `hollow_barb_flinger` | Hollow Swarm | **reserved id, design only** | (Hollow Swarm pack) | (Hollow Swarm worker) | - | 2 | Later: the centipede archer, flinging barbs from its tail segments. |

**What makes them catapults in the sim.** Each has a ranged attack with `trajectory: ballistic`. The
shell is aimed at the ground point where the target stood and lands there after a flight time of distance
/ `projectile_speed` (8). It misses a target that moved off the spot and never hits flyers. The attack also
has `min_range: 3.5` (no shots at anything closer, so melee that gets inside kills them), `splash_radius:
2.2` with `splash_falloff: 50`, and `bonus_vs: {"structure": 130}` (bonus_vs keys may name an armor type).
For the client, projectiles expose `trajectory`, `launch_pos`, `aim`, `flight_ticks`, `elapsed`,
`arc_height` (4) and `progress_milli()`, and `projectile_spawned` / `projectile_impact` carry
`trajectory`, `arc_height` and `flight_ticks`. Draw the shell at height `4 * arc_height * p * (1 - p)` over
the ground line from `launch_pos` to `aim`. Use `attacker_type` to pick the projectile model (acid shell or
silk ball).

**Devastating but fair (checked by the balance matrix).** Each catapult kills a Spitter Mound from outside
the tower's range without taking damage, and shells a clump of Weavers, Spitters or Majors that holds its
ground without losing anything. Equal-cost Yellow Runners, Wolf Spiders, Alates and Balloon Bombers wipe
the catapults out (each catapult keeps at most 30% of its value on average), and so do Soldiers that
reach them. Catapults are cost-efficient only against static defense and slow or holding clumps.

**Model briefs:** see the `ant_bombardier_beetle` and `spider_silk_slinger` rows in the visual brief tables
below. The Bombardier is a squat beetle with a mortar-like tail turret that vents steam when it fires.
The Slinger is a heavy spider anchored on its rear legs, drawing back a silk sling loaded with a glowing
silk ball.

## Tech trees

```
COLONY (ants)                                              SILK COURT (spiders)
T1  Chitin Forge   worker  -> Soldier                      T1  Ambush Burrow  spiderling -> Trapdoor
    Venom Nest     worker  -> Spitter (Red: Ember Nest      T1  Silk Loom      spiderling -> Weaver
                              -> Fire Spitter)
    Fungus Garden  worker  -> Nurse (healer, Agent K)          Cocoon Larder  spiderling -> Silk Healer (Agent K)
T2  (Evolution Spire)                                      T2  (Evolution Spire)
    Caste Chamber  Soldier -> Major          (not Yellow)      Venom Den      spiderling -> Widow
    Chitin Forge   worker  -> Burster                          Ambush Burrow  spiderling -> Wolf Spider
    Evolution Spire worker -> Resin Layer                      Silk Loom      Weaver     -> Snare Weaver   (chain)
    Royal Altar    worker  -> Alate (air)                      Venom Den      spiderling -> Balloon Bomber (air)
    Evolution Spire worker -> Thorn Archer (rapid, AA)         Silk Loom      spiderling -> Needle Spinner (rapid, AA)
    Caste Chamber  worker  -> Jelly Carrier (Agent K)          Evolution Spire spiderling -> Cocoon Tender (Agent K)
    Yellow: Tunnel Network worker -> Runner
T3  (Beetle Pen)                                           T3  (Brood Throne)
    Beetle Pen     worker  -> Bombardier Beetle                Brood Throne   spiderling -> Silk Slinger
    Chitin Forge   Soldier -> Bullet Ant     (chain)           Venom Den      Widow      -> Spitting Spider (chain)
    Royal Altar    worker  -> Herald                           Matriarch Shrine spiderling -> Orb Weaver
    Evolution Spire Thorn Archer -> Thorn Marksman (chain)     Silk Loom      Needle Spinner -> Needle Storm (chain)
    Evolution Spire Thorn Archer -> Thorn Volleyer (chain)
    Beetle Pen     worker  -> Rhino Beetle (capital)           Brood Throne   spiderling -> Giant Tarantula (capital)
```

T2 mutations require the Evolution Spire, T3 ones the Beetle Pen / Brood Throne (`requires` on the
mutation). Yellow Ants keep every new unit: Bullet Ants come from their Soldiers at the Chitin Forge, which
they still have.

## Roles at a glance

| role | Colony | Silk Court |
|---|---|---|
| A tank (plating) | Major (Shield Wall) | Giant Tarantula (capital), Trapdoor (bulk) |
| A bruiser / charger | Soldier (Charge: dash, stun, shove) | Wolf Spider (Pounce: leap and stun) |
| A skirmisher / raider | Yellow Runner (species) | Wolf Spider |
| A berserker / aggressor | Bullet Ant (Frenzy + Last Stand) | Wolf Spider (fast, burst) |
| A ambusher | - | Trapdoor (Burrow, double first strike) |
| A kamikaze | Burster (acid blast on contact, burst on death) | Balloon Bomber (air, poison blast, web burst on death) |
| B ranged | Spitter (acid arc) / Fire Spitter (Red) | Weaver (slowing web shot), Widow (poison) |
| B archer, rapid | Thorn Archer (fast straight thorns, x2 vs air) | Needle Spinner (fast straight needles, x2 vs air) |
| B archer, heavy / sniper | Thorn Marksman (60 per shot, range 8) | Spitting Spider (70 per shot, range 8.5, glue pin) |
| B archer, volley | Thorn Volleyer (Thorn Barrage: 7 lobbed thorns) | Needle Storm (Needle Barrage: 6 lobbed needles) |
| B anti-air | Thorn Archer, Alate (+50% vs air), Spitter | Needle Spinner, Weaver, Widow, Spitting Spider |
| C siege / catapult | Bombardier Beetle (ballistic acid shell, min range, falloff splash, x1.3 vs buildings) | Silk Slinger (ballistic silk ball, min range, falloff splash, slow) |
| D traps and fluids | Resin Layer (Sticky Resin pool, Acid Pool) | Snare Weaver (Web Trap, Silk Snare) |
| E healers | Nurse, Jelly Carrier, Worker Healing Spit (Agent K) | Silk Healer, Cocoon Tender (Agent K) |
| F buffer / banner / scout | Herald (War Pheromone aura, Alarm Pheromone) | Orb Weaver (Orb Web aura: allies hit harder, enemies attack slower) |
| G air | Alate | Balloon Bomber |
| H elite / capital | Bullet Ant (elite), Rhino Beetle (capital) | Spitting Spider (elite), Giant Tarantula (capital) |

## Colony (ants)

Costs are food/minerals in total. Time is the last mutation's seconds. Speed is world units per game
second. Attack: kind, damage type, damage / cooldown. Armor type in brackets.

<!-- roster:ants:start -->
| id | role | tier | building | source | cost | supply | time | hp | armor | attack | range | speed | abilities | good against | bad against |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| ant_worker | worker, heals | 1 | ant_hive | - | 50/0 | 1 | 12 | 60 | 0 (light) | melee bite 6/1.2 | 0.9 | 3 | ant_healing_spit | - | everything |
| ant_soldier | bruiser, charger | 1 | ant_chitin_forge | ant_worker | 90/50 | 1 | 20 | 185 | 2 (medium) | melee bite 15/0.95 | 0.9 | 3.15 | ant_soldier_charge | light units, siege, casters | kiting ranged, splash |
| ant_spitter | ranged | 1 | ant_venom_nest | ant_worker | 90/70 | 1 | 21 | 120 | 0 (light) | ranged acid 16/1.3, splash 0.6 | 4.5 | 3 | ant_spitter_acid_arc | melee that walks in, buildings, air | Trapdoor, Wolf, Bursters |
| red_fire_spitter | ranged (Red) | 1 | red_ember_nest | ant_worker | 95/70 | 1 | 21 | 135 | 0 (light) | ranged acid 14/1.1, splash 1 | 3.5 | 3 | red_burning_venom | clumped light units | range, armor |
| ant_major | tank | 2 | ant_caste_chamber | ant_soldier | 160/190 | 2 | 28 | 400 | 4 (armored) | melee chitin 29/1.2 | 1 | 2.9 | ant_major_shield_wall, ant_major_war_cry | pierce ranged, melee lines | poison, kiting, Bombardier splash |
| yellow_runner | raider (Yellow) | 2 | yellow_tunnel_network | ant_worker | 100/60 | 1 | 18 | 200 | 1 (light) | melee bite 17/0.8 | 0.9 | 4.4 | - | workers, siege, healers | armored, slows |
| ant_burster | kamikaze | 2 | ant_chitin_forge | ant_worker | 85/45 | 1 | 12 | 140 | 0 (light) | melee acid 46/1, splash 2, self-destructs | 0.3 | 3.7 | ant_burster_detonate, ant_burster_death_burst | clumps, buildings, static defense | spread armies, ranged fire, slows |
| ant_resin_layer | trapper, fluids | 2 | ant_mutation_tower | ant_worker | 90/60 | 1 | 20 | 130 | 0 (light) | ranged acid 14/1.5 | 4 | 2.9 | ant_sticky_resin, ant_acid_pool | chasers, melee rushes, chokes | ranged out of reach, air |
| ant_alate | air, anti-air | 2 | ant_royal_altar | ant_worker | 110/90 | 2 | 22 | 120 | 0 (light) | ranged pierce 13/1, x1.5 vs air | 3.5 | 3.6 | ant_nuptial_flight, carry_load, carry_drop, ant_alate_lure | air, melee-only armies, raids | anti-air ranged (Weaver, Widow), armored |
| ant_bombardier_beetle | siege, catapult | 3 | ant_beetle_pen | ant_worker | 180/180 | 3 | 32 | 200 | 0 (medium) | ranged acid 92/5, x1.3 vs structure, ballistic, splash 2.2 (50% at edge) | 3.5-10 | 2.4 | ant_boiling_spray | buildings, towers, slow or holding clumps | fast flankers, air, melee inside 3.5 |
| ant_bullet_ant | berserker | 3 | ant_chitin_forge | ant_soldier | 135/125 | 2 | 24 | 240 | 1 (medium) | melee poison 24/1 | 0.9 | 3.4 | ant_bullet_frenzy, ant_bullet_last_stand | light and medium units, healers | armored, slows, kiting |
| ant_herald | buffer, banner, scout | 3 | ant_royal_altar | ant_worker | 130/140 | 2 | 24 | 200 | 1 (light) | melee bite 7/1.2 | 0.9 | 3 | ant_war_pheromone, ant_alarm_pheromone | makes a swarm win | alone; focus it |
| ant_thorn_archer | archer, rapid, anti-air | 2 | ant_mutation_tower | ant_worker | 90/50 | 1 | 18 | 130 | 0 (light) | ranged pierce 8/0.55, x2 vs air, direct | 6.5 | 3.1 | - | air, light units, Bursters | armored units, splash, Balloon Bombers |
| ant_thorn_marksman | archer, heavy | 3 | ant_mutation_tower | ant_thorn_archer | 120/100 | 2 | 22 | 160 | 0 (light) | ranged pierce 76/3, direct | 8 | 2.9 | - | catapults, casters, healers | fast melee, swarms |
| ant_thorn_volleyer | archer, volley | 3 | ant_mutation_tower | ant_thorn_archer | 140/130 | 2 | 22 | 150 | 0 (light) | ranged pierce 10/1.1, direct | 5.5 | 3 | ant_thorn_barrage | clumps, slow and holding groups | units that keep moving, divers |
| ant_rhino_beetle | capital, siege | 3 | ant_beetle_pen | ant_worker | 320/440 | 6 | 70 | 580 | 5 (armored) | melee chitin 52/2, splash 1 | 1.5 | 2.5 | ant_beetle_charge | armored, buildings, clumps | kiting, poison swarms |
| ant_nurse | healer, single | 1 | ant_house | ant_worker | 90/60 | 1 | 18 | 80 | 0 (light) | melee bite 4/1.5 | 0.8 | 2.8 | ant_nurse_spit | rewards focus fire on one tank | being focused |
| ant_jelly_carrier | healer, area | 2 | ant_caste_chamber | ant_worker | 80/50 | 1 | 24 | 100 | 1 (light) | melee bite 4/1.5 | 0.8 | 2.6 | ant_jelly_pulse | clumped armies | splash, Bursters |
<!-- roster:ants:end -->

Summoned ground effects (no cost or supply, `invulnerable`, `ground_effect`, timed life):
`ant_resin_pool` (Sticky Resin: enemies inside -50% speed, -25% attack speed, 12 s) and `ant_acid_puddle`
(Acid Pool: 14 damage a second to enemies inside, 8 s).

### Colony visual briefs (silhouette first; team colour on chitin plates; amber `#ffb347` glow)

| id | brief |
|---|---|
| ant_burster | Small worker-sized ant with a hugely swollen, translucent green-yellow gaster (two thirds of its length) sloshing with acid; thin legs, head low. Glow pulses faster as it closes in. Red: ember-orange gaster with cracks. |
| ant_resin_layer | Hunched ant carrying a resin sac like a backpack, a dripping amber nozzle at the abdomen tip, and trails of amber goo behind it. Amber and acid-green glows. Ground effects: a flat glossy amber puddle with bubbles (resin pool) and a hissing green puddle with fumes (acid puddle). |
| ant_alate | Winged queen-caste ant: two pairs of long glassy wings with dark veins, slim body, hovering at low flight height. Team colour on the thorax plate. Wings shimmer amber. |
| ant_bombardier_beetle | The acid catapult beetle. Squat round beetle (not an ant) with a dark blue-black shell and orange bands; a big turret-like abdomen tip that points up and back like a mortar. Steam vents puff at the tail when it fires. Thin legs and no plating read as fragile next to the Rhino. Team colour on the wing-case stripes. Projectile: a glowing green-yellow acid shell on a high arc, with a big splash decal. |
| ant_thorn_archer | Lean worker-sized ant with a bundle of plant thorns strapped along its back and long forward mandibles that hold a thorn like a nocked arrow. Quick flicking pose. Team colour on the thorax band. Projectile: a thin straight thorn. |
| ant_thorn_marksman | Taller archer ant braced on its rear legs, with one very long barbed thorn held in elongated mandibles like a drawn longbow; a small resin eyepiece over one eye. Projectile: a long barbed thorn. |
| ant_thorn_volleyer | Stocky archer ant carrying a bulging quiver-sac of thorns on its gaster that it tips upward to loose volleys. Projectile: a cluster of small thorns on a high arc. |
| ant_bullet_ant | Tall, rangy, dark red-black ant with oversized mandibles and a long stinger curling forward; spiky silhouette, no plating. Veins glow hot red when frenzied. |
| ant_herald | Upright ant carrying a pheromone "banner": a waving leaf frond on its back, tipped with glowing pheromone droplets; long antennae held high. Gold-amber glow, team colour on the frond. |

## Silk Court (spiders)

<!-- roster:spiders:start -->
| id | role | tier | building | source | cost | supply | time | hp | armor | attack | range | speed | abilities | good against | bad against |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| spider_spiderling | worker | 1 | spider_nest | - | 60/0 | 1 | 13 | 75 | 0 (light) | melee bite 7/1.1 | 0.9 | 2.85 | spider_silk_patch | - | everything |
| spider_trapdoor | ambusher | 1 | spider_ambush_burrow | spider_spiderling | 110/70 | 2 | 24 | 255 | 2 (medium) | melee bite 28/1.3, x1.25 vs ranged | 0.9 | 3.15 | spider_burrow | ranged backlines, chasers | armored, detection, splash |
| spider_weaver | ranged, slow | 1 | spider_silk_loom | spider_spiderling | 100/50 | 2 | 22 | 165 | 1 (light) | ranged pierce 17/1.35 | 5 | 2.95 | spider_web_shot | melee (kites with the slow), air | armored, divers |
| spider_widow | ranged poison | 2 | spider_venom_den | spider_spiderling | 140/140 | 3 | 32 | 280 | 1 (medium) | ranged poison 36/1.45 | 4 | 3 | spider_neurotoxin | light swarms, workers | armored, buildings |
| spider_wolf | charger, flanker | 2 | spider_ambush_burrow | spider_spiderling | 130/100 | 2 | 22 | 250 | 1 (medium) | melee bite 25/1.1 | 0.9 | 3.6 | spider_wolf_pounce | ranged, siege, casters | armored tanks, traps |
| spider_snare_weaver | trapper | 2 | spider_mutation_tower | spider_weaver | 120/100 | 2 | 20 | 170 | 0 (light) | ranged pierce 10/1.4 | 5 | 2.95 | spider_lay_web_trap, spider_silk_snare, spider_spin_web_sheet | chasers, melee rushes, raiders | ranged, air |
| spider_balloon_bomber | kamikaze, air | 2 | spider_venom_den | spider_spiderling | 75/35 | 1 | 14 | 70 | 0 (light) | melee poison 63/1, splash 2, self-destructs | 0.5 | 3.2 | spider_balloon_detonate, spider_balloon_web_burst | clumps, melee-only armies | anti-air, spread armies |
| spider_spitting_sniper | sniper | 3 | spider_mutation_tower | spider_widow | 160/180 | 3 | 26 | 240 | 0 (light) | ranged pierce 81/2.8 | 8.5 | 2.8 | spider_glue_spit | casters, healers, siege, heroes | divers, swarms, armored |
| spider_silk_slinger | siege, catapult | 3 | spider_siege_loom | spider_spiderling | 190/190 | 3 | 32 | 190 | 0 (medium) | ranged chitin 98/5, x1.3 vs structure, ballistic, splash 2.2 (50% at edge) | 3.5-10 | 2.3 | spider_sticky_payload, spider_flash_silk | buildings, towers, slow or holding clumps | fast flankers, air, melee inside 3.5 |
| spider_orb_weaver | buffer, control | 3 | spider_shrine | spider_spiderling | 110/80 | 3 | 26 | 260 | 1 (medium) | ranged pierce 12/1.4 | 4.5 | 2.7 | spider_orb_web | makes a few units win | alone; focus it |
| spider_needle_spinner | archer, rapid, anti-air | 2 | spider_silk_loom | spider_spiderling | 110/60 | 2 | 20 | 150 | 0 (light) | ranged pierce 10/0.6, x2 vs air, direct | 6 | 2.95 | - | air, light units, raiders | armored units, splash |
| spider_needle_storm | archer, volley | 3 | spider_mutation_tower | spider_needle_spinner | 150/120 | 3 | 22 | 200 | 1 (medium) | ranged pierce 12/1.2, direct | 5.5 | 2.8 | spider_needle_barrage | clumps, slow and holding groups | units that keep moving, divers |
| spider_giant_tarantula | capital | 3 | spider_brood_throne | spider_spiderling | 300/400 | 7 | 75 | 600 | 4 (armored) | melee chitin 57/1.9, splash 0.9 | 1.2 | 2.6 | spider_tarantula_stomp, spider_tarantula_challenge | armored, clumps | kiting, poison swarms |
| spider_silk_healer | healer, single | 1 | spider_house | spider_spiderling | 100/50 | 1 | 20 | 90 | 0 (light) | melee bite 4/1.5 | 0.8 | 2.8 | spider_silk_wrap | rewards focus fire | being focused |
| spider_cocoon_tender | healer, area | 2 | spider_mutation_tower | spider_spiderling | 110/70 | 1 | 26 | 110 | 1 (light) | melee bite 4/1.5 | 0.8 | 2.5 | spider_regen_cocoon | clumped armies | splash, Balloon Bombers |
<!-- roster:spiders:end -->

Summoned ground effect: `spider_snare_trap` (Web Trap: a hidden web on the ground that bites the first
enemy to step on it for 35 poison splash and roots everyone within 1.6 for 2.5 s, then is spent; lasts 40 s).

### Silk Court visual briefs (silk, stone, bone; team colour on silk threads; violet `#9b7bff`, teal `#4fe3d0`, venom `#7dff6a`)

| id | brief |
|---|---|
| spider_wolf | Low, broad, hairy hunting spider with banded grey-brown legs, two big forward eyes that glow violet, crouched to spring. Team colour on a silk band round the abdomen. |
| spider_snare_weaver | Long-legged weaver with a silk-spool abdomen and coils of teal thread wrapped around its front legs like lassos. Ground effect: a flat radial web with beaded teal droplets, barely visible (spider_snare_trap). |
| spider_balloon_bomber | Tiny spiderling hanging under a puff of silk threads (ballooning), abdomen swollen and glowing venom green. Bobbing flight at low height. |
| spider_spitting_sniper | Spitting spider (Scytodes): high domed cephalothorax like a cannon turret, thin long legs, spotted pale and black. Teal glue glow at the fangs. Stands still and tall when aiming. |
| spider_silk_slinger | The silk-sling catapult. Long-legged spider anchored by four rear legs, front legs drawing back a taut silk sling loaded with a glowing silk-wrapped stone (catapult arm). Thin, exposed body: fragile. Teal glow on the sling. Projectile: a silk ball on a high arc, leaving sticky strands where it lands. |
| spider_needle_spinner | Slender spider with a spinneret turret on the abdomen that fires hardened silk needles; front legs raised to aim. Teal needle glow. Projectile: a thin straight needle. |
| spider_needle_storm | Bulkier needle spider with a fan of needles bristling from its abdomen like quills, which it fires upward in a spray. Projectile: a cluster of needles on a high arc. |
| spider_orb_weaver | Bright, spiky-abdomen orb weaver (Gasteracantha-like) carrying a small round orb web between its legs like a standard. Violet glow at the web hub, team colour in the spiral. |

## Abilities (new)

Placeholders in tooltips follow `{name}` for numbers the client fills in (vocabulary in docs/TEXT_STYLE.md,
Agent N, feat/game-text). Charges are mana: each cast costs a slice of a small pool that refills slowly.

| id | unit | cast | effect | tags |
|---|---|---|---|---|
| ant_burster_detonate | ant_burster | passive on attack | Its strike is the blast; it dies doing it. | kamikaze |
| ant_burster_death_burst | ant_burster | passive on death | 25 damage to enemies within 1.8, also when shot down. | kamikaze, death_burst |
| red_burster_ember_burst | ant_burster (Red) | passive on death | 15 damage and a 6/s burn for 4 s within 1.6. | kamikaze, fire |
| ant_sticky_resin | ant_resin_layer | point, 6 range, autocast, 30 mana, 1.5 s cd | Summons a resin pool (r 2.0, 12 s): enemies inside -50% speed, -25% attack speed. | fluid, slow, ground_effect |
| ant_acid_pool | ant_resin_layer | point, 6 range, 35 mana, 2 s cd | Summons an acid puddle (r 1.8, 8 s): 14 damage a second inside. | fluid, dot, ground_effect |
| ant_nuptial_flight | ant_alate | self, 20 s cd | +60% speed for 4 s: dive in, or escape. | air, mobility |
| ant_boiling_spray | ant_bombardier_beetle | self r 2.2, 16 s cd | 12 damage and a 1.5 shove to enemies hugging it (inside its min range). | siege, self_defense |
| ant_bullet_frenzy | ant_bullet_ant | passive on attack | +10% attack speed and +5% speed per hit, 4 stacks, 3 s. | berserker |
| ant_bullet_last_stand | ant_bullet_ant | aura on self | Below 50% HP: +40% damage. | berserker, low_hp |
| ant_war_pheromone | ant_herald | aura r 5 | Allies: +15% attack speed, +10% speed. | buffer, aura |
| ant_alarm_pheromone | ant_herald | self r 6, 25 s cd | Allies +15% damage for 6 s, reveals the area. | buffer, scout |
| spider_wolf_pounce | spider_wolf | unit, 5 range, autocast, 10 s cd | Leaps onto the target: 20 damage, 0.6 s stun. | charger, dash |
| spider_lay_web_trap | spider_snare_weaver | point, 6 range, 30 mana, 1 s cd | Lays a hidden web trap (spider_snare_trap) for 40 s. | trap, ground_effect |
| spider_snare_trap_bite | spider_snare_trap | passive on attack | 35 poison splash, roots enemies within 1.6 for 2.5 s, and spends the trap. | trap, root |
| spider_silk_snare | spider_snare_weaver | point r 2.0, 6 range, autocast, 40 mana, 12 s cd | Root 1 s, then -30% speed for 3 s. | trap, root, slow |
| spider_balloon_detonate | spider_balloon_bomber | passive on attack | Its strike is the blast; it dies doing it. | kamikaze |
| spider_balloon_web_burst | spider_balloon_bomber | passive on death | Enemies within 2.0: -50% speed for 3 s, also when shot down. | kamikaze, slow, death_burst |
| spider_glue_spit | spider_spitting_sniper | passive on attack | Roots the target for 1 s. | sniper, root |
| spider_sticky_payload | spider_silk_slinger | passive on attack | Enemies within 1.6 of the hit: -15% speed for 2 s. | siege, slow |
| ant_thorn_barrage | ant_thorn_volleyer | point r 2.5, 9 range, autocast, 12 s cd | 7 ballistic thorns spread over the area, 26 pierce each in a 1.0 splash. | archer, volley, barrage |
| spider_needle_barrage | spider_needle_storm | point r 2.5, 9 range, autocast, 12 s cd | 6 ballistic needles spread over the area, 32 pierce each in a 1.0 splash. | archer, volley, barrage |
| spider_orb_web | spider_orb_weaver | aura r 5 | Allies +15% damage; enemies -15% attack speed. | buffer, aura, control |

## Counter rules (what must stay true)

Checked by `sim/tests/balance_matrix.gd` (see "Balance matrix" below) and the mechanic tests in
`sim/tests/test_roster.gd`.

1. **Melee beats siege and casters.** Soldiers and Wolves that reach a Bombardier or Slinger kill it:
   min range 3 leaves it helpless up close.
2. **Ranged beats melee that is kited or slowed.** Weavers (slow) beat Soldiers at equal cost.
3. **Siege beats buildings and static defense.** A Bombardier pair kills a Spitter Mound from outside its
   range with no losses; the same money in Soldiers loses units doing it.
4. **Kamikaze beats clumps, not spread armies.** Bursters win against a clump and lose against the same
   army spread out.
5. **Traps punish chasing.** A chasing melee group that runs over webs and resin loses to the same group
   that does not chase.
6. **Healers reward focus fire.** A healed army beats the same army without a healer when the enemy
   spreads its damage; focusing the healer first removes the advantage.
7. **Air beats melee-only, anti-air beats air.** Alates beat Soldiers; Weavers, Spitters and rapid archers
   beat Alates; Spitters and Alates beat Balloon Bombers (a kamikaze beats a clump of light archers).
8. **Catapults are devastating but fair.** Fast melee flankers (Runner, Wolf) and air (Alate, Balloon
   Bomber) wipe them out. They are cost-efficient only against static defense and slow or holding clumps.
9. **Volleys punish clumps.** A barrage hurts a clumped group much more than the same group spread out.

## Balance matrix and cost efficiency

From `sim/tests/balance_matrix.gd` (full mode, run of tuning round 22, the last complete run; how it
works and the tuning rounds are in docs/BALANCE_NOTES.md, "Unit roster and the balance matrix").
**Win rate** is the unit's army (the unit as 50% of the budget; supports, healers and kamikazes 25%;
next to its faction's T1 escort) against every other unit's army of equal cost, at 800, 1200 and 1600
resources. The suite fails outside 30-70%. Per-unit DPS, eHP and power/cost² come from
`sim/tests/balance_report.gd`.

**Status:** round 22 had one failure, spider_widow win rate 72% within 30-70%. Round 23 lowered Widow damage 32 -> 31 to fix it,
but that run was stopped before it finished (the user stopped all test and balance runs), so round 23 is
**not verified**. Re-run the full matrix before merging.

| unit | win rate |
|---|---|
| ant_nurse | 39% |
| ant_soldier | 63% |
| ant_spitter | 60% |
| red_fire_spitter | 66% |
| ant_alate | 47% |
| ant_burster | 48% |
| ant_jelly_carrier | 33% |
| ant_major | 69% |
| ant_resin_layer | 39% |
| ant_thorn_archer | 31% |
| yellow_runner | 60% |
| ant_bombardier_beetle | 62% |
| ant_bullet_ant | 39% |
| ant_herald | 54% |
| ant_rhino_beetle | 67% |
| ant_thorn_marksman | 46% |
| ant_thorn_volleyer | 36% |
| spider_silk_healer | 53% |
| spider_trapdoor | 55% |
| spider_weaver | 38% |
| spider_balloon_bomber | 66% |
| spider_cocoon_tender | 54% |
| spider_needle_spinner | 51% |
| spider_snare_weaver | 38% |
| spider_widow | 72% |
| spider_wolf | 49% |
| spider_giant_tarantula | 46% |
| spider_needle_storm | 41% |
| spider_orb_weaver | 61% |
| spider_silk_slinger | 34% |
| spider_spitting_sniper | 36% |

Rock-paper-scissors-plus matrix (row army vs column army, win %; column codes are faction initial + the
last word of the id, e.g. SSN = spider_spitting_sniper):

```
                         ANU ASO ASP RSP AAL ABU ACA AMA ALA AAR YRU ABE AAN AHE ABE AMA AVO SHE STR SWE SBO STE SSP SWE SWI SWO STA SST SWE SSL SSN   rate
ant_nurse                  -   0  33  33 100  67  67  33 100  33  33   0  67   0  67   0  67   0  67  33   0  33   0  67   0 100  33   0  67  67   0    39%
ant_soldier              100   -  67  33   0   0  33   0  33 100  33   0 100  67  67 100  67  67  33  67  67  67 100 100 100  67 100 100  67  67 100    63%
ant_spitter               67  33   -  67 100 100 100 100 100  67 100   0 100 100  33   0  33  67  33  67   0  33  67  67  33  33  67  67  33  67  67    60%
red_fire_spitter          67  67  33   - 100 100  33 100 100  67 100  17 100  67  67  67  67  33 100  67   0   0  67  67  33 100 100 100  67  33  67    66%
ant_alate                  0 100   0   0   -   0   0 100 100   0 100 100 100  33  67 100  67  67 100   0   0   0   0   0   0 100 100  67   0 100   0    47%
ant_burster               33 100   0   0 100   -  33  33 100  33  33  33  33  33  33  67 100  33  33  67   0  67  33  33  33  67  67  67   0  67 100    48%
ant_jelly_carrier         33  67   0  67 100  67   -  33  67   0   0  33  33   0  67   0  67   0  33  33  33   0   0  33   0  33  33  33  33  67  33    33%
ant_major                 67 100   0   0   0  67  67   -  67 100  33  33  67  33  33 100 100 100  67 100  33 100 100 100  67  67 100 100 100  67 100    69%
ant_resin_layer            0  67   0   0   0   0  33  33   -  67  67   0  67  67  33   0  67  67  33  67   0   0  67 100  33  33  67  67  33   0 100    39%
ant_thorn_archer          67   0  33  33 100  67 100   0  33   -  33   0  33  67   0  33  33   0   0  33   0  67   0  67   0  33   0  33   0   0  67    31%
yellow_runner             67  67   0   0   0  67 100  67  33  67   -  33  67  33  33 100  33  33 100 100  67  67  67  67 100 100  67 100  67   0 100    60%
ant_bombardier_beetle    100 100 100  83   0  67  67  67 100 100  67   -  33 100 100 100  67  33 100  33  33   0  33 100  33  67  33  67   0  67   0    62%
ant_bullet_ant            33   0   0   0   0  67  67  33  33  67  33  67   -   0  33  67  33  33   0  67   0  67  67  33   0  33 100  67  33  67  67    39%
ant_herald               100  33   0  33  67  67 100  67  33  33  67   0 100   -  33  33 100  33   0  67   0  67  67  33  67 100  67 100  67  33  67    54%
ant_rhino_beetle          33  33  67  33  33  67  33  67  67 100  67   0  67  67   - 100  67  67 100 100 100  67 100 100   0  67  67 100  67  67 100    67%
ant_thorn_marksman       100   0 100  33   0  33 100   0 100  67   0   0  33  67   0   -  33  67  33  33  33  67  67 100   0  33  67  67   0 100  33    46%
ant_thorn_volleyer        33  33  67  33  33   0  33   0  33  67  67  33  67   0  33  67   -   0  33  67   0   0  33  67  33   0  67  67   0  67  33    36%
spider_silk_healer       100  33  33  67  33  67 100   0  33 100  67  67  67  67  33  33 100   -   0  67  33  67   0 100   0  67  33  33  67  67  67    53%
spider_trapdoor           33  67  67   0   0  67  67  33  67 100   0   0 100 100   0  67  67 100   - 100 100  33  67   0  33  67  33  50  67  67 100    55%
spider_weaver             67  33  33  33 100  33  67   0  33  67   0  67  33  33   0  67  33  33   0   -  33  33  33  67   0   0  33   0  33 100  67    38%
spider_balloon_bomber    100  33 100 100 100 100  67  67 100 100  33  67 100 100   0  67 100  67   0  67   -  67  67  67  33  33  33  67   0  67  67    66%
spider_cocoon_tender      67  33  67 100 100  33 100   0 100  33  33 100  33  33  33  33 100  33  67  67  33   -  33  67   0  67  67  67   0 100  33    54%
spider_needle_spinner    100   0  33  33 100  67 100   0  33 100  33  67  33  33   0  33  67 100  33  67  33  67   - 100  33   0  33  33  33 100  67    51%
spider_snare_weaver       33   0  33  33 100  67  67   0   0  33  33   0  67  67   0   0  33   0 100  33  33  33   0   -  67   0  33 100  33 100  33    38%
spider_widow             100   0  67  67 100  67 100  33  67 100   0  67 100  33 100 100  67 100  67 100  67 100  67  33   - 100  67  33  67  83 100    72%
spider_wolf                0  33  67   0   0  33  67  33  67  67   0  33  67   0  33  67 100  33  33 100  67  33 100 100   0   -  33  67  67  67 100    49%
spider_giant_tarantula    67   0  33   0   0  33  67   0  33 100  33  67   0  33  33  33  33  67  67  67  67  33  67  67  33  67   -  67  67  67  67    46%
spider_needle_storm      100   0  33   0  33  33  67   0  33  67   0  33  33   0   0  33  33  67  50 100  33  33  67   0  67  33  33   -  67 100  67    41%
spider_orb_weaver         33  33  67  33 100 100  67   0  67 100  33 100  67  33  33 100 100  33  33  67 100 100  67  67  33  33  33  33   -  67 100    61%
spider_silk_slinger       33  33  33  67   0  33  33  33 100 100 100  33  33  67  33   0  33  33  33   0  33   0   0   0  17  33  33   0  33   -  33    34%
spider_spitting_sniper   100   0  33  33 100   0  67   0   0  33   0 100  33  33   0  67  67  33   0  33  33  67  33  67   0   0  33  33   0  67   -    36%
```

Counter checks that held in round 22:
- melee ant_soldier beats siege ant_bombardier_beetle
- melee spider_wolf beats siege spider_silk_slinger
- melee spider_wolf beats siege ant_bombardier_beetle
- melee ant_soldier beats siege spider_silk_slinger
- kiting Weavers beat Soldiers
- kiting Spitters beat Trapdoors
- ant_bombardier_beetle kills a Spitter Mound untouched ({ "killed": true, "lost": 0, "hp_lost": 0, "ticks": 312 })
- the same money in melee takes damage doing it ({ "killed": true, "lost": 0, "hp_lost": 176, "ticks": 444 })
- spider_silk_slinger kills a Spitter Mound untouched ({ "killed": true, "lost": 0, "hp_lost": 0, "ticks": 324 })
- the same money in melee takes damage doing it ({ "killed": true, "lost": 0, "hp_lost": 176, "ticks": 487 })
- ant_burster destroys 92% of a clumped spider_trapdoor army (at least 70%)
- ant_burster destroys only 50% of the same army spread out (at most 50%)
- spider_balloon_bomber destroys 100% of a clumped ant_soldier army (at least 70%)
- spider_balloon_bomber destroys only 35% of the same army spread out (at most 50%)
- spider_snare_weaver's ground effects punish chasing yellow_runner (margin -0.13 vs -0.71 without)
- ant_resin_layer's ground effects punish chasing spider_trapdoor (margin 0.08 vs -0.53 without)
- focusing ant_nurse first beats spreading damage (0.38 < 0.74)
- ant_nurse is worth its cost (0.21 over the same money in ant_soldier)
- focusing spider_silk_healer first beats spreading damage (0.49 < 0.56)
- spider_silk_healer is worth its cost (0.14 over the same money in spider_trapdoor)
- ant_jelly_carrier is worth its cost (0.27 over the same money in ant_soldier)
- spider_cocoon_tender is worth its cost (0.07 over the same money in spider_trapdoor)
- Alates beat melee-only Soldiers
- anti-air spider_weaver beats ant_alate
- anti-air ant_spitter beats spider_balloon_bomber
- anti-air ant_alate beats spider_balloon_bomber
- ant_bombardier_beetle loses to yellow_runner (0% of its value left on average)
- ant_bombardier_beetle loses to spider_wolf (0% of its value left on average)
- ant_bombardier_beetle loses to ant_alate (0% of its value left on average)
- ant_bombardier_beetle loses to spider_balloon_bomber (0% of its value left on average)
- ant_bombardier_beetle shells a holding clump of spider_weaver (100% value left)
- ant_bombardier_beetle shells a holding clump of ant_spitter (100% value left)
- ant_bombardier_beetle shells a holding clump of ant_major (100% value left)
- spider_silk_slinger loses to yellow_runner (0% of its value left on average)
- spider_silk_slinger loses to spider_wolf (0% of its value left on average)
- spider_silk_slinger loses to ant_alate (0% of its value left on average)
- spider_silk_slinger loses to spider_balloon_bomber (0% of its value left on average)
- spider_silk_slinger shells a holding clump of spider_weaver (100% value left)
- spider_silk_slinger shells a holding clump of ant_spitter (100% value left)
- spider_silk_slinger shells a holding clump of ant_major (100% value left)
- rapid archer spider_needle_spinner shoots down ant_alate
- rapid archer ant_thorn_archer shoots down ant_alate
- ant_thorn_volleyer volleys hurt a clump more than a spread line (60% vs 34% in 5 s)
- spider_needle_storm volleys hurt a clump more than a spread line (68% vs 9% in 5 s)
- Wolf Spiders dive Spitting Spiders
- Spitting Spiders pick off Heralds
- Colony wins 44% of mixed-army games vs Silk Court (35-65%)
- red_ants win 58% vs yellow_ants (30-70%)
- red_ants win 50% vs spiders (30-70%)
- yellow_ants win 33% vs spiders (30-70%)

Faction and species games (W/L/D for the first-named side, two budgets each):
```
  T1:  clock off ants W(0.51/0.00) W(0.51/0.00)  day ants W(0.51/0.00) W(0.72/0.00)  night ants L(0.00/0.67) L(0.00/0.45)
  T2:  clock off ants L(0.00/0.47) L(0.00/0.16)  day ants L(0.00/0.55) L(0.00/0.40)  night ants L(0.00/0.65) L(0.00/0.42)
  T3:  clock off ants W(0.22/0.00) L(0.00/0.17)  day ants W(0.35/0.00) W(0.02/0.00)  night ants W(0.15/0.00) L(0.00/0.38)
  red_ants vs yellow_ants: T1 day LL T1 night LL T2 day WL T2 night WW T3 day WW T3 night WW
  red_ants vs spiders: T1 day WW T1 night LL T2 day WW T2 night WL T3 day WL T3 night LL
  yellow_ants vs spiders: T1 day WW T1 night LL T2 day LW T2 night LL T3 day LW T3 night LL
```

## Engine needs

The sim is not rewritten. Four small, additive hooks went in with this branch (each a few lines in
`sim/abilities.gd` / `sim/combat.gd`, with tests); the rest uses the closest existing effect for now.

| need | status |
|---|---|
| `invulnerable` tag on units (ground effects and traps cannot be targeted or damaged) | **added** (`combat.can_damage`, `abilities._passes_filter`) |
| `trigger: on_death` passives (kamikaze death bursts) | **added** (`abilities._on_death_passives`) |
| On-attack passives also fire on hits against buildings (kamikazes blow up on walls too) | **added** (`abilities._on_attack_passives`) |
| `below_hp_pct` on self effects of auras (Bullet Ant Last Stand) | **added** (`abilities._auras`) |
| Ballistic shells: `attack.trajectory` (homing / direct / ballistic), `arc_height`, flight time from distance, projectile `launch_pos` / `flight_ticks` / `progress_milli()`, `splash_falloff`, `bonus_vs` on armor type (structure), `barrage` effect for volleys | **added** (`combat.gd`, `projectile.gd`) |
| Real ability charges (n charges, one recharge timer) | open: mana pools stand in (Resin Layer 100 mana / 30-35 per cast, slow regen) |
| Ground effects as first-class entities (pools, webs) instead of invulnerable summoned units | open: summoned `ground_effect` units with an aura or an attack stand in; they use the `burrowed` collision layer so walkers pass over them |
| Trigger on an ally's death (berserker grows stronger as allies die) | open: Bullet Ant uses Last Stand (low HP) instead |
| Stealth for traps and ambushers in the sim (fog of war) | open: `stealth`/`reveal` are client-only; traps are invulnerable instead of hidden |
| Projectile arc drawing (client) | open for the client: the sim exposes the flight data; draw height `4 * arc_height * p * (1 - p)` |
| Unit armor type vs `bonus_vs` structures (buildings carry no tags) | open: acid and chitin already deal 150% / 125% to `structure` |

## Ids for Agent G (models) and Agent O (icons)

New units (each needs a model script and an icon):
`ant_burster`, `ant_resin_layer`, `ant_alate`, `ant_bombardier_beetle`, `ant_bullet_ant`, `ant_herald`,
`spider_wolf`, `spider_snare_weaver`, `spider_balloon_bomber`, `spider_spitting_sniper`,
`spider_silk_slinger`, `spider_orb_weaver`, `ant_thorn_archer`, `ant_thorn_marksman`, `ant_thorn_volleyer`,
`spider_needle_spinner`, `spider_needle_storm`.
Reserved for the Hollow Swarm pack (design only): `hollow_centipede_mortar`, `hollow_barb_flinger`.

Ground effects (flat decals, no icon needed beyond the ability's):
`ant_resin_pool`, `ant_acid_puddle`, `spider_snare_trap`.

New abilities (each needs an icon):
`ant_burster_detonate`, `ant_burster_death_burst`, `red_burster_ember_burst`, `ant_sticky_resin`,
`ant_acid_pool`, `ant_nuptial_flight`, `ant_boiling_spray`, `ant_bullet_frenzy`, `ant_bullet_last_stand`,
`ant_war_pheromone`, `ant_alarm_pheromone`, `spider_wolf_pounce`, `spider_lay_web_trap`,
`spider_snare_trap_bite`, `spider_silk_snare`, `spider_balloon_detonate`, `spider_balloon_web_burst`,
`spider_glue_spit`, `spider_sticky_payload`, `spider_orb_web`, `ant_thorn_barrage`, `spider_needle_barrage`.

Existing units this roster reuses (already modeled): `ant_worker`, `ant_soldier`, `ant_spitter`,
`red_fire_spitter`, `ant_major`, `yellow_runner`, `ant_rhino_beetle`, `spider_spiderling`,
`spider_trapdoor`, `spider_weaver`, `spider_widow`, `spider_giant_tarantula`; healers from Agent K
(`ant_nurse`, `ant_jelly_carrier`, `spider_silk_healer`, `spider_cocoon_tender`).
