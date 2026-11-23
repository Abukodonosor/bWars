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
