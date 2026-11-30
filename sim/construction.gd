## Cooperative construction: placing sites, build slots around the footprint,
## crew-dependent build rate, pausing, joining late, and cancelling. Owned by
## the World; split out like combat.gd so the rules sit in one place.
##
## A site has BuildingDef.workers_max build slots on its edge. Every worker
## ordered to build it claims a free slot, walks to it and then counts as
## active. Each tick the site adds build_rate_percent(active) work (100 =
## base rate) and grows HP with progress. Below workers_required it waits:
## no progress, but nothing is lost. Workers that leave, die or get another
## order free their slot at once.
##
## Several workers given the same BUILD (type + position): the first to
## arrive pays and lays the foundation, the others join that site. Extra
## workers beyond workers_max are turned away ("site is full").
extends RefCounted

const MoveStep = preload("move_step.gd")
const BuildSlots = preload("build_slots.gd")
const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const PlacementRules = preload("placement_rules.gd")

## Work a site gets per tick at 100% rate; build_total = ticks x this.
const WORK_PER_TICK := 100
## Slot directions in thousandths, ordered so a crew spreads out: front,
## back, sides, then diagonals.
const SLOT_DIRS: Array[Vector2i] = [
	Vector2i(0, 1000), Vector2i(0, -1000), Vector2i(1000, 0), Vector2i(-1000, 0),
	Vector2i(707, 707), Vector2i(-707, -707), Vector2i(707, -707), Vector2i(-707, 707),
]
## Gap between the footprint edge and a builder's body (fixed-point).
const SLOT_GAP := Fixed.SCALE / 10
## How close to its slot a worker must get to start building.
const ARRIVE_TOLERANCE := Fixed.SCALE / 4
## A worker that cannot reach its exact slot (crowded, blocked) still builds
## once its body is this close to the footprint edge.
const BLOCKED_REACH := Fixed.SCALE
## Ticks without progress (1.5 s, time to sidestep) before a builder short of its slot gives up and
## builds from where it stands.
const BLOCKED_STALL_TICKS := 30
## construction_progress events are sent this often while building.
const PROGRESS_EVENT_TICKS := Fixed.TICK_RATE

## Weak: the World owns this object (see combat.gd).
var world:
	get:
		return _world_ref.get_ref()
var _world_ref: WeakRef


func _init(owner_world) -> void:
	_world_ref = weakref(owner_world)


## Sets up a freshly spawned unfinished building.
func init_site(b: Entity, def: GameData.BuildingDef) -> void:
	b.build_progress = 0
	b.build_total = maxi(1, def.build_ticks) * WORK_PER_TICK
	b.build_slots.clear()
	b.build_slot_at.clear()
	for i in def.workers_max:
		b.build_slots.append(-1)
		b.build_slot_at.append(Vector2i.ZERO)
	b.build_active = 0
	b.build_rate = 0
	b.build_waiting = true


## Where the builder in `slot` stands: the spot claimed for it (on the
## footprint edge, nearest to where the worker came from).
static func slot_position(site: Entity, slot: int, worker_radius: int) -> Vector2i:
	if slot >= 0 and slot < site.build_slot_at.size() and site.build_slots[slot] >= 0 \
			and site.build_slot_at[slot] != Vector2i.ZERO:
		return site.build_slot_at[slot]
	return _dir_slot(site, slot, worker_radius)


## Fallback: the slot's fixed direction around the footprint.
static func _dir_slot(site: Entity, slot: int, worker_radius: int) -> Vector2i:
	var d := SLOT_DIRS[slot % SLOT_DIRS.size()]
	# Distance from the centre to the footprint edge along d: buildings are
	# rectangles, so diagonal slots sit further out than side ones.
	var edge := site.radius
	if site.half_extents != Vector2i.ZERO:
		var tx := site.half_extents.x * 1000 / absi(d.x) if d.x != 0 else 1 << 40
		var ty := site.half_extents.y * 1000 / absi(d.y) if d.y != 0 else 1 << 40
		edge = mini(tx, ty)
	var r := edge + worker_radius + SLOT_GAP
	return site.position + Vector2i(d.x * r / 1000, d.y * r / 1000)


# --- Workers ---

## One tick of a worker's BUILD order.
func update_worker(u: Entity) -> void:
	if u.target_id < 0:
		var pending := _pending_site(u)
		if pending == null:
			_walk_and_place(u)
			return
		u.target_id = pending.id
	var site: Entity = world.get_entity(u.target_id)
	if site == null or not site.constructing or site.owner != u.owner:
		world._clear_order(u)
		return
	if u.build_slot < 0 and not _claim(u, site):
		world._reject_unit(u, "no room to build: site is full")
		world._clear_order(u)
		return
	if u.build_joined:
		return
	var slot := slot_position(site, u.build_slot, u.radius)
	var before := u.position
	var tol := MoveStep.reach(u, ARRIVE_TOLERANCE)
	if Fixed.dist(u.position, slot) > tol:
		world._step_unit(u, slot, site.id)
	var at_slot := Fixed.dist(u.position, slot) <= tol
	# Blocked = really stuck next to the site (steering's stall counter), not
	# one still tick while turning or being bumped.
	var blocked := (u.position == before or u.stall_ticks > 0) and u.stall_ticks >= BLOCKED_STALL_TICKS \
			and Fixed.dist(u.position, site.position) <= site.radius + u.radius + BLOCKED_REACH
	if at_slot or blocked:
		u.build_joined = true
		# Builders face the site while they work.
		world._face(u, site.position)
		world._event("construction_worker_joined", {"id": site.id, "worker": u.id, "slot": u.build_slot})


## The unfinished site this worker's BUILD(type, position) refers to, if a
## crewmate already laid it.
func _pending_site(u: Entity) -> Entity:
	for e: Entity in world.entities():
		if e.alive and e.constructing and e.owner == u.owner and e.type_id == u.build_type \
				and e.position == u.target_pos:
			return e
	return null


## Walk to the spot, then re-check placement, pay and lay the foundation.
func _walk_and_place(u: Entity) -> void:
	var def: GameData.BuildingDef = world.data.buildings[u.build_type]
	var base: Entity = PlacementRules.upgrade_base(world, u.owner, def, u.target_pos)
	if base != null:
		# An in-place upgrade: walk up to the old building's wall, not into it.
		if world._surface_dist(base, u.position) > u.radius + Fixed.SCALE / 2:
			world._step_unit(u, base.position, base.id)
			if world._surface_dist(base, u.position) > u.radius + Fixed.SCALE / 2:
				return
	elif Fixed.dist(u.position, u.target_pos) > u.radius + def.radius:
		world._step_unit(u, u.target_pos, -1)
		if Fixed.dist(u.position, u.target_pos) > u.radius + def.radius:
			return
	var reason: String = world._build_order_error(u, u.build_type, u.target_pos)
	if reason.is_empty() and not world._can_afford(u.owner, def.cost):
		reason = "not enough resources"
	if not reason.is_empty():
		world._reject_unit(u, reason)
		world._clear_order(u)
		return
	world._pay(u.owner, def.cost)
	var site: Entity = PlacementRules.start_upgrade(world, u, def) \
			if base != null else world.spawn_building(u.build_type, u.owner, u.target_pos, true)
	u.target_id = site.id
	world._event("construction_started", {"id": site.id, "builder": u.id, "building": site.type_id,
		"player": u.owner, "workers_required": def.workers_required, "workers_max": def.workers_max})


func _claim(u: Entity, site: Entity) -> bool:
	var i := site.build_slots.find(-1)
	if i < 0:
		return false
	site.build_slots[i] = u.id
	if site.build_slot_at.size() == site.build_slots.size():
		site.build_slot_at[i] = BuildSlots.pick(site, u, i)
	u.build_slot = i
	u.build_joined = false
	return true


## Frees the worker's slot (order changed, site gone). Called from
## World._clear_order, so every way of leaving a BUILD order goes through it.
func release(u: Entity, reason: String) -> void:
	if u.build_slot < 0:
		return
	var site: Entity = world.get_entity(u.target_id)
	if site != null and u.build_slot < site.build_slots.size() and site.build_slots[u.build_slot] == u.id:
		site.build_slots[u.build_slot] = -1
		if u.build_slot < site.build_slot_at.size():
			site.build_slot_at[u.build_slot] = Vector2i.ZERO
		if u.build_joined:
			world._event("construction_worker_left", {"id": site.id, "worker": u.id, "reason": reason})
	u.build_slot = -1
	u.build_joined = false


# --- Sites ---

## One tick of an unfinished building: count the crew, progress, finish.
func update_site(b: Entity) -> void:
	var def: GameData.BuildingDef = world.data.buildings[b.type_id]
	var active := 0
	var bonus := 0
	for i in b.build_slots.size():
		var wid := b.build_slots[i]
		if wid < 0:
			continue
		var w: Entity = world.get_entity(wid)
		if w == null or w.order != Entity.Order.BUILD or w.target_id != b.id or w.build_slot != i:
			# Died (or was removed some other way) without going through release().
			b.build_slots[i] = -1
			world._event("construction_worker_left", {"id": b.id, "worker": wid,
				"reason": "died" if w == null else "reassigned"})
			continue
		if w.build_joined:
			active += 1
			bonus = maxi(bonus, world.abilities.work_bonus(w, "build"))
	b.build_active = active
	# An eco aura on the crew (stat "build") speeds the whole site by its best bonus.
	var rate := def.build_rate_percent(active) * (100 + bonus) / 100
	var waiting := rate == 0
	if waiting and not b.build_waiting:
		world._event("construction_paused", {"id": b.id, "active": active, "required": def.workers_required})
	elif not waiting and (b.build_waiting or rate != b.build_rate):
		world._event("construction_resumed", {"id": b.id, "active": active, "rate": rate})
	b.build_waiting = waiting
	b.build_rate = rate
	if waiting:
		return
	b.build_progress = mini(b.build_progress + rate, b.build_total)
	var max_hp := def.hp
	# A mound regrowing in place never drops below the HP it had.
	var start_hp := maxi(maxi(1, max_hp * world.BUILD_START_HP_PERCENT / 100), mini(b.upgrade_hp, max_hp))
	# Recomputed from progress rather than incremented, so rounding never drifts.
	b.hp = start_hp + (max_hp - start_hp) * b.build_progress / b.build_total
	if b.build_progress >= b.build_total:
		_finish(b)
	elif world.tick % PROGRESS_EVENT_TICKS == 0:
		world._event("construction_progress", {"id": b.id, "progress": b.build_progress,
			"total": b.build_total, "active": active, "rate": rate})


func _finish(b: Entity) -> void:
	b.constructing = false
	b.hp = world.data.buildings[b.type_id].hp
	b.build_waiting = false
	b.upgrade_hp = 0
	world._event("construction_finished", {"id": b.id, "building": b.type_id, "player": b.owner})
	# A main base upgrade opens its tier for research gates (base_tier_2).
	var bdef: GameData.BuildingDef = world.data.buildings[b.type_id]
	if bdef.base_tier >= 2:
		world.complete_research(b.owner, "base_tier_%d" % bdef.base_tier)
	if world._is_entrance(b):
		world._auto_link(b)
	_dismiss_crew(b)


## Sends every builder idle without worker_left events (the site is done or gone).
func _dismiss_crew(b: Entity) -> void:
	var crew := b.build_slots.duplicate()
	for i in b.build_slots.size():
		b.build_slots[i] = -1
	for wid: int in crew:
		var w: Entity = world.get_entity(wid)
		if w != null and w.order == Entity.Order.BUILD and w.target_id == b.id:
			w.build_slot = -1
			w.build_joined = false
			world._clear_order(w)
	b.build_active = 0


## CANCEL_BUILD: refund part of the cost, dismiss the crew, remove the site.
func cancel(player: int, b: Entity) -> String:
	if b == null or b.kind != Entity.Kind.BUILDING or b.owner != player or not b.constructing:
		return "not your unfinished building"
	var def: GameData.BuildingDef = world.data.buildings[b.type_id]
	var refund := {}
	for k: String in def.cost:
		refund[k] = int(def.cost[k]) * def.cancel_refund / 100
	world.add_resources(player, refund)
	_dismiss_crew(b)
	if b.upgrade_hp > 0:
		PlacementRules.revert_upgrade(world, b)
	else:
		b.alive = false
	world._event("construction_cancelled", {"id": b.id, "building": b.type_id, "player": player, "refund": refund})
	return ""
