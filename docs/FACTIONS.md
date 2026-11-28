# Factions (draft v1)

Like the 4 races of WC3: 4 playable factions with a different playstyle each. Every faction has its
own workers (can be odd organisms, not always the same insect as the heroes), its own mutation
buildings, 3 hero choices (heroes are specific named bugs), and a different micro toolkit.
Heroes level 1-10, WC3 attributes (STR/AGI/INT), hybrid forms at 5 and 10. Game is micro heavy
(SC2 + heroes).

Playable today: ants, spiders, termites (docs/TERMITES.md), centipedes (docs/CENTIPEDES.md) and paper wasps
(docs/WASPS.md, a race of its own; the bees stay parked). The two newest races have two unique heroes each
plus the shared hero pool (docs/HEROES.md).

## 1. Colony (Ants): swarm and economy
Identity: cheap numbers, fast expansion, tunnels, acid. Wins by macro and flanks through tunnels.
- Workers: Black Garden Ant (Lasius niger), who also herd Aphids (food income).
- Species (sub-factions): Red Wood Ant (Formica rufa, acid, dome mounds), Carpenter Ant
  (Camponotus, builders, siege and tunnels), Yellow Ant (speed, economy).
- Heroes: Queen Mother (egg layer, brood aura), Carpenter Warlord (tank, wood-bore siege),
  Wood Ant Chemist (formic acid spray, area denial).
- Signature: tunnel network teleport, formic acid, swarm buffs.

## 2. Beetle Dominion: armor and power
Identity: few, heavy, slow to build, very strong in a straight fight, weak to kiting and speed.
- Workers: Dung Beetle (rolls resource balls, lower carry count but tough) or larva grubs.
- Heroes: Stag Beetle King (Lucanus cervus: huge mandibles, throw/cleave), Rhino Beetle Breaker
  (charge, knockback), Ground Beetle Alchemist (acid spray and bombs).
- Signature: armor upgrades, charge, hardened shells, ground slam.

## 3. Silk Court (Spiders and ambushers): ambush and control
Identity: webs, traps, poison, burrows. Strong with micro and map control.
- Workers: Silk Spinner (small spiders that build webs and weave).
- Heroes: Matriarch Spider (web, brood), Praying Mantis Assassin (Mantis religiosa: camouflage,
  ambush strike), Mole Cricket Digger (Gryllotalpa: burrow, tunnels, earthquake).
- Signature: webs that slow, burrow ambush, poison stacking, camouflage.

## 4. Hollow Swarm (Myriapods and strange organisms): flexible and sustained
Identity: the weird faction. Regeneration, drain, mutation chains, flexible units, strong
late game. Mostly odd workers.
- Workers: Aphid Herders / Larvae / Fungus-symbiote workers (strange organisms, not ants).
- Heroes: Centipede Warlord (poison, fast, wall crawl), House Centipede Blade-dancer (Scutigera: fastest
  hero), Symbiote Mother (healer). Planned later: Lacewing Seraph (air healer: Chrysoperla, golden eyes,
  glass wings), Leech Mother (drain, water maps).
- Signature: lifesteal and drain, mutation chains (a unit can mutate twice), air support.

## 5. Hive of the Meadow (Bees): air and auras (in data)
Identity: the air faction. Fast, fragile flyers that ignore terrain and pick their fights, a low-hover
frontline (Guard Bee, Bumblebee) that ground melee can reach, auras and swarm buffs. Weak to anti-air
towers, archers and webs. Diurnal. Workers are flying Worker Bees. Heroes: Queen Bee (INT, aura and
summon), Hornet Warlord (AGI fighter), plus the tavern's Firefly Sage. Design, roster and ids:
docs/BEES.md; air rules: docs/AIR.md.

## Healers (two kinds per faction)
Every faction's worker can patch warriors, heroes and buildings with an energy heal at 40-60% of its
single-target healer (ants: Healing Spit; spiderlings: Silk Patch; the pattern for new factions such as
the centipedes' symbiote sap is in docs/HEALING.md). On top, every faction has a single-target healer
(strong focused heal) and an area healer (heals less per target, more in total), each with its own identity, behind a building and tier, fragile and mana or
energy limited. Numbers: docs/BALANCE_NOTES.md (Healing).

| faction | single target | area | status |
|---|---|---|---|
| Colony | Nurse Ant: Nurse Spit, burst of brood fluid + heal over time (Fungus Garden, T1). Workers also have Healing Spit on energy, and repair buildings | Jelly Carrier: Jelly Pulse, royal jelly burst + heal over time around it (Caste Chamber, T2; Yellow Ants, who have no Caste Chamber, use their Tunnel Network) | in data and sim |
| Silk Court | Silk Healer: Silk Wrap, heal + heal over time + 1 armor while wrapped (Cocoon Larder, T1) | Cocoon Tender: Regen Cocoon, a ground zone that heals everyone inside for 8 s (Evolution Spire, T2) | in data and sim |
| Beetle Dominion | Alchemist Beetle: Healing Brew, a thrown flask, big heal with a short slow on the drinker (beetles stay put) | Resin Weeper: Resin Mist, area heal over time that also grants armor while inside | design only (no faction pack yet) |
| Hollow Swarm | Symbiote Medic: Life Transfer, drains a little from an enemy and heals an ally for more (needs an enemy in range) | Lacewing Seraph (air): Golden Pulse, a flying healer's periodic heal pulse around it | design only (no faction pack yet) |

All of them use the same building blocks: target_unit heal (`heal`, `hot`), target_ground area heal over
time (`heal_zone`), self-centred pulse (no-target with radius), aura heal passive (`stat_mod hp_regen`
aura), and toggle autocast. Events for effects: `heal_spit` and `heal_pulse`.

## Neutral and mercenary camps
Wasps, bees, hornets, dragonflies, ladybugs, earwigs, moths: creep camps and hire-for-gold
units usable by any faction. Bees fly. The neutral tavern (`neutral_tavern`) hires one mercenary hero per
player per game: Stag Beetle King, Firefly Sage or Hornet Raider (docs/HEROES.md).

## Roles per faction (to keep them distinct)
- Colony: best economy and tunnels, weakest single unit.
- Beetles: best armor and frontline, slowest tempo.
- Silk Court: best control and ambush, fragile.
- Hollow Swarm: best sustain and late game, weakest early.

## Next steps
1. Agree names and roster with the user.
2. Data pack per faction (units, buildings, mutations, heroes) under data/factions/.
3. Models per unit (one file per model, distinct silhouettes).
4. Balance pass with the report script.
