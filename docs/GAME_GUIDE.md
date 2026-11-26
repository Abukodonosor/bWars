# Bug Wars: player guide

A real-time strategy game of insect armies. Gather, mutate your workers into warriors, raise a hero,
and destroy the enemy colony. This guide describes what is in the game today; anything marked
**planned** or **in development** is not playable yet.

Exact numbers (damage, costs, times) are in the in-game tooltips, which read them straight from the
game data, so this guide avoids repeating them. Hover anything in the HUD, or press **F12** for help
and the glossary.

## The goal

Destroy every enemy building. A player with no buildings left is defeated, so a hidden house can keep
you alive, and a base you abandon is not lost until its last structure falls.

## Factions

| Side (start menu) | Faction | Plays like |
|---|---|---|
| Ants base | Colony | Swarm and economy: cheap fast workers, many mid-sized fighters, tunnels. |
| Red Ants | Colony, Red Wood Ant species | Aggressive and fiery: Fire Spitters with burning splash, harder-hitting Soldiers. |
| Yellow Ants | Colony, Yellow Ant species | Economy and speed: quicker, bigger-carrying workers, Runner raiders, a fast tunnel network. |
| Spiders | Silk Court | Webs and ambush: fewer, tougher units that win by choosing the fight. |

Species are colour variants of a faction that change its tech tree, not just its look. Red Ants swap
the Venom Nest for the Ember Nest; Yellow Ants lose the Major caste and the plain tunnels and gain the
Tunnel Network with Runners. (Species stat changes such as Yellow's faster workers are defined in the
data but not yet applied in matches.)

## Economy

- **Workers** (Worker Ant for the Colony, Spiderling for the Silk Court) gather **food** from fruit and
  fungus nodes and **minerals** from crystal patches, and carry them to a **drop-off**: your Hive or
  Nest, or a Feeder. Feeders also produce a little food every minute on their own.
- You start with a hall, a few workers and some of each resource. Train more workers right away
  (select the Hive or Nest, press **W**), and set a rally point on a resource node so new workers start
  gathering by themselves.
- Nodes run out. Click one to see how much is left and when it will be gone; a depleted node is
  announced with a minimap ping. Expand with a second hall or a Feeder next to a fresh field.
- **Supply** caps your army. Your hall and your houses (Fungus Garden, Cocoon Larder) raise it; every
  unit uses some, bigger warriors more. When it is full, training and mutating stop, so build houses
  ahead. Summoned units (Broodlings, Hatchlings) use none.
- There is no **upkeep** yet (planned): a big army does not reduce your income.

## Mutation: how armies are made

There are no barracks. Every warrior was a worker once:

1. Build a mutation building (Chitin Forge, Silk Loom, ...).
2. Select a worker and right-click the building, or press **T** and pick the mutation (then click the
   building). The building's own card also offers its mutations on **W E R T**.
3. The worker walks in and disappears while a progress bar runs over the building. The cost is paid when
   it starts.
4. The new unit walks out, still selected.

The building decides the result. Some mutations start from a warrior instead of a worker: a Soldier Ant
entering the Caste Chamber becomes a Major Ant. Each worker you mutate stops mining for good, so the
core decision of the game is how much economy to turn into army, and when.

## Buildings by role

| Role | Colony (Ants) | Silk Court (Spiders) |
|---|---|---|
| Hall: trains workers, drop-off, supply | Hive | Nest |
| Supply (also mutates the healer) | Fungus Garden (Worker to Nurse Ant) | Cocoon Larder (fewer, bigger; Spiderling to Silk Healer) |
| Economy: drop-off plus passive food | Feeder | Feeder |
| Hero altar: summon and revive | Royal Altar | Matriarch Shrine |
| Tier 1 mutation | Chitin Forge (Worker to Soldier), Venom Nest (Worker to Spitter) or Ember Nest for Red Ants (Worker to Fire Spitter) | Silk Loom (Spiderling to Silk Weaver), Ambush Burrow (Spiderling to Trapdoor Spider) |
| Defense | Spitter Mound: acid tower, hits air | Web Trap: poison burst on ground enemies close by |
| Tier 2 gate | Evolution Spire | Evolution Spire |
| Tier 2 mutation | Caste Chamber (Soldier to Major); Yellow Ants: Tunnel Network (Worker to Runner) | Venom Den (Spiderling to Widow) |
| Tunnels | Tunnel Entrance; Yellow Ants: Tunnel Network and Tunnel Mouths | Silk Tunnel |
| Tier 3 capital | Beetle Pen (Worker to Rhino Beetle) | Brood Throne (Spiderling to Giant Tarantula) |

Each building's tooltip lists what it requires; anything missing is shown in red. Research upgrades at
the Evolution Spire are **planned**; today the Spire is the gate to tier 2.

**Tunnels.** Dig two of your tunnel buildings on diggable ground and they link: ground units that enter
one come out of the other after a short trip, a few at a time. Some maps also have neutral Burrow
Entrances that any player can use. Destroying one end breaks the link.

## Building with several workers

Bigger buildings need a crew. Each tooltip shows how many workers are required and the most that can
help (for example 2 to 4).

- Select enough workers, press **B** and the building's letter, and click the ground. Every selected
  worker walks over; the first to arrive pays and lays the foundation and the others take spots around it.
- Construction only advances while the required crew is on site; below that the site waits (no loss).
  The HUD shows "active / required".
- Each extra worker beyond the minimum speeds it up, a little less than the one before.
- Right-click a site with more workers to join it. Shift queues a build or join after the current order.
- A site that is full rejects extra workers ("no room to build").
- Cancelling refunds most of the cost. An unfinished building has low health and is easy to kill.

## Heroes

Each faction has one hero today (more per faction are planned), and you may own one at a time.

- **Summon** her at the altar (Royal Altar or Matriarch Shrine). Build it early: heroes grow stronger
  the longer they fight.
- **XP** comes from enemies dying near her, shared between your heroes in range. Neutral creeps give a
  bonus, but a hero far above the victim's level earns only part of it.
- **Levels and skill points.** Each level raises Strength, Agility and Intelligence and gives one skill
  point. Learn with **L**, the **+** on her card, or **Ctrl** plus the ability key. Regular abilities gain
  ranks early, the ultimate opens later, and there are more ranks than points, so every build skips some.
- **Attributes.** Strength gives health and health regeneration, Agility armor and attack speed,
  Intelligence mana and mana regeneration. The primary attribute (gold on her card) also adds damage.
- **Unlocks.** Levels also open things besides numbers: new abilities (egg sacs that hatch real units),
  a choice between two passives (free and final), a wider aura, faster mutations in your nearby
  buildings, item slots, and cheaper or faster revives. Locked entries show greyed with their level.
- **Hybrid forms.** At set levels the hero transforms for good, with a new body, bonus attributes and a
  free new ability: the Queen becomes the Winged Queen, then the Empress of the Colony; the Matriarch
  becomes the Silk Matriarch, then the Brood Mother.
- **Aura.** Every hero has an innate aura for nearby allies that grows as she levels.
- **Revive.** A fallen hero comes back at her altar for resources and time: click her portrait on the
  left. Higher levels cost more.
- **Items.** Heroes have item slots on their card; items themselves are **in development**.

## Healing

Every faction has three kinds of healer. Their heals autocast on hurt allies, and healers have no attack,
so killing the enemy's healers first is the counter.

| | Colony (Ants) | Silk Court (Spiders) |
|---|---|---|
| Worker (weak, uses energy) | Worker Ant: Healing Spit (**E**) | Spiderling: Silk Patch (**E**) |
| Single-target healer | Nurse Ant (Fungus Garden): Nurse Spit (**E**) | Silk Healer (Cocoon Larder): Silk Wrap (**E**), also adds armor |
| Area healer, tier 2 | Jelly Carrier (Caste Chamber; Yellow Ants: Tunnel Network): Jelly Pulse (**R**) | Cocoon Tender (Evolution Spire): Regen Cocoon (**R**), a healing zone |

- **Worker heals** run on **energy**, which refills only while the worker is idle or holding position, so
  they never cost you income. Worker heals and Nurse Spit can also **repair** your own finished
  buildings.
- **Anti-sustain:** heavy healing on one unit grows weaker for a while (fatigue), and units hit a moment
  ago heal for less. Pull a unit out of the fight to heal it fully.
- **Heroes:** the Queen's Royal Jelly is a big single-target heal and her Brood Aura makes nearby allies
  regenerate. Heroes regenerate from Strength, and Regal Carapace or Web Skin add more for the hero.

## Combat basics

- **Melee** units strike when their attack animation ends; a target that steps away in time makes them
  miss. **Ranged** units fire a projectile and stop at their maximum range; they never back off by
  themselves, so move them to kite.
- Only some attacks can hit **air** (Spitters, Fire Spitters, Silk Weavers, Widows, the Spitter Mound,
  the Matriarch). No playable faction has flyers yet; Bees are planned.
- **Damage types against armor types.** Pick units that fit the enemy:

  | Damage | Strong against | Weak against | Used by |
  |---|---|---|---|
  | Bite | medium, light | buildings, armored | workers, Soldiers, Runners, Trapdoor Spiders, the Queen |
  | Chitin | armored, buildings | (slightly) light | Majors, Rhino Beetle, Giant Tarantula |
  | Acid | buildings, armored | heroes (slightly) | Spitters, Fire Spitters, Spitter Mound |
  | Poison | light, medium | armored, buildings (almost nothing) | Widows, Web Trap, the Matriarch |
  | Pierce | light | armored, buildings | Silk Weavers |

- **Armor points** reduce attack damage, each point a little less than the last. Acid Arc and Formic
  Spray lower armor so every following hit lands harder. Ability damage ignores armor points.
- **Status effects** show as icons on the selected unit: stuns (cannot act), slows, roots (stuck but can
  still attack), damage over time, auras. Hover an icon to see what it does and how to play around it.

## Day and night (in development)

The clock at the top centre shows the time of day. A full day and night cycle is in development: ants
(diurnal) will fight best by day and spiders (nocturnal) at night, sight will shrink in the dark, and
creeps will sleep through part of the cycle. Until it lands, the time of day does not change units.

## Neutrals and farming

Maps have **creep camps**: neutral units guarding a spot, shown on the minimap. They attack whatever
comes close and give your hero bonus XP, so clearing nearby camps early is the fastest way to level.
On the current map the camps are neutral copies of faction units (for example a Widow nest).

**In development:** a dedicated neutral roster (aphids, ladybugs, crickets, wasps, stag beetles,
mantises and more) with sleeping camps, leashing, respawns, bounty and item drops, and **mercenary
camps** where any player can hire neutral bugs.

## Controls and hotkeys

The command card is a fixed 4x3 grid: an order always sits in the same slot. All keys live in
`client/scripts/ui/hotkeys.gd`.

| Row | Unit card | Hero card | Building card |
|---|---|---|---|
| 1 | Move **M**, Stop **S** (or **X**), Hold **H**, Attack **A** | same | train / mutate **W E R T Y U** |
| 2 | Patrol **P**, Gather **G**, Build **B**, Mutate **T** (Burrow **D** on burrowers) | Patrol **P**, 5th ability **T**, Spell Book **K**, Learn **L** | |
| 3 | abilities **Q W E R** (heals: **E** single target, **R** area) | abilities **Q W E R** | |

Build menu letters (**B** then): Colony: Hive **V**, Fungus Garden **H**, Feeder **F**, Chitin Forge
**C**, Venom or Ember Nest **N**, Spitter Mound **S**, Royal Altar **R**, Evolution Spire **E**, Caste
Chamber **A**, Tunnel Entrance **T**, Tunnel Network **K**, Tunnel Mouth **M**, Beetle Pen **B**.
Silk Court: Nest **N**, Cocoon Larder **H**, Feeder **F**, Silk Loom **L**, Ambush Burrow **A**, Matriarch
Shrine **R**, Web Trap **W**, Evolution Spire **E**, Silk Tunnel **T**, Venom Den **V**, Brood Throne **B**.

| Input | Does |
|---|---|
| Left-click, drag a box | Select; Shift adds; Ctrl-click or double-click selects that type on screen |
| Right-click ground / enemy / resource | Move / attack / gather |
| Right-click your mutation building | The selected worker walks in and mutates |
| Right-click with a building selected | Rally point (on a resource: new workers gather it) |
| **A** then click | Attack that enemy, or attack-move to the ground |
| Shift + any order | Queue it |
| **Ctrl+1..9**, **1..9** (twice: jump) | Control groups |
| **Tab** | Next unit type in a mixed selection |
| **Ctrl** + ability key | Learn that ability (hero with skill points) |
| **Esc** / right-click | Cancel targeting or placement; back out of a sub-menu |
| **F1 F2 F3** | Select a hero (twice: centre the camera) |
| **F12** | Help and glossary (pauses the match) |
| Screen edges, arrow keys, middle-drag; **W A S D** only with nothing selected | Scroll the camera; wheel zooms; click the minimap to jump |
| **Shift+Esc** | Back to the start screen |

Right-click an ability slot to toggle autocast (Acid Arc, Royal Jelly).

## Faction overview: the Colony (Ants)

Swarm and economy. Ant workers are cheap and fast, and the Colony wins by out-producing the enemy,
flanking through tunnels and drowning fights in numbers.

- **Worker Ant** (Black Garden Ant): gathers, builds, digs tunnels, and becomes every warrior.
- **Soldier Ant** (Chitin Forge): cheap melee front line with a stunning Charge.
- **Spitter** (Venom Nest): ranged acid with splash; Acid Arc strips armor; hits air.
- **Nurse Ant** (Fungus Garden) and **Jelly Carrier** (Caste Chamber): single-target and area healers.
- **Major Ant** (Caste Chamber, from a Soldier): armored chitin melee; Shield Wall trades speed for armor.
- **Rhino Beetle** (Beetle Pen): capital siege beast with splash and a ramming charge.
- **Queen Ant** (hero, Strength, melee): lays eggs that hatch Broodlings and later real units, heals with
  Royal Jelly, burns armor off clumps with Formic Spray, and calls the whole swarm with Swarm Call.
  Brood Aura speeds attacks and regeneration.
- **Red Ants** replace the Spitter with the **Fire Spitter** (Ember Nest): shorter range, wider splash and
  burning venom. Strong against light swarms.
- **Yellow Ants** have no Major and no plain Tunnel Entrance; instead the **Tunnel Network** is a fast
  tunnel hub that also mutates **Runner Ants**, the fastest raiders, and **Tunnel Mouths** add cheap exits.

Planned for the Colony: Carpenter Ants (builders and siege), more heroes (Carpenter Warlord, Wood Ant
Chemist), aphid herding for food.

## Faction overview: the Silk Court (Spiders)

Ambush and control. Fewer, tougher units that slow, root and poison, then strike where the enemy is weak.

- **Spiderling**: the worker; a little tougher than an ant worker but slower.
- **Silk Weaver** (Silk Loom): long-range pierce shots that slow; kites melee and shreds light units.
- **Trapdoor Spider** (Ambush Burrow): burrows out of sight, bonus damage against ranged units.
- **Widow** (Venom Den): ranged poison with Neurotoxin damage over time; strong against light and medium.
- **Silk Healer** (Cocoon Larder) and **Cocoon Tender** (Evolution Spire): single-target and area healers.
- **Giant Tarantula** (Brood Throne): capital siege spider; Tarantula Stomp stuns everything around it.
- **Web Trap**: a cheap poison mine for chokes.
- **Matriarch Spider** (hero, Intelligence, ranged): Web Snare roots or grounds a target, Venom Fang
  poisons and slows, Egg Sac hatches Hatchlings, and Great Web roots and slows a whole army. Ambush Aura
  adds damage to nearby allies.

Planned for the Silk Court: Praying Mantis and Mole Cricket heroes, camouflage, and the Trapdoor's
stronger first strike after surfacing.

## Planned factions

- **Beetle Dominion**: armor and power. Few, heavy, slow-to-build units that win straight fights and lose
  to kiting. Stag Beetle King, Rhino Beetle Breaker, Ground Beetle Alchemist.
- **Hollow Swarm**: myriapods and strange organisms. Regeneration, drain, units that mutate twice, a strong
  late game. Centipede Warlord, Lacewing Seraph, Leech Mother.
- **Bees** (and other flyers): air units and hero auras. One Bee ability already exists in the data.

## More

- `docs/PLAYING.md`: how to start a match and run the tests.
- `data/glossary.json`: every game term, also in the in-game help (**F12**).
- `docs/TEXT_STYLE.md`: how the in-game text is written and how its numbers come from data.
