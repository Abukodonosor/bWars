## Attack animation coverage, headless: every data unit with an attack (or
## a heal gesture) must end up with a registered animation after the
## attack_defaults fallback, on a built model node that can play it.
## Lists units without an own animation (shared or fallback). Exits 1 on gaps.
##   godot --headless --path client -s res://scripts/models/tests/check_attack_anims.gd
extends SceneTree

const DataLoader := preload("res://sim/data_loader.gd")
const Library := preload("res://scripts/models/model_library.gd")
const Registry := preload("res://scripts/models/model_registry.gd")
const Defaults := preload("res://scripts/models/attack_defaults.gd")
const Anims := preload("res://scripts/models/attack_anims.gd")


func _initialize() -> void:
	var data = DataLoader.load_dir(DataLoader.default_data_dir())
	Defaults.use_data(data)
	var ids: Array = data.units.keys()
	ids.sort()
	var users := {}
	var rows := []
	var bad: Array[String] = []
	for id: String in ids:
		var u = data.units[id]
		if u.has_tag("ground_effect") or u.has_tag("hazard"):
			continue   # drawn by the VFX layer, no body to animate
		if u.attack_damage <= 0 and not u.has_tag("healer"):
			continue
		var res := Defaults.resolve(id, Registry.unit_spec(id))
		var anim: String = res.anim
		var node := Library.create(id, Color.RED)
		var player := _player(node)
		if anim == "" or not Anims.has(anim):
			bad.append("%s: no animation" % id)
		elif player == null:
			bad.append("%s: model has no node that plays attacks" % id)
		elif str(player.get("anim") if "anim" in player else player.get("attack_anim")) != anim:
			bad.append("%s: model plays %s, expected %s" % [id, player.get("attack_anim"), anim])
		if node != null:
			node.free()
		users[anim] = users.get(anim, 0) + 1
		rows.append([id, anim, res.fallback])
	var own := 0
	var shared := []
	var fell := []
	for row: Array in rows:
		if row[2]:
			fell.append("%s -> %s" % [row[0], row[1]])
		elif users[row[1]] > 1:
			shared.append("%s (%s)" % [row[0], row[1]])
		else:
			own += 1
	print("attackers: %d  own: %d  shared hand-made: %d  generic fallback: %d" % [rows.size(), own, shared.size(), fell.size()])
	print("fallback: ", ", ".join(fell))
	print("shared: ", ", ".join(shared))
	for b in bad:
		printerr("  FAIL ", b)
	print("attack anim check: %s" % ("FAILED (%d)" % bad.size() if not bad.is_empty() else "ok"))
	quit(1 if not bad.is_empty() else 0)


static func _player(n: Node) -> Node:
	if n == null:
		return null
	if n.has_method("set_windup") and n.has_method("strike"):
		return n
	for c in n.get_children():
		var r := _player(c)
		if r != null:
			return r
	return null
