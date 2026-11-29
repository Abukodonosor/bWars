## Ability effect actions: buffs and aura refresh, damage, summons, eggs,
## dash, knockback and burrow (sim/abilities.gd).
extends RefCounted

const Abilities = preload("res://sim/abilities.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const AbilityState = preload("res://sim/ability_state.gd")

var ax: Abilities


func _init(owner_: Abilities) -> void:
	ax = owner_


func _buff_key(ability_id: String, index: int) -> String:
	var ks: Variant = ax._keys.get(ability_id)
	if ks == null:
		ks = []
		ax._keys[ability_id] = ks
	while (ks as Array).size() <= index:
		ks.append("%s#%d" % [ability_id, (ks as Array).size()])
	return ks[index]


## Aura refresh, every tick for every unit in range: the same result as
## _add_buff replacing the old buff with a fresh one (non-stacking, level
## not lower), but updating the existing buff in place without allocating.
## Returns false when there is no such buff (first application).
func _refresh_aura(s: AbilityState, key: String, caster: Entity, f: GameData.EffectDef, lvl: int, ticks: int) -> bool:
	for old in s.buffs:
		if old.key != key:
			continue
		if lvl < old.level:
			return false
		old.type = f.type
		old.stat = f.stat
		old.mul_delta = f.at(f.mul_pct, f.mul_per_level_pct, lvl) - 100
		old.add_milli = f.at(f.add_milli, f.add_per_level_milli, lvl)
		old.dot_milli = f.at(f.dps_milli_per_tick, f.dps_per_level_milli_per_tick, lvl)
		old.ticks_left = ticks
		old.source_id = caster.id
		old.level = lvl
		return true
	return false


func _add_buff(t: Entity, b: Abilities.Buff, f: GameData.EffectDef) -> void:
	var s := ax._state(t)
	var same: Array[Abilities.Buff] = []
	for old in s.buffs:
		if old.key == b.key:
			same.append(old)
	if not f.stacks and not same.is_empty():
		var old: Abilities.Buff = same[0]
		if b.level >= old.level:
			s.buffs[s.buffs.find(old)] = b
		elif old.ticks_left >= 0:
			old.ticks_left = maxi(old.ticks_left, b.ticks_left)
		return
	if f.stacks and same.size() >= f.max_stacks:
		s.buffs.erase(same[0])
	s.buffs.append(b)
	# Aura buffs refresh every tick; only real applications are news.
	if not ax.def(b.ability_id).is_aura():
		ax.world._event("buff_applied", {"id": t.id, "ability": b.ability_id, "type": b.type, "stat": b.stat,
			"ticks": b.ticks_left})


## Spell damage: ignores armor (WC3 magic damage), credits `source` with the kill.
func deal_damage(source: Entity, t: Entity, amount: int, ability_id: String) -> void:
	if amount <= 0 or not t.alive:
		return
	amount = amount * ax.ignition.taken_pct(t) / 100
	t.hp -= amount
	ax.world._event("ability_damage", {"id": t.id, "amount": amount, "ability": ability_id,
		"source": source.id if source != null else -1})
	ax.world._wake_on_hit(t)
	ax.world.defense.on_hit(t, source.id if source != null else -1)
	if t.hp <= 0:
		ax.world._kill(t, source.id if source != null else -1)


func _summon(caster: Entity, f: GameData.EffectDef, lvl: int, at: Vector2i) -> void:
	var n := f.at(f.count, f.count_per_level, lvl)
	for k in n:
		# Nearest free spot around the ring position: summons never stack.
		var e: Entity = ax.world.spawn_unit(f.unit, caster.owner, ax.world.free_spot_for(f.unit, at + _ring_offset(k, n)))
		if f.life_ticks > 0:
			ax._state(e).life_left = f.life_ticks
		ax.world._event("summoned", {"id": e.id, "unit": f.unit, "source": caster.id})


func _lay_eggs(caster: Entity, a: GameData.AbilityDef, f: GameData.EffectDef, lvl: int, at: Vector2i) -> void:
	var n := f.at(f.count, f.count_per_level, lvl)
	for k in n:
		var pos := at + _ring_offset(k + ax.eggs.size(), maxi(n, 4))
		ax.eggs.append({"owner": caster.owner, "pos": pos, "unit": f.unit, "ticks": maxi(1, f.delay_ticks),
			"total": maxi(1, f.delay_ticks), "life": f.life_ticks, "ability": a.id})
		ax.world._event("egg_laid", {"player": caster.owner, "pos": pos, "unit": f.unit, "ticks": f.delay_ticks})


## Deterministic spread: point k of n on a small ring (integer math via a
## fixed 8-direction table so no trig enters the sim).
static func _ring_offset(k: int, n: int) -> Vector2i:
	if n <= 1 and k == 0:
		return Vector2i.ZERO
	const DIRS: Array[Vector2i] = [Vector2i(1000, 0), Vector2i(707, 707), Vector2i(0, 1000), Vector2i(-707, 707),
		Vector2i(-1000, 0), Vector2i(-707, -707), Vector2i(0, -1000), Vector2i(707, -707)]
	var ring := 1 + k / 8
	var d: Vector2i = DIRS[k % 8]
	return d * Abilities.SPAWN_SPACING * ring / 1000


func _dash(u: Entity, target: Entity) -> void:
	var d := Fixed.dist(u.position, target.position)
	var gap := u.radius + target.radius
	if d <= gap:
		return
	var to := target.position + (u.position - target.position) * gap / d
	# Fliers skip terrain, so only the map edge stops them.
	u.position = ax.world.clamp_to_map(to) if u.air else ax.world._terrain_step(u.position, to)
	ax.world._event("dashed", {"id": u.id, "to": u.position})


func _knockback(t: Entity, from: Vector2i, distance: int) -> void:
	var dir := t.position - from
	var d := Fixed.dist(t.position, from)
	if d == 0 or distance == 0:
		return
	# A pull (negative distance) stops at the source instead of passing it.
	distance = maxi(distance, -d)
	var to := t.position + dir * distance / d
	t.position = ax.world.clamp_to_map(to) if t.air else ax.world._terrain_step(t.position, to)
	ax.world._event("knocked_back", {"id": t.id, "to": t.position})


func _burrow(u: Entity, down: bool) -> void:
	if u.burrowed == down or u.air:
		return
	u.queue.clear()
	ax.world._clear_order(u)
	u.burrowed = down
	ax.world._event("burrowed" if down else "unburrowed", {"id": u.id})
