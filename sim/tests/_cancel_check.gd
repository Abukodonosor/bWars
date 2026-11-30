## One-off check for cancellation (sim/cancellation.gd): wasp sites (60 %
## refund, 30 % worker loss) cancelled past 30 % lose builders by the World
## rng; two identical runs must lose the same workers and hash the same.
##   godot --headless --path client -s res://sim/tests/_cancel_check.gd
extends SceneTree

const DataLoader = preload("res://sim/data_loader.gd")
const World = preload("res://sim/world.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")


func _run(data) -> Dictionary:
	var w := World.new(data, 11, 2)
	w.add_resources(0, {"food": 5000, "minerals": 5000})
	var lost: Array = []
	var refunds: Array = []
	for s in 6:
		var site := w.spawn_building("wasp_pulp_vat" if data.buildings.has("wasp_pulp_vat") else "wasp_paper_nest",
			0, Vector2i(s * 14000, 0), true)
		site.build_progress = site.build_total / 2
		for i in 4:
			var u := w.spawn_unit("wasp_worker", 0, Vector2i(s * 14000 - 3000 + i * 2000, 6000))
			w.issue(Command.join_build(w.tick, 0, [u.id] as Array[int], site.id))
		w.run(Fixed.TICK_RATE * 8)
		w.issue(Command.cancel_build(w.tick, 0, site.id))
		w.step()
		for ev: Dictionary in w.events:
			if ev["type"] == "construction_cancelled":
				lost.append(ev["workers_lost"])
				refunds.append(ev["refund"])
	return {"hash": w.state_hash(), "lost": lost, "refunds": refunds}


func _init() -> void:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	var a := _run(data)
	var b := _run(data)
	print("lost=%s refunds=%s" % [a["lost"], a["refunds"][0]])
	print("deterministic=%s same_losses=%s" % [a["hash"] == b["hash"], a["lost"] == b["lost"]])
	quit(0 if a["hash"] == b["hash"] and a["lost"] == b["lost"] else 1)
