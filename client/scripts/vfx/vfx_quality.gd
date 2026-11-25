## VFX quality tier, persisted in the player's settings file under [vfx]
## (same file as settings.gd, its own section so other owners' sections are
## kept). Tier parameters (particle multiplier, lights, caps, cull distance)
## live in vfx_table.json "quality".
extends RefCounted

const Settings = preload("res://scripts/settings.gd")

enum Tier { LOW, MEDIUM, HIGH }

const SECTION := "vfx"
const KEY := "quality"
const DEFAULT := Tier.HIGH


static func load_tier() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(Settings.path) != OK:
		return DEFAULT
	return clampi(int(cfg.get_value(SECTION, KEY, DEFAULT)), Tier.LOW, Tier.HIGH)


static func save_tier(tier: int) -> Error:
	var cfg := ConfigFile.new()
	cfg.load(Settings.path)
	cfg.set_value(SECTION, KEY, clampi(tier, Tier.LOW, Tier.HIGH))
	return cfg.save(Settings.path)
