# Combos

The combo core from docs/CONCEPT.md: zone, then fire, then taunt, then a flyer that drags the enemy
through the fire. Data: `data/combos` (the guide), `data/zones` (burn rules), the `zone` block on
ground-effect units. Sim: `sim/ignition.gd`, `sim/carry.gd`, `aggro_pull` in `sim/effects/taunt.gd`.
Tech Map (Shift+T or the main menu) has a **Combos** tab. The evolve panel shows "Works with: ...".

## Rules
- **Ignition.** A zone with `zone.flammable` lights when something hits it: an attack from a unit
  with `ignites`, a cast of an ability with `ignites`, a fire-element evolved unit, or a burning bug
  walking in. It burns for 3 to 6 s (`data/zones/<burn_zone>.json`). On lighting it flares once
  (each bug is hit by one flare per blaze). Its slow switches off, enemies inside burn every second
  and take `damage_taken_pct` from every hit. After `spread_delay` it lights flammable zones within
  `spread_radius`. Then the fuel is gone. Allies are only hurt with `friendly_fire`.
- **Extinguish.** Zones with `"extinguishes": ["fire"]` put out burning zones they touch and stop
  new fires there: termite mud, wasp mud and centipede slime.
- **Carry.** `carry_load` (F, target an allied ground bug), `carry_drop` (C, target a point, 0.5 s
  delay, 0.3 s landing stun). You can also right-click an own carrier with ground bugs selected.
  Capacity comes from the carrier's size tag (small 1, medium 2, large 3). Riders take slots by
  their own size tag and are hidden: they cannot be targeted and cannot act, except with
  `cast_from_carrier` abilities. Capital, super and massive bugs cannot be lifted. If the carrier
  dies, its riders drop where it fell.
- **Aggro pull.** Every carrier has a lure (R). Ground enemies in its radius chase it for 3 to 5 s,
  even when they cannot hit a flyer. Pathing never avoids zones, so they walk straight through
  fire. The carrier gets a short speed boost. A taunt (tank) works the same way for units that can
  attack.

## Kit per race
| Race | Flyer (carry, lure) | Zone thrower | Fire source | Taunt tank | Healer |
|---|---|---|---|---|---|
| Ants | Alate (2 slots, Nuptial Lure 4 s) | Resin Layer (resin, acid) | Fire Spitter (red), Catapult Beetle Fire Bomb | Major | Nurse |
| Spiders | Ballooning Spider (1, Dangling Bait 3 s, wide) | Snare Weaver (web sheet, web trap) | Silk Slinger Flash Silk | Giant Tarantula | Silk Healer |
| Termites | Alate swarmer (3, Swarm Flutter 3.5 s) | Mud Mason (resin, mud) | Acid Sprayer Kindling Jet | Queen's Guard | Nurse |
| Centipedes | Kite Centipede (2, Glint Dive 5 s, small) | Spore Mortar (oil), Velvet Worm (spore mines) | Spore Mortar Phosphor Glob | Armored Millipede | Symbiote Medic |
| Wasps | Hornet (1, Hornet Buzz 4 s, fastest) | Potter (paper snare), Mud Dauber (mud) | Potter Ember Pot | Paper Guard | Comb Nurse |

Each race gets a different trade-off: centipede oil burns hottest but takes two Mortar casts.
Spider webs burn short but jump far. Termite resin burns longest, but termites are flammable.
Wasp paper lights at once, and wasps burn too. Ant resin is the all-rounder.

## Combos and counterplay
| Race | Combo | Counter |
|---|---|---|
| Ants | Resin Inferno (resin + fire bomb) | Spread out; douse it with mud or slime |
| Ants | Wedding Flight Bait (resin + fire + Alate lure + Major taunt) | Anti-air on the Alate; stun it |
| Ants | Shield Drop (Alate carries Major + Nurse onto acid) | Shoot the Alate before the drop |
| Spiders | Web Blaze (web sheet + flash silk) | It burns out fast: wait, or go around |
| Spiders | Pinned Prey (trap + glue + neurotoxin) | Scout the trap; heal or cleanse |
| Spiders | Dangling Bait (carry Tarantula + lure over fire) | Anti-air; the carrier holds one bug only |
| Termites | Resin Pyre (resin + kindling jet) | Lure them into their own fire; mud |
| Termites | Mud Wall (mud + Guard taunt + Nurse) | Out-range it with artillery |
| Termites | Swarm Drop (3 riders + flutter over fire) | Anti-air on the big, slow swarmer |
| Centipedes | Oil Inferno (oil glob + phosphor glob) | Rush the Mortar during the setup |
| Centipedes | Spore Blast (mines + fire + Millipede taunt) | Detection finds the mines; kill the healer |
| Centipedes | Glint Drag (carry tank + medic, long lure) | Anti-air on the glider; slime the oil |
| Wasps | Paper Bonfire (snares + ember pot) | Mud puts it out; wasps burn as well |
| Wasps | Hornet Drag (fire + Hornet lure + Guard taunt) | Anti-air on the Hornet; stun it |
| Wasps | Guard Drop (Hornet drops Paper Guard on healers) | Kill the lone guard fast |

General counters for every race: anti-air kills the flyer (it is the weak link of every drag
combo). A stun on the taunter or the flyer breaks the pull. Spreading out limits the flare and
the spread. Mud and slime put out fires. Healers outlast the short burns.

## Notes
- Zone damage and the damage-taken bonus apply on every tick to every bug inside (`zone_burning`
  buff). Flyers are never hit by ground fire.
- Events for the client: `zone_ignited`, `zone_extinguished`, `zone_burnt_out`, `unit_loaded`,
  `unload_started`, `unit_unloaded`, `carry_dropped`, plus the taunt events.
- Not done yet: a mud-oil mix zone, a `cast_from_carrier` ability in data (the flag works in the sim),
  and AI use of carry and lure.
- Balance numbers are first guesses. No balance matrix or test suite has been run on them.
