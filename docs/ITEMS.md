# Items

WC3-style hero items: six inventory slots, items bought at shops or dropped by creeps, stats that feed the hero's
attributes, consumables with charges and shared cooldowns, and spell artifacts. All numbers live in
`data/items/*.json` (schema `schema/item.schema.json`), item spells in `data/abilities/item_*.json` and shops in the
`shop` block of `data/buildings`. The sim (`sim/items.gd` definitions, `sim/inventory.gd` runtime) only runs generic
rules. `python3 tools/validate.py` checks the data, `python3 tools/item_report.py --check` checks prices against the
budget below.

## Inventory and slots
- Six slots, as on the hero card (2 x 3). A hero opens `item_slots` (hero data) at level 1 and one more per
  `item_slot` unlock; the rest are locked. Queen Ant 5 (6th at level 9, Royal Satchel), Matriarch Spider 4 (5th at
  level 4, 6th at level 9). The validator keeps base + unlocks at 6 or less.
- Any open slot holds any item. `slot` (hand, body, charm, consumable, passive, artifact) says what an item is (icon
  frames, shop grouping, budget), not where it goes.
- A hero's bag belongs to its hero record, so it survives death and revive like levels and skills.
- Special units may carry items too (`item_slots` on a unit, e.g. a future courier): they pick up, carry, give,
  use and drop items like heroes, but item stats only apply to heroes (they feed hero attributes).

## Item fields
| field | meaning |
|---|---|
| `icon`, `icon_color`, `school` | Icon id for Agent O's atlas, the item's iconic `#rrggbb` colour, and its theme family (chitin, venom, silk, amber, pollen, wing, spore, ember, nectar, dew, storm, shadow, earth). |
| `rarity`, `level` | common, uncommon, rare, epic, relic. `level` = hero level needed to buy, pick up or receive it. |
| `cost` | `{food, minerals}`. Consumables cost food (bodies vs potions is a real choice); gear and tomes cost minerals. |
| `stats` | Flat bonuses: `strength`, `agility`, `intelligence`, `damage`, `armor`, `hp`, `mana`, `hp_regen`, `mana_regen` (per second), `move_speed` (world units/s), `attack_speed` (percent), `vision`, `aura_radius` (world units, added to the hero's own aura). |
| `active` | Ability cast by Use Item (kind `target`: unit, point or self). |
| `abilities`, `on_hit` | Passives and auras granted while carried; `on_hit` must be passive `on_attack` abilities. |
| `use` | Instant effects run by the inventory: `strength` / `agility` / `intelligence` (permanent, tomes), `xp`, `levels`, `teleport: "home"` after `delay` seconds. |
| `reincarnate` | `{hp_percent, delay}`: when the carrier dies it comes back where it fell, keeping all its items; one charge. |
| `charges`, `stackable`, `max_stack`, `keep_empty` | Each use spends a charge; at 0 the item is used up unless `keep_empty`. Stackable copies merge into one slot up to `max_stack` charges. |
| `cooldown`, `cooldown_group` | Seconds before another item of the same group can be used on that hero (default group: the item id). Active items use the larger of this and their ability's cooldown. |
| `unique` | One copy per hero. |
| `on_death` | `drop` (default: falls at the death spot), `keep` (bound, relics), `destroy`. |
| `droppable`, `sellable` | Default true. |
| `tooltip` | Short text with `{placeholders}` (stat and use keys, `charges`, `cooldown`, `level`, `max_stack`, `delay`, `hp_percent`); `world.inventory.tooltip(id)` fills them in, the validator rejects unknown ones. |

## How bonuses stack
Items never get a second stat system. In order:
1. **Attributes**: base + per level, then the hybrid form's bonus, then item and tome strength / agility /
   intelligence. `HeroDef.derived(level, bonus)` turns them into HP (25 per STR), HP regen, armor (0.3 per AGI),
   attack speed (1% per AGI), mana (15 per INT), mana regen and primary-attribute damage, exactly as levels do.
2. **Flat item stats** are added on top: damage, armor, HP, mana, regen, move speed, attack speed percent (additive
   with agility's), vision, aura radius.
3. **Percent modifiers** apply last, to the whole sum: buffs and debuffs (`stat_mod`), auras (item auras included)
   and, once Agent J's day/night lands, the circadian bias. So a +6 damage blade on a hero under a +30% frenzy
   is worth +7.8, and a slow halves item move speed too. Floors (minimum speed and attack speed) are unchanged.

Gaining max HP or mana from an item raises current HP / mana by the same amount; losing it only clamps.

## Using items
- **Active items** (`active`): Use Item issues an ordinary CAST of the item's ability (approach, windup, targeting
  rules and validation are the ability system's). When it fires, one charge is spent and the item's cooldown group
  starts on the hero; every item of that group gets the same cooldown on its ability, so casting the ability
  directly (spell-area hotkey) obeys it too. Item abilities are granted at rank 1 while the item is carried (an
  active with no charges left is not).
- **Use items** (`use`, no ability): act at once. Tomes add permanent attributes (kept in the bag, survive
  everything); Ancient Molt grants a whole level through the normal XP path (level-up event, unlocks, forms);
  Homing Pheromone teleports to the nearest own finished drop-off (hive or nest) after its delay.
- **Passives, auras, on-hit** need no command: they work while carried, through the ability system.
- **Resurrect charm** (Cicada Shell): spent at the moment of death; after the delay the hero rises at the death spot
  with half HP and every item. An altar revive already paid for is refunded.

## Ground items, pickup and death
- `world.spawn_item_drop(item_id, pos, charges = -1, source = "map")` puts an item on the ground and returns its id
  in `world.inventory.ground_items()`. This is the hook for creep drop tables (see Agent M below), map items and
  triggers.
- Pick up = `Command.pickup_item`: the hero walks to the item and takes it when its body is within 1 of it. Any
  new order cancels the walk. No automatic pickup (WC3).
- Drop = at the hero's feet. Give = to another own hero; out of range (bodies within 1.5) the giver walks over,
  following a moving receiver.
- Hero death: every `drop` item falls on a small ring at the death spot (`item_dropped`, source `death`), `keep`
  items stay in the bag, `destroy` items vanish (`item_destroyed`). Special units drop everything not kept.
- Level, `unique` and free-slot rules apply to every way in: pickup, buy and give.

## Shops
`shop: {range, sell_percent, buys, stock: [{item, count, restock, price, requires}]}` on a building.
- A hero within `range` of the building's edge buys from the shelf and sells any sellable item back.
- Neutral shops (owner -1) serve every player; a faction shop serves its owner only. Unfinished shops do not trade.
- Each stock line starts at `count` copies; while below it, one copy comes back every `restock` seconds (0 = never).
  `price` overrides the item cost at that shop; `requires` lists buildings the buyer must own, finished.
- Selling pays `sell_percent` (default 50) of the item's cost, scaled by charges left (a stack of 3 one-charge
  potions sells as 3 potions). Sold items do not return to the shelf.

| shop | who | stock |
|---|---|---|
| `neutral_merchant_stand` Beetle Merchant (map structure, invulnerable) | everyone | potions, Moth Dust, the three tomes, Ancient Molt, uncommon gear, Web Wand, Silk Spool, Ember Seed, Venom Fang, Acid Orb, Heal Pulse Charm, Cicada Shell |
| `ant_trading_post` Aphid Market, `spider_trading_post` Silk Bazaar (0/120, 1-3 workers, 35 s) | owner | Honeydew Drop, Dew Bead, Wind Seed, Homing Pheromone, the four commons; Chitin Plate and Nectar Draught after the tier-2 spire |

Mercenary camps (Agent M) are separate neutral buildings and coexist with merchants.

## Balance: the stat budget
One point of each stat is worth (in resources, food and minerals alike):

| stat | value | why |
|---|---|---|
| strength / agility / intelligence | 30 | 25 HP + regen / 0.3 armor + 1% attack speed / 15 mana + regen, and +1 damage on the primary |
| damage | 20 | |
| armor | 45 | about 6% eHP each |
| HP | 1.2 | |
| mana | 1.0 | |
| HP regen | 60 per HP/s | |
| mana regen | 90 per mana/s | |
| move speed | 300 per 1.0 (150 per 0.5) | |
| attack speed | 8 per % | |
| vision | 12 per world unit | |
| aura radius | 40 per world unit | |

An item's value = its stats + the hand-priced value of its spell, aura, on-hit or use (`ABILITY_VALUE` in
`tools/item_report.py`). Its cost is value x the rarity multiplier, rounded to 5:

| rarity | cost per point of value | hero levels | role |
|---|---|---|---|
| common | 1.00 | 1-2 | first buys, potions, creep drops from tiny camps |
| uncommon | 0.95 | 1-3 | the faction post after tier 2, early artifacts |
| rare | 0.90 | 1-5 | mid-game spells and tomes (rare consumables may be level 1) |
| epic | 0.85 | 5-7 | after the level 5 form |
| relic | 0.80 | 7-10 | late game; bound to the hero (kept on death) |

Rarer items are more efficient per resource (up to 25% for relics), which pays for the level gate and their
scarcity (one copy at the merchant, or a big camp's drop).

**Interaction with hero levels.** A level 1 Queen has 650 HP and 24 damage; by level 10 she gains about 24 STR
(600 HP) from levels alone. A common +6 damage blade (120) is +25% damage at level 1 and about +12% at level 10,
so early gear matters most early, as in WC3. Level gates keep relics (+22 damage, +10 STR) out of a level 3
hero's hands: they are tuned against level 8+ heroes, where they are roughly one more hero level each.

**The halved HP pace.** Unit and hero HP were halved for SC2-speed fights (BALANCE_NOTES), but attribute HP was
not. So flat HP items use about half the WC3 value (Chitin Plate +75, not +150), heal potions restore 150 / 300
(23% / 46% of a level 1 hero, like WC3's 250 on a 700 HP hero), and flat damage is priced lower than an attribute
(20 vs 30): against half-HP units every damage point already kills twice as fast.

## The items (47)
Thirty-five gear, consumables and tomes plus twelve spell artifacts. Agent M's sixteen creep drop ids (honeydew,
spotted shell, chirp whistle, pincer charm, blood vial, acid gland, wasp stinger, royal jelly, mantis claw,
centipede leg, glass wing, amber relic, chitin plate, rhino horn, scorpion tail, stag antler) are all here.

### Hand (9)

| id | name | rarity | lvl | cost f/m | stats | effect | flags | school / colour |
|---|---|---|---|---|---|---|---|---|
| item_mandible_blade | Mandible Blade | common | 1 | 0/120 | +6 damage | - | - | chitin `#b8b8a0` |
| item_acid_gland | Acid Gland | uncommon | 2 | 0/135 | +4 damage | on hit: Acid Sting | - | venom `#9bd432` |
| item_wasp_stinger | Wasp Stinger | uncommon | 2 | 0/210 | +7 damage, +10 atk spd % | - | - | venom `#f0c419` |
| item_beetle_horn | Beetle Horn | uncommon | 3 | 0/220 | +5 str, +4 damage | - | - | chitin `#5a3d2b` |
| item_venom_fang | Venom Fang | uncommon | 3 | 0/190 | +3 damage, +2 agi | on hit: Fang Venom | - | venom `#6b2d8f` |
| item_mantis_claw | Mantis Claw | rare | 4 | 0/325 | +12 damage, +4 agi | - | - | chitin `#4fa83d` |
| item_spore_staff | Spore Staff | rare | 4 | 0/385 | +8 int, +100 mana, +1.0 mana/s | - | - | spore `#7a9e5a` |
| item_scorpion_tail | Scorpion Tail | epic | 6 | 0/475 | +12 damage, +4 str | on hit: Scorpion Venom | - | venom `#8a2f1c` |
| item_rhino_horn | Ancient Rhino Horn | relic | 8 | 0/665 | +22 damage, +10 str, +2 armor | - | unique, keep on death | chitin `#3b2a20` |

### Body (6)

| id | name | rarity | lvl | cost f/m | stats | effect | flags | school / colour |
|---|---|---|---|---|---|---|---|---|
| item_spotted_shell | Spotted Shell | common | 1 | 0/90 | +2 armor | - | - | chitin `#d63a2f` |
| item_chitin_plate | Chitin Plate | uncommon | 2 | 0/255 | +4 armor, +75 hp | - | - | chitin `#7d6b55` |
| item_dragonfly_boots | Dragonfly Wing Boots | uncommon | 2 | 0/140 | +0.5 speed | - | unique | wing `#4cc3d9` |
| item_silk_cloak | Silk Cloak | uncommon | 2 | 0/230 | +2 armor, +3 agi, +1.0 HP/s | - | - | silk `#e8e4f0` |
| item_glass_wing | Glass Wing Mantle | epic | 6 | 0/380 | +8 agi, +0.4 speed, +2 armor | - | unique | wing `#bfe9f2` |
| item_stag_antler | Stag Antler Guard | epic | 6 | 0/410 | +10 str, +4 armor | - | - | chitin `#6e4b2a` |

### Charm (6)

| id | name | rarity | lvl | cost f/m | stats | effect | flags | school / colour |
|---|---|---|---|---|---|---|---|---|
| item_amber_shard | Amber Shard | common | 1 | 0/135 | +3 int, +0.5 mana/s | - | - | amber `#ffb000` |
| item_pincer_charm | Pincer Charm | common | 1 | 0/90 | +3 str | - | - | chitin `#a0522d` |
| item_chirp_whistle | Chirp Whistle | uncommon | 2 | 0/170 | +3 agi | use: Rally Chirp | - | wing `#9acd32` |
| item_firefly_lantern | Glowing Firefly Lantern | uncommon | 2 | 0/110 | +4 vision | use: Firefly Flare | - | ember `#d4ff5c` |
| item_centipede_leg | Centipede Leg | uncommon | 3 | 0/160 | +0.3 speed, +10 atk spd % | - | - | earth `#b5562a` |
| item_pollen_charm | Pollen Charm | rare | 4 | 0/290 | +4 int | aura: Pollen Cloud | unique | pollen `#ffd84a` |

### Passive (2)

| id | name | rarity | lvl | cost f/m | stats | effect | flags | school / colour |
|---|---|---|---|---|---|---|---|---|
| item_cicada_shell | Cicada Shell | rare | 4 | 0/495 | - | revive 50% after 3 s | unique, 1 ch | amber `#e0a64a` |
| item_amber_relic | Amber Relic | relic | 8 | 0/700 | +6 str, +6 agi, +6 int, +3 armor, +2.0 HP/s, +2.0 aura radius | - | unique, keep on death | amber `#ff8c00` |

### Consumable (12)

| id | name | rarity | lvl | cost f/m | stats | effect | flags | school / colour |
|---|---|---|---|---|---|---|---|---|
| item_blood_vial | Blood Vial | common | 1 | 60/0 | - | use: Blood Vial | stack 3, 1 ch, cd 10 s [heal_potion] | venom `#a3162a` |
| item_dew_bead | Dew Bead | common | 1 | 60/0 | - | use: Dew Bead | stack 5, 1 ch, cd 10 s [mana_potion] | dew `#7fd3f0` |
| item_honeydew_drop | Honeydew Drop | common | 1 | 40/0 | - | use: Honeydew Sip | stack 5, 1 ch, cd 10 s [heal_potion] | nectar `#e8c547` |
| item_wind_seed | Wind Seed | common | 1 | 50/0 | - | use: Wind Seed | stack 3, 1 ch, cd 20 s [scroll] | wing `#cfe8b0` |
| item_brawn_bark | Brawn Bark Scroll | uncommon | 1 | 0/140 | - | use: strength 2 | 1 ch, cd 1 s [tome] | earth `#8b5a2b` |
| item_homing_pheromone | Homing Pheromone | uncommon | 1 | 0/85 | - | use: teleport home, delay 3 | stack 3, 1 ch, cd 30 s [teleport] | earth `#c98a4b` |
| item_moonpetal_scroll | Moonpetal Scroll | uncommon | 1 | 0/140 | - | use: intelligence 2 | 1 ch, cd 1 s [tome] | dew `#9fa8ff` |
| item_swiftleaf_scroll | Swiftleaf Scroll | uncommon | 1 | 0/140 | - | use: agility 2 | 1 ch, cd 1 s [tome] | wing `#6fbf4a` |
| item_moth_dust | Moth Dust | uncommon | 2 | 85/0 | - | use: Moth Dust | 1 ch, cd 30 s [dust] | shadow `#8c86a8` |
| item_nectar_draught | Nectar Draught | uncommon | 2 | 95/0 | - | use: Nectar Draught | stack 3, 1 ch, cd 10 s [heal_potion] | nectar `#f2a516` |
| item_ancient_molt | Ancient Molt | rare | 1 | 0/450 | - | use: levels 1 | 1 ch, cd 1 s [tome], unsellable | chitin `#d9c9a3` |
| item_royal_jelly | Royal Jelly Vial | rare | 3 | 0/450 | - | use: strength 2, agility 2, intelligence 2 | 1 ch, cd 1 s [tome] | nectar `#fff1a8` |

### Artifact (12)

| id | name | rarity | lvl | cost f/m | stats | effect | flags | school / colour |
|---|---|---|---|---|---|---|---|---|
| item_silk_spool | Silk Spool | uncommon | 2 | 0/95 | - | use: Silk Bind | unique, 5 ch | silk `#ded6c4` |
| item_web_wand | Web Wand | uncommon | 2 | 0/135 | - | use: Web Snare | unique, 4 ch | silk `#f5f5ff` |
| item_ember_seed | Ember Seed | uncommon | 3 | 0/210 | - | use: Ember Seed | unique | ember `#ff5a1f` |
| item_acid_orb | Acid Orb | rare | 4 | 0/370 | +3 int | use: Acid Orb | unique | venom `#7cff3a` |
| item_heal_pulse_charm | Heal Pulse Charm | rare | 4 | 0/350 | +1.0 HP/s | use: Heal Pulse | unique | pollen `#ff9ec7` |
| item_hoarfrost_bead | Hoarfrost Bead | rare | 5 | 0/365 | +75 mana | use: Hoarfrost | unique | dew `#bfefff` |
| item_mantis_totem | Mantis Totem | epic | 6 | 0/460 | +6 damage | use: Mantis Frenzy | unique | earth `#3f8f3a` |
| item_moonmoth_lamp | Moonmoth Lamp | epic | 6 | 0/525 | +5 int, +1.0 mana/s | use: Moonmoth Glow | unique | dew `#b6a6ff` |
| item_storm_wing | Storm Wing | epic | 6 | 0/460 | +4 agi | use: Storm Gale | unique | storm `#5b8cff` |
| item_carapace_idol | Carapace Idol | epic | 7 | 0/485 | +2 armor | use: Carapace Ward | unique | chitin `#8a8f99` |
| item_nettle_crown | Nettle Crown | epic | 7 | 0/560 | +5 str, +2 armor | aura: Nettle Sting | unique | spore `#4b7a2c` |
| item_thunderbug_jar | Thunderbug Jar | relic | 8 | 0/745 | +6 int, +150 mana | use: Thunderbug Bolt | unique | storm `#ffe94a` |


## Client API (for Agent I)
All reads are on `world.inventory` and never change sim state; all changes are commands.

**Queries**
| call | returns |
|---|---|
| `capacity(e)` | open slots (0 = carries nothing) |
| `slots_of(e)` | 6 entries: `{}` empty, `{"locked": true}`, or `{uid, item, charges, cooldown, cooldown_total, usable, locked}`; `uid` follows an item between slots |
| `item_in(e, slot)`, `charges_in(e, slot)`, `cooldown_left(e, slot)` | per slot |
| `item_spells(e)` | `[{ability, slot, item}]` for the spell area (castable item abilities in slot order) |
| `granted_abilities(e)` | every ability items give (also included in `world.abilities.abilities_of(e)`) |
| `def(item_id)` | the `ItemDef` (name, description, icon, icon_color, school, rarity, slot, cost, level, stats, ...) |
| `tooltip(item_id)` | tooltip with placeholders filled |
| `receive_error(e, item_id)` | why the hero cannot take it ("" = can): grey out shop buttons |
| `ground_items()`, `ground_item(id)` | items on the ground: `id, item, charges, position, source` |
| `is_shop(b)`, `shop_stock(b, player)` | shelf: `{item, count, max, price, restock_left, restock_total, requires, locked}` |
| `sell_value(e, slot, shop)` | what selling pays |
| `tome_attributes(e)` | permanent `{str, agi, int}` from tomes |
| `world.heroes.stats(e)` | everything derived, items included (`vision_bonus` is new) |

**Commands** (`sim/command.gd`, new enum values at the end of `Command.Type` so replays keep their meaning)
| factory | type id |
|---|---|
| `Command.pickup_item(tick, player, hero_id, ground_id)` | `ITEM_PICKUP` |
| `Command.drop_item(tick, player, hero_id, slot)` | `ITEM_DROP` |
| `Command.move_item(tick, player, hero_id, slot, to_slot)` | `ITEM_MOVE` (swap, or merge stacks) |
| `Command.give_item(tick, player, hero_id, slot, to_hero_id)` | `ITEM_GIVE` |
| `Command.use_item(tick, player, hero_id, slot, target = -1, pos = ZERO, shift = false)` | `ITEM_USE` |
| `Command.buy_item(tick, player, hero_id, shop_id, item_id)` | `ITEM_BUY` |
| `Command.sell_item(tick, player, hero_id, slot, shop_id)` | `ITEM_SELL` |

Refusals come back as the usual `rejected {reason}` events ("inventory full", "requires hero level 4", "item is on
cooldown", "too far from the shop", "out of stock", "not your shop", "only one X per hero", ...).

Suggested input (WC3): numpad 7 8 4 5 1 2 use slots 0-5 (they clash with nothing on the bar); right-click a ground
item = pickup; drag between slots = move; drag onto a hero = give; drag onto the ground = drop; shop panel when a
shop is selected and a hero of yours is near.

**Events** (`world.events`, every event also has `tick`)
| type | fields |
|---|---|
| `item_dropped` | `pickup` (ground id), `item`, `pos`, `source` (creep type, `death`, `hero`, `map`), `charges`, `hero` (who dropped it, if any) |
| `item_picked` | `pickup`, `item`, `hero`, `player`, `slot`, `charges` |
| `item_used` | `hero`, `player`, `item`, `slot`, `charges` (left), `target`, `pos` |
| `item_bought` | `hero`, `player`, `item`, `shop`, `slot`, `cost`, `stock` (left) |
| `item_sold` | `hero`, `player`, `item`, `shop`, `slot`, `refund` |
| `item_moved` | `hero`, `player`, `from`, `to` |
| `item_given` | `from`, `to`, `player`, `item`, `slot_from`, `slot_to` |
| `item_destroyed` | `hero`, `item`, `slot`, `reason` |
| `item_restocked` | `shop`, `item`, `count` |
| `item_teleported` | `id`, `player`, `item`, `from`, `to` |
| `hero_revived` | gains `item` when a resurrect charm did it |

`item_dropped` and `item_picked` keep Agent M's field names, so their client code keeps working.

## Notes for other agents
- **Agent M (neutrals, unmerged)**: on merge, `neutral._drop` should call `world.spawn_item_drop(item, pos, -1,
  source_type)` instead of keeping its own pickups, and `_collect_pickups`, `hero_items`, `item_capacity`,
  `BASE_ITEM_SLOTS` and `HeroRecord.items` go away (inventories live in `world.inventory`, slots in hero data).
  Auto-pickup on walk-over is replaced by the explicit pickup command.
- **Agent O (icons)**: every item has `icon` (`icon_item_*`), `icon_color` and `school`; rarity frames by `rarity`.
- **Agent N (game text)**: names, descriptions and tooltips are in the item files; tooltips use placeholders so
  numbers never drift from data.
- **Agent J (day/night)**: no item reads the clock; its percent bias multiplies the flat item sum (stacking above).
- **Agent K (abilities)**: item spells are ordinary abilities with `item_` ids; `abilities_of` appends item grants
  last (one small hook in `sim/abilities.gd`).

## Known limits
- `vision` and Moth Dust's invisibility are exposed but do nothing in the sim until fog of war exists.
- "Ally" means the same player until the sim has teams (`Inventory._allied`).
- Drop is at the hero's feet (no walk-to-point drop yet); buy and sell need the hero in range (no walk-to-shop).
