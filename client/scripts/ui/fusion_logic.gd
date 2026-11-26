## Fusion buildings in the UI: what a mutation needs ("Needs: 1 Worker +
## 1 Warrior"), what the selection still lacks ("Needs 1 more Warrior"), and
## feeding a mixed selection into a fusion on right-click. Pure, headless.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const GameData = preload("res://sim/game_data.gd")
const Inputs = preload("res://sim/mutation_inputs.gd")


## [[id, type]] of the player's commandable units among `ids`, by id.
static func candidates(world: World, player: int, ids: Array[int]) -> Array:
	var out: Array = []
	var sorted_ids := ids.duplicate()
	sorted_ids.sort()
	for id in sorted_ids:
		var e := world.get_entity(id)
		if e != null and e.is_unit() and e.owner == player and not e.mutating and not e.fusion_held and not e.in_tunnel:
			out.append([e.id, e.type_id])
	return out


## "Needs 1 more Warrior" when the selection cannot fill `m` by itself ("" = it can).
static func missing_for(world: World, player: int, ids: Array[int], m: GameData.MutationDef) -> String:
	if not m.is_fusion():
		return ""
	var a := Inputs.assign(world.data, m, candidates(world, player, ids))
	return Inputs.missing_text(world.data, a["missing"])


## Right-click on `b`: for each fusion there (by id) the selection can fill,
## a command for exactly the units that fill it, as many groups as fit.
## {"commands": [Command], "used": [ids]}; the rest go to their own steps.
static func smart(world: World, player: int, ids: Array[int], b: Entity, shift := false) -> Dictionary:
	var cmds: Array[Command] = []
	var used: Array[int] = []
	for m in world.data.mutations_for_building(b.type_id):
		if not m.is_fusion() or not world.mutation_rules.requirement_error(player, m).is_empty():
			continue
		while true:
			var left: Array = candidates(world, player, ids).filter(func(c: Array) -> bool: return not used.has(int(c[0])))
			var a := Inputs.assign(world.data, m, left)
			if not a["ok"]:
				break
			var group: Array[int] = []
			group.assign(a["used"])
			used.append_array(group)
			cmds.append(Command.mutate(world.tick, player, group, b.id, m.id, shift))
	return {"commands": cmds, "used": used}


## "Needs: 1 Worker + 1 Warrior" for any mutation (a plain one needs its
## single source unit), shown on every mutation button.
static func needs_label(data: GameData, m: GameData.MutationDef) -> String:
	if m.is_fusion():
		return Inputs.needs_text(data, m)
	if data.units.has(m.from_unit):
		return "Needs: 1 %s" % data.units[m.from_unit].name
	return "Needs: 1 fighter"
