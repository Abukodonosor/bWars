## Graphics settings as plain data and pure functions, so the decisions
## (preset table, Auto pick, unit LOD) are unit-testable headless. Applying
## them to the renderer is graphics_quality.gd's job.
##
## Levels: low (Intel UHD class), med, high (RTX 2060 class), ultra, plus
## "auto", which starts from a GPU guess and then steps by measured frame time.
## Saved in user://settings.cfg, section [graphics].
extends RefCounted

const LEVELS: Array[String] = ["low", "med", "high", "ultra"]
const CHOICES: Array[String] = ["auto", "low", "med", "high", "ultra"]
const SETTINGS_PATH := "user://settings.cfg"
## Older builds stored only the level here.
const LEGACY_PATH := "user://graphics.cfg"

## Every preset has every key (tests enforce it). Units: distances in world
## metres from the camera, scale as a fraction of the window resolution.
## The RTS camera zooms 16-46 m and on-screen units sit at ~0.8-1.4x the zoom
## distance, so low animates the nearer half of the screen at default zoom
## (34 m) and the far half poses at half rate; zoomed fully out, far units
## become statues.
const PRESETS := {
	"low": {
		"shadow_atlas": 2048, "shadow_splits": 2, "soft_shadows": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		"pcss": 0.0, "ssao": false, "ssil": false, "glow": false, "fog": true,
		"msaa": Viewport.MSAA_DISABLED, "fxaa": true, "render_scale": 0.67, "fsr": true,
		"mesh_lod": 4.0, "lod_full": 30.0, "lod_half": 44.0, "max_animated": 40,
		"unit_shadows": 32.0, "far_shadows": false, "particles": 0.4, "building_lights": false,
	},
	"med": {
		"shadow_atlas": 4096, "shadow_splits": 4, "soft_shadows": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"pcss": 0.0, "ssao": true, "ssil": false, "glow": true, "fog": true,
		"msaa": Viewport.MSAA_DISABLED, "fxaa": true, "render_scale": 0.85, "fsr": true,
		"mesh_lod": 2.0, "lod_full": 38.0, "lod_half": 54.0, "max_animated": 90,
		"unit_shadows": 44.0, "far_shadows": false, "particles": 0.7, "building_lights": true,
	},
	"high": {
		"shadow_atlas": 8192, "shadow_splits": 4, "soft_shadows": RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
		"pcss": 0.6, "ssao": true, "ssil": true, "glow": true, "fog": true,
		"msaa": Viewport.MSAA_4X, "fxaa": false, "render_scale": 1.0, "fsr": false,
		"mesh_lod": 1.0, "lod_full": 48.0, "lod_half": 70.0, "max_animated": 180,
		"unit_shadows": 60.0, "far_shadows": true, "particles": 1.0, "building_lights": true,
	},
	"ultra": {
		"shadow_atlas": 8192, "shadow_splits": 4, "soft_shadows": RenderingServer.SHADOW_QUALITY_SOFT_ULTRA,
		"pcss": 0.9, "ssao": true, "ssil": true, "glow": true, "fog": true,
		"msaa": Viewport.MSAA_8X, "fxaa": false, "render_scale": 1.0, "fsr": false,
		"mesh_lod": 0.5, "lod_full": 60.0, "lod_half": 90.0, "max_animated": 400,
		"unit_shadows": 90.0, "far_shadows": true, "particles": 1.0, "building_lights": true,
	},
}

## Auto: aim for this frame rate; step down below the low mark, up above the
## high one (hysteresis so it does not flip-flop).
const AUTO_TARGET_FPS := 60.0
const AUTO_DOWN_FPS := 50.0
const AUTO_UP_FPS := 95.0

## Unit LOD levels.
enum Lod { FULL, HALF, STATUE, HIDDEN }

## The preset applied right now (rigs and effects read it). Starts as high so
## tools without a Graphics node (gallery, tests) look their best.
static var current: Dictionary = PRESETS["high"]
static var current_level := "high"


static func preset(level: String) -> Dictionary:
	return PRESETS.get(level, PRESETS["high"])


static func use(level: String) -> void:
	current_level = level if PRESETS.has(level) else "high"
	current = preset(current_level)


## First guess from the adapter: integrated/software GPUs start at low.
static func adapter_guess(vendor: String, adapter_name: String, device_type: int) -> String:
	var v := vendor.to_lower()
	var n := adapter_name.to_lower()
	if device_type == RenderingDevice.DEVICE_TYPE_CPU or n.contains("llvmpipe") or n.contains("swiftshader"):
		return "low"
	if device_type == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU or v.contains("intel"):
		return "low"
	if device_type == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
		return "high"
	return "med"


## One Auto step from measured frame times (ms, any order): returns the level
## to use next. Uses the 90th percentile so a few hitches do not count.
static func auto_step(level: String, frame_ms: PackedFloat32Array) -> String:
	if frame_ms.size() < 30:
		return level
	var sorted := frame_ms.duplicate()
	sorted.sort()
	var p90: float = sorted[int(sorted.size() * 0.9)]
	var fps := 1000.0 / maxf(p90, 0.001)
	var i := LEVELS.find(level)
	if i < 0:
		return "med"
	if fps < AUTO_DOWN_FPS and i > 0:
		return LEVELS[i - 1]
	if fps > AUTO_UP_FPS and i < LEVELS.size() - 1:
		return LEVELS[i + 1]
	return level


## LOD for a unit `rank`-th closest among the visible ones, `dist` metres from
## the camera. The animated budget caps how many units pose at all.
static func lod_for(dist: float, rank: int, on_screen: bool, p: Dictionary) -> int:
	if not on_screen:
		return Lod.HIDDEN
	if rank >= int(p.max_animated):
		return Lod.STATUE
	if dist <= float(p.lod_full):
		return Lod.FULL
	if dist <= float(p.lod_half):
		return Lod.HALF
	return Lod.STATUE


## Whether a unit at `dist` casts a real shadow.
static func casts_shadow(dist: float, lod: int, p: Dictionary) -> bool:
	if lod == Lod.STATUE:
		return bool(p.far_shadows)
	return dist <= float(p.unit_shadows)


## Particle count for an effect after the preset's budget (at least 1).
static func particles(n: int) -> int:
	return maxi(1, int(round(n * float(current.particles))))


# --- persistence ---

## {"quality": choice, "overlay": bool, "auto_level": level Auto settled on
## last time ("" if none)}, defaults when missing.
static func load_settings(path := SETTINGS_PATH) -> Dictionary:
	var out := {"quality": "auto", "overlay": false, "auto_level": ""}
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		var q := str(cfg.get_value("graphics", "quality", "auto")).to_lower()
		out.quality = q if q in CHOICES else "auto"
		out.overlay = bool(cfg.get_value("graphics", "overlay", false))
		var al := str(cfg.get_value("graphics", "auto_level", ""))
		out.auto_level = al if al in LEVELS else ""
	elif path == SETTINGS_PATH:
		var legacy := ConfigFile.new()
		if legacy.load(LEGACY_PATH) == OK:
			var q := str(legacy.get_value("graphics", "quality", "auto")).to_lower()
			out.quality = q if q in CHOICES else "auto"
	return out


static func save_settings(settings: Dictionary, path := SETTINGS_PATH) -> Error:
	var cfg := ConfigFile.new()
	cfg.load(path)   # keep other sections (audio, controls) intact
	cfg.set_value("graphics", "quality", settings.get("quality", "auto"))
	cfg.set_value("graphics", "overlay", bool(settings.get("overlay", false)))
	if str(settings.get("auto_level", "")) in LEVELS:
		cfg.set_value("graphics", "auto_level", settings.auto_level)
	return cfg.save(path)
