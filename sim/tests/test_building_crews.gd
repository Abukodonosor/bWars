## Shipped building crews. Crew sizes are race identity since the per-race
## building rules (ants build with big fast crews, spiders and centipedes with
## small ones), so only the shape is checked here, not fixed numbers per role.
extends "test_case.gd"

const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")


func test_shipped_crews_follow_building_roles() -> void:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	check(data.is_valid(), "loads: %s" % [data.errors])
	var base_crew := {}
	for b: GameData.BuildingDef in data.buildings.values():
		if b.role == "base" and b.build_ticks > 0:
			base_crew[b.faction] = maxi(base_crew.get(b.faction, 0), b.workers_required)
	for b: GameData.BuildingDef in data.buildings.values():
		check(GameData.BUILDING_ROLES.has(b.role), "%s has a role" % b.id)
		if b.build_ticks <= 0:
			continue
		check(b.workers_max >= b.workers_required, "%s max >= required" % b.id)
		check(b.workers_required >= 1 and b.workers_max <= DataLoader.MAX_BUILD_WORKERS, "%s crew in range" % b.id)
		if b.role == "economy":
			check(b.workers_max >= 2, "%s feeder takes a helper" % b.id)
		if base_crew.has(b.faction):
			check(b.workers_required <= base_crew[b.faction], "%s needs no more than its race's town hall" % b.id)
