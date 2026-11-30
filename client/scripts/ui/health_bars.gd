## Screen-space overlay drawing HP bars over entities and mutation progress
## over buildings. One Control drawing everything is far cheaper than a
## widget per unit. Shown for selected or damaged entities; Alt shows all.
extends Control

const Relation = preload("res://scripts/ui/lobby/relation_colors.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const GameData = preload("res://sim/game_data.gd")

const UNIT_WIDTH := 34.0
const BUILDING_WIDTH := 72.0
const HEIGHT := 5.0
const BG := Color(0.05, 0.035, 0.02, 0.85)
const PROGRESS := Color("e8a33a")
const CARRY_COLORS := {"food": Color("74d64e"), "minerals": Color("5cb8ff")}
const ResourceInfo = preload("res://scripts/resource_info.gd")
const EvolutionLogic = preload("evolution_logic.gd")
## "Ready to evolve" marker colour.
const READY := Color("ffcf5a")

var world: World
var views: Node3D
var camera: Camera3D
var selected: Array[int] = []
## The HUD's player: only their sites show the crew line.
var local_player := 0
## Entity under the cursor (game.gd), or -1: resource nodes show their
## amount and a tooltip while hovered.
var hovered := -1
## Where the cursor is, for the hover tooltip.
var hover_pos := Vector2.ZERO
## Hover highlight colour and, while Shift is held, the detail card lines.
var hover_color := Color.WHITE
var hover_details := PackedStringArray()
## Armed mode's label (input_mode.gd), drawn by the cursor; "" in NORMAL.
var mode_label := ""
## Numbered route waypoints: [{"at": Vector3, "n": int, "color": Color}].
var route_marks: Array[Dictionary] = []
## Own units that could evolve right now (game.gd refreshes it): a gold marker.
var ready_ids: Array[int] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if world == null or camera == null:
		return
	var show_all := Input.is_key_pressed(KEY_ALT)
	if hovered >= 0:
		var he := world.get_entity(hovered)
		if he != null and he.kind != Entity.Kind.RESOURCE and not he.hidden:
			_draw_plate(he)
	if not hover_details.is_empty():
		_draw_card(hover_details)
	for m: Dictionary in route_marks:
		var at: Vector3 = m["at"]
		if camera.is_position_behind(at):
			continue
		var sp := camera.unproject_position(at)
		draw_circle(sp, 8.0, Color(0.05, 0.04, 0.02, 0.85))
		draw_arc(sp, 8.0, 0, TAU, 20, m["color"], 1.5, true)
		draw_string(get_theme_default_font(), sp + Vector2(-8, 4), str(m["n"]), HORIZONTAL_ALIGNMENT_CENTER, 16, 11, m["color"])
	if not mode_label.is_empty():
		var font := get_theme_default_font()
		var at := hover_pos + Vector2(22, -6)
		var mode_lines := mode_label.split("\n")
		for i in mode_lines.size():
			var col := Color("ffd34a") if i == 0 else Color("f2dcae")
			draw_string_outline(font, at + Vector2(0, 16 * i), mode_lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color.BLACK)
			draw_string(font, at + Vector2(0, 16 * i), mode_lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
	for e in world.entities():
		if e.kind == Entity.Kind.RESOURCE:
			if not e.hidden and (show_all or selected.has(e.id) or hovered == e.id):
				_draw_resource(e)
			continue
		if e.hidden:
			continue
		var max_hp := _max_hp(e)
		var mutations: Array = world.mutations_in(e.id) if e.kind == Entity.Kind.BUILDING else []
		var shown := show_all or selected.has(e.id) or e.hp < max_hp or not mutations.is_empty() \
			or e.constructing or not e.production.is_empty()
		var carrying := e.carry_amount > 0
		# Evolved units (any owner: scouting) carry their element's chip.
		var scout: Dictionary = EvolutionLogic.scout_aspect(world, e.id) if e.evolution != null else {}
		var is_ready := ready_ids.has(e.id)
		if not shown and not carrying and scout.is_empty() and not is_ready:
			continue
		var anchor: Variant = views.bar_anchor(e.id)
		if anchor == null or camera.is_position_behind(anchor):
			continue
		var p := camera.unproject_position(anchor)
		if carrying:
			draw_circle(p + Vector2(0, -9 if shown else 0), 4.0, CARRY_COLORS.get(e.carry_resource, Color.WHITE))
		var w := BUILDING_WIDTH if e.kind == Entity.Kind.BUILDING else UNIT_WIDTH
		if not scout.is_empty():
			var c := p + Vector2(-w / 2.0 - 7.0, HEIGHT / 2.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -5), c + Vector2(5, 0), c + Vector2(0, 5), c + Vector2(-5, 0)]),
				scout["color"])
		if is_ready:
			var t := p + Vector2(0, -12)
			draw_colored_polygon(PackedVector2Array([t + Vector2(0, -6), t + Vector2(5, 2), t + Vector2(-5, 2)]), READY)
		if not shown:
			continue
		_bar(p, w, float(e.hp) / max_hp, Relation.bar(world, local_player, e.owner, _hp_color(float(e.hp) / max_hp)))
		var progress := -1.0
		if e.constructing:
			progress = float(e.build_progress) / maxi(e.build_total, 1)
		elif not mutations.is_empty():
			progress = float(mutations[0]["elapsed"]) / mutations[0]["total"]
		elif not e.production.is_empty():
			progress = float(e.production_timer) / (world.data.units[e.production[0]] as GameData.UnitDef).build_ticks
		if not mutations.is_empty():
			# A worker is inside: make it unmistakable what is coming out and when.
			var m: Dictionary = mutations[0]
			var r := Rect2(p.x - w / 2.0, p.y + HEIGHT + 3, w, 8)
			draw_rect(r.grow(1.0), BG)
			draw_rect(Rect2(r.position, Vector2(w * clampf(progress, 0.0, 1.0), 8)), PROGRESS)
			var font := get_theme_default_font()
			var label := "%s %d%%" % [(world.data.units[m["to_unit"]] as GameData.UnitDef).name, int(progress * 100)]
			if mutations.size() > 1:
				label += "  (+%d)" % (mutations.size() - 1)
			draw_string_outline(font, Vector2(p.x - 80, r.end.y + 14), label, HORIZONTAL_ALIGNMENT_CENTER, 160, 13, 4, Color.BLACK)
			draw_string(font, Vector2(p.x - 80, r.end.y + 14), label, HORIZONTAL_ALIGNMENT_CENTER, 160, 13, PROGRESS)
		elif progress >= 0.0:
			_bar(p + Vector2(0, HEIGHT + 3), w, progress, PROGRESS)
		if e.constructing and e.owner == world_player():
			_draw_crew(e, p + Vector2(0, HEIGHT * 2 + 8))


func world_player() -> int:
	return local_player


## Under a site's bars: "Needs 2 workers (1 assigned)" in red while it is
## short of its crew, else the crew at work.
func _draw_crew(e: Entity, at: Vector2) -> void:
	var c := crew_text(world, e)
	var font := get_theme_default_font()
	var col := Color("ff5a48") if c["short"] else Color("f2dcae")
	draw_string_outline(font, at + Vector2(-110, 12), c["text"], HORIZONTAL_ALIGNMENT_CENTER, 220, 13, 4, Color.BLACK)
	draw_string(font, at + Vector2(-110, 12), c["text"], HORIZONTAL_ALIGNMENT_CENTER, 220, 13, col)


## {"text", "short", "assigned", "required"} for an unfinished building.
## Assigned = workers ordered to it: holding a slot, walking there, or
## still on the way with the same build order (they join on arrival).
static func crew_text(w: World, e: Entity) -> Dictionary:
	var def: GameData.BuildingDef = w.data.buildings[e.type_id]
	var crew := {}
	for s in e.build_slots:
		if s >= 0:
			crew[s] = true
	for u in w.entities():
		if u.is_unit() and u.owner == e.owner and u.order == Entity.Order.BUILD and (u.target_id == e.id \
				or (u.target_id < 0 and u.build_type == e.type_id and u.target_pos == e.position)):
			crew[u.id] = true
	var assigned := crew.size()
	var need := maxi(1, def.workers_required)
	if assigned < need:
		return {"text": "Needs %d worker%s (%d assigned)" % [need, "" if need == 1 else "s", assigned], "short": true,
			"assigned": assigned, "required": need}
	var text := "%d worker%s building" % [assigned, "" if assigned == 1 else "s"]
	if e.build_active < assigned:
		text = "%d workers assigned (%d at work)" % [assigned, e.build_active]
	return {"text": text, "short": false, "assigned": assigned, "required": need}


## Floating name plate over the hovered unit or building: name in the
## hover colour and a slim HP bar, above its normal bars.
func _draw_plate(e: Entity) -> void:
	var anchor: Variant = views.bar_anchor(e.id)
	if anchor == null or camera.is_position_behind(anchor):
		return
	var p := camera.unproject_position(anchor) + Vector2(0, -30)
	var font := get_theme_default_font()
	var name_: String = world.data.units[e.type_id].name if e.is_unit() else world.data.buildings[e.type_id].name
	draw_string_outline(font, p + Vector2(-90, 0), name_, HORIZONTAL_ALIGNMENT_CENTER, 180, 13, 4, Color.BLACK)
	draw_string(font, p + Vector2(-90, 0), name_, HORIZONTAL_ALIGNMENT_CENTER, 180, 13, hover_color)
	var frac := float(e.hp) / maxi(world.max_hp(e), 1)
	_bar(p + Vector2(0, 4), 60.0, frac, _hp_color(frac))


## Shift detail card by the cursor.
func _draw_card(lines: PackedStringArray) -> void:
	var font := get_theme_default_font()
	var w := 0.0
	for l in lines:
		w = maxf(w, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
	var box := Rect2(hover_pos + Vector2(20, 20), Vector2(w + 16, lines.size() * 17 + 10))
	box.position.x = minf(box.position.x, size.x - box.size.x - 4)
	box.position.y = minf(box.position.y, size.y - box.size.y - 260)
	draw_rect(box, Color(0.06, 0.04, 0.02, 0.93))
	draw_rect(box, hover_color, false, 1.5)
	for k in lines.size():
		draw_string(font, box.position + Vector2(8, 20 + k * 17), lines[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			hover_color if k == 0 else Color("f2dcae"))


## Remaining-amount bar and number above a node; plus a tooltip by the
## cursor while it is hovered.
func _draw_resource(e: Entity) -> void:
	var anchor: Variant = views.bar_anchor(e.id)
	if anchor == null or camera.is_position_behind(anchor):
		return
	var p := camera.unproject_position(anchor)
	var i := ResourceInfo.info(world, e)
	var col: Color = CARRY_COLORS.get(e.resource_kind, Color.WHITE)
	if i["low"]:
		col = Color("e8a33a")
	_bar(p, BUILDING_WIDTH * 0.8, i["fraction"], col)
	var font := get_theme_default_font()
	var amount := str(i["remaining"])
	draw_string_outline(font, p + Vector2(-40, -4), amount, HORIZONTAL_ALIGNMENT_CENTER, 80, 12, 4, Color.BLACK)
	draw_string(font, p + Vector2(-40, -4), amount, HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color("f2dcae"))
	if hovered != e.id:
		return
	var lines: Array[String] = ["%s" % i["name"], "%d / %d remaining" % [i["remaining"], i["max"]]]
	if i["gatherers"] > 0:
		lines.append("%d gathering · depleted in ~%s" % [i["gatherers"], ResourceInfo.format_eta(i["eta_seconds"])])
	else:
		lines.append("Right-click with workers to gather")
	var w := 0.0
	for l in lines:
		w = maxf(w, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
	var box := Rect2(hover_pos + Vector2(18, 18), Vector2(w + 16, lines.size() * 17 + 10))
	box.position.x = minf(box.position.x, size.x - box.size.x - 4)
	draw_rect(box, Color(0.06, 0.04, 0.02, 0.92))
	draw_rect(box, Color("8a5c21"), false, 1.5)
	for k in lines.size():
		draw_string(font, box.position + Vector2(8, 20 + k * 17), lines[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Color("ffd34a") if k == 0 else Color("f2dcae"))


func _bar(center: Vector2, width: float, frac: float, color: Color) -> void:
	var r := Rect2(center.x - width / 2.0, center.y, width, HEIGHT)
	draw_rect(r.grow(1.0), BG)
	draw_rect(Rect2(r.position, Vector2(width * clampf(frac, 0.0, 1.0), HEIGHT)), color)
	# Bottom shade gives the flat bar a little depth.
	draw_line(r.position + Vector2(0, HEIGHT), r.end, Color(0, 0, 0, 0.35), 1.0)


static func _hp_color(frac: float) -> Color:
	if frac > 0.6:
		return Color("4fd64a")
	if frac > 0.3:
		return Color("e8c63a")
	return Color("e8473a")


func _max_hp(e: Entity) -> int:
	return world.max_hp(e)
