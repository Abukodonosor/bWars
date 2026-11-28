## Which body role parts a unit wears (docs/ART_DIRECTION.md, reference
## image): roles are visible on the body. Merged into the unit spec by
## model_registry.unit_spec(); alien_parts.gd builds them.
##   role_sac: "acid"  dripping acid sacs (spreaders, venom spitters)
##             "heal"  a soft glowing sac (healers)
##             "fire"  a flame sac with embers (fire droppers)
##             "oil" / "mud"  heavy dark sacs (resin, oil and mud throwers)
##   tank: true  huge plated head with horns (the taunting front line)
extends RefCounted

const ROLES := {
	"ant_spitter": {"role_sac": "acid"},
	"red_fire_spitter": {"role_sac": "fire"},
	"ant_resin_layer": {"role_sac": "oil"},
	"ant_nurse": {"role_sac": "heal"},
	"ant_jelly_carrier": {"role_sac": "heal"},
	"ant_major": {"tank": true},
	"spider_widow": {"role_sac": "acid"},
	"spider_spitting_sniper": {"role_sac": "acid"},
	"spider_snare_weaver": {"role_sac": "mud"},
	"spider_silk_healer": {"role_sac": "heal"},
	"spider_cocoon_tender": {"role_sac": "heal"},
	"spider_giant_tarantula": {"tank": true},
}


## Role keys for `id` ({} when it has none). Ids not listed are inferred
## from keywords so new healers and spitters get their sac without a row.
static func for_id(id: String) -> Dictionary:
	if ROLES.has(id):
		return ROLES[id]
	if id.contains("heal") or id.contains("nurse") or id.contains("medic"):
		return {"role_sac": "heal"}
	if id.contains("fire") or id.contains("magma") or id.contains("ember"):
		return {"role_sac": "fire"}
	if id.contains("acid") or id.contains("spitter") or id.contains("venom"):
		return {"role_sac": "acid"}
	if id.contains("mud"):
		return {"role_sac": "mud"}
	if id.contains("oil") or id.contains("resin") or id.contains("tar"):
		return {"role_sac": "oil"}
	return {}
