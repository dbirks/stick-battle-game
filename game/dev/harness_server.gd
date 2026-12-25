extends Node

const MAX_BUFFER_BYTES: int = 65536
const HELLO_TIMEOUT_MS: int = 2000

var _server: TCPServer
var _client: StreamPeerTCP
var _token: String = ""
var _enabled: bool = false
var _authenticated: bool = false
var _buffer: PackedByteArray = PackedByteArray()
var _processing: bool = false
var _touch_down: bool = false
var _touch_position: Vector2 = Vector2.ZERO
var _quit_requested: bool = false
var _connected_at_ms: int = 0


func _ready() -> void:
	var port_text: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--harness-port="):
			port_text = argument.substr("--harness-port=".length())
	var token: String = OS.get_environment("SBG_HARNESS_TOKEN")
	if not port_text.is_valid_int() or token.is_empty():
		queue_free()
		return
	var port: int = port_text.to_int()
	if port < 1024 or port > 65535:
		queue_free()
		return
	_token = token
	_server = TCPServer.new()
	var listen_error: Error = _server.listen(port, "127.0.0.1")
	if listen_error != OK:
		push_error("HarnessServer could not listen: %s" % error_string(listen_error))
		queue_free()
		return
	_enabled = true
	while not is_instance_valid(get_tree().current_scene):
		await get_tree().process_frame
	get_tree().current_scene.set("harness_mode", true)
	print("HARNESS_READY port=%d" % port)


func _process(_delta: float) -> void:
	if not _enabled:
		return
	_poll_client()
	if _processing:
		return
	_accept_clients()
	if _client != null and not _client_connected():
		_close_client()
	if not _client_connected():
		_buffer.clear()
		_authenticated = false
		return
	if not _authenticated and Time.get_ticks_msec() - _connected_at_ms >= HELLO_TIMEOUT_MS:
		_close_client()
		return
	var available: int = _client.get_available_bytes()
	if available > 0:
		# Read only enough to detect an overlong line; never buffer a large client write.
		var read_limit: int = mini(available, MAX_BUFFER_BYTES + 1 - _buffer.size())
		var read_result: Array = _client.get_partial_data(read_limit)
		if read_result.size() != 2 or read_result[0] != OK:
			_close_client()
			return
		var bytes: PackedByteArray = read_result[1]
		_buffer.append_array(bytes)
	if _buffer.is_empty():
		return
	_processing = true
	while _client_connected() and not _quit_requested:
		var newline: int = _buffer.find(10)
		if newline < 0:
			if _buffer.size() > MAX_BUFFER_BYTES:
				await _reject_and_close(null, "Request line exceeds 65536 bytes")
				_processing = false
				return
			break
		if newline > MAX_BUFFER_BYTES:
			await _reject_and_close(null, "Request line exceeds 65536 bytes")
			_processing = false
			return
		var line_bytes: PackedByteArray = _buffer.slice(0, newline)
		_buffer = _buffer.slice(newline + 1)
		await _handle_line(line_bytes.get_string_from_utf8())
	_processing = false


func _poll_client() -> void:
	if _client == null:
		return
	_client.poll()
	var status: int = _client.get_status()
	if status == StreamPeerTCP.STATUS_NONE or status == StreamPeerTCP.STATUS_ERROR:
		_close_client()


func _accept_clients() -> void:
	while _server.is_connection_available():
		var candidate: StreamPeerTCP = _server.take_connection()
		if _client_connected():
			candidate.disconnect_from_host()
		else:
			_client = candidate
			_connected_at_ms = Time.get_ticks_msec()
			_buffer.clear()
			_authenticated = false
			_touch_down = false
			_touch_position = Vector2.ZERO


func _client_connected() -> bool:
	return _client != null and _client.get_status() == StreamPeerTCP.STATUS_CONNECTED


func _close_client() -> void:
	if _client != null:
		_client.disconnect_from_host()
	_client = null
	_connected_at_ms = 0
	_buffer.clear()
	_authenticated = false
	_touch_down = false
	_touch_position = Vector2.ZERO


func _handle_line(line: String) -> void:
	var parser: JSON = JSON.new()
	if parser.parse(line) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		if _authenticated:
			_send_error(null, "bad_request", "Invalid JSON request")
		else:
			await _reject_and_close(null, "Invalid JSON request")
		return
	var request: Dictionary = parser.data
	var id: Variant = _request_id(request)
	if not _valid_int(request.get("id")) or typeof(request.get("cmd")) != TYPE_STRING:
		if _authenticated:
			_send_error(id, "bad_request", "Request requires integer id and string cmd")
		else:
			await _reject_and_close(id, "Request requires integer id and string cmd")
		return
	var cmd: String = request["cmd"]
	if not _authenticated:
		if cmd != "hello" or typeof(request.get("token")) != TYPE_STRING or not _tokens_equal(request["token"], _token):
			await _reject_and_close(id, "Hello authentication failed")
			return
		_authenticated = true
		_send_hello(id)
		return
	await _handle_command(request, id, cmd)


func _reject_and_close(id: Variant, message: String) -> void:
	_send_error(id, "bad_request", message)
	await get_tree().process_frame
	_close_client()


func _handle_command(request: Dictionary, id: Variant, cmd: String) -> void:
	match cmd:
		"hello":
			if typeof(request.get("token")) != TYPE_STRING or not _tokens_equal(request["token"], _token):
				_send_error(id, "bad_request", "Hello authentication failed")
			else:
				_send_hello(id)
		"reset":
			_reset(request, id)
		"step":
			_step(request, id)
		"observe":
			var scene: Node = get_tree().current_scene
			if scene == null or not scene.has_method("observation"):
				_send_error(id, "internal", "Game scene is unavailable")
			else:
				_send_ok(id, {"observation": scene.call("observation")})
		"get_state":
			var world: Object = _world()
			if world == null:
				_send_error(id, "internal", "Game world is unavailable")
			else:
				_send_ok(id, {"state": world.call("canonical"), "state_hash": world.call("state_hash")})
		"screenshot":
			await _screenshot(request, id)
		"quit":
			_send_ok(id, {})
			_quit_requested = true
			await get_tree().process_frame
			get_tree().quit(0)
		_:
			_send_error(id, "unsupported", "Unknown command")


func _reset(request: Dictionary, id: Variant) -> void:
	if not _valid_int(request.get("seed")):
		_send_error(id, "bad_request", "seed must be an integer")
		return
	var scene: Node = get_tree().current_scene
	var world: Object = _world()
	if scene == null or world == null or not scene.has_method("restart"):
		_send_error(id, "internal", "Game scene is unavailable")
		return
	var fixture: Dictionary = {}
	if request.has("fixture"):
		var parsed: Dictionary = world.call("parse_fixture", request["fixture"])
		if parsed.has("error"):
			_send_error(id, "bad_request", str(parsed["error"]))
			return
		fixture = parsed["fixture"]
	var seed_value: int = int(request["seed"])
	_touch_down = false
	_touch_position = Vector2.ZERO
	scene.call("restart", seed_value)
	world.call("reset", seed_value, fixture)
	_send_ok(id, {"observation": scene.call("observation")})


func _step(request: Dictionary, id: Variant) -> void:
	if not request.has("action") or not request.has("ticks") or not _valid_int(request["ticks"]):
		_send_error(id, "bad_request", "step requires action and integer ticks")
		return
	var ticks: int = int(request["ticks"])
	if ticks < 1 or ticks > 600 or not _valid_action(request["action"]):
		_send_error(id, "bad_request", "Invalid step action or ticks")
		return
	var scene: Node = get_tree().current_scene
	var world: Object = _world()
	if scene == null or world == null or not scene.has_method("advance_ticks"):
		_send_error(id, "internal", "Game scene is unavailable")
		return
	# A null action advances ticks without changing the held touch.
	if request["action"] != null:
		var visible_size: Vector2 = get_viewport().get_visible_rect().size
		var event: InputEvent = _make_input_event(request["action"], visible_size)
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	var events: Array = scene.call("advance_ticks", ticks)
	_send_ok(id, {
		"observation": scene.call("observation"),
		"events": events,
		"state_hash": world.call("state_hash"),
	})


func _make_input_event(action: Variant, visible_size: Vector2) -> InputEvent:
	var event: InputEvent
	if action == null:
		var release: InputEventScreenTouch = InputEventScreenTouch.new()
		release.index = 0
		release.pressed = false
		var visible_position: Vector2 = _touch_position if _touch_down else Vector2(visible_size.x * 0.5, visible_size.y * 0.85)
		release.position = get_viewport().get_final_transform() * visible_position
		event = release
		_touch_down = false
		return event
	var action_dict: Dictionary = action
	if action_dict["kind"] == "release":
		return _make_input_event(null, visible_size)
	if action_dict["kind"] == "pointer":
		return _make_pointer_event(action_dict, visible_size)
	var target: float = float(action_dict["target_x"])
	var position: Vector2 = Vector2(target * visible_size.x, visible_size.y * 0.85)
	_touch_position = position
	# parse_input_event takes window coordinates; _input receives viewport coordinates.
	var event_position: Vector2 = get_viewport().get_final_transform() * position
	if _touch_down:
		var drag: InputEventScreenDrag = InputEventScreenDrag.new()
		drag.index = 0
		drag.position = event_position
		event = drag
	else:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.index = 0
		touch.pressed = true
		touch.position = event_position
		event = touch
		_touch_down = true
	return event


func _screenshot(request: Dictionary, id: Variant) -> void:
	var path_value: Variant = request.get("path")
	if typeof(path_value) != TYPE_STRING or not _valid_path(path_value):
		_send_error(id, "bad_request", "path must be an absolute filesystem .png path")
		return
	var artifact_dir: String = OS.get_environment("SBG_HARNESS_ARTIFACT_DIR")
	if artifact_dir.is_empty():
		_send_error(id, "unsupported", "Screenshot artifact directory is not configured")
		return
	var path: String = path_value
	var normalized_path: String = path.simplify_path()
	var normalized_dir: String = artifact_dir.simplify_path()
	var prefix: String = normalized_dir.trim_suffix("/") + "/"
	if not normalized_dir.is_absolute_path() or normalized_dir.contains("://") or not normalized_path.begins_with(prefix):
		_send_error(id, "bad_request", "path must be inside SBG_HARNESS_ARTIFACT_DIR")
		return
	if DisplayServer.get_name() == "headless":
		_send_error(id, "unsupported", "Screenshots are unavailable in headless mode")
		return
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var save_error: Error = image.save_png(normalized_path)
	if save_error != OK:
		_send_error(id, "internal", "Could not save screenshot")
	else:
		_send_ok(id, {"path": normalized_path, "width": image.get_width(), "height": image.get_height()})


func _send_hello(id: Variant) -> void:
	var version: Dictionary = Engine.get_version_info()
	var scene: Node = get_tree().current_scene
	var capabilities: Dictionary = {
		"state": true,
		"exact_step": true,
		"reset": true,
		"touch": true,
		"pixels": DisplayServer.get_name() != "headless",
	}
	_send_ok(id, {
		"protocol": 1,
		"engine": version["string"],
		"capabilities": capabilities,
		"scene": scene.scene_file_path,
	})


func _world() -> Object:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return null
	return scene.get("world") as Object


func _request_id(request: Dictionary) -> Variant:
	if _valid_int(request.get("id")):
		return int(request["id"])
	return null


func _tokens_equal(candidate: String, expected: String) -> bool:
	var candidate_bytes: PackedByteArray = candidate.to_utf8_buffer()
	var expected_bytes: PackedByteArray = expected.to_utf8_buffer()
	if candidate_bytes.size() != expected_bytes.size():
		return false
	var difference: int = 0
	for index: int in candidate_bytes.size():
		difference |= candidate_bytes[index] ^ expected_bytes[index]
	return difference == 0


func _valid_int(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = value
	return is_finite(number) and number == floor(number) and number >= -9.223372036854775e18 and number < 9.223372036854775e18


func _valid_number(value: Variant) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	return is_finite(float(value))


func _valid_action(action: Variant) -> bool:
	if action == null:
		return true
	if typeof(action) != TYPE_DICTIONARY:
		return false
	var action_dict: Dictionary = action
	if not action_dict.has("kind") or typeof(action_dict["kind"]) != TYPE_STRING:
		return false
	var kind: String = action_dict["kind"]
	if kind == "pointer":
		return _valid_pointer(action_dict)
	for key: Variant in action_dict.keys():
		if key != "kind" and not (kind == "move" and key == "target_x"):
			return false
	if kind == "release":
		return action_dict.size() == 1
	if kind != "move" or not action_dict.has("target_x") or not _valid_number(action_dict["target_x"]):
		return false
	var target: float = float(action_dict["target_x"])
	return target >= 0.0 and target <= 1.0


## ADR-0024: a generic one-finger action for modes that use the whole screen:
## {"kind": "pointer", "phase": "down" | "move" | "up", "x": 0..1, "y": 0..1} in viewport fractions.
func _valid_pointer(action: Dictionary) -> bool:
	if action.size() != 4 or typeof(action.get("phase")) != TYPE_STRING:
		return false
	if not (action["phase"] in ["down", "move", "up"]):
		return false
	for axis: String in ["x", "y"]:
		if not _valid_number(action.get(axis)):
			return false
		var v: float = float(action[axis])
		if v < 0.0 or v > 1.0:
			return false
	return true


func _make_pointer_event(action: Dictionary, visible_size: Vector2) -> InputEvent:
	var position: Vector2 = Vector2(float(action["x"]) * visible_size.x, float(action["y"]) * visible_size.y)
	var event_position: Vector2 = get_viewport().get_final_transform() * position
	var phase: String = action["phase"]
	_touch_position = position
	# A "move" without a finger down is a press, and a "down" while down is a drag, so a policy
	# cannot leave the game with two fingers or none.
	if phase == "up":
		var release: InputEventScreenTouch = InputEventScreenTouch.new()
		release.index = 0
		release.pressed = false
		release.position = event_position
		_touch_down = false
		return release
	if _touch_down:
		var drag: InputEventScreenDrag = InputEventScreenDrag.new()
		drag.index = 0
		drag.position = event_position
		return drag
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = 0
	touch.pressed = true
	touch.position = event_position
	_touch_down = true
	return touch


func _valid_path(value: Variant) -> bool:
	if typeof(value) != TYPE_STRING:
		return false
	var path: String = value
	return path.is_absolute_path() and not path.contains("://") and path.ends_with(".png")


func _send_ok(id: Variant, fields: Dictionary) -> void:
	var response: Dictionary = {"id": id, "ok": true}
	response.merge(fields, true)
	_write_response(response)


func _send_error(id: Variant, kind: String, message: String) -> void:
	_write_response({"id": id, "ok": false, "error": {"kind": kind, "message": message}})


func _write_response(response: Dictionary) -> void:
	if not _client_connected():
		return
	var data: PackedByteArray = (JSON.stringify(response) + "\n").to_utf8_buffer()
	if _client.put_data(data) != OK:
		_close_client()
