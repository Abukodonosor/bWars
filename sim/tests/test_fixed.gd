extends "test_case.gd"

const Fixed = preload("res://sim/fixed.gd")
const Rng = preload("res://sim/rng.gd")


func test_isqrt_is_floor_sqrt() -> void:
	for n: int in [0, 1, 2, 3, 4, 15, 16, 17, 99, 100, 1_000_000, 2_147_483_647, 4_000_000_000_000]:
		var r := Fixed.isqrt(n)
		check(r * r <= n and (r + 1) * (r + 1) > n, "isqrt(%d) = %d" % [n, r])


func test_step_toward_snaps_when_close() -> void:
	check_eq(Fixed.step_toward(Vector2i(0, 0), Vector2i(100, 0), 150), Vector2i(100, 0), "snap")
	check_eq(Fixed.step_toward(Vector2i(0, 0), Vector2i(1000, 0), 150), Vector2i(150, 0), "axis step")
	var diag := Fixed.step_toward(Vector2i(0, 0), Vector2i(3000, 4000), 500)
	check_eq(diag, Vector2i(300, 400), "diagonal step")


func test_time_and_speed_conversion() -> void:
	check_eq(Fixed.seconds_to_ticks(5.0), 5 * Fixed.TICK_RATE, "5s")
	check_eq(Fixed.seconds_to_ticks(0.0), 1, "never zero ticks")
	check_eq(Fixed.speed_per_tick(3.0), 3 * Fixed.SCALE / Fixed.TICK_RATE, "speed")


func test_rng_is_seeded() -> void:
	var a := Rng.new(42)
	var b := Rng.new(42)
	var c := Rng.new(43)
	var same := true
	var differs := false
	for i in 100:
		var x := a.next_int()
		same = same and x == b.next_int()
		differs = differs or x != c.next_int()
	check(same, "same seed, same sequence")
	check(differs, "different seed, different sequence")
	for i in 1000:
		var r := a.range_int(-5, 5)
		check(r >= -5 and r <= 5, "range_int in bounds: %d" % r)


func test_trig_tables() -> void:
	check_eq(Fixed.sin_of(0), 0, "sin 0")
	check_eq(Fixed.sin_of(Fixed.ANGLE_QUARTER), Fixed.TRIG_ONE, "sin 90")
	check_eq(Fixed.cos_of(Fixed.ANGLE_HALF), -Fixed.TRIG_ONE, "cos 180")
	# 4096 / 12 is 29.97 degrees.
	check(absi(Fixed.sin_of(Fixed.ANGLE_FULL / 12) - 8185) <= 1, "sin 30-ish: %d" % Fixed.sin_of(Fixed.ANGLE_FULL / 12))
	check_eq(Fixed.sin_of(Fixed.ANGLE_FULL / 8), 11585, "sin 45")
	var worst := 0
	for a in range(0, Fixed.ANGLE_FULL, 7):
		var s := Fixed.sin_of(a)
		var c := Fixed.cos_of(a)
		worst = maxi(worst, absi(s * s + c * c - Fixed.TRIG_ONE * Fixed.TRIG_ONE) / Fixed.TRIG_ONE)
	check(worst <= 2, "sin^2 + cos^2 == 1 (worst error %d)" % worst)


func test_atan2_round_trips() -> void:
	check_eq(Fixed.atan2i(0, 1000), 0, "+x")
	check_eq(Fixed.atan2i(1000, 0), Fixed.ANGLE_QUARTER, "+y")
	check_eq(Fixed.atan2i(0, -1000), Fixed.ANGLE_HALF, "-x")
	check_eq(Fixed.atan2i(-1000, 0), Fixed.ANGLE_FULL * 3 / 4, "-y")
	check_eq(Fixed.atan2i(1000, 1000), Fixed.ANGLE_FULL / 8, "45")
	var worst := 0
	for a in range(0, Fixed.ANGLE_FULL, 5):
		var back := Fixed.atan2i(Fixed.sin_of(a) * 10, Fixed.cos_of(a) * 10)
		worst = maxi(worst, absi(Fixed.angle_diff(a, back)))
	check(worst <= 1, "atan2(sin, cos) == angle (worst %d)" % worst)


func test_angle_diff_takes_the_short_way() -> void:
	check_eq(Fixed.angle_diff(100, 300), 200, "ccw")
	check_eq(Fixed.angle_diff(300, 100), -200, "cw")
	check_eq(Fixed.angle_diff(4000, 100), 196, "across zero")
	check_eq(Fixed.angle_diff(100, 4000), -196, "across zero back")
