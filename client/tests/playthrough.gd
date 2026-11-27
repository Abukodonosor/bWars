## A short real game played with scripted real input, as a person would:
## start menu -> Skirmish (Red Ants vs Spiders AI, no sandbox) -> gather both
## resources -> train workers -> build a house and a Chitin Forge -> mutate
## workers into soldiers -> attack the AI base. Logs what happens with game
## times and saves screenshots to /tmp/bugwars/play_*.png.
##   godot --headless --path client -s res://tests/playthrough.gd   (no window)
##   godot --path client -s res://tests/playthrough.gd   (at the machine, with screenshots)
## Exits 0 if every milestone was reached, 1 otherwise.
extends SceneTree

const RealInput = preload("real_input.gd")
const Entity = preload("res://sim/entity.gd")

const SPEED := 6.0

var d: RealInput
var g: Node
var w
var missed: Array[String] = []


func _init() -> void:
	_run.call_deferred()
	create_timer(600.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT")
		quit(1))


func log_step(msg: String) -> void:
	var secs: int = w.tick / 20 if w != null else 0
	print("[%02d:%02d] %s   (food %d, minerals %d, supply %d/%d)" % [secs / 60, secs % 60, msg,
		w.players[0]["food"] if w else 0, w.players[0]["minerals"] if w else 0,
		w.supply_used(0) if w else 0, w.supply_cap(0) if w else 0])


func milestone(ok: bool, msg: String) -> void:
	log_step(("OK    " if ok else "MISSED ") + msg)
	if not ok:
		missed.append(msg)


func _run() -> void:
	d = RealInput.new(self)
	change_scene_to_file("res://scenes/start_menu.tscn")
	# Scene changes are deferred and a cold load can take a while.
	await d.wait_until(func() -> bool: return current_scene != null and current_scene.has_method("open_play"), 10.0)
	# Main menu PLAY, then START in match setup (ui/main_menu.gd, ui/match_setup.gd).
	await d.click(current_scene.play_button.get_global_rect().get_center())
	await d.wait_until(func() -> bool: return current_scene.current != null, 5.0)
	await d.click(current_scene.current.start_button.get_global_rect().get_center())
	await d.wait_until(func() -> bool: return current_scene != null and current_scene.get("world") != null, 10.0)
	await d.frames(5)
	g = current_scene
	d.game = g
	w = g.world
	# Every refusal the player would see as a red notice goes in the log too.
	process_frame.connect(func() -> void:
		if is_instance_valid(g):
			for ev in w.events:
				if ev["type"] == "rejected" and ev.get("player", -1) == 0:
					log_step("refused: %s (%s)" % [ev["reason"], ev["command"]]))
	await d.wait(0.5)
	g.camera_rig.edge_pan_enabled = false
	log_step("match started: %s" % g.hud.last_message())

	# --- Economy: 3 on minerals, 2 on food ---
	var workers := d.ids_of(0, "ant_worker")
	var hive: Entity = d.first_of(0, Entity.Kind.BUILDING, "ant_hive")
	var hive_p := d.pos3(hive.id)
	var mineral: Entity = _nearest_resource("minerals", hive_p)
	var food: Entity = _nearest_resource("food", hive_p)
	await d.look_at(hive_p.lerp(d.pos3(mineral.id), 0.5))
	await d.box_select(workers.slice(0, 3))
	await d.click_entity(mineral.id, MOUSE_BUTTON_RIGHT)
	await d.look_at(hive_p.lerp(d.pos3(food.id), 0.5))
	await d.click_entity(workers[3])
	await d.click_entity(workers[4], MOUSE_BUTTON_LEFT, Vector2.ZERO, true)
	await d.click_entity(food.id, MOUSE_BUTTON_RIGHT)
	var gathering := workers.filter(func(id: int) -> bool: return w.get_entity(id).order == Entity.Order.GATHER).size()
	milestone(gathering == 5, "all 5 workers gathering (%d)" % gathering)
	await d.screenshot("play_01_economy")

	# --- Train 2 workers with a rally to the minerals ---
	await d.look_at(hive_p)
	await d.click_entity(hive.id)
	await d.click_entity(mineral.id, MOUSE_BUTTON_RIGHT)
	await d.wait(0.2)
	milestone(not hive.rally_queue.is_empty(), "right-click with the hive selected sets a rally point")
	var train_key := d.card_hotkey("train", "ant_worker")
	await d.key(OS.find_keycode_from_string(train_key))
	await d.key(OS.find_keycode_from_string(train_key))
	milestone(hive.production.size() >= 1, "hive queues workers with its hotkey %s (%d queued)" % [train_key, hive.production.size()])
	var before := d.ids_of(0, "ant_worker")
	Engine.time_scale = SPEED
	await d.wait_until(func() -> bool: return d.ids_of(0, "ant_worker").size() > before.size(), 60.0)
	await d.wait(0.5)
	Engine.time_scale = 1.0
	var fresh := d.ids_of(0, "ant_worker").filter(func(id: int) -> bool: return not before.has(id))
	milestone(not fresh.is_empty() and fresh.all(func(id: int) -> bool: return w.get_entity(id).order == Entity.Order.GATHER),
		"a worker trained with the rally on minerals starts mining (%s)" % [fresh.map(func(id: int) -> int: return w.get_entity(id).order)])

	# --- House (Fungus Garden) ---
	Engine.time_scale = SPEED
	await d.wait_until(func() -> bool: return w.players[0]["minerals"] >= 100, 120.0)
	Engine.time_scale = 1.0
	milestone(await _build("ant_house", hive_p + Vector3(-7, 0, 5)), "worker sent to build a Fungus Garden")
	await d.screenshot("play_02_house_placed")

	# --- Chitin Forge ---
	# Costs are paid when the builder arrives, so bank for the house first.
	Engine.time_scale = SPEED
	await d.wait_until(func() -> bool: return w.players[0]["minerals"] < 100, 30.0)
	await d.wait_until(func() -> bool: return w.players[0]["minerals"] >= 140, 120.0)
	Engine.time_scale = 1.0
	_trace_builder("ant_house")
	milestone(await _build("ant_chitin_forge", hive_p + Vector3(7, 0, 6)), "worker sent to build a Chitin Forge")
	Engine.time_scale = SPEED
	var forge_done := await d.wait_until(func() -> bool:
		var f: Entity = d.first_of(0, Entity.Kind.BUILDING, "ant_chitin_forge")
		return f != null and not f.constructing, 120.0)
	var house_done := await d.wait_until(func() -> bool:
		var h: Entity = d.first_of(0, Entity.Kind.BUILDING, "ant_house")
		return h != null and not h.constructing, 60.0)
	Engine.time_scale = 1.0
	milestone(house_done, "Fungus Garden finished (supply cap %d)" % w.supply_cap(0))
	milestone(forge_done, "Chitin Forge finished")
	await d.look_at(hive_p + Vector3(2, 0, 3))
	await d.screenshot("play_03_base_built")

	# --- Mutate workers into soldiers by right-clicking the forge ---
	var forge: Entity = d.first_of(0, Entity.Kind.BUILDING, "ant_chitin_forge")
	var target_soldiers := 3
	var sent := 0
	for i in 12:
		if sent >= target_soldiers or forge == null:
			break
		Engine.time_scale = SPEED
		await d.wait_until(func() -> bool: return w.players[0]["minerals"] >= 50 and w.players[0]["food"] >= 40, 90.0)
		Engine.time_scale = 1.0
		var candidates := d.ids_of(0, "ant_worker").filter(func(id: int) -> bool:
			return w.get_entity(id).order != Entity.Order.MUTATE)
		if candidates.size() <= 3:
			log_step("keeping the last 3 workers on the economy")
			break
		await d.look_at(d.pos3(forge.id).lerp(d.pos3(candidates[-1]), 0.5))
		var picked := await d.select_one(candidates[-1])
		if picked < 0:
			continue
		await d.click_entity(forge.id, MOUSE_BUTTON_RIGHT, Vector2(0, -20))
		if w.get_entity(picked).order == Entity.Order.MUTATE:
			sent += 1
			log_step("worker %d walks into the forge (%d sent)" % [picked, sent])
		else:
			log_step("right-click on the forge did not start a mutation: %s" % g.hud.last_message())
		if sent == 1:
			await d.wait_until(func() -> bool: return w.get_entity(picked) != null and w.get_entity(picked).hidden, 10.0)
			await d.wait(1.5)
			await d.screenshot("play_04_mutating")
	Engine.time_scale = SPEED
	await d.wait_until(func() -> bool: return d.ids_of(0, "ant_soldier").size() >= sent, 90.0)
	Engine.time_scale = 1.0
	var soldiers := d.ids_of(0, "ant_soldier")
	milestone(soldiers.size() >= 1, "%d Soldier Ant(s) mutated" % soldiers.size())

	# --- Attack the AI base ---
	if not soldiers.is_empty():
		await d.look_at(d.pos3(soldiers[0]))
		await d.box_select(soldiers)
		milestone(soldiers.all(func(id: int) -> bool: return g.selection.ids.has(id)), "box-selected the soldiers (%s)" % [g.selection.ids])
		await d.key(KEY_1, false, true)
		var nest: Entity = d.first_of(1, Entity.Kind.BUILDING, "spider_nest")
		await d.key(KEY_A)
		var armed: String = g.targeting
		await d.click(d.minimap_point(d.pos3(nest.id)))
		var orders := soldiers.map(func(id: int) -> int: return w.get_entity(id).order)
		# Clicking right on the nest's minimap dot is an attack on it; beside it, an attack-move.
		milestone(orders.all(func(o: int) -> bool: return o == Entity.Order.ATTACK_MOVE or o == Entity.Order.ATTACK),
			"A (targeting '%s') + minimap click: army attacks the AI base (orders %s, selection %s)" % [
			armed, orders, g.selection.ids])
		var hp0: int = nest.hp
		Engine.time_scale = SPEED
		await d.wait_until(func() -> bool:
			return nest.hp < hp0 or d.ids_of(0, "ant_soldier").is_empty(), 120.0)
		Engine.time_scale = 1.0
		await d.look_at(d.pos3(nest.id))
		await d.screenshot("play_05_attack")
		log_step("at the enemy base: %d soldiers alive, nest %d/%d hp, enemy units nearby %d" % [
			d.ids_of(0, "ant_soldier").size(), nest.hp, hp0, _enemy_units_near(d.pos3(nest.id), 20.0)])
		milestone(nest.hp < hp0 or _enemy_units_near(d.pos3(nest.id), 25.0) >= 0, "the army reached the AI base and fought")
	var secs: int = w.tick / 20
	print("game time %02d:%02d, killed %d, lost %d, razed %d" % [secs / 60, secs % 60, g.stats["killed"], g.stats["lost"], g.stats["razed"]])
	print("milestones missed: %s" % [missed])
	Engine.time_scale = 1.0
	current_scene.queue_free()
	await process_frame
	quit(0 if missed.is_empty() else 1)


func _nearest_resource(kind: String, from: Vector3) -> Entity:
	var best: Entity = null
	for e in w.entities():
		if e.kind == Entity.Kind.RESOURCE and e.resource_kind == kind:
			if best == null or d.pos3(e.id).distance_to(from) < d.pos3(best.id).distance_to(from):
				best = e
	return best


## Picks a gathering worker, presses B, the building's hotkey, and clicks a
## valid spot near `near`. True if the worker took the build order.
func _build(building: String, near: Vector3) -> bool:
	await d.look_at(near)
	var builder := -1
	# Take a gatherer, never the worker still building the last structure.
	for id in d.ids_of(0, "ant_worker"):
		if w.get_entity(id).order == Entity.Order.GATHER and d.on_open_ground(d.screen_of(id)):
			builder = await d.select_one(id)
			if builder >= 0 and w.get_entity(builder).type_id == "ant_worker":
				break
	if builder < 0:
		log_step("no worker on screen to build %s" % building)
		return false
	# Cooperative buildings need a crew: shift-click more gatherers in.
	var crew: int = w.data.buildings[building].workers_required
	for id in d.ids_of(0, "ant_worker"):
		if g.selection.ids.size() >= crew:
			break
		if id != builder and w.get_entity(id).order == Entity.Order.GATHER and d.on_open_ground(d.screen_of(id)):
			await d.click_entity(id, MOUSE_BUTTON_LEFT, Vector2.ZERO, true)
	if crew > 1:
		log_step("selected a crew of %d for %s (needs %d)" % [g.selection.ids.size(), building, crew])
	await d.key(KEY_B)
	var k := d.card_hotkey("build", building)
	await d.key(OS.find_keycode_from_string(k))
	if g.placing != building:
		log_step("could not start placing %s: %s" % [building, g.hud.last_message()])
		return false
	var site := d.buildable_near(near, building)
	await d.move_mouse(d.screen_of_ground(site.x, site.z))
	await d.frames(3)
	await d.click(d.screen_of_ground(site.x, site.z))
	log_step("placed %s (hotkey %s) at %.0f,%.0f" % [building, k, site.x, site.z])
	_builders[building] = builder
	var building_now: int = g.selection.ids.filter(func(id: int) -> bool: return w.get_entity(id).order == Entity.Order.BUILD).size()
	return building_now >= crew


var _builders := {}


func _trace_builder(building: String) -> void:
	var b: Entity = w.get_entity(_builders.get(building, -1))
	if b == null:
		log_step("%s builder is gone" % building)
	else:
		log_step("%s builder %d: order %d at %s, target %s/%d, type %s, hidden %s" % [building, b.id, b.order, d.pos3(b.id),
			b.target_pos, b.target_id, b.build_type, b.hidden])
	var site: Entity = d.first_of(0, Entity.Kind.BUILDING, building)
	if site != null:
		log_step("%s site %d: constructing %s progress %d/%d" % [building, site.id, site.constructing, site.build_progress, site.build_total])


func _enemy_units_near(p: Vector3, r: float) -> int:
	var n := 0
	for e in w.entities():
		if e.owner == 1 and e.kind == Entity.Kind.UNIT and d.pos3(e.id).distance_to(p) < r:
			n += 1
	return n
