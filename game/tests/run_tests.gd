extends SceneTree

## Counts engine and script errors so a test that hits a runtime error fails instead of passing silently.
class ErrorCounter extends Logger:
	var count: int = 0
	var last: String = ""
	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			editor_notify: bool, error_type: int, script_backtrace: Array[ScriptBacktrace]) -> void:
		count += 1
		last = "%s (%s:%d) %s" % [code, file, line, rationale]
## Headless test runner (ADR-0005). Runs on the first process frame, so tests get a live tree via Engine.get_main_loop().
## Optional user arg: -- --filter=<substring of "file:method">. Exit code 0 only if all ran and passed.

var _ran: bool = false

func _process(_delta: float) -> bool:
	if not _ran:
		_ran = true
		_run_all()
	return false

func _run_all() -> void:
	var filter := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--filter="):
			filter = arg.trim_prefix("--filter=")
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	var passed := 0
	var failed := 0
	for path: String in _test_paths():
		var file: String = path.get_file()
		var script: GDScript = load(path)
		if script == null:
			printerr("LOAD-ERROR %s" % file)
			failed += 1
			continue
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_") or (filter != "" and not (file + ":" + name).contains(filter)):
				continue
			var t: GdTest = script.new()
			var errors_before: int = errors.count
			t.call(name)
			if errors.count != errors_before:
				t.failures.append("engine/script error: " + errors.last)
			if t.failures.is_empty():
				passed += 1
				print("PASS %s:%s" % [file, name])
			else:
				failed += 1
				for f in t.failures:
					printerr("FAIL %s:%s %s" % [file, name, f])
	print("RESULT passed=%d failed=%d" % [passed, failed])
	quit(0 if failed == 0 and passed > 0 else 1)


## Test files: res://tests/test_*.gd, then every res://modes/<id>/tests/test_*.gd and
## res://kit/tests/test_*.gd (ADR-0024: each mode owns its tests). Sorted, so the order is stable.
func _test_paths() -> Array[String]:
	var dirs: Array[String] = ["res://tests", "res://kit/tests"]
	if DirAccess.dir_exists_absolute("res://modes"):
		for mode: String in DirAccess.get_directories_at("res://modes"):
			dirs.append("res://modes/%s/tests" % mode)
	var paths: Array[String] = []
	for dir: String in dirs:
		if not DirAccess.dir_exists_absolute(dir):
			continue
		var names: Array = Array(DirAccess.get_files_at(dir))
		names.sort()
		for f: String in names:
			if f.begins_with("test_") and f.ends_with(".gd"):
				paths.append(dir + "/" + f)
	return paths
