## State, build dust, camera shake, death splashes and lookups for combat_fx.gd.
extends Node3D

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const Burst = preload("res://scripts/fx_burst.gd")
const Projectile = preload("res://scripts/fx_projectile.gd")
const PerfStats = preload("res://scripts/perf_stats.gd")
const Ballistics = preload("res://scripts/ballistics.gd")

## Client-side projectile speed (world units/s) when the sim does not fly one.
const FALLBACK_PROJECTILE_SPEED := 16.0
## Inferred wind-up length before an "attacked" event (old dialect).
const INFERRED_WINDUP_S := 0.3

var world: World
var views: Node3D

## Set once the sim sends attack_windup / projectile_spawned events.
var _sim_windups := false
var _sim_projectiles := false
## attacker id -> {"t": seconds elapsed, "dur": seconds, "kind": String}
var _windups: Dictionary = {}
## sim projectile id -> Projectile node
var _projectiles: Dictionary = {}
## Landed projectiles waiting for reuse (no per-shot node creation).
var _pool: Array = []
const POOL_MAX := 64


## Dust off a construction site while its crew works (throttled).
var _dust_at: Dictionary = {}


func play_build_dust(site_id: int) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_dust_at.get(site_id, 0)) < 600:
		return
	_dust_at[site_id] = now
	var at: Variant = views.interpolated_position(site_id)
	if at == null:
		return
	var p := (at as Vector3) + Vector3(randf_range(-1.2, 1.2), 0.3, randf_range(-1.2, 1.2))
	var fx: Node3D = Burst.work("dust", p)
	if fx != null:
		add_child(fx)


## Camera shake: amplitude decays with distance from the camera's focus and
## over time. Uses the camera's h/v offsets, so the RTS camera rig is
## untouched.
var _shake := 0.0


func add_shake(amount: float, at: Variant = null) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var k := 1.0
	if at != null and cam.get_parent() is Node3D:
		var focus := (cam.get_parent() as Node3D).global_position
		k = clampf(1.0 - focus.distance_to(at) / 30.0, 0.0, 1.0)
	_shake = minf(_shake + amount * k, 1.0)


func _shake_tick(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _shake <= 0.0:
		if cam.h_offset != 0.0 or cam.v_offset != 0.0:
			cam.h_offset = 0.0
			cam.v_offset = 0.0
		return
	_shake = maxf(_shake - delta * 2.5, 0.0)
	cam.h_offset = randf_range(-1.0, 1.0) * _shake * 0.25
	cam.v_offset = randf_range(-1.0, 1.0) * _shake * 0.25


## Splatter where a unit died: a heavier ichor burst.
func play_death_splash(id: int) -> void:
	var at: Variant = views.interpolated_position(id)
	if at == null:
		return
	add_child(Burst.ichor((at as Vector3) + Vector3(0, 0.3, 0), _ichor_color(_type_of(id)), 1.6))


# --- lookups ---

func _rig(id: int) -> Node:
	var m: Node = views.model_of(id)
	var r := EntityViews.animated_model(m)
	return r if r != null and r.has_method("set_windup") else null


func _type_of(id: int) -> String:
	var e := world.get_entity(id)
	return e.type_id if e != null else ""


func _height_of(id: int) -> float:
	var v: Variant = views.bar_anchor(id)
	var p: Variant = views.interpolated_position(id)
	if v == null or p == null:
		return 0.6
	return maxf((v as Vector3).y - (p as Vector3).y - 0.35, 0.3)


func _radius_of(id: int) -> float:
	var e := world.get_entity(id)
	return Fixed.to_float(e.radius) if e != null else 0.5


func _kind_of(type_id: String) -> String:
	var ud = world.data.units.get(type_id) if world != null else null
	if ud == null:
		return "melee"
	if ud.has_method("is_ranged"):
		return "ranged" if ud.is_ranged() else "melee"
	return "ranged" if ud.attack_range > World.MELEE_MAX_RANGE else "melee"


static func _style_of(type_id: String, damage_type: String) -> String:
	if type_id.contains("bombardier"):
		return "acid_shell"
	if type_id.contains("slinger"):
		return "silk_ball"
	if type_id.contains("catapult") or type_id.contains("mortar"):
		return "boulder"
	if type_id.begins_with("bee"):
		return "stinger"
	if damage_type == "pierce" or type_id.contains("sniper") or type_id.contains("alate"):
		return "barb"
	if type_id.begins_with("spider") or damage_type == "venom" or damage_type == "poison":
		return "venom"
	if type_id.begins_with("red_") or damage_type == "fire":
		return "fire"
	return "acid"


## Haemolymph colour: insects run yellow-green, spiders pale blue (haemocyanin).
static func _ichor_color(type_id: String) -> Color:
	if type_id.begins_with("spider") or type_id.contains("tarantula"):
		return Color(0.45, 0.7, 0.95)
	if type_id.begins_with("bee"):
		return Color(0.95, 0.8, 0.3)
	return Color(0.7, 0.85, 0.25)
