## Everything a match setup picks, as plain data: the one object the menu
## fills and MatchLauncher (the autoload) hands to the match. to_args() turns
## it into the launch flags game.gd parses (the same flags a command-line or
## editor start uses), so there is a single path from menu to sim.
extends RefCounted

const MatchOptions = preload("res://scripts/ui/match_options.gd")

const OPPONENTS: Array[String] = ["bot", "none", "two_bots"]
const RANDOM := "random"

## Absolute path of the map JSON and its display name.
var map_path := ""
var map_name := ""
## Side values: a species id (red_ants) or a faction id (spiders); ai may be RANDOM.
var you := "red_ants"
var ai := "spiders"
## "bot" | "none" (practice) | "two_bots" (watch).
var opponent := "bot"
## data/ai difficulty id ("medium" is shown as Normal) and personality id.
var difficulty := "medium"
var personality := "balanced"
## Baseline ruleset id (always Classic) and the option values that differ from it.
var mode_id := MatchOptions.PRIMARY
var options := {}
## Extra raw flags (--sandbox, ...), kept for callers that need them.
var extra := PackedStringArray()


func to_dict() -> Dictionary:
	return {"map_path": map_path, "map_name": map_name, "you": you, "ai": ai, "opponent": opponent,
		"difficulty": difficulty, "personality": personality, "mode_id": mode_id,
		"options": options.duplicate(true), "extra": Array(extra)}


static func from_dict(d: Dictionary) -> RefCounted:
	var s = new()
	s.map_path = str(d.get("map_path", s.map_path))
	s.map_name = str(d.get("map_name", s.map_name))
	s.you = str(d.get("you", s.you))
	s.ai = str(d.get("ai", s.ai))
	s.opponent = str(d.get("opponent", s.opponent)) if OPPONENTS.has(str(d.get("opponent", ""))) else "bot"
	s.difficulty = str(d.get("difficulty", s.difficulty))
	s.personality = str(d.get("personality", s.personality))
	s.mode_id = str(d.get("mode_id", s.mode_id))
	var o: Variant = d.get("options", {})
	s.options = (o as Dictionary).duplicate(true) if o is Dictionary else {}
	var e: Variant = d.get("extra", [])
	s.extra = PackedStringArray(e) if e is Array or e is PackedStringArray else PackedStringArray()
	return s


## Launch flags for game.gd. `modes`: every loaded mode (menu_choices.gd).
func to_args(modes: Array) -> PackedStringArray:
	var out := PackedStringArray(["--map=%s" % map_path, "--you=%s" % you, "--ai=%s" % ai,
		"--difficulty=%s" % difficulty, "--personality=%s" % personality])
	# The Classic ruleset (or {} if its file is gone) is the options' baseline.
	var mode := MatchOptions.find_mode(modes, MatchOptions.PRIMARY)
	# Only the option flags: the menu has no modes, so no --mode is sent.
	for f in MatchOptions.flags(mode, options):
		if not f.begins_with("--mode="):
			out.append(f)
	match opponent:
		"none":
			out.append("--no-ai")
		"two_bots":
			out.append("--spectate")
	out.append_array(extra)
	return out


## "Twin Hollows, Red Ants vs Spiders (Normal)".
func summary() -> String:
	var vs := "no opponent" if opponent == "none" else ai.capitalize()
	var diff := "" if opponent == "none" else " (%s)" % difficulty_label(difficulty)
	return "%s, %s vs %s%s" % [map_name if not map_name.is_empty() else map_path.get_file().get_basename().capitalize(),
		you.capitalize(), vs, diff]


static func difficulty_label(id: String) -> String:
	return "Normal" if id in ["medium", "normal"] else id.capitalize()
