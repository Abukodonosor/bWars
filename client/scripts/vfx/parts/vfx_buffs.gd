## Buff, debuff, aura and heal effects for vfx_manager.gd.
extends RefCounted

const VfxManager = preload("res://scripts/vfx/vfx_manager.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")

var vm: VfxManager


func _init(owner_: VfxManager) -> void:
	vm = owner_


## The buff kinds one buff_applied / buff_expired event stands for.
## world._event() merges fields without overwriting, so the sim's "type"
## field (the buff kind) is shadowed by the event type. Read "buff_type" when
## the sim provides it; otherwise infer from the ability: a stat means
## stat_mod, no stat means the ability's other kinds (keys dedupe repeats).
func _buff_kinds(ev: Dictionary, a: GameData.AbilityDef) -> Array[String]:
	var out: Array[String] = []
	var given := str(ev.get("buff_type", ""))
	if given.is_empty() and str(ev["type"]) in VfxManager.BUFF_KINDS:
		given = str(ev["type"])
	if not given.is_empty():
		out.append(given)
		return out
	if not str(ev.get("stat", "")).is_empty():
		out.append("stat_mod")
		return out
	if a != null:
		for f in a.effects:
			if f.type != "stat_mod" and f.type in VfxManager.BUFF_KINDS and not out.has(f.type):
				out.append(f.type)
	return out


func _on_buff(ev: Dictionary) -> void:
	var a := vm.vfx_helpers._def(ev["ability"])
	for kind in _buff_kinds(ev, a):
		_show_buff(ev, a, kind)


func _show_buff(ev: Dictionary, a: GameData.AbilityDef, type: String) -> void:
	var stat: String = ev.get("stat", "")
	var ticks: int = ev.get("ticks", 0)
	var dur := ticks * VfxManager.TICK_SECONDS if ticks > 0 else VfxManager.UNTIMED_BUFF_SECONDS
	var event_key := ""
	var c := vm.table.ability_color(a) if a != null else vm.table.color("arcane")
	var debuff := type == "dot"
	match type:
		"stun":
			event_key = "buff_stun"
		"root":
			event_key = "buff_root"
		"dot":
			event_key = "buff_motes"
		"stat_mod":
			debuff = _is_debuff(a, stat)
			if debuff and stat == "speed":
				event_key = "buff_slow"
			else:
				event_key = "buff_motes"
				if not debuff:
					c = vm.table.stat_color(stat)
		_:
			return
	var ent := vm.table.event_entry(event_key)
	if ent.has("color") and event_key != "buff_motes":
		c = vm.table.color(str(ent["color"]))
	var key := "buff|%d|%s|%s|%s" % [ev["id"], ev["ability"], type, stat]
	var running := vm.keyed(key)
	if running != null:
		running.lifetime = maxf(running.age, 0.0) + dur
		return
	var ctx := {"anchor": ev["id"], "duration": dur, "color": c, "key": key, "debuff": debuff,
		"radius": vm.vfx_helpers._body_radius(ev["id"])}
	if event_key != "buff_motes":
		ctx["offset"] = vm.vfx_helpers._icon_offset(ev["id"])
	vm.play(str(ent.get("effect", "")), ctx)


## Ends the visuals of an expired buff. Without a known kind (see
## _buff_kinds) every visual of that ability on that unit ends.
func _end_buff(ev: Dictionary) -> void:
	var kind := str(ev.get("buff_type", ""))
	if kind.is_empty() and str(ev["type"]) in VfxManager.BUFF_KINDS:
		kind = str(ev["type"])
	var prefix := "buff|%d|%s|" % [ev["id"], ev["ability"]]
	if not kind.is_empty():
		prefix += kind + "|"
	for k: String in vm._keyed.keys():
		if k.begins_with(prefix):
			var n := vm.keyed(k)
			if n != null:
				n.release()


func _is_debuff(a: GameData.AbilityDef, stat: String) -> bool:
	if a == null:
		return false
	for f in a.effects:
		if f.type == "stat_mod" and f.stat == stat:
			return f.mul_pct < 100 or f.add_milli < 0 or f.affects == "enemy"
	return false


func _on_healed(ev: Dictionary) -> void:
	if int(ev["amount"]) <= 0:
		return
	var id: int = ev["id"]
	if vm._clock - float(vm._last_sparkle.get(id, -10.0)) < VfxManager.HEAL_SPARKLE_GAP:
		return
	vm._last_sparkle[id] = vm._clock
	var c := vm.table.color(str(vm.table.event_entry("healed").get("color", "heal")))
	var a := vm.vfx_helpers._def(str(ev.get("ability", "")))
	if a != null and vm.table.has_ability(a.id):
		c = vm.table.ability_color(a)
	vm.play(str(vm.table.event_entry("healed").get("effect", "")), {"anchor": id, "color": c,
		"radius": vm.vfx_helpers._body_radius(id)})


func _heal_color(ev: Dictionary) -> Color:
	var a := vm.vfx_helpers._def(str(ev.get("ability", "")))
	return vm.table.ability_color(a) if a != null else vm.table.color("heal")


## Keeps one aura circle per (hero, learned aura); drops the rest.
func _scan_auras() -> void:
	if vm.world == null:
		return
	vm._aura_seen.clear()
	for e in vm.world.entities():
		if not e.alive or not e.is_unit() or e.ability_state == null or e.hidden:
			continue
		for aid in vm.world.abilities.abilities_of(e):
			var a := vm.vfx_helpers._def(aid)
			if a == null or not a.is_aura() or vm.world.abilities.level_of(e, aid) <= 0:
				continue
			var key := "aura|%d|%s" % [e.id, aid]
			vm._aura_seen[key] = true
			if vm.keyed(key) == null:
				var r := Fixed.to_float(a.radius)
				vm.vfx_abilities._play_slot(a, "aura", {"anchor": e.id, "duration": INF, "key": key,
					"radius": r if r > 0.0 else Fixed.to_float(e.radius) * 1.8, "color": vm.table.ability_color(a)})
	for k: String in vm._keyed.keys():
		if k.begins_with("aura|") and not vm._aura_seen.has(k):
			var n := vm.keyed(k)
			if n != null:
				n.release()
