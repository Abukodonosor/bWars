## Large-fight scenarios for the stress tool and the golden hashes.
## Shipped data (not fixtures), so they exercise what players actually get.
extends RefCounted

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Command = preload("res://sim/command.gd")
const DataLoader = preload("res://sim/data_loader.gd")

const ROSTERS := [
	["ant_soldier", "ant_spitter", "ant_major", "ant_nurse", "ant_soldier", "red_fire_spitter",
		"ant_rhino_beetle", "ant_jelly_carrier", "ant_spitter", "ant_worker", "yellow_runner", "ant_soldier"],
	["spider_trapdoor", "spider_weaver", "spider_widow", "spider_silk_healer", "spider_spiderling",
		"spider_giant_tarantula", "spider_cocoon_tender", "spider_weaver", "spider_trapdoor",
		"spider_hatchling", "spider_widow", "spider_trapdoor"],
]
const HEROES := ["hero_queen_ant", "hero_matriarch_spider"]

static var _data = null


## Shipped data, loaded once per process (scenarios are built many times).
static func shipped_data():
	if _data == null:
		_data = DataLoader.load_dir(DataLoader.default_data_dir())
	return _data


## Everything at once: per side a hero and the whole roster (melee, ranged
## with projectiles, splash, healers with autocast heals, workers) in blocks
## of 14 wide, attack-moving into each other on open ground. `count` is the
## total of both sides.
static func full(count: int, seed_value: int = 1) -> World:
	var w := World.new(shipped_data(), seed_value, 2)
	H.rich(w, 0)
	H.rich(w, 1)
	var per_side := count / 2
	for p in 2:
		var ids: Array[int] = []
		var x0 := 20.0 if p == 0 else 80.0
		var dir := 1.0 if p == 0 else -1.0
		var y0 := 50.0 - 7 * 1.6
		ids.append(w.spawn_unit(HEROES[p], p, H.at(x0 - 3 * dir, 50)).id)
		for i in per_side - 1:
			var pos := Vector2(x0 - (i / 14 % 4) * 1.6 * dir - (i / 56) * 7.0 * dir, y0 + (i % 14) * 1.6 + (i / 56 % 2) * 0.8)
			ids.append(w.spawn_unit(ROSTERS[p][i % ROSTERS[p].size()], p, H.at(pos.x, pos.y)).id)
		w.issue(Command.attack_move(0, p, ids, H.at(80.0 if p == 0 else 20.0, 50)))
	return w
