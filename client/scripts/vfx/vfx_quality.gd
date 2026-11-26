## VFX quality tier, persisted in the player's settings file under [vfx]
## (defaults to the graphics preset in render_settings.gd when unset)
## (same file as settings.gd, its own section so other owners' sections are
## kept). Tier parameters (particle multiplier, lights, caps, cull distance)
## live in vfx_table.json "quality".
extends RefCounted

const Settings = preload("res://scripts/settings.gd")
const RenderSettings = preload("res://scripts/render_settings.gd")

enum Tier { LOW, MEDIUM, HIGH }

const SECTION := "vfx"
const KEY := "quality"
const DEFAULT := Tier.HIGH


## The saved [vfx] tier, else the one matching the graphics preset.
static func load_tier() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(Settings.path) != OK or not cfg.has_section_key(SECTION, KEY):
		return from_render_level(RenderSettings.current_level)
	return clampi(int(cfg.get_value(SECTION, KEY, DEFAULT)), Tier.LOW, Tier.HIGH)


## render_settings.gd preset name -> tier (unknown names: the default).
static func from_render_level(level: String) -> int:
	match level:
		"low":
			return Tier.LOW
		"med":
			return Tier.MEDIUM
	return DEFAULT


static func save_tier(tier: int) -> Error:
	var cfg := ConfigFile.new()
	cfg.load(Settings.path)
	cfg.set_value(SECTION, KEY, clampi(tier, Tier.LOW, Tier.HIGH))
	return cfg.save(Settings.path)
