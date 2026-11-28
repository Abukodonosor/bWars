## Drives the scene's lighting from the sim clock every frame: game.gd calls
## update() after views.sync(). Reads world.day_phase(), world.day_progress()
## and world.day_night.phase_progress() (display only, never fed back).
##
## One DirectionalLight is the sun by day and the moon by night, so shadows
## always fall away from whichever body is up and the procedural sky draws
## its disc (warm sun, small blue moon). The fill light gets no sky disc.
## Colours, energies, ambient, fog and exposure blend through the phase keys
## (daynight_palette.gd); the chitin shader's `night_glow` global makes eyes
## and bioluminescent sacs glow brighter after dark; fireflies come out.
##
## Cost: a few property writes per frame. Sky colours re-bake the radiance
## map, so they only change when the cycle has moved a visible step (coarser
## on the Low tier), and Low gets no fireflies.
extends Node

const Palette := preload("res://scripts/daynight/daynight_palette.gd")
const Fireflies := preload("res://scripts/daynight/fireflies.gd")
const EnvReflect := preload("res://scripts/daynight/env_reflect.gd")
const RenderSettings := preload("res://scripts/render_settings.gd")

## Azimuth (deg) at noon: the authored sun in main.tscn, so midday looks as
## before. Bodies rise BASE_AZ - SWEEP and set at BASE_AZ + SWEEP.
const BASE_AZ := -48.0
const SWEEP := 80.0
const HORIZON_ELEV := 9.0
const SUN_PEAK := 62.0
const MOON_PEAK := 48.0
## Cycle fraction between sky re-bakes (High and up / Low).
const SKY_STEP := 1.0 / 480.0
const SKY_STEP_LOW := 1.0 / 120.0

var sun: DirectionalLight3D
var fill: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var fireflies: Node3D
## The last state applied, for tests and the debug overlay.
var phase := "day"
var night := 0.0
var is_moon := false
## Set by an underground map theme (scripts/map_theme): the theme owns the
## light, so update() leaves it alone.
var locked := false
var _sky_at := -1.0


## `scene` is the game root holding WorldEnvironment, Sun and Fill;
## fireflies follow `follow` (the camera rig).
func setup(scene: Node, follow: Node3D) -> void:
	sun = scene.get_node_or_null("Sun") as DirectionalLight3D
	fill = scene.get_node_or_null("Fill") as DirectionalLight3D
	var we := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we != null and we.environment != null:
		env = we.environment
		if env.sky != null:
			sky_mat = env.sky.sky_material as ProceduralSkyMaterial
	EnvReflect.setup(env, sky_mat)
	if fill != null:
		fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	if sky_mat != null:
		sky_mat.sun_angle_max = 18.0
		sky_mat.sun_curve = 0.08
	if RenderSettings.current_level != "low":
		fireflies = Fireflies.new()
		fireflies.name = "Fireflies"
		fireflies.set("follow", follow)
		scene.add_child.call_deferred(fireflies)


func update(world: Object, _delta: float) -> void:
	if world == null or locked:
		return
	phase = world.call("day_phase")
	var progress: float = world.call("day_progress")
	var dn: Object = world.get("day_night")
	var enabled: bool = dn != null and bool(dn.get("enabled"))
	var t: float = dn.call("phase_progress") if enabled else 0.0
	var key := Palette.sample(phase if enabled else "day", t)
	night = key.night
	_place_body(progress if enabled else 0.5, _day_fraction(dn) if enabled else 1.0, key)
	if fill != null:
		fill.light_color = key.fill_color
		fill.light_energy = key.fill_energy
	if env != null:
		env.ambient_light_color = key.ambient_color
		env.ambient_light_energy = key.ambient_energy
		env.fog_light_color = key.fog_color
		env.tonemap_exposure = key.exposure
	_update_sky(progress, key)
	EnvReflect.update(key, sun)
	RenderingServer.global_shader_parameter_set("night_glow", night)
	if fireflies != null:
		fireflies.set("strength", smoothstep(0.45, 0.9, night))


## Day (with dusk) share of the cycle: the sun is up for that part, the
## moon for the rest (night with dawn).
static func _day_fraction(dn: Object) -> float:
	var d := float(dn.get("day_ticks"))
	var n := float(dn.get("night_ticks"))
	return d / maxf(d + n, 1.0)


## Sun or moon direction and light for cycle position `p`.
func _place_body(p: float, day_frac: float, key: Dictionary) -> void:
	if sun == null:
		return
	is_moon = p >= day_frac
	var t := (p - day_frac) / maxf(1.0 - day_frac, 1e-3) if is_moon else p / maxf(day_frac, 1e-3)
	sun.rotation_degrees = body_rotation(t, MOON_PEAK if is_moon else SUN_PEAK)
	# Dip at the hand-over so the shadow flip (sun sets, moon rises on the
	# other side) happens in the dimmest moment, never below the moon floor.
	var edge := smoothstep(0.0, 0.05, t) * smoothstep(1.0, 0.95, t)
	var energy: float = key.light_energy * lerpf(Palette.LightCurve.HANDOVER_DIP, 1.0, edge)
	if is_moon:
		energy = maxf(energy, Palette.MIN_MOON_ENERGY)
	sun.light_color = key.light_color
	sun.light_energy = energy


## Light rotation (degrees) for a body `t` (0 rise .. 1 set) along its arc.
static func body_rotation(t: float, peak: float) -> Vector3:
	var elev := lerpf(HORIZON_ELEV, peak, sin(clampf(t, 0.0, 1.0) * PI))
	return Vector3(-elev, BASE_AZ + lerpf(-SWEEP, SWEEP, t), 0.0)


func _update_sky(progress: float, key: Dictionary) -> void:
	if sky_mat == null:
		return
	var step := SKY_STEP_LOW if RenderSettings.current_level == "low" else SKY_STEP
	if _sky_at >= 0.0 and absf(progress - _sky_at) < step:
		return
	_sky_at = progress
	sky_mat.sky_top_color = key.sky_top
	sky_mat.sky_horizon_color = key.sky_horizon
	sky_mat.ground_horizon_color = (key.sky_horizon as Color).darkened(0.25)
	# The moon is a smaller, cooler disc than the sun.
	sky_mat.sun_angle_max = 8.0 if is_moon else 18.0
