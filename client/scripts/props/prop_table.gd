## The prop table: every ambient prop id -> its family file, scale range,
## blocking footprint and tags. One source of truth for the client
## (prop_field.gd draws by family) and the map generator (tools/prop_table.py
## parses the JSON block below, so keep it strict JSON: quoted keys, no
## trailing commas).
##   family  file client/scripts/props/prop_<family>.gd (static build(kind))
##   scale   [min, max] the generator picks from (decoration)
##   block   footprint radius in world units at scale 1; > 0 = blocks pathing
##           (written as doodad "blocking" + "radius", sim/terrain_grid.gd)
##   big     casts shadows, never LOD-culled or thinned on Low
##   sway    soft plant: wind sway (off on Low)
##   tags    biomes it suits (meadow, desert, canyon, swamp, grove, snow, crystal)
##           and "water" (placed on water cells), "decal" (flat ground detail)
extends RefCounted

const FAMILY_DIR := "res://scripts/props/prop_%s.gd"

# BEGIN TABLE
const TABLE := {
	"boulder_round": {"family": "stones", "scale": [2.2, 4.0], "block": 1.0, "big": true, "tags": ["meadow", "grove"]},
	"boulder_angular": {"family": "stones", "scale": [2.0, 3.4], "block": 1.0, "big": true, "tags": ["meadow", "canyon"]},
	"stone_small": {"family": "stones", "scale": [0.6, 1.3], "block": 0, "tags": ["meadow", "desert", "canyon"]},
	"pebble": {"family": "stones", "scale": [0.8, 1.4], "block": 0, "tags": ["meadow", "swamp"]},
	"moss_patch": {"family": "stones", "scale": [0.8, 1.6], "block": 0, "tags": ["meadow", "swamp", "grove"]},
	"mushroom_giant": {"family": "mushrooms", "scale": [2.0, 3.2], "block": 0.5, "big": true, "tags": ["meadow", "grove"]},
	"mushroom_glow": {"family": "mushrooms", "scale": [2.5, 3.0], "block": 0.4, "big": true, "tags": ["grove"]},
	"mushroom_cluster": {"family": "mushrooms", "scale": [0.7, 1.3], "block": 0, "tags": ["meadow", "grove"]},
	"grass_blade": {"family": "plants", "scale": [0.8, 1.6], "block": 0, "big": true, "sway": true, "tags": ["meadow", "swamp"]},
	"clover_leaf": {"family": "plants", "scale": [0.8, 1.5], "block": 0, "sway": true, "tags": ["meadow"]},
	"fern": {"family": "plants", "scale": [0.8, 1.4], "block": 0, "sway": true, "tags": ["meadow", "grove", "swamp"]},
	"flower_big": {"family": "plants", "scale": [0.8, 1.3], "block": 0, "sway": true, "tags": ["meadow"]},
	"dandelion": {"family": "plants", "scale": [0.8, 1.3], "block": 0, "sway": true, "tags": ["meadow"]},
	"vine": {"family": "plants", "scale": [0.8, 1.3], "block": 0, "tags": ["meadow", "grove"]},
	"root_arch": {"family": "plants", "scale": [1.3, 1.8], "block": 1.0, "big": true, "tags": ["meadow", "swamp"]},
	"twig_big": {"family": "litter", "scale": [0.8, 1.4], "block": 0, "tags": ["meadow", "swamp"]},
	"log_fallen": {"family": "litter", "scale": [1.6, 2.2], "block": 1.0, "big": true, "tags": ["meadow", "grove"]},
	"leaf_fallen": {"family": "litter", "scale": [0.8, 1.6], "block": 0, "sway": true, "tags": ["meadow", "grove"]},
	"pebbles": {"family": "litter", "scale": [0.8, 1.3], "block": 0, "tags": ["meadow", "desert"]},
	"dew_drop": {"family": "litter", "scale": [0.6, 1.2], "block": 0, "tags": ["meadow", "swamp"]},
	"petal": {"family": "litter", "scale": [0.8, 1.3], "block": 0, "sway": true, "tags": ["meadow"]},
	"cactus_saguaro": {"family": "cacti", "scale": [2.0, 3.4], "block": 0.45, "big": true, "tags": ["desert", "canyon"]},
	"cactus_barrel": {"family": "cacti", "scale": [1.6, 2.6], "block": 0.6, "big": true, "tags": ["desert", "canyon"]},
	"cactus_pear": {"family": "cacti", "scale": [0.9, 1.6], "block": 0, "tags": ["desert", "canyon"]},
	"cactus_bloom": {"family": "cacti", "scale": [0.8, 1.3], "block": 0, "tags": ["desert"]},
	"mesa": {"family": "rocks", "scale": [1.4, 2.2], "block": 2.6, "big": true, "tags": ["canyon", "desert"]},
	"hoodoo": {"family": "rocks", "scale": [1.4, 2.4], "block": 0.7, "big": true, "tags": ["canyon", "desert"]},
	"slate_slab": {"family": "rocks", "scale": [0.8, 1.6], "block": 0, "tags": ["canyon", "meadow", "snow"]},
	"river_pebbles": {"family": "rocks", "scale": [0.8, 1.5], "block": 0, "tags": ["swamp", "meadow", "crystal"]},
	"boulder_crystal": {"family": "rocks", "scale": [2.0, 3.2], "block": 1.0, "big": true, "tags": ["crystal", "canyon"]},
	"boulder_mossy": {"family": "rocks", "scale": [2.0, 3.4], "block": 1.0, "big": true, "tags": ["swamp", "grove", "meadow"]},
	"stone_egg": {"family": "rocks", "scale": [1.8, 2.8], "block": 0.8, "big": true, "tags": ["desert", "crystal", "meadow"]},
	"cap_glow_blue": {"family": "fungi", "scale": [2.2, 3.2], "block": 0.4, "big": true, "tags": ["grove"]},
	"cap_glow_amber": {"family": "fungi", "scale": [2.0, 3.0], "block": 0.4, "big": true, "tags": ["grove", "swamp"]},
	"fly_agaric": {"family": "fungi", "scale": [2.0, 3.0], "block": 0.45, "big": true, "tags": ["grove", "meadow"]},
	"parasol_tall": {"family": "fungi", "scale": [2.4, 3.6], "block": 0.3, "big": true, "tags": ["grove"]},
	"bracket_fungus": {"family": "fungi", "scale": [0.8, 1.4], "block": 0, "tags": ["grove", "swamp"]},
	"fairy_ring": {"family": "fungi", "scale": [0.9, 1.4], "block": 0, "tags": ["grove", "meadow"]},
	"coral_fungus": {"family": "fungi", "scale": [0.8, 1.5], "block": 0, "tags": ["grove", "crystal", "swamp"]},
	"bones_bleached": {"family": "desert", "scale": [0.9, 1.6], "block": 0, "tags": ["desert", "canyon"]},
	"rock_arch": {"family": "desert", "scale": [1.6, 2.4], "block": 1.2, "big": true, "tags": ["desert", "canyon"]},
	"bush_dry": {"family": "desert", "scale": [0.8, 1.5], "block": 0, "sway": true, "tags": ["desert", "canyon"]},
	"cattail": {"family": "swamp", "scale": [0.9, 1.6], "block": 0, "sway": true, "tags": ["swamp"]},
	"lily_pad": {"family": "swamp", "scale": [0.8, 1.6], "block": 0, "tags": ["swamp", "water"]},
	"reed": {"family": "swamp", "scale": [0.8, 1.5], "block": 0, "sway": true, "tags": ["swamp"]},
	"mangrove_root": {"family": "swamp", "scale": [1.6, 2.4], "block": 1.0, "big": true, "tags": ["swamp"]},
	"pebble_frozen": {"family": "snow", "scale": [0.8, 1.4], "block": 0, "tags": ["snow", "crystal"]},
	"icicle_cluster": {"family": "snow", "scale": [0.8, 1.4], "block": 0, "tags": ["snow", "crystal"]},
	"rock_snowcap": {"family": "snow", "scale": [2.0, 3.0], "block": 1.0, "big": true, "tags": ["snow", "crystal"]},
	"decal_cracks": {"family": "decals", "scale": [1.0, 2.0], "block": 0, "tags": ["decal", "desert", "canyon"]},
	"decal_scorch": {"family": "decals", "scale": [1.0, 1.8], "block": 0, "tags": ["decal", "canyon", "desert"]},
	"decal_gravel": {"family": "decals", "scale": [0.8, 1.6], "block": 0, "tags": ["decal", "meadow", "canyon", "crystal"]},
	"decal_tuft": {"family": "decals", "scale": [0.8, 1.4], "block": 0, "sway": true, "tags": ["decal", "meadow", "swamp", "grove"]},
	"decal_clods": {"family": "decals", "scale": [0.8, 1.4], "block": 0, "tags": ["decal", "desert", "swamp", "meadow"]},
	"stump_giant": {"family": "landmarks", "scale": [1.0, 1.3], "block": 2.4, "big": true, "tags": ["landmark", "meadow", "swamp"]},
	"seed_giant": {"family": "landmarks", "scale": [1.0, 1.3], "block": 1.6, "big": true, "tags": ["landmark", "grove", "crystal"]},
	"ruin_arch": {"family": "landmarks", "scale": [1.0, 1.3], "block": 1.2, "big": true, "tags": ["landmark", "desert", "canyon"]},
	"lookout_rock": {"family": "landmarks", "scale": [1.0, 1.2], "block": 1.4, "big": true, "tags": ["landmark"]},
	"nest_ancient": {"family": "landmarks", "scale": [0.9, 1.2], "block": 0, "big": true, "tags": ["landmark", "meadow", "swamp", "grove"]},
	"ruin_ring": {"family": "landmarks", "scale": [0.9, 1.2], "block": 0, "big": true, "tags": ["landmark", "desert", "canyon", "crystal"]},
	"log_bridge": {"family": "landmarks", "scale": [0.9, 1.2], "block": 0, "big": true, "tags": ["landmark", "bridge"]},
	"root_low": {"family": "landmarks", "scale": [0.8, 1.3], "block": 0, "tags": ["landmark", "border"]}
}
# END TABLE

static var _families: Dictionary = {}


static func entry(kind: String) -> Variant:
	return TABLE.get(kind)


## The family script that builds `kind`, or null.
static func family_of(kind: String) -> Variant:
	var e: Variant = TABLE.get(kind)
	if e == null:
		return null
	var fam := str(e["family"])
	if not _families.has(fam):
		_families[fam] = load(FAMILY_DIR % fam)
	return _families[fam]
