## Game speed only scales real time per tick; the sim itself never sees it.
extends "test_case.gd"

const GameSpeed = preload("res://sim/game_speed.gd")
const Fixed = preload("res://sim/fixed.gd")


func test_speeds_follow_sc2_ratios() -> void:
	check_eq(GameSpeed.DEFAULT, GameSpeed.Speed.FASTER, "Faster by default")
	check_eq(GameSpeed.ticks_per_second(GameSpeed.Speed.NORMAL), float(Fixed.TICK_RATE), "Normal = one game second per second")
	check_eq(GameSpeed.ticks_per_second(GameSpeed.Speed.FASTER), Fixed.TICK_RATE * 1.4, "Faster = 1.4x")
	check_eq(GameSpeed.ticks_per_second(GameSpeed.Speed.SLOW), Fixed.TICK_RATE * 0.8, "Slow = 0.8x")
	check(is_equal_approx(GameSpeed.real_seconds(14.0, GameSpeed.Speed.FASTER), 10.0), "14 game s = 10 real s at Faster")


func test_names_round_trip_and_bad_input_falls_back() -> void:
	for s in GameSpeed.NAMES.size():
		check_eq(GameSpeed.from_name(GameSpeed.name_of(s)), s, "round trip %d" % s)
	check_eq(GameSpeed.from_name(" Fast "), GameSpeed.Speed.FAST, "trimmed, any case")
	check_eq(GameSpeed.from_name("ludicrous"), GameSpeed.DEFAULT, "unknown -> default")
