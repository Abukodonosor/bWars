## The demo tour's actions (sim/demo_tour.gd runs one per "do" entry): each
## turns into ordinary Commands on the sandbox World, or a client-only UI cue.
## docs/DEMO.md lists them. Kept apart so demo_tour.gd stays short.
extends RefCounted

const Fixed = preload("fixed.gd")
const Entity = preload("entity.gd")
const Command = preload("command.gd")
const SandboxOps = preload("sandbox_ops.gd")
const DemoCombo = preload("demo_combo.gd")

const DEFAULT_PLAYER := 0


static func run(tour, index: int, a: Dictionary) -> void:
	var world = tour.world
	var notes: Array[String] = tour.notes
	var t: int = world.tick
	var p := int(a.get("player", DEFAULT_PLAYER))
	var who: Array[int] = tour.alive(str(a.get("units", "")))
	if a.has("units") and who.is_empty() and not a.has("spawn"):
		notes.append("step %d: group '%s' is empty, %s skipped" % [index, a["units"], a.keys()])
		return
	if a.has("spawn"):
		var owner := int(a.get("owner", p))
		tour.pending_spawns.append(["%s|%d" % [a["spawn"], owner], str(a.get("as", ""))])
		world.issue(Command.debug_spawn(t, p, str(a["spawn"]), owner, fp(a["at"]), int(a.get("count", 1))))
	elif a.has("build"):
		var pos := fp(a["at"])
		tour.pending_sites.append([str(a["build"]), pos, str(a.get("as", ""))])
		world.issue(Command.build_group(t, p, who, str(a["build"]), pos))
	elif a.has("gather"):
		var node: Variant = nearest(world, who, func(e) -> bool:
			return e.kind == Entity.Kind.RESOURCE and e.resource_kind == str(a["gather"]))
		if node != null:
			world.issue(Command.gather(t, p, who, node.id))
	elif a.has("mutate"):
		var m = world.data.mutations[a["mutate"]]
		var b: Variant = nearest(world, who, func(e) -> bool:
			return e.kind == Entity.Kind.BUILDING and e.owner == p and e.type_id == m.building and not e.constructing)
		if b == null:
			notes.append("step %d: no finished %s for the mutation" % [index, m.building])
			return
		for id in who:
			world.issue(Command.mutate(t, p, id, b.id, m.id))
	elif a.has("attack_move"):
		# A point, or a group label (its first unit's position).
		var goal: Variant = a["attack_move"]
		if goal is String:
			var tg: Array[int] = tour.alive(goal)
			if tg.is_empty():
				return
			world.issue(Command.attack_move(t, p, who, world.get_entity(tg[0]).position))
		else:
			world.issue(Command.attack_move(t, p, who, fp(goal)))
	elif a.has("move"):
		world.issue(Command.move(t, p, who, fp(a["move"])))
	elif a.has("attack"):
		var target: Array[int] = tour.alive(str(a["attack"]))
		if not target.is_empty():
			world.issue(Command.attack(t, p, who, target[0]))
	elif a.has("cast"):
		# Units that already cast it on their own (autocast) are left alone.
		who = who.filter(func(id: int) -> bool:
			return world.abilities.cooldown_left(world.get_entity(id), str(a["cast"])) <= 0)
		if who.is_empty():
			return
		var target := -1
		var pos := Vector2i.ZERO
		if a.has("target"):
			var tg: Array[int] = tour.alive(str(a["target"]))
			if tg.is_empty():
				notes.append("step %d: no target left for %s" % [index, a["cast"]])
				return
			pos = world.get_entity(tg[0]).position
			# Point abilities aim at the group; unit abilities lock on.
			if world.data.abilities[a["cast"]].target == "unit":
				target = tg[0]
		elif a.has("at"):
			pos = fp(a["at"])
		world.issue(Command.cast(t, p, who, str(a["cast"]), target, pos))
	elif a.has("learn"):
		for id in who:
			world.issue(Command.learn(t, p, id, str(a["learn"])))
	elif a.has("hero_level"):
		for id in who:
			world.issue(Command.debug_hero_level(t, p, id, int(a["hero_level"])))
	elif a.has("set_hp"):
		world.issue(Command.debug_set_hp(t, p, who, int(a["set_hp"])))
	elif a.has("god"):
		world.issue(Command.debug_god(t, p, who, bool(a["god"])))
	elif a.has("cheat"):
		var on := bool(a.get("on", true))
		match str(a["cheat"]):
			"instant_build":
				world.issue(Command.debug_instant_build(t, p, on))
			"instant_mutation":
				world.issue(Command.debug_instant_mutation(t, p, on))
			"unlimited":
				world.issue(Command.debug_unlimited(t, p, int(a.get("target", p)), on))
			"passive":
				world.issue(Command.debug_passive(t, p, int(a.get("target", 1)), on))
			"resources":
				world.issue(Command.debug_resources(t, p, int(a.get("target", p)), int(a.get("amount", 1000))))
			"heal_all":
				world.issue(Command.debug_heal_all(t, p))
			_:
				notes.append("step %d: unknown cheat '%s'" % [index, a["cheat"]])
	elif a.has("fog"):
		# "reveal" or "normal"; only where the match allows reveal (the tour does).
		if world.vision.allow_reveal:
			world.issue(Command.set_fog(t, p, str(a["fog"])))
		else:
			notes.append("step %d: fog reveal not allowed here" % index)
	elif a.has("ignite") or a.has("ignite_at"):
		# Sandbox ignite: the named zone group, or every flammable zone near a group.
		var ids: Array[int] = tour.alive(str(a.get("ignite", "")))
		var near: Array[int] = tour.alive(str(a.get("ignite_at", "")))
		var pos: Vector2i = world.get_entity(near[0]).position if not near.is_empty() else Vector2i.ZERO
		world.issue(SandboxOps.ignite(t, p, ids, pos))
	elif a.has("combo"):
		tour.insert_steps(DemoCombo.expand(str(a["combo"]), float(t) / Fixed.TICK_RATE, a.get("at", [0, 0]),
			str(a.get("enemy", "")), str(a.get("as", a["combo"])), world.data))
	elif a.has("evo_xp"):
		world.issue(SandboxOps.evo_xp(t, p, who, int(a["evo_xp"])))
	elif a.has("ui"):
		tour.ui_cues.append({"ui": str(a["ui"]), "ids": who})
	elif a.has("stop"):
		world.issue(Command.stop(t, p, who))
	else:
		notes.append("step %d: unknown action %s" % [index, a.keys()])


## Nearest entity matching `pred` to the group's first unit (id order).
static func nearest(world, who: Array[int], pred: Callable):
	if who.is_empty():
		return null
	var from: Vector2i = world.get_entity(who[0]).position
	var best = null
	var best_d := -1
	for e in world.entities():
		if e.alive and pred.call(e):
			var d: int = Fixed.dist(from, e.position)
			if best == null or d < best_d:
				best = e
				best_d = d
	return best


static func fp(xy: Array) -> Vector2i:
	return Vector2i(Fixed.from_float(float(xy[0])), Fixed.from_float(float(xy[1])))
