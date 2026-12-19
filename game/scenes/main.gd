extends Node2D
## Renderer and UI bridge for the authoritative PocWorld simulation.

var world: PocWorld
var input_controller: InputController
var harness_mode: bool = false
var seed: int = 1

var _score_label: Label
var _restart_button: Button
var _game_over_label: Label
var _hit_flash_ticks: int = 0
var _hit_flash_x: int = 0


func _ready() -> void:
	world = PocWorld.new()
	input_controller = get_node("InputController") as InputController
	_score_label = get_node("UI/ScoreLabel") as Label
	_restart_button = get_node("UI/RestartButton") as Button
	_game_over_label = get_node("UI/GameOverLabel") as Label
	input_controller.target_changed.connect(_on_target_changed)
	_restart_button.pressed.connect(_on_restart_pressed)
	Engine.physics_ticks_per_second = 60.0
	seed = 1
	world.reset(seed)
	_refresh_ui(world.canonical())
	queue_redraw()


func _physics_process(_delta: float) -> void:
	if not harness_mode:
		advance_ticks(1)


func advance_ticks(n: int) -> Array[Dictionary]:
	var all_events: Array[Dictionary] = []
	if world == null:
		return all_events
	for _i: int in range(n):
		if _hit_flash_ticks > 0:
			_hit_flash_ticks -= 1
		var events: Array[Dictionary] = world.step()
		for event: Dictionary in events:
			all_events.append(event)
			if String(event.get("type", "")) == "collect":
				_hit_flash_ticks = 12
				_hit_flash_x = int(event.get("x", 0))
	_refresh_ui(world.canonical())
	queue_redraw()
	return all_events


func restart(new_seed: int = -1) -> void:
	if new_seed == -1:
		seed += 1
	else:
		seed = new_seed
	world.reset(seed)
	if input_controller != null:
		input_controller.clear()
	world.set_target_x(-1)
	_hit_flash_ticks = 0
	_refresh_ui(world.canonical())
	queue_redraw()


func observation() -> Dictionary:
	var state: Dictionary = world.canonical()
	var viewport: Viewport = get_viewport()
	var visible_size: Vector2 = Vector2(540.0, 960.0)
	if viewport != null:
		visible_size = viewport.get_visible_rect().size
	var collectible: Variant = null
	if bool(state["coll_active"]):
		collectible = {
			"x": _round4(float(state["coll_x"]) / float(PocWorld.WIDTH)),
			"y": _round4(float(state["coll_y"]) / float(PocWorld.HEIGHT)),
		}
	return {
		"tick": int(state["tick"]),
		"viewport": [int(visible_size.x), int(visible_size.y)],
		"player_x": _round4(float(state["player_x"]) / float(PocWorld.WIDTH)),
		"collectible": collectible,
		"score": int(state["score"]),
		"misses": int(state["misses"]),
		"remaining": PocWorld.COLLECTIBLES_PER_RUN - int(state["resolved"]),
		"over": bool(state["over"]),
	}


func _on_target_changed(target_x: int) -> void:
	if world != null:
		world.set_target_x(target_x)


func _on_restart_pressed() -> void:
	restart()


func _refresh_ui(state: Dictionary) -> void:
	var score: int = int(state["score"])
	_score_label.text = "Score %d / %d" % [score, PocWorld.COLLECTIBLES_PER_RUN]
	_game_over_label.text = "Run over: %d / %d" % [score, PocWorld.COLLECTIBLES_PER_RUN]
	_game_over_label.visible = bool(state["over"])


func _round4(value: float) -> float:
	return round(value * 10000.0) / 10000.0


func _draw() -> void:
	var visible_size: Vector2 = get_viewport().get_visible_rect().size
	draw_rect(Rect2(Vector2.ZERO, visible_size), Color("#1B1F3B"))
	if world == null:
		return
	var state: Dictionary = world.canonical()
	var width: float = visible_size.x
	var height: float = visible_size.y
	var ground_y: float = height * 0.88
	draw_line(Vector2(0.0, ground_y), Vector2(width, ground_y), Color("#3A3F6B"), 4.0)

	var player_x: float = float(state["player_x"]) / float(PocWorld.WIDTH) * width
	var player_color: Color = Color("#4FC3F7")
	draw_circle(Vector2(player_x, ground_y - 70.0), 14.0, player_color)
	draw_line(
		Vector2(player_x, ground_y - 56.0), Vector2(player_x, ground_y - 30.0),
		player_color, 4.0
	)
	draw_line(
		Vector2(player_x - 18.0, ground_y - 55.0),
		Vector2(player_x + 18.0, ground_y - 55.0), player_color, 4.0
	)
	draw_line(
		Vector2(player_x, ground_y - 30.0), Vector2(player_x - 14.0, ground_y),
		player_color, 4.0
	)
	draw_line(
		Vector2(player_x, ground_y - 30.0), Vector2(player_x + 14.0, ground_y),
		player_color, 4.0
	)

	if bool(state["coll_active"]):
		var collectible_x: float = float(state["coll_x"]) / float(PocWorld.WIDTH) * width
		var collectible_y: float = float(state["coll_y"]) / float(PocWorld.HEIGHT)
		var screen_y: float = lerpf(ground_y - 40.0, height * 0.12, collectible_y)
		var collectible_center: Vector2 = Vector2(collectible_x, screen_y)
		draw_circle(collectible_center, 19.0, Color("#FFFFFF"))
		draw_circle(collectible_center, 16.0, Color("#FFD54F"))

	if _hit_flash_ticks > 0:
		var flash_x: float = float(_hit_flash_x) / float(PocWorld.WIDTH) * width
		draw_arc(
			Vector2(flash_x, ground_y - 40.0), 30.0, 0.0, TAU, 64,
			Color("#FFD54F"), 4.0, true
		)
