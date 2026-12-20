class_name PocWorld extends RefCounted
## Deterministic Milestone 0 simulation, authoritative implementation of
## docs/contracts/poc.md "Game rules". Pure: no Node, no Engine time, no
## physics, no Godot RNG. All quantities are integers.

const WIDTH := 10000
const HEIGHT := 10000
const PLAYER_SPEED := 120
const FALL_SPEED := 100
const CATCH_RADIUS := 600
const SPAWN_MIN_X := 500
const SPAWN_MAX_X := 9500
const SPAWN_GAP := 30
const COLLECTIBLES_PER_RUN := 10
const START_X := 5000

var tick: int = 0
var seed: int = 1
var rng: Xorshift32 = Xorshift32.new(1)
var player_x: int = START_X
var target_x: int = -1
var coll_active: bool = false
var coll_x: int = -1
var coll_y: int = -1
var score: int = 0
var misses: int = 0
var spawned: int = 0
var resolved: int = 0
var gap_remaining: int = 0
var over: bool = false
var _fixture_spawn_xs: Array[int] = []

func _init() -> void:
	reset(1)

func reset(new_seed: int, fixture: Dictionary = {}) -> void:
	seed = new_seed
	rng = Xorshift32.new(seed)
	tick = 0
	target_x = -1
	coll_active = false
	coll_x = -1
	coll_y = -1
	score = 0
	misses = 0
	spawned = 0
	resolved = 0
	gap_remaining = 0
	over = false
	_fixture_spawn_xs.clear()
	player_x = START_X
	if fixture.has("player_x"):
		player_x = clampi(int(fixture["player_x"]), 0, WIDTH)
	if fixture.has("spawn_xs"):
		for x: Variant in fixture["spawn_xs"]:
			_fixture_spawn_xs.append(int(x))

func set_target_x(new_target_x: int) -> void:
	if new_target_x == -1:
		target_x = -1
	else:
		target_x = clampi(new_target_x, 0, WIDTH)

func step() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	# 1. Run over: nothing but the tick counter.
	if over:
		tick += 1
		return events
	# 2. Apply the latest target: move toward it by at most PLAYER_SPEED.
	if target_x >= 0:
		var diff: int = target_x - player_x
		if diff != 0:
			player_x = clampi(
				player_x + clampi(diff, -PLAYER_SPEED, PLAYER_SPEED), 0, WIDTH)
	# 3. Falling collectible: descend, resolve at y <= 0.
	if coll_active:
		coll_y -= FALL_SPEED
		if coll_y <= 0:
			if absi(player_x - coll_x) <= CATCH_RADIUS:
				score += 1
				events.append({"type": "collect", "tick": tick, "x": coll_x})
			else:
				misses += 1
				events.append({"type": "miss", "tick": tick, "x": coll_x})
			coll_active = false
			coll_x = -1
			coll_y = -1
			resolved += 1
			gap_remaining = SPAWN_GAP
			if resolved == COLLECTIBLES_PER_RUN:
				over = true
				events.append({"type": "run_over", "tick": tick})
	else:
		# 4. No collectible: count down the gap; spawn when it reaches 0.
		if gap_remaining > 0:
			gap_remaining -= 1
		if gap_remaining == 0:
			var x: int
			if spawned < _fixture_spawn_xs.size():
				x = _fixture_spawn_xs[spawned]
			else:
				x = SPAWN_MIN_X + rng.next() % (SPAWN_MAX_X - SPAWN_MIN_X + 1)
			coll_active = true
			coll_x = x
			coll_y = HEIGHT
			spawned += 1
			events.append({"type": "spawn", "tick": tick, "x": x})
	# 5. Advance the clock.
	tick += 1
	return events

## Validates and normalizes a harness fixture using the POC fixture rules.
static func parse_fixture(value: Variant) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY:
		return {"error": "fixture must be an object"}
	var source: Dictionary = value
	for key: Variant in source.keys():
		if key != "player_x" and key != "spawn_xs":
			return {"error": "Unknown fixture key"}
	var fixture: Dictionary = {}
	if source.has("player_x"):
		var player_x: Variant = source["player_x"]
		var valid_player_x: bool = typeof(player_x) == TYPE_INT
		if typeof(player_x) == TYPE_FLOAT:
			var number: float = player_x
			valid_player_x = is_finite(number) and number == floor(number) and number >= -9.223372036854775e18 and number < 9.223372036854775e18
		if not valid_player_x or int(player_x) < 0 or int(player_x) > WIDTH:
			return {"error": "player_x must be an integer from 0 to 10000"}
		fixture["player_x"] = int(player_x)
	if source.has("spawn_xs"):
		if typeof(source["spawn_xs"]) != TYPE_ARRAY:
			return {"error": "spawn_xs must be an array"}
		var spawn_xs: Array = source["spawn_xs"]
		if spawn_xs.size() > 100:
			return {"error": "spawn_xs cannot contain more than 100 items"}
		var normalized: Array[int] = []
		for item: Variant in spawn_xs:
			var valid_item: bool = typeof(item) == TYPE_INT
			if typeof(item) == TYPE_FLOAT:
				var number: float = item
				valid_item = is_finite(number) and number == floor(number) and number >= -9.223372036854775e18 and number < 9.223372036854775e18
			if not valid_item or int(item) < 0 or int(item) > WIDTH:
				return {"error": "spawn_xs items must be integers from 0 to 10000"}
			normalized.append(int(item))
		fixture["spawn_xs"] = normalized
	return {"fixture": fixture}

func canonical() -> Dictionary:
	var fixture_remaining: Array = _fixture_spawn_xs.slice(spawned)
	return {
		"schema": 2,
		"tick": tick,
		"seed": seed,
		"rng": rng.state,
		"player_x": player_x,
		"target_x": target_x,
		"coll_active": coll_active,
		"coll_x": coll_x,
		"coll_y": coll_y,
		"score": score,
		"misses": misses,
		"spawned": spawned,
		"resolved": resolved,
		"gap_remaining": gap_remaining,
		"over": over,
		"fixture_remaining": fixture_remaining,
	}

func state_hash() -> String:
	return JSON.stringify(canonical(), "", true).sha256_text()
