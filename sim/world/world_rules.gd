## World layer 4 (extends world_queries.gd): day and night, fog of war,
## removing the dead, targeting and combat rules, burrow.
extends "world_queries.gd"


## Shroud on/off (match setting). Setting it re-applies the fog settings.
var fog_enabled: bool:
	get:
		return vision.enabled
	set(v):
		configure_fog({"mode": "normal" if v else "off"})
## Everything visible (sandbox and vs-bot reveal). Stealth still needs detection.
var reveal_map: bool:
	get:
		return vision.reveal_map
	set(v):
		vision.reveal_map = v


# --- Day and night ---

## "day", "dusk", "night" or "dawn" ("day" when the clock is off).
func day_phase() -> String:
	return day_night.phase_name()


## 0..1 through the day/night cycle, 0 = sunrise (display only).
func day_progress() -> float:
	return day_night.progress()


## HUD clock / lighting snapshot: {enabled, frozen, phase, icon ("sun",
## "sunset", "moon", "sunrise"), is_night, progress, phase_progress,
## daylight 0..1, seconds_to_next_phase, next_phase}. Display only.
func day_night_indicator() -> Dictionary:
	return day_night.indicator()


## Sight radius (fixed-point) of `e` right now; shorter at night for day
## creatures. What fog of war and the client should use for vision.
func vision_range(e: Entity) -> int:
	return day_night.vision(e)


## Applies clock settings (seconds, as in data/rules) and re-derives every
## phase-dependent stat. For match setup and the editor.
func configure_day_night(settings: Dictionary) -> void:
	day_night.configure(settings)
	_on_phase_changed()


## Re-applies phase-dependent state after the clock changed phase or was
## reconfigured (match setup, map override, load). Units with ability state
## re-derive speed every tick (abilities.gd); the rest are set here, in one
## step per phase. Creeps fall asleep or wake by their sleeps_at; a creep
## that is fighting stays awake until the next phase.
func _on_phase_changed() -> void:
	for e in _entities:
		if not e.alive or not e.is_unit():
			continue
		var ud: GameData.UnitDef = data.units[e.type_id]
		if e.ability_state == null:
			e.speed = DayNight.scaled(ud.speed, day_night.stat_pct(e, "speed"))
		var sleep := day_night.should_sleep(e)
		if sleep and get_entity(e.attack_target) != null:
			sleep = false
		if sleep != e.sleeping:
			e.sleeping = sleep
			_event("creep_asleep" if sleep else "creep_awake", {"id": e.id})


## Something hit `t`: a sleeping creep wakes, and so does its camp (sleeping
## neutral units within CAMP_WAKE_RADIUS), in id order.
func _wake_on_hit(t: Entity) -> void:
	if not t.sleeping:
		return
	for e in _entities:
		if e.alive and e.sleeping and e.owner == t.owner \
				and Fixed.dist(e.position, t.position) <= CAMP_WAKE_RADIUS:
			e.sleeping = false
			_event("creep_awake", {"id": e.id, "woken_by": t.id})


# --- Fog of war (vision.gd, docs/FOG.md) ---

## Match fog settings: {"mode": "normal"|"explored"|"off", "allow_reveal",
## "shared_vision", "reveal_map"}. Match setup, sandbox and editor only;
## during a match the reveal changes through Command.set_fog.
func configure_fog(settings: Dictionary) -> void:
	var s := {"allow_reveal": vision.allow_reveal, "shared_vision": vision.shared_vision,
		"reveal_map": vision.reveal_map}
	s.merge(settings, true)
	vision.configure(s)


## Whether `player` sees the ground at fixed-point `pos`.
func is_visible(player: int, pos: Vector2i) -> bool:
	return vision.is_visible(player, pos)


## Vision.UNEXPLORED, EXPLORED or VISIBLE for a vision cell.
func visibility(player: int, cell: Vector2i) -> int:
	return vision.visibility(player, cell)


## Whether `player` sees entity `e` (and so may target it).
func can_see(player: int, e: Entity) -> bool:
	return vision.can_see(player, e)


## This tick's unit_spotted / unit_lost events.
func vision_events() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ev in events:
		if ev["type"] == "unit_spotted" or ev["type"] == "unit_lost":
			out.append(ev)
	return out


func _remove_dead() -> void:
	# Most ticks nobody died: a read-only scan instead of rebuilding the array.
	var any_dead := false
	for e in _entities:
		if not e.alive:
			any_dead = true
			break
	if not any_dead:
		return
	var kept: Array[Entity] = []
	for e in _entities:
		if e.alive:
			kept.append(e)
		else:
			_by_id.erase(e.id)
			defense.forget(e.id)
			if e.kind == Entity.Kind.BUILDING:
				_building_count[e.owner] = _building_count.get(e.owner, 0) - 1
			if e.kind != Entity.Kind.UNIT:
				if e.blocks_pathing:
					nav.block_shape(e.position, e.radius, e.half_extents, -1)
					nav.opened(e.position, e.radius, e.half_extents)
				_static_dirty = true
				_wake_all = true
			elif e.nav_blocked:
				nav.block_circle(e.position, e.radius, -1)
	_entities = kept


# --- Targeting rules (combat lands in M3 and calls these) ---

## Whether `attacker` may target `target` at all, ignoring range. Neutral
## creeps and players are hostile to each other; invulnerable buildings (map
## structures) are never targets. Air units
## can be hit only by attacks with "air" in attack.targets; ground (and
## buildings) only by "ground". Burrowed, mutating and tunnelling units can
## neither attack nor be attacked. Tunnel entrances are ordinary targets.
func can_attack(attacker: Entity, target: Entity) -> bool:
	if attacker == null or target == null or not attacker.alive or not target.alive:
		return false
	if attacker.hidden or attacker.burrowed or attacker.constructing:
		return false
	if sandbox and debug.is_passive(attacker.owner):
		return false
	# Units, and finished buildings with a weapon (towers, traps).
	var ad := data.attack_def(attacker.type_id)
	if ad == null:
		return false
	# Same owner never fights; neutral (-1) creeps fight players and players
	# fight creeps, like WC3 creep camps. Resources are never targets.
	return combat.can_damage(attacker.owner, ad, target) or force_attack.allows(attacker, target) \
		and combat.can_damage(attacker.owner, ad, target, true)


# --- Combat ---

## Rules live in combat.gd; these keep the unit-update call sites short.
func _engage(u: Entity) -> bool:
	# Exact shortcut: with no current target and no hostile owner within
	# reach, combat.engage can only return false without side effects. Idle
	# armies call this every tick, so skip the call chain.
	# Current sight, not base sight: at night some bugs see farther (day_night.gd).
	if u.attack_target < 0 and not _enemy_near(u, vision_range(u)):
		return false
	return combat.engage(u)


## Hold position: fight only targets already within attack range, never step
## toward one (WC3/SC2 hold). Stays on hold until given another order.
func _hold(u: Entity) -> void:
	if u.hidden or u.burrowed:
		return
	var ud: GameData.UnitDef = data.units[u.type_id]
	if ud.attack_damage <= 0:
		return
	var t := get_entity(u.attack_target)
	if t == null or not can_attack(u, t) or not _in_attack_range(u, ud, t):
		t = null
		var best_d := 0
		for e in _entities:
			if can_attack(u, e) and _in_attack_range(u, ud, e):
				var d := Fixed.dist(u.position, e.position)
				if t == null or d < best_d:
					t = e
					best_d = d
		u.attack_target = t.id if t != null else -1
	if t != null:
		_fight(u, t)


func _in_attack_range(u: Entity, ud: GameData.UnitDef, t: Entity) -> bool:
	return Fixed.dist(u.position, t.position) <= ud.attack_range + u.radius + t.radius


func _fight(u: Entity, t: Entity) -> void:
	combat.fight(u, t)


## Armor reduces damage by a diminishing percentage (6% per point, as in WC3)
## in integer math; every hit does at least 1.
static func damage_against(damage: int, armor: int) -> int:
	return maxi(1, damage * 100 / (100 + 6 * maxi(armor, 0)))


func _armor(e: Entity) -> int:
	if e.kind == Entity.Kind.BUILDING:
		return data.buildings[e.type_id].armor
	return abilities.armor(e, data.units[e.type_id].armor)


## Current max HP (heroes grow per level; the client's bars use this).
func max_hp(e: Entity) -> int:
	return handicapped(e.owner, abilities.max_hp(e))


## `hp` scaled by `owner`'s lobby handicap (integer, at least 1).
func handicapped(owner: int, hp: int) -> int:
	if owner < 0 or owner >= handicap.size() or handicap[owner] >= 100:
		return hp
	return maxi(1, hp * handicap[owner] / 100)


func _kill(t: Entity, killer_id: int) -> void:
	if sandbox and debug.spare(t):
		return
	t.alive = false
	t.hp = 0
	# Friendly kills (force attack) give no credit: no XP, bounty, loot or combo.
	var credited := force_attack.credit(killer_id, t)
	var friendly := credited != killer_id
	killer_id = credited
	if t.kind == Entity.Kind.BUILDING and _is_entrance(t):
		var partner := get_entity(t.linked_to)
		if partner != null:
			partner.linked_to = -1
			partner.tunnel_id = -1
	_event("died", {"id": t.id, "type_id": t.type_id, "kind": t.kind, "owner": t.owner,
		"killer": killer_id, "pos": t.position, "friendly_fire": friendly})


## The rules' win condition (win_conditions.gd).
func _check_victory() -> void:
	victory.check()


func _ever_had_building(p: int) -> bool:
	return _had_building.has(p)


# --- Burrow ---

func _apply_burrow(cmd: Command) -> void:
	var down := cmd.target_id == 1
	for u in _commandable_units(cmd):
		if u.air or not unit_has_tag(u, GameData.TAG_BURROW):
			_reject(cmd, "this unit cannot burrow")
			continue
		if u.burrowed == down:
			continue
		u.queue.clear()
		_clear_order(u)
		u.burrowed = down
		_event("burrowed" if down else "unburrowed", {"id": u.id})
