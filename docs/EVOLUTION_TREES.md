# Evolution trees

(prose to come)

<!-- evolution:generated:start -->

## Trees per faction and species (generated)

### Ants (`ants`)

```
row 0: Worker Ant [ant_worker]
row 1: Jelly Carrier [ant_jelly_carrier]   Nurse Ant [ant_nurse]   Rhino Beetle [ant_rhino_beetle]   Soldier Ant [ant_soldier]   Spitter [ant_spitter]
row 2: Major Ant [ant_major]

Soldier Ant --[Caste Chamber 60/120, 28 s]--> Major Ant
Worker Ant --[Caste Chamber 70/110, 24 s]--> Jelly Carrier
Worker Ant --[Fungus Garden 40/60, 18 s]--> Nurse Ant
Worker Ant --[Beetle Pen 200/350, 70 s]--> Rhino Beetle
Worker Ant --[Chitin Forge 40/50, 20 s]--> Soldier Ant
Worker Ant --[Venom Nest 40/70, 21 s]--> Spitter
```

```mermaid
graph TD
  ant_soldier[Soldier Ant] -->|Caste Chamber 60/120| ant_major[Major Ant]
  ant_worker[Worker Ant] -->|Caste Chamber 70/110| ant_jelly_carrier[Jelly Carrier]
  ant_worker[Worker Ant] -->|Fungus Garden 40/60| ant_nurse[Nurse Ant]
  ant_worker[Worker Ant] -->|Beetle Pen 200/350| ant_rhino_beetle[Rhino Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 40/50| ant_soldier[Soldier Ant]
  ant_worker[Worker Ant] -->|Venom Nest 40/70| ant_spitter[Spitter]
  any((every building)) -->|Evolution Spire 300/300| ant_super_beetle{{Super Beetle}}
```

Super bug progress counts **5 buildings**: Beetle Pen, Caste Chamber, Chitin Forge, Evolution Spire, Venom Nest.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Beetle Pen `ant_beetle_pen` | Horn Charge `trait_horn_charge` | Earth or Metal (fork) | 60/60, 16 |
| Caste Chamber `ant_caste_chamber` | Caste Bulk `trait_caste_bulk` (max 2) | Earth | 40/40, 12 |
| Chitin Forge `ant_chitin_forge` | Chitin Plating `trait_chitin_plating` (max 2) | Metal | 40/40, 12 |
| Evolution Spire `ant_upgrade_spire` | Spire Resonance `trait_spire_resonance` | Fire or Water (fork) | 50/70, 14 |
| Venom Nest `ant_venom_nest` | Venom Glands `trait_venom_glands` | Fire or Water (fork) | 40/40, 12 |

Set bonuses: **Elite** at 3 buildings (Visited 3 different mutation buildings: +30 HP and +2 damage.); **Apex** at 4 buildings (Visited 4 different mutation buildings: a further +60 HP, +1 armor and +10% attack speed.).

Super form **Elemental Apex** `super_ants`: ascend at Evolution Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Super Beetle `ant_super_beetle`; variants: Magma Beetle `ant_super_magma_beetle` when Fire dominates.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Ants / Red Ants (`ants`, `red_ants`)

```
row 0: Worker Ant [ant_worker]
row 1: Jelly Carrier [ant_jelly_carrier]   Nurse Ant [ant_nurse]   Rhino Beetle [ant_rhino_beetle]   Soldier Ant [ant_soldier]   Fire Spitter [red_fire_spitter]
row 2: Major Ant [ant_major]

Soldier Ant --[Caste Chamber 60/120, 28 s]--> Major Ant
Worker Ant --[Caste Chamber 70/110, 24 s]--> Jelly Carrier
Worker Ant --[Fungus Garden 40/60, 18 s]--> Nurse Ant
Worker Ant --[Beetle Pen 200/350, 70 s]--> Rhino Beetle
Worker Ant --[Chitin Forge 40/50, 20 s]--> Soldier Ant
Worker Ant --[Ember Nest 45/70, 21 s]--> Fire Spitter
```

```mermaid
graph TD
  ant_soldier[Soldier Ant] -->|Caste Chamber 60/120| ant_major[Major Ant]
  ant_worker[Worker Ant] -->|Caste Chamber 70/110| ant_jelly_carrier[Jelly Carrier]
  ant_worker[Worker Ant] -->|Fungus Garden 40/60| ant_nurse[Nurse Ant]
  ant_worker[Worker Ant] -->|Beetle Pen 200/350| ant_rhino_beetle[Rhino Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 40/50| ant_soldier[Soldier Ant]
  ant_worker[Worker Ant] -->|Ember Nest 45/70| red_fire_spitter[Fire Spitter]
  any((every building)) -->|Evolution Spire 300/300| ant_super_beetle{{Super Beetle}}
```

Super bug progress counts **5 buildings**: Beetle Pen, Caste Chamber, Chitin Forge, Evolution Spire, Ember Nest.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Beetle Pen `ant_beetle_pen` | Horn Charge `trait_horn_charge` | Earth or Metal (fork) | 60/60, 16 |
| Caste Chamber `ant_caste_chamber` | Caste Bulk `trait_caste_bulk` (max 2) | Earth | 40/40, 12 |
| Chitin Forge `ant_chitin_forge` | Chitin Plating `trait_chitin_plating` (max 2) | Metal | 40/40, 12 |
| Evolution Spire `ant_upgrade_spire` | Spire Resonance `trait_spire_resonance` | Fire or Water (fork) | 50/70, 14 |
| Ember Nest `red_ember_nest` | Ember Glands `trait_ember_glands` | Fire | 40/40, 12 |

Set bonuses: **Elite** at 3 buildings (Visited 3 different mutation buildings: +30 HP and +2 damage.); **Apex** at 4 buildings (Visited 4 different mutation buildings: a further +60 HP, +1 armor and +10% attack speed.).

Super form **Elemental Apex** `super_ants`: ascend at Evolution Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Super Beetle `ant_super_beetle`; variants: Magma Beetle `ant_super_magma_beetle` when Fire dominates.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Ants / Yellow Ants (`ants`, `yellow_ants`)

```
row 0: Worker Ant [ant_worker]
row 1: Jelly Carrier [ant_jelly_carrier]   Nurse Ant [ant_nurse]   Rhino Beetle [ant_rhino_beetle]   Soldier Ant [ant_soldier]   Spitter [ant_spitter]   Runner Ant [yellow_runner]

Worker Ant --[Fungus Garden 40/60, 18 s]--> Nurse Ant
Worker Ant --[Beetle Pen 200/350, 70 s]--> Rhino Beetle
Worker Ant --[Chitin Forge 40/50, 20 s]--> Soldier Ant
Worker Ant --[Venom Nest 40/70, 21 s]--> Spitter
Worker Ant --[Tunnel Network 70/110, 24 s]--> Jelly Carrier
Worker Ant --[Tunnel Network 50/60, 18 s]--> Runner Ant
```

```mermaid
graph TD
  ant_worker[Worker Ant] -->|Fungus Garden 40/60| ant_nurse[Nurse Ant]
  ant_worker[Worker Ant] -->|Beetle Pen 200/350| ant_rhino_beetle[Rhino Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 40/50| ant_soldier[Soldier Ant]
  ant_worker[Worker Ant] -->|Venom Nest 40/70| ant_spitter[Spitter]
  ant_worker[Worker Ant] -->|Tunnel Network 70/110| ant_jelly_carrier[Jelly Carrier]
  ant_worker[Worker Ant] -->|Tunnel Network 50/60| yellow_runner[Runner Ant]
  any((every building)) -->|Evolution Spire 300/300| ant_super_beetle{{Super Beetle}}
```

Super bug progress counts **5 buildings**: Beetle Pen, Chitin Forge, Evolution Spire, Venom Nest, Tunnel Network.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Beetle Pen `ant_beetle_pen` | Horn Charge `trait_horn_charge` | Earth or Metal (fork) | 60/60, 16 |
| Chitin Forge `ant_chitin_forge` | Chitin Plating `trait_chitin_plating` (max 2) | Metal | 40/40, 12 |
| Evolution Spire `ant_upgrade_spire` | Spire Resonance `trait_spire_resonance` | Fire or Water (fork) | 50/70, 14 |
| Venom Nest `ant_venom_nest` | Venom Glands `trait_venom_glands` | Fire or Water (fork) | 40/40, 12 |
| Tunnel Network `yellow_tunnel_network` | Tunnel Digger `trait_tunnel_digger` | Earth or Water (fork) | 40/40, 12 |

Set bonuses: **Elite** at 3 buildings (Visited 3 different mutation buildings: +30 HP and +2 damage.); **Apex** at 4 buildings (Visited 4 different mutation buildings: a further +60 HP, +1 armor and +10% attack speed.).

Super form **Elemental Apex** `super_ants`: ascend at Evolution Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Super Beetle `ant_super_beetle`; variants: Magma Beetle `ant_super_magma_beetle` when Fire dominates.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Spiders (`spiders`)

```
row 0: Spiderling [spider_spiderling]
row 1: Cocoon Tender [spider_cocoon_tender]   Giant Tarantula [spider_giant_tarantula]   Silk Healer [spider_silk_healer]   Trapdoor Spider [spider_trapdoor]   Silk Weaver [spider_weaver]   Widow [spider_widow]

Spiderling --[Evolution Spire 80/120, 26 s]--> Cocoon Tender
Spiderling --[Brood Throne 220/380, 75 s]--> Giant Tarantula
Spiderling --[Cocoon Larder 50/70, 20 s]--> Silk Healer
Spiderling --[Ambush Burrow 60/80, 24 s]--> Trapdoor Spider
Spiderling --[Silk Loom 50/70, 22 s]--> Silk Weaver
Spiderling --[Venom Den 80/140, 32 s]--> Widow
```

```mermaid
graph TD
  spider_spiderling[Spiderling] -->|Evolution Spire 80/120| spider_cocoon_tender[Cocoon Tender]
  spider_spiderling[Spiderling] -->|Brood Throne 220/380| spider_giant_tarantula[Giant Tarantula]
  spider_spiderling[Spiderling] -->|Cocoon Larder 50/70| spider_silk_healer[Silk Healer]
  spider_spiderling[Spiderling] -->|Ambush Burrow 60/80| spider_trapdoor[Trapdoor Spider]
  spider_spiderling[Spiderling] -->|Silk Loom 50/70| spider_weaver[Silk Weaver]
  spider_spiderling[Spiderling] -->|Venom Den 80/140| spider_widow[Widow]
  any((every building)) -->|Evolution Spire 300/300| spider_super_tarantula{{Super Tarantula}}
```

Super bug progress counts **5 buildings**: Ambush Burrow, Brood Throne, Silk Loom, Evolution Spire, Venom Den.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Ambush Burrow `spider_ambush_burrow` | Ambush Instinct `trait_ambush_instinct` | Earth | 40/40, 12 |
| Brood Throne `spider_brood_throne` | Brood Mass `trait_brood_mass` (max 2) | Earth or Fire (fork) | 60/60, 16 |
| Silk Loom `spider_silk_loom` | Web Spinner `trait_web_spinner` | Metal | 40/40, 12 |
| Evolution Spire `spider_upgrade_spire` | Spire Resonance `trait_spider_resonance` | Metal or Water (fork) | 50/70, 14 |
| Venom Den `spider_venom_den` | Venom Sacs `trait_venom_sacs` | Fire or Water (fork) | 40/40, 12 |

Set bonuses: **Elite** at 3 buildings (Visited 3 different mutation buildings: +30 HP and +2 damage.); **Apex** at 4 buildings (Visited 4 different mutation buildings: a further +60 HP, +1 armor and +10% attack speed.).

Super form **Elemental Apex** `super_spiders`: ascend at Evolution Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Super Tarantula `spider_super_tarantula`; variants: Tide Widow `spider_super_tide_widow` when Water dominates.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

## Element matrix (generated)

Percent of a basic attack's damage, attacker element (row) against target element (column):

| attacker \ target | Fire | Water | Earth | Metal |
|---|---|---|---|---|
| Fire | 100 | 70 | 100 | 155 |
| Water | 130 | 100 | 80 | 100 |
| Earth | 100 | 120 | 100 | 90 |
| Metal | 80 | 100 | 110 | 100 |

Element hooks:

- `steam_burst` (Water hits Fire): Water extinguishes Fire: the target's burns are put out at once and its fire abilities are locked for 3 s. VFX `vfx_steam_burst`.
- `melt` (Fire hits Metal): Fire melts Metal plating: -3 armor for 3 s. VFX `vfx_melt`.
- `shatter` (Metal hits Earth): Metal cuts into Earth's rock shell (cracking VFX; the +25% is in the table). VFX `vfx_shatter`.
- `dam` (Earth hits Water): Earth dams Water: -20% speed for 2 s. VFX `vfx_dam`.

| aspect | colour | icon | material | vfx | stats per point | abilities | resists |
|---|---|---|---|---|---|---|---|
| Fire `fire` | `#ff5a1f` | `element_fire` | `mat_fire_embers` | `vfx_fire_embers` | attack_speed_pct +12 | evo_fire_burn | - |
| Water `water` | `#1f6fff` | `element_water` | `mat_water_droplets` | `vfx_water_droplets` | hp +35 | evo_water_chill, evo_water_mist | - |
| Earth `earth` | `#c8962c` | `element_earth` | `mat_earth_rock` | `vfx_earth_dust` | hp +35, scale_pct +10 | evo_earth_tremor | dot 60% |
| Metal `metal` | `#9aa4ae` | `element_metal` | `mat_metal_steel` | `vfx_metal_glint` | armor +1, speed -0.15 | evo_metal_mandibles | pierce 80% |

| hybrid | aspects | colour | icon | vfx | takes | stats |
|---|---|---|---|---|---|---|
| Iron Colossus `combo_iron_colossus` | earth + metal | `#6d7680` | `combo_iron_colossus` | `vfx_iron_colossus` | Fire 100%, Metal 100% | - |
| Lava `combo_lava` | earth + fire | `#ff7a2a` | `combo_lava` | `vfx_lava` | Metal 100%, Water 100% | - |
| Molten `combo_molten` | fire + metal | `#ff9b3a` | `combo_molten` | `vfx_molten` | Fire 100%, Water 100% | - |
| Mud `combo_mud` | earth + water | `#7a5a32` | `combo_mud` | `vfx_mud` | Earth 100%, Metal 100% | - |
| Rust `combo_rust` | metal + water | `#a8552a` | `combo_rust` | `vfx_rust` | Earth 100%, Fire 100% | - |
| Steam `combo_steam` | fire + water | `#d8e4ee` | `combo_steam` | `vfx_steam` | Fire 100%, Water 100% | - |

## Ids for Agents G (models, materials), L (VFX) and O (icons) (generated)

- Super form units (G: one model each; O: unit icon): `ant_super_beetle`, `ant_super_magma_beetle`, `spider_super_tarantula`, `spider_super_tide_widow`.
- Element materials (G: a material per element on chitin/silk plates): `mat_earth_rock`, `mat_fire_embers`, `mat_metal_steel`, `mat_water_droplets`.
- Element and hybrid VFX (L): `vfx_earth_dust`, `vfx_fire_embers`, `vfx_metal_glint`, `vfx_water_droplets`, `vfx_iron_colossus`, `vfx_lava`, `vfx_molten`, `vfx_mud`, `vfx_rust`, `vfx_steam`; hook VFX: `vfx_steam_burst`, `vfx_melt`, `vfx_shatter`, `vfx_dam`.
- Icons (O): traits `trait_ambush_instinct`, `trait_brood_mass`, `trait_caste_bulk`, `trait_chitin_plating`, `trait_ember_glands`, `trait_horn_charge`, `trait_spider_resonance`, `trait_spire_resonance`, `trait_tunnel_digger`, `trait_venom_glands`, `trait_venom_sacs`, `trait_web_spinner`; elements `element_earth`, `element_fire`, `element_metal`, `element_water`; hybrids `combo_iron_colossus`, `combo_lava`, `combo_molten`, `combo_mud`, `combo_rust`, `combo_steam`; set bonuses `set_apex`, `set_elite`; super forms `super_ants`, `super_spiders`.
- New abilities (O: ability icon each): `ant_beetle_charge`, `ant_super_quake`, `evo_dam`, `evo_earth_tremor`, `evo_fire_burn`, `evo_melt`, `evo_metal_mandibles`, `evo_venom_bite`, `evo_water_chill`, `evo_water_mist`, `spider_super_web_storm`, `spider_tarantula_stomp`, `spider_web_shot`.
- Trait ids: `trait_ambush_instinct`, `trait_brood_mass`, `trait_caste_bulk`, `trait_chitin_plating`, `trait_ember_glands`, `trait_horn_charge`, `trait_spider_resonance`, `trait_spire_resonance`, `trait_tunnel_digger`, `trait_venom_glands`, `trait_venom_sacs`, `trait_web_spinner`.
- Aspect ids: `earth`, `fire`, `metal`, `water`; hybrid names: Iron Colossus `combo_iron_colossus`, Lava `combo_lava`, Molten `combo_molten`, Mud `combo_mud`, Rust `combo_rust`, Steam `combo_steam`.

<!-- evolution:generated:end -->
