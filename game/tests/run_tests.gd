extends SceneTree
## Headless test runner (ADR-0005). Runs every test_* method of every res://tests/test_*.gd.
## Optional user arg: -- --filter=<substring of "file:method">. Exit code 0 only if all ran and passed.

func _init() -> void:
	var filter := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--filter="):
			filter = arg.trim_prefix("--filter=")
	var passed := 0
	var failed := 0
	var files := Array(DirAccess.get_files_at("res://tests")).filter(
		func(f: String) -> bool: return f.begins_with("test_") and f.ends_with(".gd"))
	files.sort()
	for file: String in files:
		var script: GDScript = load("res://tests/" + file)
		if script == null:
			printerr("LOAD-ERROR %s" % file)
			failed += 1
			continue
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_") or (filter != "" and not (file + ":" + name).contains(filter)):
				continue
			var t: GdTest = script.new()
			t.call(name)
			if t.failures.is_empty():
				passed += 1
				print("PASS %s:%s" % [file, name])
			else:
				failed += 1
				for f in t.failures:
					printerr("FAIL %s:%s %s" % [file, name, f])
	print("RESULT passed=%d failed=%d" % [passed, failed])
	quit(0 if failed == 0 and passed > 0 else 1)
