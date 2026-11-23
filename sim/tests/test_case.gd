## Base for test scripts: every method named test_* is run by run_tests.gd on a
## fresh instance. Checks record failures instead of aborting, so one run
## reports every broken expectation.
extends RefCounted

var failures: Array[String] = []


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func check_eq(actual: Variant, expected: Variant, msg: String) -> void:
	if actual != expected:
		failures.append("%s: expected %s, got %s" % [msg, str(expected), str(actual)])
