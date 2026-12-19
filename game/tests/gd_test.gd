class_name GdTest extends RefCounted
## Base class for tests run by run_tests.gd. Methods named test_* run in a fresh instance.

var failures: Array[String] = []

func assert_true(cond: bool, msg: String = "") -> void:
	if not cond:
		failures.append("expected true: " + msg)

func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("%s: expected %s, got %s" % [msg, var_to_str(expected), var_to_str(actual)])
