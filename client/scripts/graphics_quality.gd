## Renderer setup and the low/med/high quality presets, shared by the game and
## the model gallery. Add it as a node next to the WorldEnvironment and the sun
## (DirectionalLight3D) and it configures both on _ready.
##
## Quality, first hit wins:
##   1. env BUGWARS_QUALITY=low|med|high
##   2. user://graphics.cfg  [graphics] quality="..." (written by set_quality)
##   3. auto: integrated/software GPUs get "low", everything else "high"
##
## The interesting part is the shadow fit. A steep RTS camera only ever sees a
## band of ground between roughly 0.75x and 1.4x its zoom distance, so the
## cascades are fitted to that band instead of Godot's defaults (which spend
## the sharpest cascade on empty air between the lens and the ground).
## Cascades are refitted only when the zoom changes by a few percent: refitting
## every frame changes their size, which is what makes shadows shimmer.
extends Node

const LEVELS := ["low", "med", "high"]
const CONFIG_PATH := "user://graphics.cfg"

## Shadow-caster height to keep inside the first cascade (tallest unit/building).
const CASTER_HEIGHT := 4.0
## Refit cascades when the camera's distance to the ground changes this much.
const REFIT_STEP := 0.04

const PRESETS := {
	"low": {
		# Intel iGPU budget: one cheap shadow map, no screen-space passes.
		"shadow_atlas": 2048, "shadow_16bit": true, "splits": 2, "soft_filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"angular": 0.0, "blur": 1.0, "ssao": false, "ssil": false, "glow": true, "fog": true,
		"msaa": Viewport.MSAA_DISABLED, "screen_aa": Viewport.SCREEN_SPACE_AA_FXAA, "scale": 1.0,
	},
	"med": {
		"shadow_atlas": 4096, "shadow_16bit": true, "splits": 4, "soft_filter": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"angular": 0.0, "blur": 1.2, "ssao": true, "ssao_q": RenderingServer.ENV_SSAO_QUALITY_MEDIUM, "ssao_half": true,
		"ssil": false, "glow": true, "fog": true,
		"msaa": Viewport.MSAA_2X, "screen_aa": Viewport.SCREEN_SPACE_AA_DISABLED, "scale": 1.0,
	},
	"high": {
		# Angular size > 0 turns on PCSS: contact-hardening soft shadows.
		"shadow_atlas": 8192, "shadow_16bit": true, "splits": 4, "soft_filter": RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
		"angular": 0.6, "blur": 1.0, "ssao": true, "ssao_q": RenderingServer.ENV_SSAO_QUALITY_HIGH, "ssao_half": false,
		"ssil": true, "ssil_q": RenderingServer.ENV_SSIL_QUALITY_MEDIUM, "glow": true, "fog": true,
		"msaa": Viewport.MSAA_4X, "screen_aa": Viewport.SCREEN_SPACE_AA_DISABLED, "scale": 1.0,
	},
}

## Applied preset name.
var quality := "high"
## When false the cascades keep the values in the scene (gallery: fixed camera).
@export var fit_cascades_to_camera := true

var _env: Environment
var _sun: DirectionalLight3D
var _fitted_for := -1.0


static func requested_quality() -> String:
	var q := OS.get_environment("BUGWARS_QUALITY").to_lower()
	if q in LEVELS:
		return q
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		q = str(cfg.get_value("graphics", "quality", "")).to_lower()
		if q in LEVELS:
			return q
	return auto_quality()


## Integrated and software rasterisers get the cheap preset by default.
static func auto_quality() -> String:
	var vendor := RenderingServer.get_video_adapter_vendor().to_lower()
	var name := RenderingServer.get_video_adapter_name().to_lower()
	var dev_type := RenderingServer.get_video_adapter_type()
	if dev_type == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU or dev_type == RenderingDevice.DEVICE_TYPE_CPU \
			or vendor.contains("intel") or name.contains("llvmpipe"):
		return "low"
	return "high"


func _ready() -> void:
	var parent := get_parent()
	for c in parent.get_children():
		if c is WorldEnvironment and _env == null:
			_env = (c as WorldEnvironment).environment
		elif c is DirectionalLight3D and _sun == null and (c as DirectionalLight3D).shadow_enabled:
			_sun = c
	apply(requested_quality())


## Switches preset at runtime and remembers it for the next launch.
func set_quality(level: String, persist := true) -> void:
	if not level in LEVELS:
		push_warning("graphics: unknown quality '%s'" % level)
		return
	apply(level)
	if persist:
		var cfg := ConfigFile.new()
		cfg.load(CONFIG_PATH)
		cfg.set_value("graphics", "quality", level)
		cfg.save(CONFIG_PATH)


func apply(level: String) -> void:
	quality = level
	var p: Dictionary = PRESETS[level]
	RenderingServer.directional_shadow_atlas_set_size(p.shadow_atlas, p.shadow_16bit)
	RenderingServer.directional_soft_shadow_filter_set_quality(p.soft_filter)
	RenderingServer.positional_soft_shadow_filter_set_quality(p.soft_filter)
	var vp := get_viewport()
	vp.msaa_3d = p.msaa
	vp.screen_space_aa = p.screen_aa
	vp.scaling_3d_scale = p.scale
	if _sun != null:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if p.splits == 4 \
				else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.directional_shadow_blend_splits = p.splits == 4
		_sun.light_angular_distance = p.angular
		_sun.shadow_blur = p.blur
	if _env != null:
		_env.ssao_enabled = p.ssao
		if p.ssao:
			RenderingServer.environment_set_ssao_quality(p.ssao_q, p.ssao_half, 0.5, 2, 50.0, 300.0)
		_env.ssil_enabled = p.ssil
		if p.ssil:
			RenderingServer.environment_set_ssil_quality(p.ssil_q, true, 0.5, 4, 50.0, 300.0)
		_env.glow_enabled = p.glow
		_env.fog_enabled = p.fog
	_fitted_for = -1.0
	_fit_cascades()


func _process(_delta: float) -> void:
	_fit_cascades()


## Fits max distance and split points to the ground band the camera sees.
func _fit_cascades() -> void:
	if not fit_cascades_to_camera or _sun == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var band := ground_depth_band(cam)
	if band.y <= 0.0:
		return
	if _fitted_for > 0.0 and absf(band.y - _fitted_for) / _fitted_for < REFIT_STEP:
		return
	_fitted_for = band.y
	var near := maxf(band.x - CASTER_HEIGHT, 0.5)
	var far := band.y + CASTER_HEIGHT
	var span := far - near
	_sun.directional_shadow_max_distance = far
	# Fractions of max distance. The first boundary sits just past the bottom
	# of the screen so the closest units (largest on screen) get the most texels.
	if _sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS:
		_sun.directional_shadow_split_1 = (near + span * 0.22) / far
		_sun.directional_shadow_split_2 = (near + span * 0.45) / far
		_sun.directional_shadow_split_3 = (near + span * 0.7) / far
	else:
		_sun.directional_shadow_split_1 = (near + span * 0.4) / far
	_sun.directional_shadow_fade_start = 0.92


## View-space depth (x = nearest, y = farthest) of the ground plane under the
## camera's rig, from the four frustum corner rays. Rays that miss the ground
## (sky) clamp to 3x the camera height.
static func ground_depth_band(cam: Camera3D) -> Vector2:
	var size := cam.get_viewport().get_visible_rect().size
	var ground_y: float = (cam.get_parent() as Node3D).global_position.y if cam.get_parent() is Node3D else 0.0
	var h: float = cam.global_position.y - ground_y
	if h <= 0.1:
		return Vector2.ZERO
	var fwd := -cam.global_basis.z
	var lo := INF
	var hi := 0.0
	for c in [Vector2.ZERO, Vector2(size.x, 0), Vector2(0, size.y), size]:
		var dir: Vector3 = cam.project_ray_normal(c)
		var t: float = h * 3.0
		if dir.y < -0.01:
			t = minf(-h / dir.y, h * 3.0)
		var depth: float = dir.dot(fwd) * t
		lo = minf(lo, depth)
		hi = maxf(hi, depth)
	return Vector2(lo, hi)
