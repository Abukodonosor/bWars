## Writes the enemy bot's debug log (sim/ai/bot_log.gd) to user://bot_log.txt.
## On with --bot-log or settings.cfg [bot] log=true; the file starts fresh
## each match and gets new lines every second of game time.
extends RefCounted

const Settings = preload("res://scripts/settings.gd")
const FILE := "user://bot_log.txt"
const FLUSH_TICKS := 20


static func wanted(flag: bool) -> bool:
	if flag:
		return true
	var cfg := ConfigFile.new()
	return cfg.load(Settings.path) == OK and bool(cfg.get_value("bot", "log", false))


static func start(bot) -> void:
	bot.debug_log.enabled = true
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f != null:
		f.store_line("Bug Wars bot log (%s)" % ProjectSettings.globalize_path(FILE))


static func flush(bot, tick: int) -> void:
	if bot == null or not bot.debug_log.enabled or tick % FLUSH_TICKS != 0:
		return
	var lines: Array[String] = bot.debug_log.take_new()
	if lines.is_empty():
		return
	var f := FileAccess.open(FILE, FileAccess.READ_WRITE)
	if f == null:
		return
	f.seek_end()
	for l in lines:
		f.store_line(l)
