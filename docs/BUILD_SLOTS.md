# Build slots: the same on every race

A player who knows one race should find everything in the same place on
another. The Build page (B) has two pages, Basic and Advanced, each a 4x3
card: slots 0-9 hold buildings, slot 10 is Tab (other page), slot 11 is
Back (Esc). `client/scripts/ui/build_slots.gd` places every building;
`client/tests/test_build_slots.gd` checks it for every race and species.

    row 0:   0   1   2   3
    row 1:   4   5   6   7
    row 2:   8   9  Tab Back

## Canonical slots

A slot is taken by the race's building of that kind, on the same key for
every race, or stays empty when the race has none. Kinds come from
existing data (role, tags, the roster `slot`); a building's optional
`slot_hint` decides only where a race has two candidates for one slot
(today: the centipede Symbiont Bath over the Glowworm Spring for healer).

| Page | Slot | Key | Kind | Tag | Rule (data) |
|---|---|---|---|---|---|
| Basic | 0 | H | Supply house | SUPL | role `supply` |
| Basic | 1 | F | Feeder / economy | ECO | role `economy` (lowest tier) |
| Basic | 2 | R | Hero altar | HERO | tag `altar` |
| Basic | 3 | V | Main base | BASE | role `base` (termites grow theirs from the Clay Chamber, so empty there) |
| Basic | 4 | P | Defense tower | DEF | role `defense`, not a wall or trap (lowest tier) |
| Basic | 5 | W | Wall | DEF | role `defense` with tag `wall` |
| Basic | 6 | D | Healing building | UTL | roster slot `healer` |
| Basic | 7-9 | own | Race-unique | any | tier, then id |
| Advanced | 0 | M | First mutation building | MUT | the mutation building the tower (else the upgrade spire) requires |
| Advanced | 1 | U | Mutation tower | MUT | tag `mutation_tower` |
| Advanced | 2 | E | Upgrade spire | UPG | role `upgrade` |
| Advanced | 3-9 | own | Soldier and unique mutation buildings | MUT | by roster class: 3 melee tank, 4 skirmisher, 5 ranged, 6 siege, 7 trap layer, 8 flyer special, 9 capital; a taken slot falls to the next free one |

Unique buildings keep their mnemonic key (`hotkeys.gd` BUILD) unless it is
a canonical key of that page; Esc, Tab and X (an alias of Stop) are never
used. Keys are unique per page by construction.

## Same on every race

| Card | Action | Slot | Key |
|---|---|---|---|
| Worker | Move / Stop / Hold / Attack | 0 / 1 / 2 / 3 | M / S / H / A |
| Worker | Patrol / Gather / Build | 4 / 5 / 6 | P / G / B |
| Worker | Evolve (or Burrow) | 7 | T (D) |
| Worker | Surround / Follow / Force attack | 9 / 10 / 11 | U / F / Ctrl+A |
| Main base | Train worker | 0 | W |
| Main base | Upgrade to tier 2 | 3 | G |
| Main base | Heroes (summon / revive) | 7 | H |
| Any trainer | Research page | 8 | Z |
| Any trainer | Clear rally / Rally attack / Rally | 9 / 10 / 11 | C / A / Y |
| Build page | Other page / Back | 10 / 11 | Tab / Esc |
| Every icon | Role tag, same names and colours | top-right of the icon | SUPL ECO MUT HERO BASE DEF UPG UTL |

## Per race

| Race | Page | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Ants | Basic | Fungus Garden (H) | Aphid Pasture (F) | Royal Altar (R) | Queen's Mound (V) | Spitter Mound (P) | — | Nurse Gallery (D) | Satellite Hill (L) | Tunnel Entrance (T) | Acid Flak Mound (G) |
| Ants | Advanced | Chitin Forge (M) | Brood Spire (U) | Resin Spire (E) | — | Caste Chamber (A) | Venom Nest (N) | Sapper Pit (W) | — | — | Beetle Pen (B) |
| Bees | Basic | Honeycomb House (H) | Nectar Feeder (F) | Royal Cell (R) | Hive (V) | Watch Tower (P) | — | — | — | — | — |
| Bees | Advanced | Wax Forge (M) | — | Upgrade Spire (E) | Royal Jelly Lab (J) | Stinger Barracks (B) | — | — | — | — | — |
| Centipedes | Basic | Symbiont Garden (H) | Carrion Pit (F) | Ancestor Coil (R) | Hollow (V) | Spore Pod (P) | Chitin Palisade (W) | Symbiont Bath (D) | Burrow Hatch (T) | Glowworm Spring (L) | — |
| Centipedes | Advanced | Molting Pit (M) | Molt Tower (U) | Lantern Shaft (E) | Millipede Den (N) | Mortar Warren (S) | Venom Cistern (C) | — | Slime Grotto (G) | — | Leviathan Deep (B) |
| Parasites | Basic | Egg Clutch (H) | Blood Pool (F) | Mosquito Mire (R) | Host Mound (V) | Saliva Spitter (P) | Tissue Wall (W) | Transfusion Sac (D) | — | — | — |
| Parasites | Advanced | Tick Nursery (M) | Molting Cyst (U) | Gland Spire (E) | — | Louse Warren (L) | Flea Pit (J) | Bile Cyst (S) | Leech Bog (G) | — | Engorgement Sac (B) |
| Spiders | Basic | Egg Sac Cluster (H) | Web Larder (F) | Matriarch Shrine (R) | Web Citadel (V) | Web Spire (P) | Snare Line (W) | Healing Cocoon (D) | Web Hub (J) | Web Trap (E) | Silk Zipline (T) |
| Spiders | Advanced | Silk Loom (M) | Silk Crucible (U) | Silk Obelisk (E) | — | Ambush Burrow (A) | Venom Den (V) | Siege Loom (S) | — | — | Brood Throne (B) |
| Termites | Basic | Clay Chamber (H) | Fungus Farm (F) | Nuptial Spire (R) | — | Spine Tower (P) | Mud Wall (W) | Ventilation Shaft (D) | — | — | — |
| Termites | Advanced | Nursery (M) | Metamorph Kiln (U) | Saliva Spire (E) | Soldier Gallery (G) | Cocoon Chamber (C) | Acid Vault (A) | Acid Cannon Mound (S) | — | — | Royal Cell (B) |
| Wasps | Basic | Paper Cell (H) | Nectar Cache (F) | Royal Comb (R) | Paper Nest (V) | Sting Turret (P) | Paper Wall (W) | Nectar Hall (D) | — | — | — |
| Wasps | Advanced | Raider Comb (M) | Metamorph Comb (U) | Paper Spire (E) | Guard Comb (G) | Hornet Loft (O) | Sting Gallery (A) | Mud Kiln (S) | — | — | Hornet Throne (B) |
