extends Node
## Ships in every build but holds no debug capability (ADR-0006). It adds the harness bridge only when
## both harness args are given and res://dev/harness_server.gd exists. Release exports exclude dev/,
## so there the bridge cannot load at all.

const BRIDGE_PATH := "res://dev/harness_server.gd"

func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var wants_bridge: bool = false
	for arg: String in args:
		if arg.begins_with("--harness-port="):
			wants_bridge = true
	if wants_bridge and ResourceLoader.exists(BRIDGE_PATH):
		var bridge: Node = (load(BRIDGE_PATH) as GDScript).new()
		bridge.name = "HarnessServer"
		get_tree().root.add_child.call_deferred(bridge)
	queue_free()
