# The air layer (Agent Z)

How flying bugs work in the sim, which data fields drive them, and what the engine still lacks. Bees are
the air faction (docs/BEES.md), but every faction has flyers (Alate, Balloon Bomber) and needs anti-air.

## Data

| field | where | meaning |
|---|---|---|
| `movement: "air"` | unit, hero | Flies. Collision `layer` must be `air` (validator). |
| `flight_height` | unit, hero | Drawn height in world units (default 2.5). The client draws the body at this height and a ground shadow at the unit's x/y. Projectiles aimed at a flyer (`target_air`) fly to this height. |
| tag `hover` + `flight_height` | ground unit | A **low flyer on the ground layer**: drawn floating, but it walks around walls and water, collides with walkers and ground melee hits it (Guard Bee, Bumblebee). |
| `attack.can_target_air` / `can_target_ground` | attacks | Default false / true. Flyers attack ground by default. |
| tag `builder` | unit | Needed to build at all; a flyer with it builds (Worker Bee). Flyers never dig tunnels. |
| ability `target_filter` `"air"` | ability | Enemy **area** effects (radius, auras, on-death bursts, ground-effect auras, pools) reach flyers only when the filter names `air`. |
| effect `ground_flyer` | ability | Pulls a flyer down to the ground layer for its duration (webs): ground melee can then hit it. |

## Rules (sim)

| rule | where | test |
|---|---|---|
| Flyers ignore terrain, water, buildings and footprints; they steer in a straight line (no A*, no path cache) | `world.gd` (`u.air` skips `_waypoint`, `_collide_static`, `_terrain_step`) | test_air_tunnels (over a building), test_terrain (over water) |
| Flyers collide only with other flyers (soft separation in the air layer) | `world.gd` collision layers | test_air_layer, test_separation |
| Flyers block nothing (never mark the ground grid); data with `blocks_pathing` on a flyer is an error | `world.gd` nav blocking, loader, validator | test_air_layer |
| Ground melee never hits air, whatever its data says; air melee hits air if `can_target_air` | `combat.can_damage`, loader, validator | test_air_layer, test_combat |
| Ranged attacks hit air only with `can_target_air`; homing shots carry `target_air` | `combat.gd` | test_air_tunnels, test_combat |
| Ballistic shells land on the ground: they never hit a flyer, and their splash skips flyers; a ballistic attack may not list air | `combat._update_projectile`, `_splash`, validator | test_ballistic |
| Attack splash hits flyers only when the attack can target air ("the effect says so") | `combat._splash` | test_ranged_melee |
| Enemy area ability effects skip flyers unless the filter names air; heals and buffs reach own flyers | `abilities._area_reaches` | test_air_layer |
| Kamikaze dive: an air unit with a melee attack, splash and a self-damage on-attack passive (Sting Bomber, Balloon Bomber) dives on contact; an on-death burst also fires when it is shot down | `abilities.gd` passives | test_roster |
| Flyers cannot use tunnels or burrow; burrowed units cannot be attacked by anything, flyers included | `world.gd`, `abilities.gd` | test_air_tunnels |
| Flyers gather (no harvest slot terrain checks), mutate in buildings and exit onto a free air spot | `world.gd` slots, `_exit_point(air)` | test_bees |
| Flying heroes: `movement` and `flight_height` in the hero file | `data_loader._add_hero` | test_air_layer |
| Webs ground flyers: `ground_flyer` (Matriarch Web Snare, Silk Snare, Web Spire) | `abilities.gd` | test_bees |

## Anti-air per faction

| faction | units | towers | webs / grounding |
|---|---|---|---|
| Colony (ants) | Spitter, Fire Spitter, Thorn Archer, Thorn Volleyer, Alate (+50% vs air) | Spitter Mound (air and ground) | - |
| Silk Court (spiders) | Weaver, Widow, Snare Weaver, Spitting Spider, Orb Weaver, Needle Spinner | **Web Spire** (`spider_web_spire`, new: air only, its strands ground the flyer for 1.5 s) | Silk Snare and Web Snare pull flyers down |
| Hive (bees) | Stinger Archer, Hornet, Guard-free air melee | Watch Tower (air and ground) | - |

## Engine needs (not in the sim yet)

1. **Fog of war and high ground.** There is no fog or elevation in the sim on this branch. When they land
   (feat/fog-of-war), flyers must see over cliffs and high ground (line of sight ignores terrain for
   `u.air`), and ground units below a cliff must not see up unless a flyer spots for them. Sight stays
   `sight` plus the `circadian` vision.
2. **Landing and takeoff (hover state).** Optional, not built: a `land` toggle for flyers tagged
   `can_land` would put the unit on the ground layer (melee can hit it), stop it, and give a resting
   bonus; any move order takes off after a short delay. Today, hover units are fixed to the ground layer
   and the `ground_flyer` buff is the only temporary landing.
3. **Resource names per faction.** Bees use the same ids `food` and `minerals`; the HUD should show them
   as Nectar and Wax. Needs a `resource_names` map in the faction file plus a client lookup.
4. **Neutral air raids.** Wasp swarms and birds should attack from the air on a timer (raid waves are on
   feat/neutral-farming-bigmap, Agent M). They need only data: creeps with `movement: "air"`. Every
   faction has anti-air towers and units above to answer them. A raid planner should pick air raids only
   against players that own anti-air, or warn them first.
5. **Air pathing at scale.** Flyers steer straight and are cheap, but hundreds of flyers in one clump only
   separate in the air layer. If perf needs it, give flyers a looser soft-separation margin.
6. **Client.** `flight_height` drives the drawn height and the shadow. Hover units use the same field.
   Projectiles with `target_air` should aim at the flyer's height. A `ground_flyer` buff should draw the
   flyer dropping to the ground.
