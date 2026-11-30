## GameData constants (base of sim/game_data.gd, which extends this, so
## GameData.TAG_HERO and friends still resolve). The def files preload it.
extends RefCounted


const ATTACK_MELEE := 0
const ATTACK_RANGED := 1
## Same enums as schema/common.schema.json.
const DAMAGE_TYPES: Array[String] = ["pierce", "chitin", "acid", "poison", "bite"]
const ARMOR_TYPES: Array[String] = ["light", "medium", "armored", "hero", "structure", "fortified"]
## Same enum as schema/building.schema.json "role".
const BUILDING_ROLES: Array[String] = ["base", "supply", "economy", "mutation", "upgrade", "defense", "utility"]

## MutationDef.kind values and the any-unit source marker.
const MUTATION_TYPE := 0
const MUTATION_INFUSE := 1
const MUTATION_ASCEND := 2
const ANY_UNIT := "*"
const INFUSE_PREFIX := "infuse_"
const ASCEND_PREFIX := "ascend_"
## Unit tag on super forms (cannot infuse or ascend again).
const TAG_SUPER := "super"
## The element ring's members; aspects outside it have no matrix row.
const ELEMENTS: Array[String] = ["fire", "water", "earth", "metal"]

## Building tag that marks a resource drop-off (hive, nest).
const TAG_DROPOFF := "dropoff"
## Unit tag for gatherers / mutation material.
const TAG_WORKER := "worker"
## Unit tag: may construct buildings of its faction.
const TAG_BUILDER := "builder"
## Unit tag: may dig tunnel entrances.
const TAG_DIGGER := "digger"
## Unit tag: may burrow.
const TAG_BURROW := "burrow"
## Building tag: cannot be targeted or damaged (map structures such as
## neutral tunnel entrances).
const TAG_INVULNERABLE := "invulnerable"
## Unit tag set on heroes (added by the loader).
const TAG_HERO := "hero"
## Unit tag on hero form units (hybrid evolutions; not trainable).
const TAG_HERO_FORM := "hero_form"
## Building tag: heroes are trained and revived here.
const TAG_ALTAR := "altar"
