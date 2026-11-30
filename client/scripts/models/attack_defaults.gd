## Data-driven attack animation fallback. A unit keeps its own animation
## (attack_anims.gd, named by the model SPEC) when that animation FITS its
## data attack: same class (melee, ranged, heal) and a body it was made for.
## Otherwise (no animation, an unknown id, a spitter pose on a melee bug, a
## queen slash on a dragonfly) the first matching ROWS entry picks a generic
## one from attack_defaults_poses.gd, timed from the data attack's windup
## and cooldown, with a muzzle point the projectile starts from.
## Kept apart from attack_anims.gd so new data units animate with no code.
extends RefCounted

const DataLoader := preload("res://sim/data_loader.gd")
const Poses := preload("res://scripts/models/attack_defaults_poses.gd")

## Body plans by model SPEC kind; no SPEC (a procedural creep: plants,
## slimes, elementals) is "rooted" and animates through rooted_strike.gd.
const PLANS := {
	"ant": "legged", "beetle": "legged", "tick": "legged", "parasite": "legged", "bee": "flyer",
	"spider": "spider", "lacewing": "flyer", "mosquito": "flyer", "centipede": "segmented",
	"millipede": "segmented", "velvet": "segmented", "larva": "worm", "leech": "worm",
}

## Hand-made animations: class and the body plans they were made for.
const FIT := {
	"worker_nip": ["melee", "legged"], "broodling_nibble": ["melee", "legged worm"],
	"soldier_bite": ["melee", "legged"], "major_crush": ["melee", "legged"],
	"runner_double_snap": ["melee", "legged"], "bullet_sting": ["melee", "legged"],
	"beetle_horn_toss": ["melee", "legged"], "queen_royal_strike": ["melee", "legged"],
	"queen_hybrid_slash": ["melee", "legged"], "queen_apex_slam": ["melee", "legged"],
	"spiderling_fang": ["melee", "spider"], "hatchling_nip": ["melee", "spider"],
	"widow_rear_bite": ["melee", "spider"], "trapdoor_ambush_lunge": ["melee", "spider segmented"],
	"tarantula_slam_bite": ["melee", "spider"], "matriarch_veil_strike": ["melee", "spider"],
	"matriarch_hybrid_lash": ["melee", "spider"], "matriarch_apex_crush": ["melee", "spider"],
	"bee_sting": ["melee", "flyer"], "bee_fighter_dive_sting": ["melee ranged", "flyer"],
	"bee_queen_sting": ["melee", "flyer"], "leech_latch": ["melee", "worm segmented"],
	"spitter_acid": ["ranged", "legged flyer"], "fire_spitter_burst": ["ranged", "legged"],
	"weaver_web_shot": ["ranged", "spider"], "bombardier_mortar": ["ranged", "legged"],
	"slinger_sling": ["ranged", "spider"], "catapult_lob": ["ranged", "legged"],
	"nurse_fluid_spit": ["heal", "legged worm"], "jelly_sac_squeeze": ["heal", "legged flyer"],
	"silk_wrap_bind": ["heal", "spider"], "cocoon_spin": ["heal", "spider"],
}

## First match wins. Keys: cls (melee/ranged/heal), plan, tags (any), dmg
## (damage types, any), traj (trajectory). Value: the generic animation.
const ROWS: Array[Dictionary] = [
	{"tags": ["kamikaze"], "anim": "gen_kamikaze_burst"},
	{"cls": "heal", "anim": "gen_healer_pulse"},
	{"plan": "rooted", "cls": "ranged", "anim": "gen_rooted_spit"},
	{"plan": "rooted", "anim": "gen_rooted_snap"},
	{"cls": "ranged", "tags": ["beam"], "anim": "gen_beam"},
	{"cls": "ranged", "traj": "ballistic", "tags": ["siege", "artillery"], "anim": "gen_mortar_arc"},
	{"cls": "ranged", "traj": "ballistic", "anim": "gen_sling_shot"},
	{"cls": "ranged", "tags": ["volley"], "anim": "gen_spine_volley"},
	{"cls": "ranged", "plan": "flyer", "anim": "gen_flyer_spit"},
	{"cls": "ranged", "dmg": ["pierce"], "anim": "gen_dart_shot"},
	{"cls": "ranged", "anim": "gen_spit_shot"},
	{"tags": ["worker", "gatherer"], "anim": "gen_worker_bite"},
	{"plan": "flyer", "anim": "gen_flyer_dive"},
	{"plan": "worm", "anim": "gen_worm_lunge"},
	{"tags": ["tank", "capital", "super", "massive"], "anim": "gen_slam_rear"},
	{"plan": "spider", "anim": "gen_claw_lunge"},
	{"plan": "segmented", "anim": "gen_claw_lunge"},
	{"dmg": ["pierce", "poison"], "anim": "gen_sting_thrust"},
	{"dmg": ["chitin"], "anim": "gen_slam_rear"},
	{"anim": "gen_bite_lunge"},
]

## Where the shot leaves the body, per generic animation: a bone ("head",
## "abdomen", "body") and an offset in that bone's space, or "rig" for the
## model's own muzzle (catapult cup, sling) when it has one.
const MUZZLES := {
	"gen_spit_shot": ["head", Vector3(0, -0.02, -0.28)],
	"gen_flyer_spit": ["head", Vector3(0, -0.04, -0.24)],
	"gen_rooted_spit": ["body", Vector3(0, 0.5, -0.2)],
	"gen_dart_shot": ["abdomen", Vector3(0, -0.06, 0.3)],
	"gen_spine_volley": ["body", Vector3(0, 0.3, 0.05)],
	"gen_sling_shot": ["rig", Vector3(0, 0.75, 0.25)],
	"gen_mortar_arc": ["rig", Vector3(0, 0.85, 0.3)],
	"gen_beam": ["head", Vector3(0, 0.02, -0.3)],
	"spitter_acid": ["head", Vector3(0, -0.02, -0.28)],
	"fire_spitter_burst": ["abdomen", Vector3(0, -0.05, 0.32)],
	"weaver_web_shot": ["abdomen", Vector3(0, 0.0, 0.32)],
}

static var _data = null
static var _cache: Dictionary = {}


## Swap in an already loaded GameData (tests, the game) instead of reading
## the data dir on first use.
static func use_data(data) -> void:
	_data = data
	_cache.clear()


static func _units() -> Dictionary:
	if _data == null:
		_data = DataLoader.load_dir(DataLoader.default_data_dir())
	return _data.units


## {anim, own, fallback, timing, muzzle} for a unit id and its model spec.
## `anim` is "" only for ids with no attack in data.
static func resolve(unit_id: String, spec: Dictionary) -> Dictionary:
	if _cache.has(unit_id):
		return _cache[unit_id]
	var out := {"anim": str(spec.get("attack_anim", "")), "own": true, "fallback": false, "timing": {}}
	var u = _units().get(unit_id)
	if u != null and (u.attack_damage > 0 or _cls(u) == "heal"):
		var plan: String = PLANS.get(str(spec.get("kind", "")), "legged" if spec.has("kind") else "rooted")
		var cls := _cls(u)
		if not _fits(out.anim, cls, plan, u.tags.has("healer") or u.tags.has("support")):
			out.anim = pick(cls, plan, u.tags, u.damage_type, u.trajectory)
			out.own = false
			out.fallback = true
			out.timing = timing_for(out.anim, float(u.attack_windup_ticks) / 20.0, float(u.attack_cooldown_ticks) / 20.0)
	_cache[unit_id] = out
	return out


## The generic row for these traits (public for the check script).
static func pick(cls: String, plan: String, tags: Array, dmg: String, traj: String) -> String:
	for row: Dictionary in ROWS:
		if row.has("cls") and row.cls != cls:
			continue
		if row.has("plan") and row.plan != plan:
			continue
		if row.has("traj") and row.traj != traj:
			continue
		if row.has("dmg") and not (row.dmg as Array).has(dmg):
			continue
		if row.has("tags") and not (row.tags as Array).any(func(t: String) -> bool: return tags.has(t)):
			continue
		return str(row.anim)
	return "gen_bite_lunge"


## Strike and recovery from the data: the strike is a fraction of the
## windup, the recovery a share of the dead time before the next windup.
static func timing_for(anim: String, windup: float, cooldown: float) -> Dictionary:
	var base: Dictionary = Poses.ANIMS.get(anim, Poses.ANIMS["gen_bite_lunge"])
	var w := windup if windup > 0.0 else 0.4
	var idle := maxf(cooldown - w, 0.2)
	return {"strike": clampf(w * 0.5, 0.1, 0.36), "recover": clampf(idle * 0.4, 0.18, 1.0),
		"impact": float(base.impact)}


static func _cls(u) -> String:
	if u.tags.has("healer") and u.attack_damage <= 0:
		return "heal"
	return "ranged" if u.attack_kind == 1 else "melee"


## A healer gesture fits a healer even when it also nips; it never fits a
## plain attacker, and a strike never fits a pure healer.
static func _fits(anim: String, cls: String, plan: String, healer := false) -> bool:
	if not FIT.has(anim):
		return false
	var f: Array = FIT[anim]
	if not (f[1] as String).split(" ").has(plan):
		return false
	return (f[0] as String).split(" ").has(cls) or (f[0] == "heal" and healer)


## Applies the resolved animation to a built model's rig (registry hook).
static func apply(model: Node, unit_id: String, spec: Dictionary) -> void:
	var res := resolve(unit_id, spec)
	if not res.fallback and not MUZZLES.has(res.anim):
		return
	var rig := _find_rig(model)
	if rig == null:
		if res.fallback and str(res.anim).begins_with("gen_rooted") and model is Node3D:
			var Rooted: GDScript = load("res://scripts/models/rooted_strike.gd")
			Rooted.call("attach", model, res.anim)
		return
	rig.set("attack_anim", res.anim)
	rig.set("attack_timing", res.timing)
	var m: Array = MUZZLES.get(res.anim, [])
	if not m.is_empty():
		rig.set("muzzle_bone", m[0])
		if m[0] != "rig" or rig.get("muzzle") == Vector3.ZERO:
			rig.set("muzzle_offset", m[1])


static func _find_rig(n: Node) -> Node:
	if n == null:
		return null
	if n.has_method("set_windup") and "attack_anim" in n:
		return n
	for c in n.get_children():
		var r := _find_rig(c)
		if r != null:
			return r
	return null


## World point the projectile leaves from: the named bone plus its offset,
## or the rig's own muzzle; the body's front at mid height without either.
static func muzzle_world(rig) -> Vector3:
	var bone_name: String = rig.muzzle_bone
	if bone_name == "rig" and rig.muzzle != Vector3.ZERO:
		return rig.global_transform * rig.muzzle
	var bone: int = {"head": rig.head, "abdomen": rig.abdomen, "body": rig.body}.get(bone_name, -1)
	if bone_name == "":
		bone = rig.head
	if bone >= 0 and rig.skeleton != null:
		var off: Vector3 = rig.muzzle_offset if rig.muzzle_offset != Vector3.ZERO else Vector3(0, 0, -0.25)
		return rig.skeleton.global_transform * rig.skeleton.get_bone_global_pose(bone) * off
	if rig.muzzle != Vector3.ZERO:
		return rig.global_transform * rig.muzzle
	return rig.global_transform * (rig.muzzle_offset if rig.muzzle_offset != Vector3.ZERO else Vector3(0, 0.4, -0.4))
