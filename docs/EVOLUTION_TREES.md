# Evolution trees

(prose to come)

<!-- evolution:generated:start -->

## Trees per faction and species (generated)

### Ants (`ants`)

```
row 0: Worker Ant [ant_worker]
row 1: Alate [ant_alate]   Bombardier Beetle [ant_bombardier_beetle]   Burster [ant_burster]   Herald [ant_herald]   Jelly Carrier [ant_jelly_carrier]   Nurse Ant [ant_nurse]   Resin Layer [ant_resin_layer]   Rhino Beetle [ant_rhino_beetle]   Soldier Ant [ant_soldier]   Spitter [ant_spitter]   Thorn Archer [ant_thorn_archer]
row 2: Bullet Ant [ant_bullet_ant]   Major Ant [ant_major]   Thorn Marksman [ant_thorn_marksman]   Thorn Volleyer [ant_thorn_volleyer]

Soldier Ant --[Chitin Forge 45/75, 24 s]--> Bullet Ant   (needs Beetle Pen)
Soldier Ant --[Caste Chamber 70/140, 28 s]--> Major Ant
Thorn Archer --[Evolution Spire 30/50, 22 s]--> Thorn Marksman   (needs Beetle Pen)
Thorn Archer --[Evolution Spire 50/80, 22 s]--> Thorn Volleyer   (needs Beetle Pen)
Worker Ant --[Royal Altar 60/90, 22 s]--> Alate   (needs Evolution Spire)
Worker Ant --[Beetle Pen 130/180, 32 s]--> Bombardier Beetle
Worker Ant --[Chitin Forge 35/45, 12 s]--> Burster   (needs Evolution Spire)
Worker Ant --[Royal Altar 80/140, 24 s]--> Herald   (needs Beetle Pen)
Worker Ant --[Caste Chamber 30/50, 24 s]--> Jelly Carrier
Worker Ant --[Fungus Garden 40/60, 18 s]--> Nurse Ant
Worker Ant --[Evolution Spire 40/60, 20 s]--> Resin Layer
Worker Ant --[Beetle Pen 270/440, 70 s]--> Rhino Beetle
Worker Ant --[Chitin Forge 40/50, 20 s]--> Soldier Ant
Worker Ant --[Venom Nest 40/70, 21 s]--> Spitter
Worker Ant --[Evolution Spire 40/50, 18 s]--> Thorn Archer
```

```mermaid
graph TD
  ant_soldier[Soldier Ant] -->|Chitin Forge 45/75| ant_bullet_ant[Bullet Ant]
  ant_soldier[Soldier Ant] -->|Caste Chamber 70/140| ant_major[Major Ant]
  ant_thorn_archer[Thorn Archer] -->|Evolution Spire 30/50| ant_thorn_marksman[Thorn Marksman]
  ant_thorn_archer[Thorn Archer] -->|Evolution Spire 50/80| ant_thorn_volleyer[Thorn Volleyer]
  ant_worker[Worker Ant] -->|Royal Altar 60/90| ant_alate[Alate]
  ant_worker[Worker Ant] -->|Beetle Pen 130/180| ant_bombardier_beetle[Bombardier Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 35/45| ant_burster[Burster]
  ant_worker[Worker Ant] -->|Royal Altar 80/140| ant_herald[Herald]
  ant_worker[Worker Ant] -->|Caste Chamber 30/50| ant_jelly_carrier[Jelly Carrier]
  ant_worker[Worker Ant] -->|Fungus Garden 40/60| ant_nurse[Nurse Ant]
  ant_worker[Worker Ant] -->|Evolution Spire 40/60| ant_resin_layer[Resin Layer]
  ant_worker[Worker Ant] -->|Beetle Pen 270/440| ant_rhino_beetle[Rhino Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 40/50| ant_soldier[Soldier Ant]
  ant_worker[Worker Ant] -->|Venom Nest 40/70| ant_spitter[Spitter]
  ant_worker[Worker Ant] -->|Evolution Spire 40/50| ant_thorn_archer[Thorn Archer]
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
row 1: Alate [ant_alate]   Bombardier Beetle [ant_bombardier_beetle]   Burster [ant_burster]   Herald [ant_herald]   Jelly Carrier [ant_jelly_carrier]   Nurse Ant [ant_nurse]   Resin Layer [ant_resin_layer]   Rhino Beetle [ant_rhino_beetle]   Soldier Ant [ant_soldier]   Thorn Archer [ant_thorn_archer]   Fire Spitter [red_fire_spitter]
row 2: Bullet Ant [ant_bullet_ant]   Major Ant [ant_major]   Thorn Marksman [ant_thorn_marksman]   Thorn Volleyer [ant_thorn_volleyer]

Soldier Ant --[Chitin Forge 45/75, 24 s]--> Bullet Ant   (needs Beetle Pen)
Soldier Ant --[Caste Chamber 70/140, 28 s]--> Major Ant
Thorn Archer --[Evolution Spire 30/50, 22 s]--> Thorn Marksman   (needs Beetle Pen)
Thorn Archer --[Evolution Spire 50/80, 22 s]--> Thorn Volleyer   (needs Beetle Pen)
Worker Ant --[Royal Altar 60/90, 22 s]--> Alate   (needs Evolution Spire)
Worker Ant --[Beetle Pen 130/180, 32 s]--> Bombardier Beetle
Worker Ant --[Chitin Forge 35/45, 12 s]--> Burster   (needs Evolution Spire)
Worker Ant --[Royal Altar 80/140, 24 s]--> Herald   (needs Beetle Pen)
Worker Ant --[Caste Chamber 30/50, 24 s]--> Jelly Carrier
Worker Ant --[Fungus Garden 40/60, 18 s]--> Nurse Ant
Worker Ant --[Evolution Spire 40/60, 20 s]--> Resin Layer
Worker Ant --[Beetle Pen 270/440, 70 s]--> Rhino Beetle
Worker Ant --[Chitin Forge 40/50, 20 s]--> Soldier Ant
Worker Ant --[Evolution Spire 40/50, 18 s]--> Thorn Archer
Worker Ant --[Ember Nest 45/70, 21 s]--> Fire Spitter
```

```mermaid
graph TD
  ant_soldier[Soldier Ant] -->|Chitin Forge 45/75| ant_bullet_ant[Bullet Ant]
  ant_soldier[Soldier Ant] -->|Caste Chamber 70/140| ant_major[Major Ant]
  ant_thorn_archer[Thorn Archer] -->|Evolution Spire 30/50| ant_thorn_marksman[Thorn Marksman]
  ant_thorn_archer[Thorn Archer] -->|Evolution Spire 50/80| ant_thorn_volleyer[Thorn Volleyer]
  ant_worker[Worker Ant] -->|Royal Altar 60/90| ant_alate[Alate]
  ant_worker[Worker Ant] -->|Beetle Pen 130/180| ant_bombardier_beetle[Bombardier Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 35/45| ant_burster[Burster]
  ant_worker[Worker Ant] -->|Royal Altar 80/140| ant_herald[Herald]
  ant_worker[Worker Ant] -->|Caste Chamber 30/50| ant_jelly_carrier[Jelly Carrier]
  ant_worker[Worker Ant] -->|Fungus Garden 40/60| ant_nurse[Nurse Ant]
  ant_worker[Worker Ant] -->|Evolution Spire 40/60| ant_resin_layer[Resin Layer]
  ant_worker[Worker Ant] -->|Beetle Pen 270/440| ant_rhino_beetle[Rhino Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 40/50| ant_soldier[Soldier Ant]
  ant_worker[Worker Ant] -->|Evolution Spire 40/50| ant_thorn_archer[Thorn Archer]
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
row 1: Alate [ant_alate]   Bombardier Beetle [ant_bombardier_beetle]   Burster [ant_burster]   Herald [ant_herald]   Jelly Carrier [ant_jelly_carrier]   Nurse Ant [ant_nurse]   Resin Layer [ant_resin_layer]   Rhino Beetle [ant_rhino_beetle]   Soldier Ant [ant_soldier]   Spitter [ant_spitter]   Thorn Archer [ant_thorn_archer]   Runner Ant [yellow_runner]
row 2: Bullet Ant [ant_bullet_ant]   Thorn Marksman [ant_thorn_marksman]   Thorn Volleyer [ant_thorn_volleyer]

Soldier Ant --[Chitin Forge 45/75, 24 s]--> Bullet Ant   (needs Beetle Pen)
Thorn Archer --[Evolution Spire 30/50, 22 s]--> Thorn Marksman   (needs Beetle Pen)
Thorn Archer --[Evolution Spire 50/80, 22 s]--> Thorn Volleyer   (needs Beetle Pen)
Worker Ant --[Royal Altar 60/90, 22 s]--> Alate   (needs Evolution Spire)
Worker Ant --[Beetle Pen 130/180, 32 s]--> Bombardier Beetle
Worker Ant --[Chitin Forge 35/45, 12 s]--> Burster   (needs Evolution Spire)
Worker Ant --[Royal Altar 80/140, 24 s]--> Herald   (needs Beetle Pen)
Worker Ant --[Fungus Garden 40/60, 18 s]--> Nurse Ant
Worker Ant --[Evolution Spire 40/60, 20 s]--> Resin Layer
Worker Ant --[Beetle Pen 270/440, 70 s]--> Rhino Beetle
Worker Ant --[Chitin Forge 40/50, 20 s]--> Soldier Ant
Worker Ant --[Venom Nest 40/70, 21 s]--> Spitter
Worker Ant --[Evolution Spire 40/50, 18 s]--> Thorn Archer
Worker Ant --[Tunnel Network 30/50, 24 s]--> Jelly Carrier
Worker Ant --[Tunnel Network 50/60, 18 s]--> Runner Ant
```

```mermaid
graph TD
  ant_soldier[Soldier Ant] -->|Chitin Forge 45/75| ant_bullet_ant[Bullet Ant]
  ant_thorn_archer[Thorn Archer] -->|Evolution Spire 30/50| ant_thorn_marksman[Thorn Marksman]
  ant_thorn_archer[Thorn Archer] -->|Evolution Spire 50/80| ant_thorn_volleyer[Thorn Volleyer]
  ant_worker[Worker Ant] -->|Royal Altar 60/90| ant_alate[Alate]
  ant_worker[Worker Ant] -->|Beetle Pen 130/180| ant_bombardier_beetle[Bombardier Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 35/45| ant_burster[Burster]
  ant_worker[Worker Ant] -->|Royal Altar 80/140| ant_herald[Herald]
  ant_worker[Worker Ant] -->|Fungus Garden 40/60| ant_nurse[Nurse Ant]
  ant_worker[Worker Ant] -->|Evolution Spire 40/60| ant_resin_layer[Resin Layer]
  ant_worker[Worker Ant] -->|Beetle Pen 270/440| ant_rhino_beetle[Rhino Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 40/50| ant_soldier[Soldier Ant]
  ant_worker[Worker Ant] -->|Venom Nest 40/70| ant_spitter[Spitter]
  ant_worker[Worker Ant] -->|Evolution Spire 40/50| ant_thorn_archer[Thorn Archer]
  ant_worker[Worker Ant] -->|Tunnel Network 30/50| ant_jelly_carrier[Jelly Carrier]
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

### Hive of the Meadow (`bees`)

```
row 0: Worker Bee [bee_worker]
row 1: Banner Drone [bee_banner_drone]   Bumblebee [bee_bumblebee]   Guard Bee [bee_guard]   Honey Bomber [bee_honey_bomber]   Honey Dripper [bee_honey_dripper]   Pollen Drifter [bee_pollen_drifter]   Royal Jelly Nurse [bee_royal_nurse]   Sting Bomber [bee_sting_bomber]   Stinger Archer [bee_stinger_archer]   Wasp Raider [bee_wasp_raider]
row 2: Hornet [bee_hornet]

Wasp Raider --[Royal Jelly Lab 50/80, 24 s]--> Hornet
Worker Bee --[Royal Jelly Lab 70/130, 24 s]--> Banner Drone
Worker Bee --[Royal Jelly Lab 270/420, 70 s]--> Bumblebee
Worker Bee --[Wax Forge 40/50, 20 s]--> Guard Bee
Worker Bee --[Royal Jelly Lab 100/150, 30 s]--> Honey Bomber
Worker Bee --[Upgrade Spire 40/60, 20 s]--> Honey Dripper
Worker Bee --[Upgrade Spire 50/60, 24 s]--> Pollen Drifter
Worker Bee --[Honeycomb House 40/60, 18 s]--> Royal Jelly Nurse
Worker Bee --[Stinger Barracks 30/40, 12 s]--> Sting Bomber   (needs Upgrade Spire)
Worker Bee --[Wax Forge 45/65, 21 s]--> Stinger Archer
Worker Bee --[Stinger Barracks 50/60, 18 s]--> Wasp Raider
```

```mermaid
graph TD
  bee_wasp_raider[Wasp Raider] -->|Royal Jelly Lab 50/80| bee_hornet[Hornet]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 70/130| bee_banner_drone[Banner Drone]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 270/420| bee_bumblebee[Bumblebee]
  bee_worker[Worker Bee] -->|Wax Forge 40/50| bee_guard[Guard Bee]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 100/150| bee_honey_bomber[Honey Bomber]
  bee_worker[Worker Bee] -->|Upgrade Spire 40/60| bee_honey_dripper[Honey Dripper]
  bee_worker[Worker Bee] -->|Upgrade Spire 50/60| bee_pollen_drifter[Pollen Drifter]
  bee_worker[Worker Bee] -->|Honeycomb House 40/60| bee_royal_nurse[Royal Jelly Nurse]
  bee_worker[Worker Bee] -->|Stinger Barracks 30/40| bee_sting_bomber[Sting Bomber]
  bee_worker[Worker Bee] -->|Wax Forge 45/65| bee_stinger_archer[Stinger Archer]
  bee_worker[Worker Bee] -->|Stinger Barracks 50/60| bee_wasp_raider[Wasp Raider]
  any((every building)) -->|Upgrade Spire 300/300| bee_super_sky_hornet{{Sky Hornet}}
```

Super bug progress counts **4 buildings**: Royal Jelly Lab, Stinger Barracks, Upgrade Spire, Wax Forge.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Royal Jelly Lab `bee_royal_jelly_lab` | Royal Growth `trait_royal_growth` (max 2) | Metal | 40/40, 12 |
| Stinger Barracks `bee_stinger_barracks` | Barbed Stinger `trait_barbed_stinger` | Fire | 40/40, 12 |
| Upgrade Spire `bee_upgrade_spire` | Hive Resonance `trait_hive_resonance` | Water | 40/40, 12 |
| Wax Forge `bee_wax_forge` | Wax Armor `trait_wax_armor` (max 2) | Earth | 40/40, 12 |

Super form **Elemental Apex** `super_bees`: ascend at Upgrade Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Sky Hornet `bee_super_sky_hornet`.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Hive of the Meadow / Bumblebees (`bees`, `bumblebee_hive`)

```
row 0: Worker Bee [bee_worker]
row 1: Banner Drone [bee_banner_drone]   Bumblebee [bee_bumblebee]   Guard Bee [bee_guard]   Honey Bomber [bee_honey_bomber]   Honey Dripper [bee_honey_dripper]   Pollen Drifter [bee_pollen_drifter]   Royal Jelly Nurse [bee_royal_nurse]   Sting Bomber [bee_sting_bomber]   Stinger Archer [bee_stinger_archer]   Wasp Raider [bee_wasp_raider]
row 2: Hornet [bee_hornet]

Wasp Raider --[Royal Jelly Lab 50/80, 24 s]--> Hornet
Worker Bee --[Royal Jelly Lab 70/130, 24 s]--> Banner Drone
Worker Bee --[Royal Jelly Lab 270/420, 70 s]--> Bumblebee
Worker Bee --[Wax Forge 40/50, 20 s]--> Guard Bee
Worker Bee --[Royal Jelly Lab 100/150, 30 s]--> Honey Bomber
Worker Bee --[Upgrade Spire 40/60, 20 s]--> Honey Dripper
Worker Bee --[Upgrade Spire 50/60, 24 s]--> Pollen Drifter
Worker Bee --[Honeycomb House 40/60, 18 s]--> Royal Jelly Nurse
Worker Bee --[Stinger Barracks 30/40, 12 s]--> Sting Bomber   (needs Upgrade Spire)
Worker Bee --[Wax Forge 45/65, 21 s]--> Stinger Archer
Worker Bee --[Stinger Barracks 50/60, 18 s]--> Wasp Raider
```

```mermaid
graph TD
  bee_wasp_raider[Wasp Raider] -->|Royal Jelly Lab 50/80| bee_hornet[Hornet]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 70/130| bee_banner_drone[Banner Drone]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 270/420| bee_bumblebee[Bumblebee]
  bee_worker[Worker Bee] -->|Wax Forge 40/50| bee_guard[Guard Bee]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 100/150| bee_honey_bomber[Honey Bomber]
  bee_worker[Worker Bee] -->|Upgrade Spire 40/60| bee_honey_dripper[Honey Dripper]
  bee_worker[Worker Bee] -->|Upgrade Spire 50/60| bee_pollen_drifter[Pollen Drifter]
  bee_worker[Worker Bee] -->|Honeycomb House 40/60| bee_royal_nurse[Royal Jelly Nurse]
  bee_worker[Worker Bee] -->|Stinger Barracks 30/40| bee_sting_bomber[Sting Bomber]
  bee_worker[Worker Bee] -->|Wax Forge 45/65| bee_stinger_archer[Stinger Archer]
  bee_worker[Worker Bee] -->|Stinger Barracks 50/60| bee_wasp_raider[Wasp Raider]
  any((every building)) -->|Upgrade Spire 300/300| bee_super_sky_hornet{{Sky Hornet}}
```

Super bug progress counts **4 buildings**: Royal Jelly Lab, Stinger Barracks, Upgrade Spire, Wax Forge.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Royal Jelly Lab `bee_royal_jelly_lab` | Royal Growth `trait_royal_growth` (max 2) | Metal | 40/40, 12 |
| Stinger Barracks `bee_stinger_barracks` | Barbed Stinger `trait_barbed_stinger` | Fire | 40/40, 12 |
| Upgrade Spire `bee_upgrade_spire` | Hive Resonance `trait_hive_resonance` | Water | 40/40, 12 |
| Wax Forge `bee_wax_forge` | Wax Armor `trait_wax_armor` (max 2) | Earth | 40/40, 12 |

Super form **Elemental Apex** `super_bees`: ascend at Upgrade Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Sky Hornet `bee_super_sky_hornet`.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Hive of the Meadow / Honeybees (`bees`, `honeybee_hive`)

```
row 0: Worker Bee [bee_worker]
row 1: Banner Drone [bee_banner_drone]   Bumblebee [bee_bumblebee]   Guard Bee [bee_guard]   Honey Bomber [bee_honey_bomber]   Honey Dripper [bee_honey_dripper]   Pollen Drifter [bee_pollen_drifter]   Royal Jelly Nurse [bee_royal_nurse]   Sting Bomber [bee_sting_bomber]   Stinger Archer [bee_stinger_archer]   Wasp Raider [bee_wasp_raider]
row 2: Hornet [bee_hornet]

Wasp Raider --[Royal Jelly Lab 50/80, 24 s]--> Hornet
Worker Bee --[Royal Jelly Lab 70/130, 24 s]--> Banner Drone
Worker Bee --[Royal Jelly Lab 270/420, 70 s]--> Bumblebee
Worker Bee --[Wax Forge 40/50, 20 s]--> Guard Bee
Worker Bee --[Royal Jelly Lab 100/150, 30 s]--> Honey Bomber
Worker Bee --[Upgrade Spire 40/60, 20 s]--> Honey Dripper
Worker Bee --[Upgrade Spire 50/60, 24 s]--> Pollen Drifter
Worker Bee --[Honeycomb House 40/60, 18 s]--> Royal Jelly Nurse
Worker Bee --[Stinger Barracks 30/40, 12 s]--> Sting Bomber   (needs Upgrade Spire)
Worker Bee --[Wax Forge 45/65, 21 s]--> Stinger Archer
Worker Bee --[Stinger Barracks 50/60, 18 s]--> Wasp Raider
```

```mermaid
graph TD
  bee_wasp_raider[Wasp Raider] -->|Royal Jelly Lab 50/80| bee_hornet[Hornet]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 70/130| bee_banner_drone[Banner Drone]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 270/420| bee_bumblebee[Bumblebee]
  bee_worker[Worker Bee] -->|Wax Forge 40/50| bee_guard[Guard Bee]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 100/150| bee_honey_bomber[Honey Bomber]
  bee_worker[Worker Bee] -->|Upgrade Spire 40/60| bee_honey_dripper[Honey Dripper]
  bee_worker[Worker Bee] -->|Upgrade Spire 50/60| bee_pollen_drifter[Pollen Drifter]
  bee_worker[Worker Bee] -->|Honeycomb House 40/60| bee_royal_nurse[Royal Jelly Nurse]
  bee_worker[Worker Bee] -->|Stinger Barracks 30/40| bee_sting_bomber[Sting Bomber]
  bee_worker[Worker Bee] -->|Wax Forge 45/65| bee_stinger_archer[Stinger Archer]
  bee_worker[Worker Bee] -->|Stinger Barracks 50/60| bee_wasp_raider[Wasp Raider]
  any((every building)) -->|Upgrade Spire 300/300| bee_super_sky_hornet{{Sky Hornet}}
```

Super bug progress counts **4 buildings**: Royal Jelly Lab, Stinger Barracks, Upgrade Spire, Wax Forge.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Royal Jelly Lab `bee_royal_jelly_lab` | Royal Growth `trait_royal_growth` (max 2) | Metal | 40/40, 12 |
| Stinger Barracks `bee_stinger_barracks` | Barbed Stinger `trait_barbed_stinger` | Fire | 40/40, 12 |
| Upgrade Spire `bee_upgrade_spire` | Hive Resonance `trait_hive_resonance` | Water | 40/40, 12 |
| Wax Forge `bee_wax_forge` | Wax Armor `trait_wax_armor` (max 2) | Earth | 40/40, 12 |

Super form **Elemental Apex** `super_bees`: ascend at Upgrade Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Sky Hornet `bee_super_sky_hornet`.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Hive of the Meadow / Hornets (`bees`, `hornet_hive`)

```
row 0: Worker Bee [bee_worker]
row 1: Banner Drone [bee_banner_drone]   Bumblebee [bee_bumblebee]   Guard Bee [bee_guard]   Honey Bomber [bee_honey_bomber]   Honey Dripper [bee_honey_dripper]   Pollen Drifter [bee_pollen_drifter]   Royal Jelly Nurse [bee_royal_nurse]   Sting Bomber [bee_sting_bomber]   Stinger Archer [bee_stinger_archer]   Wasp Raider [bee_wasp_raider]
row 2: Hornet [bee_hornet]

Wasp Raider --[Royal Jelly Lab 50/80, 24 s]--> Hornet
Worker Bee --[Royal Jelly Lab 70/130, 24 s]--> Banner Drone
Worker Bee --[Royal Jelly Lab 270/420, 70 s]--> Bumblebee
Worker Bee --[Wax Forge 40/50, 20 s]--> Guard Bee
Worker Bee --[Royal Jelly Lab 100/150, 30 s]--> Honey Bomber
Worker Bee --[Upgrade Spire 40/60, 20 s]--> Honey Dripper
Worker Bee --[Upgrade Spire 50/60, 24 s]--> Pollen Drifter
Worker Bee --[Honeycomb House 40/60, 18 s]--> Royal Jelly Nurse
Worker Bee --[Stinger Barracks 30/40, 12 s]--> Sting Bomber   (needs Upgrade Spire)
Worker Bee --[Wax Forge 45/65, 21 s]--> Stinger Archer
Worker Bee --[Stinger Barracks 50/60, 18 s]--> Wasp Raider
```

```mermaid
graph TD
  bee_wasp_raider[Wasp Raider] -->|Royal Jelly Lab 50/80| bee_hornet[Hornet]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 70/130| bee_banner_drone[Banner Drone]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 270/420| bee_bumblebee[Bumblebee]
  bee_worker[Worker Bee] -->|Wax Forge 40/50| bee_guard[Guard Bee]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 100/150| bee_honey_bomber[Honey Bomber]
  bee_worker[Worker Bee] -->|Upgrade Spire 40/60| bee_honey_dripper[Honey Dripper]
  bee_worker[Worker Bee] -->|Upgrade Spire 50/60| bee_pollen_drifter[Pollen Drifter]
  bee_worker[Worker Bee] -->|Honeycomb House 40/60| bee_royal_nurse[Royal Jelly Nurse]
  bee_worker[Worker Bee] -->|Stinger Barracks 30/40| bee_sting_bomber[Sting Bomber]
  bee_worker[Worker Bee] -->|Wax Forge 45/65| bee_stinger_archer[Stinger Archer]
  bee_worker[Worker Bee] -->|Stinger Barracks 50/60| bee_wasp_raider[Wasp Raider]
  any((every building)) -->|Upgrade Spire 300/300| bee_super_sky_hornet{{Sky Hornet}}
```

Super bug progress counts **4 buildings**: Royal Jelly Lab, Stinger Barracks, Upgrade Spire, Wax Forge.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Royal Jelly Lab `bee_royal_jelly_lab` | Royal Growth `trait_royal_growth` (max 2) | Metal | 40/40, 12 |
| Stinger Barracks `bee_stinger_barracks` | Barbed Stinger `trait_barbed_stinger` | Fire | 40/40, 12 |
| Upgrade Spire `bee_upgrade_spire` | Hive Resonance `trait_hive_resonance` | Water | 40/40, 12 |
| Wax Forge `bee_wax_forge` | Wax Armor `trait_wax_armor` (max 2) | Earth | 40/40, 12 |

Super form **Elemental Apex** `super_bees`: ascend at Upgrade Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Sky Hornet `bee_super_sky_hornet`.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Spiders (`spiders`)

```
row 0: Spiderling [spider_spiderling]
row 1: Balloon Bomber [spider_balloon_bomber]   Cocoon Tender [spider_cocoon_tender]   Giant Tarantula [spider_giant_tarantula]   Needle Spinner [spider_needle_spinner]   Orb Weaver [spider_orb_weaver]   Silk Healer [spider_silk_healer]   Silk Slinger [spider_silk_slinger]   Trapdoor Spider [spider_trapdoor]   Silk Weaver [spider_weaver]   Widow [spider_widow]   Wolf Spider [spider_wolf]
row 2: Needle Storm [spider_needle_storm]   Snare Weaver [spider_snare_weaver]   Spitting Spider [spider_spitting_sniper]

Needle Spinner --[Silk Loom 40/60, 22 s]--> Needle Storm   (needs Brood Throne)
Spiderling --[Venom Den 15/35, 14 s]--> Balloon Bomber
Spiderling --[Evolution Spire 50/70, 26 s]--> Cocoon Tender
Spiderling --[Brood Throne 240/400, 75 s]--> Giant Tarantula
Spiderling --[Silk Loom 50/60, 20 s]--> Needle Spinner   (needs Evolution Spire)
Spiderling --[Matriarch Shrine 50/80, 26 s]--> Orb Weaver   (needs Brood Throne)
Spiderling --[Cocoon Larder 40/50, 20 s]--> Silk Healer
Spiderling --[Brood Throne 130/190, 32 s]--> Silk Slinger
Spiderling --[Ambush Burrow 50/70, 24 s]--> Trapdoor Spider
Spiderling --[Silk Loom 40/50, 22 s]--> Silk Weaver
Spiderling --[Venom Den 80/140, 32 s]--> Widow
Spiderling --[Ambush Burrow 70/100, 22 s]--> Wolf Spider   (needs Evolution Spire)
Silk Weaver --[Silk Loom 20/50, 20 s]--> Snare Weaver   (needs Evolution Spire)
Widow --[Venom Den 20/40, 26 s]--> Spitting Spider   (needs Brood Throne)
```

```mermaid
graph TD
  spider_needle_spinner[Needle Spinner] -->|Silk Loom 40/60| spider_needle_storm[Needle Storm]
  spider_spiderling[Spiderling] -->|Venom Den 15/35| spider_balloon_bomber[Balloon Bomber]
  spider_spiderling[Spiderling] -->|Evolution Spire 50/70| spider_cocoon_tender[Cocoon Tender]
  spider_spiderling[Spiderling] -->|Brood Throne 240/400| spider_giant_tarantula[Giant Tarantula]
  spider_spiderling[Spiderling] -->|Silk Loom 50/60| spider_needle_spinner[Needle Spinner]
  spider_spiderling[Spiderling] -->|Matriarch Shrine 50/80| spider_orb_weaver[Orb Weaver]
  spider_spiderling[Spiderling] -->|Cocoon Larder 40/50| spider_silk_healer[Silk Healer]
  spider_spiderling[Spiderling] -->|Brood Throne 130/190| spider_silk_slinger[Silk Slinger]
  spider_spiderling[Spiderling] -->|Ambush Burrow 50/70| spider_trapdoor[Trapdoor Spider]
  spider_spiderling[Spiderling] -->|Silk Loom 40/50| spider_weaver[Silk Weaver]
  spider_spiderling[Spiderling] -->|Venom Den 80/140| spider_widow[Widow]
  spider_spiderling[Spiderling] -->|Ambush Burrow 70/100| spider_wolf[Wolf Spider]
  spider_weaver[Silk Weaver] -->|Silk Loom 20/50| spider_snare_weaver[Snare Weaver]
  spider_widow[Widow] -->|Venom Den 20/40| spider_spitting_sniper[Spitting Spider]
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

- Super form units (G: one model each; O: unit icon): `ant_super_beetle`, `ant_super_magma_beetle`, `bee_super_sky_hornet`, `spider_super_tarantula`, `spider_super_tide_widow`.
- Element materials (G: a material per element on chitin/silk plates): `mat_earth_rock`, `mat_fire_embers`, `mat_metal_steel`, `mat_water_droplets`.
- Element and hybrid VFX (L): `vfx_earth_dust`, `vfx_fire_embers`, `vfx_metal_glint`, `vfx_water_droplets`, `vfx_iron_colossus`, `vfx_lava`, `vfx_molten`, `vfx_mud`, `vfx_rust`, `vfx_steam`; hook VFX: `vfx_steam_burst`, `vfx_melt`, `vfx_shatter`, `vfx_dam`.
- Icons (O): traits `trait_ambush_instinct`, `trait_barbed_stinger`, `trait_brood_mass`, `trait_caste_bulk`, `trait_chitin_plating`, `trait_ember_glands`, `trait_hive_resonance`, `trait_horn_charge`, `trait_royal_growth`, `trait_spider_resonance`, `trait_spire_resonance`, `trait_tunnel_digger`, `trait_venom_glands`, `trait_venom_sacs`, `trait_wax_armor`, `trait_web_spinner`; elements `element_earth`, `element_fire`, `element_metal`, `element_water`; hybrids `combo_iron_colossus`, `combo_lava`, `combo_molten`, `combo_mud`, `combo_rust`, `combo_steam`; set bonuses `set_apex`, `set_elite`; super forms `super_ants`, `super_bees`, `super_spiders`.
- New abilities (O: ability icon each): `ant_beetle_charge`, `ant_super_quake`, `bee_stinger_burst`, `evo_dam`, `evo_earth_tremor`, `evo_fire_burn`, `evo_melt`, `evo_metal_mandibles`, `evo_venom_bite`, `evo_water_chill`, `evo_water_mist`, `spider_super_web_storm`, `spider_tarantula_stomp`, `spider_web_shot`.
- Trait ids: `trait_ambush_instinct`, `trait_barbed_stinger`, `trait_brood_mass`, `trait_caste_bulk`, `trait_chitin_plating`, `trait_ember_glands`, `trait_hive_resonance`, `trait_horn_charge`, `trait_royal_growth`, `trait_spider_resonance`, `trait_spire_resonance`, `trait_tunnel_digger`, `trait_venom_glands`, `trait_venom_sacs`, `trait_wax_armor`, `trait_web_spinner`.
- Aspect ids: `earth`, `fire`, `metal`, `water`; hybrid names: Iron Colossus `combo_iron_colossus`, Lava `combo_lava`, Molten `combo_molten`, Mud `combo_mud`, Rust `combo_rust`, Steam `combo_steam`.

<!-- evolution:generated:end -->
