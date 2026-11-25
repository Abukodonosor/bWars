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
| `ant_bombardier_beetle` | Colony | in data | `ant_beetle_pen` | `ant_worker` | 140/140 | 3 | The ant acid catapult beetle. It lobs boiling acid in a high arc (range 9, min range 3, splash 1.5, 45 acid every 3.2 s; acid deals 150% to buildings). Slow (2.6), fragile up close (260 hp, medium armor). |
| `spider_silk_slinger` | Silk Court | in data | `spider_brood_throne` | `spider_spiderling` | 170/170 | 3 | The silk-sling catapult. It slings silk-wrapped stone in an arc (range 9, min range 3, splash 1.6, 45 chitin every 3.2 s), and the hit area is slowed 30% for 3 s. Slow (2.5), 280 hp. |
| `hollow_centipede_mortar` | Hollow Swarm | **reserved id, design only** | (Hollow Swarm pack) | (Hollow Swarm worker) | - | 3 | Later: a long centipede with a mortar segment that shells from range. No data until the Hollow Swarm faction pack exists. Model it only once that is scheduled. |

**What makes them catapults in the sim.** The attack is `kind: ranged`, `homing: false` (ballistic: it
flies to where the target stood and misses if it moved), `min_range: 3` (no shots at anything closer, so
melee that gets inside kills them), `splash_radius` (everything in the impact circle is hit), and a
projectile speed of 10. The arc height is a client visual: the sim flies the shot in a straight line, so
the client should draw a high parabola between `projectile_spawned.pos` and `aim`. Use `attacker_type` to
pick the projectile model (acid glob or silk ball).

**Counters (checked by the balance matrix).** Each catapult kills a Spitter Mound from outside the tower's
range without taking damage, while the same money in melee takes damage doing it. Equal-cost Soldiers or
Wolf Spiders that reach a catapult kill it.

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
    Caste Chamber  worker  -> Jelly Carrier (Agent K)          Evolution Spire spiderling -> Cocoon Tender (Agent K)
    Yellow: Tunnel Network worker -> Runner
T3  (Beetle Pen)                                           T3  (Brood Throne)
    Beetle Pen     worker  -> Bombardier Beetle                Brood Throne   spiderling -> Silk Slinger
    Chitin Forge   Soldier -> Bullet Ant     (chain)           Venom Den      Widow      -> Spitting Spider (chain)
    Royal Altar    worker  -> Herald                           Matriarch Shrine spiderling -> Orb Weaver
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
| B sniper | - (Colony brings range by siege instead) | Spitting Spider (range 8.5, glue pin) |
| B anti-air | Alate (+50% vs air), Spitter | Weaver, Widow, Spitting Spider |
| C siege / catapult | Bombardier Beetle (arcing acid, min range, splash) | Silk Slinger (arcing silk ball, min range, splash slow) |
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
| ant_worker | worker, heals | 1 | ant_hive | - | 50/0 | 1 | 12 | 60 | 0 (light) | melee bite 5/1.2 | 0.9 | 3 | ant_healing_spit | - | everything |
| ant_soldier | bruiser, charger | 1 | ant_chitin_forge | ant_worker | 90/50 | 1 | 20 | 185 | 2 (medium) | melee bite 13/0.95 | 0.9 | 3.15 | ant_soldier_charge | light units, siege, casters | kiting ranged, splash |
| ant_spitter | ranged | 1 | ant_venom_nest | ant_worker | 90/70 | 1 | 21 | 120 | 0 (light) | ranged acid 14/1.3, splash 0.6 | 4.5 | 3 | ant_spitter_acid_arc | melee that walks in, buildings, air | Trapdoor, Wolf, Bursters |
| red_fire_spitter | ranged (Red) | 1 | red_ember_nest | ant_worker | 95/70 | 1 | 21 | 135 | 0 (light) | ranged acid 12/1.1, splash 1 | 3.5 | 3 | red_burning_venom | clumped light units | range, armor |
| ant_major | tank | 2 | ant_caste_chamber | ant_soldier | 160/190 | 2 | 28 | 400 | 4 (armored) | melee chitin 25/1.2 | 1 | 2.9 | ant_major_shield_wall | pierce ranged, melee lines | poison, kiting, Bombardier splash |
| yellow_runner | raider (Yellow) | 2 | yellow_tunnel_network | ant_worker | 100/60 | 1 | 18 | 200 | 1 (light) | melee bite 15/0.8 | 0.9 | 4.4 | - | workers, siege, healers | armored, slows |
| ant_burster | kamikaze | 2 | ant_chitin_forge | ant_worker | 85/45 | 1 | 12 | 140 | 0 (light) | melee acid 40/1, splash 2, self-destructs | 0.3 | 3.7 | ant_burster_detonate, ant_burster_death_burst | clumps, buildings, static defense | spread armies, ranged fire, slows |
| ant_resin_layer | trapper, fluids | 2 | ant_upgrade_spire | ant_worker | 90/60 | 1 | 20 | 130 | 0 (light) | ranged acid 12/1.5 | 4 | 2.9 | ant_sticky_resin, ant_acid_pool | chasers, melee rushes, chokes | ranged out of reach, air |
| ant_alate | air, anti-air | 2 | ant_royal_altar | ant_worker | 110/90 | 2 | 22 | 120 | 0 (light) | ranged pierce 11/1, x1.5 vs air | 3.5 | 3.6 | ant_nuptial_flight | air, melee-only armies, raids | anti-air ranged (Weaver, Widow), armored |
| ant_bombardier_beetle | siege, catapult | 3 | ant_beetle_pen | ant_worker | 140/140 | 3 | 32 | 260 | 1 (medium) | ranged acid 45/3.2, splash 1.5 | 3-9 | 2.6 | ant_boiling_spray | buildings, towers, slow clumps | melee divers inside 3, fast units |
| ant_bullet_ant | berserker | 3 | ant_chitin_forge | ant_soldier | 135/125 | 2 | 24 | 240 | 1 (medium) | melee poison 21/1 | 0.9 | 3.4 | ant_bullet_frenzy, ant_bullet_last_stand | light and medium units, healers | armored, slows, kiting |
| ant_herald | buffer, banner, scout | 3 | ant_royal_altar | ant_worker | 130/140 | 2 | 24 | 200 | 1 (light) | melee bite 6/1.2 | 0.9 | 3 | ant_war_pheromone, ant_alarm_pheromone | makes a swarm win | alone; focus it |
| ant_rhino_beetle | capital, siege | 3 | ant_beetle_pen | ant_worker | 320/440 | 6 | 70 | 570 | 5 (armored) | melee chitin 45/2, splash 1 | 1.5 | 2.5 | ant_beetle_charge | armored, buildings, clumps | kiting, poison swarms |
| ant_nurse | healer, single | 1 | ant_house | ant_worker | 90/60 | 1 | 18 | 80 | 0 (light) | - | - | 2.8 | ant_nurse_spit | rewards focus fire on one tank | being focused |
| ant_jelly_carrier | healer, area | 2 | ant_caste_chamber | ant_worker | 80/50 | 1 | 24 | 100 | 1 (light) | - | - | 2.6 | ant_jelly_pulse | clumped armies | splash, Bursters |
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
| ant_bombardier_beetle | Squat round beetle (not an ant) with a dark blue-black shell and orange bands; a big turret-like abdomen tip that points up and back like a mortar. Steam vents puff at the tail when it fires. Team colour on the wing-case stripes. |
| ant_bullet_ant | Tall, rangy, dark red-black ant with oversized mandibles and a long stinger curling forward; spiky silhouette, no plating. Veins glow hot red when frenzied. |
| ant_herald | Upright ant carrying a pheromone "banner": a waving leaf frond on its back, tipped with glowing pheromone droplets; long antennae held high. Gold-amber glow, team colour on the frond. |

## Silk Court (spiders)

<!-- roster:spiders:start -->
| id | role | tier | building | source | cost | supply | time | hp | armor | attack | range | speed | abilities | good against | bad against |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| spider_spiderling | worker | 1 | spider_nest | - | 60/0 | 1 | 13 | 75 | 0 (light) | melee bite 6/1.1 | 0.9 | 2.85 | - | - | everything |
| spider_trapdoor | ambusher | 1 | spider_ambush_burrow | spider_spiderling | 110/70 | 2 | 24 | 255 | 2 (medium) | melee bite 24/1.3, x1.25 vs ranged | 0.9 | 3.15 | spider_burrow | ranged backlines, chasers | armored, detection, splash |
| spider_weaver | ranged, slow | 1 | spider_silk_loom | spider_spiderling | 100/50 | 2 | 22 | 165 | 1 (light) | ranged pierce 15/1.35 | 5 | 2.95 | spider_web_shot | melee (kites with the slow), air | armored, divers |
| spider_widow | ranged poison | 2 | spider_venom_den | spider_spiderling | 140/140 | 3 | 32 | 280 | 1 (medium) | ranged poison 32/1.45 | 4 | 3 | spider_neurotoxin | light swarms, workers | armored, buildings |
| spider_wolf | charger, flanker | 2 | spider_ambush_burrow | spider_spiderling | 130/100 | 2 | 22 | 250 | 1 (medium) | melee bite 22/1.1 | 0.9 | 3.6 | spider_wolf_pounce | ranged, siege, casters | armored tanks, traps |
| spider_snare_weaver | trapper | 2 | spider_silk_loom | spider_weaver | 120/100 | 2 | 20 | 170 | 0 (light) | ranged pierce 9/1.4 | 5 | 2.95 | spider_lay_web_trap, spider_silk_snare | chasers, melee rushes, raiders | ranged, air |
| spider_balloon_bomber | kamikaze, air | 2 | spider_venom_den | spider_spiderling | 75/35 | 1 | 14 | 70 | 0 (light) | melee poison 55/1, splash 2, self-destructs | 0.5 | 3.2 | spider_balloon_detonate, spider_balloon_web_burst | clumps, melee-only armies | anti-air, spread armies |
| spider_spitting_sniper | sniper | 3 | spider_venom_den | spider_widow | 160/180 | 3 | 26 | 240 | 0 (light) | ranged pierce 70/2.8 | 8.5 | 2.8 | spider_glue_spit | casters, healers, siege, heroes | divers, swarms, armored |
| spider_silk_slinger | siege, catapult | 3 | spider_brood_throne | spider_spiderling | 170/170 | 3 | 32 | 280 | 1 (medium) | ranged chitin 45/3.2, splash 1.6 | 3-9 | 2.5 | spider_sticky_payload | buildings, towers, clumps | divers inside 3, fast units |
| spider_orb_weaver | buffer, control | 3 | spider_shrine | spider_spiderling | 110/80 | 3 | 26 | 260 | 1 (medium) | ranged pierce 10/1.4 | 4.5 | 2.7 | spider_orb_web | makes a few units win | alone; focus it |
| spider_giant_tarantula | capital | 3 | spider_brood_throne | spider_spiderling | 300/400 | 7 | 75 | 600 | 4 (armored) | melee chitin 50/1.9, splash 0.9 | 1.2 | 2.6 | spider_tarantula_stomp | armored, clumps | kiting, poison swarms |
| spider_silk_healer | healer, single | 1 | spider_house | spider_spiderling | 100/50 | 1 | 20 | 90 | 0 (light) | - | - | 2.8 | spider_silk_wrap | rewards focus fire | being focused |
| spider_cocoon_tender | healer, area | 2 | spider_upgrade_spire | spider_spiderling | 110/70 | 1 | 26 | 110 | 1 (light) | - | - | 2.5 | spider_regen_cocoon | clumped armies | splash, Balloon Bombers |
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
| spider_silk_slinger | Heavy-bodied spider anchored by four rear legs, front legs drawing back a taut silk sling loaded with a glowing silk ball (catapult arm). Teal glow on the sling. |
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
| ant_boiling_spray | ant_bombardier_beetle | self r 2.2, 16 s cd | 25 damage and a 1.5 shove to enemies hugging it (inside its min range). | siege, self_defense |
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
| spider_sticky_payload | spider_silk_slinger | passive on attack | Enemies within 1.6 of the hit: -30% speed for 3 s. | siege, slow |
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
7. **Air beats melee-only, anti-air beats air.** Alates beat Soldiers; Weavers beat Alates.

## Balance matrix and cost efficiency

From `godot --headless --path client -s res://sim/tests/balance_matrix.gd` (full mode, final tuning round;
how it works and the tuning rounds: docs/BALANCE_NOTES.md, "Unit roster and the balance matrix"). **Win rate**
is the unit's army (the unit as 50% of the budget, supports, healers and kamikazes 25%, next to its
faction's T1 escort) against every other unit's army of equal cost, at 800, 1200 and 1600 resources; the
suite fails outside 30-70%. **power/cost²** is the crude DPS x eHP / cost² score from
`sim/tests/balance_report.gd` (it ignores range, splash, abilities and kamikaze deaths).

| unit | win rate | cost f/m | DPS | eHP | power/cost² |
|---|---|---|---|---|---|
| ant_nurse | 41% | - | - | - | - |
| ant_soldier | 57% | 90/50 | 13.7 | 207 | 14.47 |
| ant_spitter | 61% | 90/70 | 10.8 | 120 | 5.05 |
| red_fire_spitter | 63% | 95/70 | 10.9 | 135 | 5.41 |
| ant_alate | 45% | 110/90 | 11.0 | 120 | 3.30 |
| ant_burster | 47% | 85/45 | 40.0 | 140 | 33.14 |
| ant_jelly_carrier | 34% | - | - | - | - |
| ant_major | 63% | 160/190 | 20.8 | 496 | 8.44 |
| ant_resin_layer | 36% | 90/60 | 8.0 | 130 | 4.62 |
| yellow_runner | 57% | 100/60 | 18.8 | 212 | 15.53 |
| ant_bombardier_beetle | 68% | 140/140 | 14.1 | 276 | 4.94 |
| ant_bullet_ant | 32% | 135/125 | 21.0 | 254 | 7.90 |
| ant_herald | 52% | 130/140 | 5.0 | 212 | 1.45 |
| ant_rhino_beetle | 67% | 320/440 | 22.5 | 741 | 2.89 |
| spider_silk_healer | 51% | - | - | - | - |
| spider_trapdoor | 53% | 110/70 | 18.5 | 286 | 16.27 |
| spider_weaver | 33% | 100/50 | 11.1 | 175 | 8.64 |
| spider_balloon_bomber | 61% | 75/35 | 55.0 | 70 | 31.82 |
| spider_cocoon_tender | 55% | - | - | - | - |
| spider_snare_weaver | 36% | 120/100 | 6.4 | 170 | 2.26 |
| spider_widow | 67% | 140/140 | 22.1 | 297 | 8.35 |
| spider_wolf | 41% | 130/100 | 20.0 | 265 | 10.02 |
| spider_giant_tarantula | 41% | 300/400 | 26.3 | 744 | 4.00 |
| spider_orb_weaver | 55% | 110/80 | 7.1 | 276 | 5.45 |
| spider_silk_slinger | 51% | 170/170 | 14.1 | 297 | 3.61 |
| spider_spitting_sniper | 32% | 160/180 | 25.0 | 240 | 5.19 |

Rock-paper-scissors-plus matrix (row army vs column army, win %; column codes are faction initial + the
last word of the id, e.g. SSN = spider_spitting_sniper):

```
                         ANU ASO ASP RSP AAL ABU ACA AMA ALA YRU ABE AAN AHE ABE SHE STR SWE SBO STE SWE SWI SWO STA SWE SSL SSN   rate
ant_nurse                  -   0  33  33 100  67  67  33 100  33   0  67   0  67   0  67  33   0  33  67   0 100  33  67  33   0    41%
ant_soldier              100   -  67  33   0   0  33   0  33  33   0 100  67  67  67  33  67  67  67 100 100  67 100  67  67 100    57%
ant_spitter               67  33   -  67 100 100 100 100 100 100   0 100 100  33  67  33  67   0  33  67  33  33  67  33  33  67    61%
red_fire_spitter          67  67  33   - 100 100  33 100 100 100   0 100  67  67  33 100  67   0   0  67  33 100 100  67   0  67    63%
ant_alate                  0 100   0   0   -   0   0 100 100 100  67 100  33  67  67 100   0   0   0   0   0 100 100   0 100   0    45%
ant_burster               33 100   0   0 100   -  33  33 100  33  67  33  33  33  33  33  67   0  67  33  33  67  67   0  67 100    47%
ant_jelly_carrier         33  67   0  67 100  67   -  33  67   0   0  33   0  67   0  33  33  33   0  33   0  33  33  33  50  33    34%
ant_major                 67 100   0   0   0  67  67   -  67  33  33  67  33  33 100  67 100  33 100 100  67  67 100 100  67 100    63%
ant_resin_layer            0  67   0   0   0   0  33  33   -  67   0  67  67  33  67  33  67   0   0 100  33  33  67  33   0 100    36%
yellow_runner             67  67   0   0   0  67 100  67  33   -  33  67  33  33  33 100 100  67  67  67 100 100  67  67   0 100    57%
ant_bombardier_beetle    100 100 100 100  33  33 100  67 100  67   -  67 100  67  67  33  67  67   0 100  67 100  33  33  67  33    68%
ant_bullet_ant            33   0   0   0   0  67  67  33  33  33  33   -   0  33  33   0  67   0  67  33   0  33 100  33  33  67    32%
ant_herald               100  33   0  33  67  67 100  67  33  67   0 100   -  33  33   0  67   0  67  33  67 100  67  67  33  67    52%
ant_rhino_beetle          33  33  67  33  33  67  33  67  67  67  33  67  67   - 100 100 100 100  67 100  67  67  67  67  67 100    67%
spider_silk_healer       100  33  33  67  33  67 100   0  33  67  33  67  67   0   -   0  67  33  67 100   0  67  33  67  67  67    51%
spider_trapdoor           33  67  67   0   0  67  67  33  67   0  67 100 100   0 100   - 100 100  33   0  33  67  33  67  33 100    53%
spider_weaver             67  33  33  33 100  33  67   0  33   0  33  33  33   0  33   0   -  33  33  67   0   0  33  33  33  67    33%
spider_balloon_bomber    100  33 100 100 100 100  67  67 100  33  33 100 100   0  67   0  67   -  67  67  33  33  33   0  67  67    61%
spider_cocoon_tender      67  33  67 100 100  33 100   0 100  33 100  33  33  33  33  67  67  33   -  67   0  67  67   0 100  33    55%
spider_snare_weaver       33   0  33  33 100  67  67   0   0  33   0  67  67   0   0 100  33  33  33   -  67   0  33  33  33  33    36%
spider_widow             100   0  67  67 100  67 100  33  67   0  33 100  33  33 100  67 100  67 100  33   - 100  67  67  67 100    67%
spider_wolf                0  33  67   0   0  33  67  33  67   0   0  67   0  33  33  33 100  67  33 100   0   -  33  67  67 100    41%
spider_giant_tarantula    67   0  33   0   0  33  67   0  33  33  67   0  33  33  67  67  67  67  33  67  33  67   -  67  33  67    41%
spider_orb_weaver         33  33  67  33 100 100  67   0  67  33  67  67  33  33  33  33  67 100 100  67  33  33  33   -  33 100    55%
spider_silk_slinger       67  33  67 100   0  33  50  33 100 100  33  67  67  33  33  67  67  33   0  67  33  33  67  67   -  33    51%
spider_spitting_sniper   100   0  33  33 100   0  67   0   0   0  67  33  33   0  33   0  33  33  67  67   0   0  33   0  67   -    32%
```

Counter checks (all must hold):
- melee ant_soldier beats siege ant_bombardier_beetle
- melee spider_wolf beats siege spider_silk_slinger
- melee spider_wolf beats siege ant_bombardier_beetle
- melee ant_soldier beats siege spider_silk_slinger
- kiting Weavers beat Soldiers
- kiting Spitters beat Trapdoors
- ant_bombardier_beetle kills a Spitter Mound untouched ({ "killed": true, "lost": 0, "hp_lost": 0, "ticks": 359 })
- the same money in melee takes damage doing it ({ "killed": true, "lost": 1, "hp_lost": 16, "ticks": 530 })
- spider_silk_slinger kills a Spitter Mound untouched ({ "killed": true, "lost": 0, "hp_lost": 0, "ticks": 565 })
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
- Wolf Spiders dive Spitting Spiders
- Spitting Spiders pick off Heralds
- Colony wins 39% of mixed-army games vs Silk Court (35-65%)
- red_ants win 38% vs yellow_ants (30-70%)
- red_ants win 50% vs spiders (30-70%)
- yellow_ants win 33% vs spiders (30-70%)

Faction and species games (W/L/D for the first-named side, two budgets each):
```
  T1:  clock off ants W(0.51/0.00) W(0.51/0.00)  day ants W(0.51/0.00) W(0.72/0.00)  night ants L(0.00/0.67) L(0.00/0.45)
  T2:  clock off ants L(0.00/0.47) L(0.00/0.16)  day ants L(0.00/0.55) L(0.00/0.40)  night ants L(0.00/0.65) L(0.00/0.42)
  T3:  clock off ants L(0.00/0.08) L(0.00/0.32)  day ants W(0.34/0.00) W(0.14/0.00)  night ants W(0.21/0.00) L(0.00/0.46)
  red_ants vs yellow_ants: T1 day LL T1 night LL T2 day WL T2 night WW T3 day WL T3 night DL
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
| Real ability charges (n charges, one recharge timer) | open: mana pools stand in (Resin Layer 100 mana / 30-35 per cast, slow regen) |
| Ground effects as first-class entities (pools, webs) instead of invulnerable summoned units | open: summoned `ground_effect` units with an aura or an attack stand in; they use the `burrowed` collision layer so walkers pass over them |
| Trigger on an ally's death (berserker grows stronger as allies die) | open: Bullet Ant uses Last Stand (low HP) instead |
| Stealth for traps and ambushers in the sim (fog of war) | open: `stealth`/`reveal` are client-only; traps are invulnerable instead of hidden |
| Projectile arc height for catapults (client visual) | open for the client: ballistic + `min_range` + splash already behave like a mortar in the sim |
| Unit armor type vs `bonus_vs` structures (buildings carry no tags) | open: acid and chitin already deal 150% / 125% to `structure` |

## Ids for Agent G (models) and Agent O (icons)

New units (each needs a model script and an icon):
`ant_burster`, `ant_resin_layer`, `ant_alate`, `ant_bombardier_beetle`, `ant_bullet_ant`, `ant_herald`,
`spider_wolf`, `spider_snare_weaver`, `spider_balloon_bomber`, `spider_spitting_sniper`,
`spider_silk_slinger`, `spider_orb_weaver`.

Ground effects (flat decals, no icon needed beyond the ability's):
`ant_resin_pool`, `ant_acid_puddle`, `spider_snare_trap`.

New abilities (each needs an icon):
`ant_burster_detonate`, `ant_burster_death_burst`, `red_burster_ember_burst`, `ant_sticky_resin`,
`ant_acid_pool`, `ant_nuptial_flight`, `ant_boiling_spray`, `ant_bullet_frenzy`, `ant_bullet_last_stand`,
`ant_war_pheromone`, `ant_alarm_pheromone`, `spider_wolf_pounce`, `spider_lay_web_trap`,
`spider_snare_trap_bite`, `spider_silk_snare`, `spider_balloon_detonate`, `spider_balloon_web_burst`,
`spider_glue_spit`, `spider_sticky_payload`, `spider_orb_web`.

Existing units this roster reuses (already modeled): `ant_worker`, `ant_soldier`, `ant_spitter`,
`red_fire_spitter`, `ant_major`, `yellow_runner`, `ant_rhino_beetle`, `spider_spiderling`,
`spider_trapdoor`, `spider_weaver`, `spider_widow`, `spider_giant_tarantula`; healers from Agent K
(`ant_nurse`, `ant_jelly_carrier`, `spider_silk_healer`, `spider_cocoon_tender`).
