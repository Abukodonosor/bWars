## Ability targeting and feedback in the 3D view:
##  - targeting mode for unit / point abilities: a range circle around the
##    caster and an area-of-effect disc (or target ring) under the cursor;
##    Shift keeps the cursor armed and queues the casts
##  - smart cast: the hotkey casts at the cursor at once, no click
##  - floating text for spell damage, heals, XP, level-ups, revives, stuns
##  - egg clutches drawn where they will hatch
## Owned by game.gd, which forwards clicks while is_active(). It only reads the
## World and returns Commands.
extends Node3D

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const AbilityOrders = preload("res://scripts/ability_orders.gd")

const RANGE_COLOR := Color(0.45, 1.0, 0.5, 0.75)
const AOE_COLOR := Color(1.0, 0.75, 0.25, 0.28)
const AOE_EDGE := Color(1.0, 0.8, 0.3, 0.9)
const OUT_OF_RANGE := Color(1.0, 0.35, 0.3, 0.9)

var world: World
var views: Node3D
var local_player := 0
## Hotkeys cast at the cursor without a confirming click (WC3 "quick cast").
var smart_cast := false
## (screen_pos) -> Entity or null, and (screen_pos) -> Vector3 or null; from game.gd.
var pick_entity: Callable
var pick_ground: Callable

## Armed ability ("" = not targeting) and the selection it was armed for.
var ability := ""
var caster_ids: Array[int] = []

var _range_ring: MeshInstance3D
var _aoe_disc: MeshInstance3D
var _aoe_ring: MeshInstance3D
var _eggs: Array[MeshInstance3D] = []
var _egg_mat: StandardMaterial3D


func _ready() -> void:
	_range_ring = _ring_mesh(RANGE_COLOR, 0.06)
	_aoe_ring = _ring_mesh(AOE_EDGE, 0.08)
	_aoe_disc = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	disc.radial_segments = 48
	_aoe_disc.mesh = disc
	_aoe_disc.material_override = _flat_mat(AOE_COLOR)
	add_child(_aoe_disc)
	for n: Node3D in [_range_ring, _aoe_ring, _aoe_disc]:
		n.visible = false
	_egg_mat = StandardMaterial3D.new()
	_egg_mat.albedo_color = Color("f4ead2")
	_egg_mat.roughness = 0.35
	_egg_mat.emission_enabled = true
	_egg_mat.emission = Color("ffd98a")
	_egg_mat.emission_energy_multiplier = 0.0


func is_active() -> bool:
	return not ability.is_empty()


## The bar asked to cast `ability_id` with the active subgroup. Returns the
## commands to issue now (no-target, toggles, smart cast) or [] after arming
## targeting. `hint` gets the targeting help text ("" = none).
func begin(ability_id: String, ids: Array[int], mouse: Vector2) -> Dictionary:
	cancel()
	var a: GameData.AbilityDef = world.data.abilities.get(ability_id)
	if a == null or AbilityOrders.casters(world, local_player, ids, ability_id).is_empty():
		return {"commands": [] as Array[Command], "hint": ""}
	if a.toggle or a.target == "self" or a.kind != "target":
		var g := Vector2i.ZERO
		return {"commands": AbilityOrders.cast(world, local_player, ids, ability_id, null, g,
			Input.is_key_pressed(KEY_SHIFT)), "hint": ""}
	ability = ability_id
	caster_ids = ids.duplicate()
	if smart_cast:
		var cmds := resolve(pick_entity.call(mouse), pick_ground.call(mouse), Input.is_key_pressed(KEY_SHIFT))
		if not cmds.is_empty():
			return {"commands": cmds, "hint": ""}
	var what := "an enemy" if a.target_filter.has("enemy") else ("an ally" if a.target_filter.has("ally") else "a unit")
	return {"commands": [] as Array[Command], "hint": "%s: left-click %s   (Shift queues, right-click or Esc cancels)" % [
		a.name, what if a.needs_unit() else ("an area" if a.radius > 0 else "a point")]}


## A click while armed. Returns the commands, or [] if the click was not a
## valid target (the cursor stays armed, as in WC3).
func resolve(target: Entity, ground: Variant, shift: bool) -> Array[Command]:
	var a: GameData.AbilityDef = world.data.abilities.get(ability)
	if a == null or ground == null:
		return []
	var gp := Vector2i(Fixed.from_float(ground.x), Fixed.from_float(ground.z))
	var cmds: Array[Command] = []
	if a.needs_unit():
		if target == null or not target.is_unit():
			return []
		cmds = AbilityOrders.cast(world, local_player, caster_ids, ability, target, gp, shift)
	else:
		cmds = AbilityOrders.cast(world, local_player, caster_ids, ability, null, gp, shift)
	if not shift:
		cancel()
	return cmds


func cancel() -> void:
	ability = ""
	caster_ids.clear()
	for n: Node3D in [_range_ring, _aoe_ring, _aoe_disc]:
		if n != null:
			n.visible = false


func _process(_delta: float) -> void:
	_sync_eggs()
	if not is_active():
		return
	var a: GameData.AbilityDef = world.data.abilities.get(ability)
	var casters := AbilityOrders.casters(world, local_player, caster_ids, ability)
	if a == null or casters.is_empty():
		cancel()
		return
	var caster := casters[0]
	var cpos: Variant = views.interpolated_position(caster.id)
	if cpos == null:
		cpos = EntityViews.to_3d(caster.position)
	var reach := Fixed.to_float(a.range + caster.radius)
	_place_ring(_range_ring, cpos, reach)
	var mouse := get_viewport().get_mouse_position()
	var g: Variant = pick_ground.call(mouse)
	if g == null:
		_aoe_disc.visible = false
		_aoe_ring.visible = false
		return
	var at: Vector3 = g
	var in_range := Vector2(at.x - cpos.x, at.z - cpos.z).length() <= reach + 0.05
	var edge := AOE_EDGE if in_range else OUT_OF_RANGE
	(_aoe_ring.material_override as StandardMaterial3D).albedo_color = edge
	if a.needs_unit():
		var t: Entity = pick_entity.call(mouse)
		_aoe_disc.visible = false
		if t != null and t.is_unit():
			var tp: Variant = views.interpolated_position(t.id)
			_place_ring(_aoe_ring, tp if tp != null else EntityViews.to_3d(t.position), Fixed.to_float(t.radius) + 0.35)
		else:
			_place_ring(_aoe_ring, at, 0.4)
	else:
		var r := maxf(Fixed.to_float(a.radius), 0.4)
		_place_ring(_aoe_ring, at, r)
		_aoe_disc.visible = a.radius > 0
		_aoe_disc.position = at + Vector3(0, 0.04, 0)
		_aoe_disc.scale = Vector3(r, 1, r)


# --- Feedback from sim events ---

## Turns this tick's events into floating text and returns notification
## lines for the HUD message area (local player only).
func on_events(events: Array[Dictionary]) -> Array[String]:
	var notes: Array[String] = []
	for ev in events:
		match ev["type"]:
			"ability_damage":
				_float_at(ev["id"], "-%d" % ev["amount"], Color("ff6a4a"), 26)
			"healed":
				if ev["amount"] > 0:
					_float_at(ev["id"], "+%d" % ev["amount"], Color("6fe07a"), 26)
			"hero_xp":
				if ev["player"] == local_player:
					_float_at(ev["id"], "+%d xp" % ev["amount"], Color("c9a2ff"), 18)
			"hero_level_up":
				_float_at(ev["id"], "LEVEL %d!" % ev["level"], Color("ffd34a"), 40, 2.2)
				# Unlock popup: floating text stacked above the hero, and one notice
				# (the HUD shows a single message) listing everything new.
				var names: Array[String] = []
				for u: Dictionary in ev.get("unlocks", []):
					if u["kind"] == "form":
						continue  # hero_transformed announces forms
					names.append(u["name"])
					_float_at(ev["id"], "Unlocked: %s" % u["name"], Color("8fe0ff"), 22, 2.6, names.size() * 0.45)
				if ev["player"] == local_player:
					var e := world.get_entity(ev["id"])
					notes.append("%s reached level %d. %d skill point%s to spend (Ctrl+Q/W/E/R)%s" % [
						world.data.units[e.type_id].name if e != null else "Hero", ev["level"], ev["points"],
						"" if ev["points"] == 1 else "s", ("   Unlocked: " + ", ".join(names)) if not names.is_empty() else ""])
			"hero_died":
				if ev["player"] == local_player:
					notes.append("Your %s has fallen. Revive at the altar." % world.data.units[ev["hero"]].name)
			"hero_revive_started":
				if ev["player"] == local_player:
					notes.append("Reviving %s (%ds)" % [world.data.units[ev["hero"]].name,
						roundi(float(ev["ticks"]) / World.TICK_RATE)])
			"hero_transformed":
				_float_at(ev["id"], "EVOLVED: %s" % ev["form"], Color("ffb04a"), 36, 2.4)
				var e := world.get_entity(ev["id"])
				if e != null:
					_burst(e.position, Fixed.to_float(e.radius) * 3.0)
				if ev["player"] == local_player:
					notes.append("Your hero evolved into the %s!" % ev["form"])
			"hero_revived":
				_float_at(ev["id"], "REVIVED", Color("fff2a8"), 34, 2.0)
				if ev["player"] == local_player:
					notes.append("%s has been revived at level %d" % [world.data.units[ev["hero"]].name, ev["level"]])
			"ability_learned":
				if ev["player"] == local_player:
					_float_at(ev["id"], "%s %d" % [world.data.abilities[ev["ability"]].name, ev["level"]],
						Color("ffe68a"), 20)
			"ability_cast":
				_float_at(ev["id"], world.data.abilities[ev["ability"]].name, Color("f2dcae"), 18, 1.0)
				if ev["radius"] > 0:
					_burst(ev["pos"], Fixed.to_float(ev["radius"]))
			"cast_cancelled":
				_float_at(ev["id"], "cancelled", Color(0.7, 0.7, 0.7), 16, 0.8)
			"buff_applied":
				if ev["type"] == "stun" or ev["type"] == "root":
					_float_at(ev["id"], "Stunned" if ev["type"] == "stun" else "Rooted", Color("8fb7ff"), 18, 1.0)
			"egg_hatched":
				_burst(ev["pos"], 0.7)
	return notes


func _float_at(id: int, text: String, color: Color, size: int, seconds := 1.3, lift := 0.0) -> void:
	var e := world.get_entity(id)
	if e == null or e.hidden:
		return
	var pos: Variant = views.interpolated_position(id)
	var p: Vector3 = pos if pos != null else EntityViews.to_3d(e.position)
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.outline_size = 8
	label.modulate = color
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = false
	label.pixel_size = 0.01
	label.position = p + Vector3(0, 2.2 + lift, 0)
	add_child(label)
	var tw := create_tween().set_parallel()
	tw.tween_property(label, "position:y", label.position.y + 1.6, seconds).set_ease(Tween.EASE_OUT)
	tw.tween_property(label, "modulate:a", 0.0, seconds).set_delay(seconds * 0.5)
	tw.chain().tween_callback(label.queue_free)


## Expanding ring where an area spell landed.
func _burst(at: Vector2i, radius: float) -> void:
	var ring := _ring_mesh(AOE_EDGE, 0.12)
	var p := EntityViews.to_3d(at)
	_place_ring(ring, p, radius * 0.3)
	var mat := ring.material_override as StandardMaterial3D
	var tw := create_tween().set_parallel()
	tw.tween_property(ring, "scale", Vector3(radius, 1, radius), 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tw.chain().tween_callback(ring.queue_free)


func _sync_eggs() -> void:
	if world == null:
		return
	var eggs: Array[Dictionary] = world.abilities.eggs
	while _eggs.size() < eggs.size():
		var m := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.22
		s.height = 0.55
		m.mesh = s
		m.material_override = _egg_mat
		add_child(m)
		_eggs.append(m)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0)
	for i in _eggs.size():
		var m := _eggs[i]
		m.visible = i < eggs.size()
		if not m.visible:
			continue
		var egg: Dictionary = eggs[i]
		var p := EntityViews.to_3d(egg["pos"])
		var ready := 1.0 - float(egg["ticks"]) / maxi(int(egg["total"]), 1)
		m.position = p + Vector3(0, 0.25 + ready * 0.05 * pulse, 0)
		m.rotation.z = sin(Time.get_ticks_msec() / 90.0 + i) * 0.25 * ready
	_egg_mat.emission_energy_multiplier = 0.4 * pulse


func _ring_mesh(color: Color, thickness: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 1.0 - thickness
	t.outer_radius = 1.0
	t.rings = 48
	m.mesh = t
	m.material_override = _flat_mat(color)
	m.visible = false
	add_child(m)
	return m


func _place_ring(m: MeshInstance3D, at: Vector3, radius: float) -> void:
	m.visible = true
	m.position = Vector3(at.x, EntityViews.ground_y(at.x, at.z) + 0.06, at.z)
	m.scale = Vector3(radius, 0.05, radius)


static func _flat_mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	return mat
