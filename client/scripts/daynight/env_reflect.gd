## Something for metal to reflect. Metallic chitin renders dark unless the
## environment gives it a bright sky, horizon and sun to mirror, and the RTS
## camera mostly sees the ground half of the reflection. sky_cycle.gd calls:
##   setup(env, sky_mat)  once: bigger radiance map (not on Low), a lighter
##                        sky ground so downward reflections are not black
##   update(key, sun)     every frame: the shader's env_* globals follow the
##                        day/night sky and the sun or moon direction
## The chitin shader's fake reflection (fake_env) carries the metal look on
## the GLES3 Compatibility renderer (no SSR, weak radiance) and adds a
## lighter top-up on Forward+, where the real sky reflection does most.
extends RefCounted

const RenderSettings := preload("res://scripts/render_settings.gd")

const FAKE_ENV_COMPAT := 1.0
const FAKE_ENV_FORWARD := 0.45


static func setup(env: Environment, sky_mat: ProceduralSkyMaterial) -> void:
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	RenderingServer.global_shader_parameter_set("fake_env", FAKE_ENV_COMPAT if compat else FAKE_ENV_FORWARD)
	if env == null:
		return
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	if env.sky != null and RenderSettings.current_level != "low":
		env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	if sky_mat != null:
		sky_mat.ground_bottom_color = Color(0.36, 0.3, 0.22)
		sky_mat.ground_curve = 0.06
		sky_mat.sun_curve = 0.06


## `key`: the blended phase key (daynight_palette.gd); `sun`: the key light
## (sun by day, moon by night).
static func update(key: Dictionary, sun: DirectionalLight3D) -> void:
	var horizon: Color = key.sky_horizon
	RenderingServer.global_shader_parameter_set("env_sky", (key.sky_top as Color).lightened(0.15))
	RenderingServer.global_shader_parameter_set("env_horizon", horizon.lightened(0.2))
	RenderingServer.global_shader_parameter_set("env_ground", horizon.lerp(Color(0.3, 0.24, 0.16), 0.55))
	if sun != null:
		# The light shines along its -Z; the reflection looks back toward it.
		RenderingServer.global_shader_parameter_set("env_sun_dir", sun.global_transform.basis.z.normalized())
		RenderingServer.global_shader_parameter_set("env_sun_color", sun.light_color * minf(sun.light_energy, 1.6))
