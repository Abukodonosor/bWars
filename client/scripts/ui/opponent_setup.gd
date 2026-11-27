## Match setup "Opponent" block: who plays (Bot / No opponent / Two bots),
## the enemy side (Random or a pick), bot difficulty (Easy, Normal, Hard,
## Brutal; Normal by default) and personality (docs/BOT.md). game.gd
## resolves "random" with resolve_random() from the match seed, so a replay
## gets the same pick.
extends VBoxContainer

const Style = preload("res://scripts/ui/menu_style.gd")
const AiData = preload("res://sim/ai/ai_data.gd")
const Rng = preload("res://sim/rng.gd")
const RANDOM := "random"

signal changed

const OPPONENTS: Array[String] = ["bot", "none", "two_bots"]
const OPPONENT_LABELS: Array[String] = ["Bot", "No opponent (practice)", "Two bots (watch)"]
## The difficulties offered, in order; "medium" is shown as Normal.
const DIFFICULTIES: Array[String] = ["easy", "medium", "hard", "brutal"]
const DEFAULT_DIFFICULTY := "medium"

var opponent_pick: OptionButton
var enemy_pick: OptionButton
var difficulty_pick: OptionButton
var personality_pick: OptionButton
## Side values behind enemy_pick (index 0 = RANDOM).
var enemy_ids: Array[String] = []
var difficulty_ids: Array[String] = []
var personality_ids: Array[String] = []


func setup(sides: Array[Dictionary], enemy_default: String) -> void:
	name = "OpponentSetup"
	add_theme_constant_override("separation", 8)
	add_child(Style.heading("Opponent"))
	var g := Style.grid(4)
	add_child(g)
	opponent_pick = Style.row(g, "Opponent", Style.options(OPPONENTS, OPPONENT_LABELS)) as OptionButton
	enemy_ids = [RANDOM] as Array[String]
	var labels: Array = ["Random"]
	for s in sides:
		enemy_ids.append(str(s["value"]))
		labels.append(s["name"])
	enemy_pick = Style.row(g, "Faction", Style.options(enemy_ids, labels)) as OptionButton
	enemy_pick.select(maxi(0, enemy_ids.find(enemy_default)))
	var ai := AiData.load_dir()
	var known: Array = ai.difficulty_ids()
	difficulty_pick = Style.row(g, "Difficulty", OptionButton.new()) as OptionButton
	for id in DIFFICULTIES:
		if known.has(id):
			_add(difficulty_pick, difficulty_ids, id, ai.difficulty(id))
	difficulty_pick.select(maxi(0, difficulty_ids.find(DEFAULT_DIFFICULTY)))
	personality_pick = Style.row(g, "Personality", OptionButton.new()) as OptionButton
	for id in ai.personality_ids():
		_add(personality_pick, personality_ids, id, ai.personality(id))
	personality_ids.append(RANDOM)
	personality_pick.add_item("Random")
	personality_pick.select(maxi(0, personality_ids.find(AiData.DEFAULT_PERSONALITY)))
	for p: OptionButton in [opponent_pick, enemy_pick, difficulty_pick, personality_pick]:
		p.custom_minimum_size.x = 150
		p.item_selected.connect(func(_i: int) -> void: _changed())
	_changed()


static func _add(pick: OptionButton, ids: Array[String], id: String, d: Dictionary) -> void:
	ids.append(id)
	pick.add_item("Normal" if id == "medium" else str(d.get("name", id)))
	pick.set_item_tooltip(pick.item_count - 1, str(d.get("description", "")))


func _changed() -> void:
	var bot := opponent() != "none"
	difficulty_pick.disabled = not bot
	personality_pick.disabled = not bot
	changed.emit()


func opponent() -> String:
	return OPPONENTS[maxi(0, opponent_pick.selected)]


func enemy() -> String:
	return enemy_ids[maxi(0, enemy_pick.selected)]


func difficulty() -> String:
	return difficulty_ids[difficulty_pick.selected] if difficulty_pick.selected >= 0 else DEFAULT_DIFFICULTY


func personality() -> String:
	return personality_ids[personality_pick.selected] if personality_pick.selected >= 0 else AiData.DEFAULT_PERSONALITY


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
