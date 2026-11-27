# Vision (set by the user)

Bug Wars is an advanced COMBAT SIMULATOR in an RTS shell: WC3 heroes plus SC2 pace and micro, played
with insects. The game is about fighting well under constant pressure. Neutral bugs and natural
enemies keep attacking, so you must defend at all times, even in quiet moments.

## What this means for priorities
1. Combat depth first: damage and armor types, elements (fire, water, earth, metal), ranged and
   ballistic fire, melee, kamikaze, traps and fluids, healing, heroes with abilities, day and night,
   fog of war and vision, terrain and high ground, positioning and focus fire.
2. Micro is the skill: stutter step, kiting, target priority, ability timing, retreating, healing
   focus, control groups, shift-queued orders. Controls must be fast and exact.
3. Pace: fast (SC2 Faster feel), constant pressure from raids and roaming threats.
4. Economy stays simple: workers gather food and minerals, and a worker entering a building mutates
   into a fighter. Economy only feeds the fight (no deep trade, no loot inventory).
5. Progression through fighting: units earn evolution through hits, kills and battles; heroes level to 10.
6. Deterministic simulation with replays, a balance matrix harness and sandbox arena to study fights.
7. Large battles must run fast (sim in a fast core, rendering with LOD).

## What we do NOT chase now
Campaign, deep economy and tech trees for their own sake, shops and item inventories, many races
before the combat feels great.

## Direction
Prove the fight: one excellent 1v1 versus a bot that fights well, with raids and neutrals,
then widen (more factions, heroes, maps).

## Default game: the original Classic (user)
PLAY is the game as it was before modes and mods: the normal start (faction resources and
workers), the original pace, a match against the bot, no forced raids or pressure, no fog,
day/night, loot or evolution gating unless the player turns them on in match setup Options.
Modes (Combat Sim, Survival, Arena Duel, Gauntlet, Sandbox) and mods are optional: Custom Games,
the Options presets and the Mods screen only, never the default.

## Stage 1 (user decision): SIMPLE GAME, like it was, with races, without game modes
Master is a simple classic RTS: workers gather, buildings, mutation into fighters, heroes, races
(ants red and yellow, spiders), a normal bot opponent, a clean menu. No game modes, no mods.
Everything else (new races, evolution tree, raids, loot, fog, day and night, items) is added
LATER, one piece at a time, only when the simple game is solid. Tag classic-stable = 5ea9133 is the
last build the user liked.
