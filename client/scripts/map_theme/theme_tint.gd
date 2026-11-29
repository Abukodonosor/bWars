## Per-frame tint for open-air themes (theme_outdoor.gd). A child of the game
## root, so it runs after game.gd's _process has let the sky cycle write the
## light. A colour is tinted only when it differs from what this node wrote
## last, i.e. when the cycle has just rewritten it: no compounding, and sky
## colours are only touched when the cycle re-bakes them anyway.
extends Node

var _sun: DirectionalLight3D
var _env: Environment
var _sky: ProceduralSkyMaterial
var _sun_tint := Color.WHITE
var _sky_tint := Color.WHITE
var _fog_tint := Color.WHITE
## Property key -> the value this node last wrote.
var _wrote := {}


func setup(game: Node, env: Environment, th: Dictionary) -> void:
	_sun = game.get_node_or_null("Sun") as DirectionalLight3D
	_env = env
	if env != null and env.sky != null:
		_sky = env.sky.sky_material as ProceduralSkyMaterial
	_sun_tint = th.get("sun_tint", Color.WHITE)
	_sky_tint = th.get("sky_tint", Color.WHITE)
	_fog_tint = th.get("fog_tint", Color.WHITE)


func _process(_delta: float) -> void:
	if _sun != null and _sun_tint != Color.WHITE:
		_sun.light_color = _tinted("sun", _sun.light_color, _sun_tint)
	if _env != null:
		if _sky_tint != Color.WHITE:
			_env.ambient_light_color = _tinted("ambient", _env.ambient_light_color, _sky_tint)
		if _fog_tint != Color.WHITE:
			_env.fog_light_color = _tinted("fog", _env.fog_light_color, _fog_tint)
	if _sky != null and _sky_tint != Color.WHITE:
		_sky.sky_top_color = _tinted("top", _sky.sky_top_color, _sky_tint)
		_sky.sky_horizon_color = _tinted("horizon", _sky.sky_horizon_color, _sky_tint)


func _tinted(key: String, now: Color, tint: Color) -> Color:
	if _wrote.get(key) == now:
		return now
	var c := Color(now.r * tint.r, now.g * tint.g, now.b * tint.b, now.a)
	_wrote[key] = c
	return c
