class_name InputController extends Node
## Converts touch and mouse input into simulation target coordinates.

signal target_changed(target_x: int)

const DIRECTION_LEFT: int = 0
const DIRECTION_RIGHT: int = 1
const NO_DIRECTION: int = -1

var _press_active: bool = false
var _held_keys: Dictionary = {}
var _last_direction: int = NO_DIRECTION


func process_event(event: InputEvent, visible_size: Vector2) -> void:
	if event is InputEventKey:
		_process_key_event(event as InputEventKey)
		return
	if visible_size.x <= 0.0:
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		if touch.pressed:
			if touch.position.y < 80.0:
				return
			_press_active = true
			_emit_target(touch.position.x, visible_size)
		else:
			_press_active = false
			target_changed.emit(-1)
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event as InputEventScreenDrag
		_emit_target(drag.position.x, visible_size)
	elif event is InputEventMouseButton:
		var mouse_button: InputEventMouseButton = event as InputEventMouseButton
		if mouse_button.button_index != MOUSE_BUTTON_LEFT:
			return
		if mouse_button.pressed:
			if mouse_button.position.y < 80.0:
				return
			_press_active = true
			_emit_target(mouse_button.position.x, visible_size)
		else:
			_press_active = false
			target_changed.emit(-1)
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if _press_active and (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_emit_target(motion.position.x, visible_size)


func _input(event: InputEvent) -> void:
	process_event(event, get_viewport().get_visible_rect().size)


func clear() -> void:
	## Forget held pointer and keyboard input without changing the current target.
	_press_active = false
	_held_keys.clear()
	_last_direction = NO_DIRECTION


func _emit_target(event_x: float, visible_size: Vector2) -> void:
	var normalized: float = clampf(event_x / visible_size.x, 0.0, 1.0)
	target_changed.emit(roundi(normalized * 10000.0))


func _process_key_event(event: InputEventKey) -> void:
	if event.echo:
		return
	var key: int = _event_steering_key(event)
	if key == -1:
		return
	var direction: int = _direction_for_key(key)
	if event.pressed:
		_held_keys[key] = direction
		_last_direction = direction
		target_changed.emit(_target_for_direction(direction))
	else:
		_held_keys.erase(key)
		_emit_key_release()


func _event_steering_key(event: InputEventKey) -> int:
	# Prefer the physical key for layout-independent A/D input, then accept keycode.
	var physical_key: int = int(event.physical_keycode)
	if _is_steering_key(physical_key):
		return physical_key
	var logical_key: int = int(event.keycode)
	if _is_steering_key(logical_key):
		return logical_key
	return -1


func _is_steering_key(key: int) -> bool:
	return key == KEY_LEFT or key == KEY_A or key == KEY_RIGHT or key == KEY_D


func _direction_for_key(key: int) -> int:
	if key == KEY_LEFT or key == KEY_A:
		return DIRECTION_LEFT
	return DIRECTION_RIGHT


func _target_for_direction(direction: int) -> int:
	if direction == DIRECTION_LEFT:
		return 0
	return 10000


func _direction_held(direction: int) -> bool:
	for held_direction: Variant in _held_keys.values():
		if int(held_direction) == direction:
			return true
	return false


func _emit_key_release() -> void:
	if _held_keys.is_empty():
		_last_direction = NO_DIRECTION
		target_changed.emit(-1)
		return
	var direction: int = _last_direction
	if not _direction_held(direction):
		if _direction_held(DIRECTION_LEFT):
			direction = DIRECTION_LEFT
		elif _direction_held(DIRECTION_RIGHT):
			direction = DIRECTION_RIGHT
		else:
			_last_direction = NO_DIRECTION
			target_changed.emit(-1)
			return
	_last_direction = direction
	target_changed.emit(_target_for_direction(direction))
