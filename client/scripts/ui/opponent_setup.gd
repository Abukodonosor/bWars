## Match setup for the enemy bot (docs/BOT.md): difficulty (the mode's own by
## default), personality and Random choices. The start menu builds the
## pickers with add_pickers() and adds args(); game.gd resolves "random"
## with resolve_random() from the match seed, so a replay gets the same pick.
extends RefCounted

const AiData = preload("res://sim/ai/ai_data.gd")
const Rng = preload("res://sim/rng.gd")
const RANDOM := "random"

var difficulty_pick: OptionButton
var personality_pick: OptionButton
## Ids per picker row ("" = mode default, RANDOM = pick at match start).
var difficulty_ids: Array[String] = []
var personality_ids: Array[String] = []


## Adds "AI difficulty" and "AI personality" rows via `row` (label -> OptionButton).
func add_pickers(row: Callable) -> void:
	var ai_data = AiData.load_dir()
	difficulty_pick = row.call("AI difficulty")
	difficulty_ids = [""] as Array[String]
	difficulty_pick.add_item("Mode default")
	for id in ai_data.difficulty_ids():
		_add(difficulty_pick, difficulty_ids, id, ai_data.difficulty(id))
	difficulty_pick.select(0)
	personality_pick = row.call("AI personality")
	for id in ai_data.personality_ids():
		_add(personality_pick, personality_ids, id, ai_data.personality(id))
	personality_ids.append(RANDOM)
	personality_pick.add_item("Random")
	personality_pick.select(maxi(0, personality_ids.find(AiData.DEFAULT_PERSONALITY)))


static func _add(pick: OptionButton, ids: Array[String], id: String, d: Dictionary) -> void:
	ids.append(id)
	pick.add_item(str(d.get("name", id)))
	pick.set_item_tooltip(pick.item_count - 1, str(d.get("description", "")))


func args() -> PackedStringArray:
	var out := PackedStringArray()
	if difficulty_pick != null and difficulty_pick.selected > 0:
		out.append("--difficulty=%s" % difficulty_ids[difficulty_pick.selected])
	if personality_pick != null and personality_pick.selected >= 0:
		out.append("--personality=%s" % personality_ids[personality_pick.selected])
	return out


## The side entry "Random" for the AI opponent picker.
static func random_side() -> Dictionary:
	return {"label": "Random", "value": RANDOM, "info": "A random faction or species, picked at match start.",
		"faction": RANDOM}


## Replaces "random" in opts ai / personality / difficulty, deterministically.
## `sides`: faction and species ids allowed for the enemy.
static func resolve_random(opts: Dictionary, sides: Array[String], seed_value: int) -> void:
	var rng := Rng.new(seed_value * 31 + 7)
	if str(opts.get("ai", "")) == RANDOM and not sides.is_empty():
		opts["ai"] = sides[rng.next_int() % sides.size()]
	if str(opts.get("personality", "")) == RANDOM:
		var ids: Array[String] = AiData.load_dir().personality_ids()
		opts["personality"] = ids[rng.next_int() % ids.size()]
	if str(opts.get("difficulty", "")) == RANDOM:
		var pool: Array[String] = ["easy", "medium", "hard", "brutal"]
		opts["difficulty"] = pool[rng.next_int() % pool.size()]
