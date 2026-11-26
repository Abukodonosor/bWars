## Applies the graphics presets (render_settings.gd) to the renderer, runs
## Auto quality and owns the F10 performance overlay. Add it as a node next
## to the WorldEnvironment and the sun (DirectionalLight3D).
##
## Choice, first hit wins: env BUGWARS_QUALITY, user://settings.cfg, "auto".
## Auto starts from a GPU guess, then measures frame time for a few seconds
## and steps a level down (or up) until it settles; the settled level is
## remembered so the next launch starts there.
##
## Shadows: a steep RTS camera only sees a ground band between roughly 0.75x
## and 1.4x its zoom distance, so the cascades are fitted to that band, and
## only refitted on zoom steps of a few percent (refitting every frame
## resizes the cascades, which is what makes shadows shimmer).
extends Node

const Settings := preload("res://scripts/render_settings.gd")
const Overlay := preload("res://scripts/perf_overlay.gd")
const DisplaySettings := preload("res://scripts/ui/display_settings.gd")

## Shadow-caster height to keep inside the first cascade (tallest building).
const CASTER_HEIGHT := 4.0
const REFIT_STEP := 0.04
## Auto: frames ignored after a change (shader compiles, loading) and frames
## measured per decision; at most this many steps.
const AUTO_SETTLE_FRAMES := 120
const AUTO_SAMPLE_FRAMES := 180
const AUTO_MAX_STEPS := 3

## "auto" or a level.
var choice := "auto"
## Level applied now.
var quality := "high"
@export var fit_cascades_to_camera := true

var _env: Environment
var _sun: DirectionalLight3D
var _fitted_for := -1.0
var _overlay: CanvasLayer
var _auto_skip := 0
var _auto_steps := 0
var _auto_samples := PackedFloat32Array()


static func requested_choice() -> String:
	var q := OS.get_environment("BUGWARS_QUALITY").to_lower()
	if q in Settings.CHOICES:
		return q
	return str(Settings.load_settings().quality)


## Kept for callers of the previous API.
static func auto_quality() -> String:
	return Settings.adapter_guess(RenderingServer.get_video_adapter_vendor(),
			RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_type())


func _ready() -> void:
	add_to_group("graphics_quality")
	var parent := get_parent()
	for c in parent.get_children():
		if c is WorldEnvironment and _env == null:
			_env = (c as WorldEnvironment).environment
		elif c is DirectionalLight3D and _sun == null and (c as DirectionalLight3D).shadow_enabled:
			_sun = c
	var saved := Settings.load_settings()
	choice = requested_choice()
	_overlay = Overlay.new()
	_overlay.visible = bool(saved.overlay)
	add_child(_overlay)
	_start(choice, str(saved.get("auto_level", "")))


## Switches quality at runtime ("auto" or a level) and remembers it.
func set_quality(level: String, persist := true) -> void:
	if not level in Settings.CHOICES:
		push_warning("graphics: unknown quality '%s'" % level)
		return
	choice = level
	_start(level, "")
	if persist:
		_save()


func toggle_overlay() -> void:
	_overlay.visible = not _overlay.visible
	_save()


func _start(c: String, remembered: String) -> void:
	_auto_steps = 0
	_auto_samples.clear()
	_auto_skip = AUTO_SETTLE_FRAMES
	if c == "auto":
		apply(remembered if remembered in Settings.LEVELS else auto_quality())
	else:
		apply(c)


func _save() -> void:
	var s := Settings.load_settings()
	s.quality = choice
	s.overlay = _overlay.visible
	if choice == "auto":
		s.auto_level = quality
	Settings.save_settings(s)


func apply(level: String) -> void:
	quality = level
	Settings.use(level)
	var p: Dictionary = Settings.current
	RenderingServer.directional_shadow_atlas_set_size(p.shadow_atlas, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(p.soft_shadows)
	RenderingServer.positional_soft_shadow_filter_set_quality(p.soft_shadows)
	var vp := get_viewport()
	vp.msaa_3d = p.msaa
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if p.fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
	# Options > Graphics > Render scale overrides the preset's (0 = preset).
	var scale: float = DisplaySettings.render_scale_override()
	if scale <= 0.0:
		scale = p.render_scale
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if p.fsr and scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = scale
	vp.mesh_lod_threshold = p.mesh_lod
	if _sun != null:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if p.shadow_splits == 4 \
				else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.directional_shadow_blend_splits = p.shadow_splits == 4
		_sun.light_angular_distance = p.pcss
	if _env != null:
		_env.ssao_enabled = p.ssao
		if p.ssao:
			var high: bool = p.ssil
			RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH if high
					else RenderingServer.ENV_SSAO_QUALITY_MEDIUM, not high, 0.5, 2, 50.0, 300.0)
		_env.ssil_enabled = p.ssil
		if p.ssil:
			RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true, 0.5, 4, 50.0, 300.0)
		_env.glow_enabled = p.glow
		_env.fog_enabled = p.fog
	_fitted_for = -1.0
	_fit_cascades()
	if _overlay != null:
		_overlay.quality_label = ("auto: " if choice == "auto" else "") + level


func _process(delta: float) -> void:
	_fit_cascades()
	_auto_tick(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F10:
		toggle_overlay()
		get_viewport().set_input_as_handled()


func _auto_tick(delta: float) -> void:
	if choice != "auto" or _auto_steps >= AUTO_MAX_STEPS or DisplayServer.get_name() == "headless":
		return
	if _auto_skip > 0:
		_auto_skip -= 1
		return
	_auto_samples.append(delta * 1000.0)
	if _auto_samples.size() < AUTO_SAMPLE_FRAMES:
		return
	var next := Settings.auto_step(quality, _auto_samples)
	_auto_samples.clear()
	_auto_steps += 1
	if next == quality:
		_auto_steps = AUTO_MAX_STEPS   # settled
		_save()
		return
	apply(next)
	_auto_skip = AUTO_SETTLE_FRAMES
	_save()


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
	var split := cascade_splits(band, _sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	_sun.directional_shadow_max_distance = split.w
	_sun.directional_shadow_split_1 = split.x
	_sun.directional_shadow_split_2 = split.y
	_sun.directional_shadow_split_3 = split.z
	_sun.directional_shadow_fade_start = 0.92


## (split1, split2, split3, max distance) for a ground depth band. The first
## boundary sits just past the bottom of the screen so the closest units
## (largest on screen) get the most texels.
static func cascade_splits(band: Vector2, four: bool) -> Vector4:
	var near := maxf(band.x - CASTER_HEIGHT, 0.5)
	var far := band.y + CASTER_HEIGHT
	var span := far - near
	if four:
		return Vector4((near + span * 0.22) / far, (near + span * 0.45) / far, (near + span * 0.7) / far, far)
	return Vector4((near + span * 0.4) / far, 0.6, 0.8, far)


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
