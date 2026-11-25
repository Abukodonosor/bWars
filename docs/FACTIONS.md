# Factions (draft v1)

Like the 4 races of WC3: 4 playable factions with a different playstyle each. Every faction has its
own workers (can be odd organisms, not always the same insect as the heroes), its own mutation
buildings, 3 hero choices (heroes are specific named bugs), and a different micro toolkit.
Heroes level 1-10, WC3 attributes (STR/AGI/INT), hybrid forms at 5 and 10. Game is micro heavy
(SC2 + heroes).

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
- Heroes: Centipede Warlord (poison, fast, wall crawl), Lacewing Seraph (air healer: Chrysoperla,
  golden eyes, glass wings), Leech Mother (drain, water maps).
- Signature: lifesteal and drain, mutation chains (a unit can mutate twice), air support.

## Neutral and mercenary camps
Wasps, bees, hornets, dragonflies, ladybugs, earwigs, moths: creep camps and hire-for-gold
units usable by any faction. Bees fly. Neutral hero tavern can hire one.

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
