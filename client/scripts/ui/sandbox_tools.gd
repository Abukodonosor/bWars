## Sandbox panel section "Zones, carry and combos" (sandbox_panel.gd adds it):
## spawn a ground zone (every zone unit in the data, plus Fire = a flammable
## zone set alight), Ignite, a Carry test (a carrier flyer and a bug it can
## lift), a camera jump to the map's expansion sites, and combo presets: one
## click places a race's combo from data/combos with enemy dummies, Play runs
## it (sim/demo_combo.gd, through a DemoTour runner on the live World). All
## lists come from the loaded data and map; everything goes through sandbox
## Commands. Tools act at the centre of the view (the pointer is on the panel).
extends VBoxContainer

const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const DemoTour = preload("res://sim/demo_tour.gd")
const DemoCombo = preload("res://sim/demo_combo.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const SandboxOps = preload("res://sim/sandbox_ops.gd")

const FIRE := "__fire__"

var panel: Node
var zone_pick: OptionButton
var site_pick: OptionButton
var combo_pick: OptionButton
## [unit id or FIRE]; [site Vector2]; [combo id].
var _zones: Array[String] = []
var _sites: Array[Vector2] = []
var _combos: Array[String] = []
## Runs a combo preset: a tour with no steps of its own on the live World.
var _runner: DemoTour
var _preset_at := Vector2.ZERO


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	var data = _game().world.data
	panel.call("_heading", self, "Zones, carry and combos")
	var r: HBoxContainer = panel.call("_row", self)
	zone_pick = OptionButton.new()
	var ids: Array = data.units.keys()
	ids.sort()
	for id: String in ids:
		if not (data.units[id].zone as Dictionary).is_empty():
			_zones.append(id)
			zone_pick.add_item(data.units[id].name)
	if _first_flammable(data) != "":
		_zones.append(FIRE)
		zone_pick.add_item("Fire (burning zone)")
	r.add_child(zone_pick)
	panel.call("_btn", r, "Spawn zone", spawn_zone)
	panel.call("_btn", r, "Ignite", ignite)
	r = panel.call("_row", self)
	panel.call("_btn", r, "Carry test", carry_test)
	site_pick = OptionButton.new()
	for i in _game().world.expansion.sites.size():
		var s: Dictionary = _game().world.expansion.sites[i]
		_sites.append(Vector2(Fixed.to_float(s["pos"].x), Fixed.to_float(s["pos"].y)))
		site_pick.add_item("Site %d (%s)" % [i + 1, s["layout"] if s["player"] < 0 else "base %d" % (s["player"] + 1)])
	site_pick.item_selected.connect(func(i: int) -> void: goto_site(i))
	site_pick.disabled = _sites.is_empty()
	r.add_child(site_pick)
	r = panel.call("_row", self)
	combo_pick = OptionButton.new()
	for f: String in DirAccess.get_files_at(DataLoader.default_data_dir().path_join("combos")):
		var cid := f.get_basename()
		var c := DemoCombo.read(cid)
		if f.ends_with(".json") and DemoCombo.missing(data, cid).is_empty():
			_combos.append(cid)
			combo_pick.add_item("%s: %s" % [str(c.get("race", "")).capitalize(), c.get("name", cid)])
	r.add_child(combo_pick)
	panel.call("_btn", r, "Set up", setup_combo)
	panel.call("_btn", r, "Play", play_combo)


func _game() -> Node:
	return panel.get("game")


## Ground at the centre of the view (world x, z).
func view_centre() -> Vector2:
	var g: Node = _game()
	var p: Variant = g.camera_rig.screen_to_ground(g.get_viewport().get_visible_rect().size / 2.0)
	return Vector2(p.x, p.z) if p != null else Vector2.ZERO


func _issue(c) -> void:
	_game().world.issue(c)


func _fp(v: Vector2) -> Vector2i:
	return Vector2i(Fixed.from_float(v.x), Fixed.from_float(v.y))


func _first_flammable(data) -> String:
	for id: String in _zones:
		if id != FIRE and bool(data.units[id].zone.get("flammable", false)):
			return id
	return ""


func spawn_zone() -> void:
	if _zones.is_empty():
		return
	var g := _game()
	var id := _zones[zone_pick.selected]
	var at := view_centre()
	var t: int = g.world.tick
	var unit := _first_flammable(g.world.data) if id == FIRE else id
	_issue(Command.debug_spawn(t, g.LOCAL_PLAYER, unit, g.LOCAL_PLAYER, _fp(at), 1))
	if id == FIRE:
		# The zone lands on the next tick; light it the tick after.
		_issue(SandboxOps.ignite(t + 2, g.LOCAL_PLAYER, [] as Array[int], _fp(at)))
	panel.call("_say", "Spawned %s at the view centre" % ("fire" if id == FIRE else unit))


## Lights the selected zones, or every flammable zone near the view centre.
func ignite() -> void:
	var g := _game()
	var ids: Array[int] = []
	for id: int in g.selection.ids:
		var e: Entity = g.world.get_entity(id)
		var u = g.world.data.units.get(e.type_id) if e != null else null
		if u != null and not (u.zone as Dictionary).is_empty():
			ids.append(id)
	_issue(SandboxOps.ignite(g.world.tick, g.LOCAL_PLAYER, ids, _fp(view_centre())))
	panel.call("_say", "Ignite: %s" % ("%d selected zones" % ids.size() if not ids.is_empty() else "zones near the view centre"))


## A carrier flyer of your race (any race if none) and a small ground bug it
## can lift, then the flyer loads it: select the flyer and drop it anywhere.
func carry_test() -> void:
	var g := _game()
	var d = g.world.data
	var mine := _faction_of(str(g.opts["you"]))
	var flyer := ""
	var ids: Array = d.units.keys()
	ids.sort()
	for pass_mine: bool in [true, false]:
		for id: String in ids:
			if flyer.is_empty() and d.units[id].abilities.has("carry_load") and (not pass_mine or d.units[id].faction == mine):
				flyer = id
	if flyer.is_empty():
		panel.call("_say", "No unit with carry_load in the data")
		return
	var bug := ""
	for id: String in ids:
		var u = d.units[id]
		if bug.is_empty() and u.faction == d.units[flyer].faction and not u.air and u.zone.is_empty() \
				and not d.heroes.has(id) and u.has_tag("small"):
			bug = id
	if bug.is_empty():
		bug = flyer
	_setup_runner()
	var at := view_centre()
	var t0 := float(g.world.tick) / Fixed.TICK_RATE
	_runner.insert_steps([{"time": t0, "do": [{"spawn": flyer, "at": [at.x, at.y], "as": "carry_flyer"},
		{"spawn": bug, "at": [at.x + 1.0, at.y], "as": "carry_bug"}]},
		{"time": t0 + 0.6, "do": [{"units": "carry_flyer", "cast": "carry_load", "target": "carry_bug"}]}])
	panel.call("_say", "Carry test: %s lifts %s; select it and use Drop" % [flyer, bug])


func goto_site(i: int) -> void:
	if i >= 0 and i < _sites.size():
		_game().camera_rig.focus(Vector3(_sites[i].x, 0, _sites[i].y))


## Places the picked combo's units (yours) and four enemy dummies, ready.
func setup_combo() -> void:
	if _combos.is_empty():
		return
	var g := _game()
	_setup_runner()
	_preset_at = view_centre()
	var enemy := _dummy_unit()
	var t0 := float(g.world.tick) / Fixed.TICK_RATE
	var steps := DemoCombo.expand(_combos[combo_pick.selected], t0, [_preset_at.x, _preset_at.y], "preset_enemy", "preset", g.world.data)
	var spawn: Dictionary = steps[0]
	spawn["do"].append({"spawn": enemy, "owner": g.AI_PLAYER, "at": [_preset_at.x + 7.0, _preset_at.y], "count": 4,
		"as": "preset_enemy"})
	spawn["do"].append({"cheat": "passive", "target": g.AI_PLAYER})
	_runner.insert_steps([spawn])
	panel.call("_say", "Combo placed with %s dummies; press Play" % enemy)


func play_combo() -> void:
	if _runner == null or _combos.is_empty():
		return
	var g := _game()
	var t0 := float(g.world.tick) / Fixed.TICK_RATE
	var steps := DemoCombo.expand(_combos[combo_pick.selected], t0, [_preset_at.x, _preset_at.y], "preset_enemy", "preset", g.world.data)
	_runner.insert_steps(steps.slice(1))
	panel.call("_say", "Playing %s" % _combos[combo_pick.selected])


## The enemy's first plain fighter (not a worker, flyer, zone or hero).
func _dummy_unit() -> String:
	var g := _game()
	var d = g.world.data
	var fac := _faction_of(str(g.opts["ai"]))
	var ids: Array = d.units.keys()
	ids.sort()
	for id: String in ids:
		var u = d.units[id]
		if u.faction == fac and u.gather_amount == 0 and not u.air and u.zone.is_empty() and not d.heroes.has(id) \
				and not u.cost.is_empty():
			return id
	return ids[0]


## A side pick ("red_ants" or "ants") -> its faction id.
func _faction_of(pick: String) -> String:
	var d = _game().world.data
	return str(d.species[pick]) if d.species.has(pick) else pick


func _setup_runner() -> void:
	if _runner == null:
		_runner = DemoTour.new(_game().world, {"steps": [], "end": 0})


## game.gd calls these around each world.step() (like the tour player).
func before_step() -> void:
	if _runner != null:
		_runner.update()


func after_step(events: Array) -> void:
	if _runner != null:
		_runner.on_events(events)
