class_name InputController extends Node
## Converts touch and mouse input into simulation target coordinates.

signal target_changed(target_x: int)

var _press_active: bool = false


func process_event(event: InputEvent, visible_size: Vector2) -> void:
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
	## Forget a held press without changing the simulation's current target.
	_press_active = false


func _emit_target(event_x: float, visible_size: Vector2) -> void:
	var normalized: float = clampf(event_x / visible_size.x, 0.0, 1.0)
	target_changed.emit(roundi(normalized * 10000.0))
