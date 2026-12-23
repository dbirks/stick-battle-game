class_name BattleWorld extends RefCounted
## Authoritative 3D-battle simulation on the ground plane (docs/contracts/battle.md).

var state: BattleState

func _init() -> void:
	reset(1)

func reset(seed: int, fixture: Dictionary = {}) -> void:
	state = BattleState.new()
	state.seed = seed
	state.rng = Xorshift32.new(seed)
	state.squad_x = int(fixture.get("squad_x", BattleRules.START_X))
	if fixture.has("waves"):
		state.fixture_waves = (fixture["waves"] as Array).duplicate(true)
	# ADR-0019: a generated game (no fixture waves) marches faster; fixtures keep GATE_SPEED.
	var default_march: int = BattleRules.GATE_SPEED if fixture.has("waves") else BattleRules.GEN_MARCH_SPEED
	state.march_speed = int(fixture.get("march_speed", default_march))
	var count: int = int(fixture.get("allies", BattleRules.START_ALLIES))
	for i: int in count:
		state.allies.add(state.new_id(), state.squad_x, BattleRules.ALLY_FRONT_Z, BattleRules.ALLY_HP)
	Formation.move_squad(state)
	Formation.assign_slots(state)
	state.allies.x = state.allies.tx.duplicate()
	state.allies.z = state.allies.tz.duplicate()

func set_target_x(target_x: int) -> void:
	state.target_x = -1 if target_x < 0 else clampi(target_x, 0, BattleRules.TRACK_W)

func step() -> Array[Dictionary]:
	state.events = []
	if state.phase == "defeat":
		state.tick += 1
		return []
	Formation.move_squad(state)
	Waves.update(state)
	Formation.march_groups(state)
	Gates.update(state)
	Pickups.update(state)
	Formation.assign_slots(state)
	Melee.update(state)
	Formation.move_soldiers(state)
	Fire.update(state)
	state.remove_dead()
	Waves.check_clear(state)
	state.tick += 1
	return state.events.duplicate()

func canonical() -> Dictionary:
	return state.canonical()

func state_hash() -> String:
	return JSON.stringify(canonical(), "", true).sha256_text()

## Validates a harness fixture. Returns {"fixture": Dictionary} or {"error": String}.
static func parse_fixture(value: Variant) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY:
		return {"error": "fixture must be an object"}
	var src: Dictionary = value
	var out: Dictionary = {}
	for key: Variant in src.keys():
		if not (key in ["allies", "squad_x", "waves", "march_speed"]):
			return {"error": "unknown fixture key %s" % str(key)}
	if src.has("allies"):
		if not _is_int(src["allies"]) or int(src["allies"]) < 1 or int(src["allies"]) > BattleRules.ARMY_CAP:
			return {"error": "allies must be an integer from 1 to %d" % BattleRules.ARMY_CAP}
		out["allies"] = int(src["allies"])
	if src.has("squad_x"):
		if not _is_int(src["squad_x"]) or int(src["squad_x"]) < 0 or int(src["squad_x"]) > BattleRules.TRACK_W:
			return {"error": "squad_x must be an integer from 0 to %d" % BattleRules.TRACK_W}
		out["squad_x"] = int(src["squad_x"])
	if src.has("march_speed"):
		if not _is_int(src["march_speed"]) or int(src["march_speed"]) < 30 or int(src["march_speed"]) > 300:
			return {"error": "march_speed must be an integer from 30 to 300"}
		out["march_speed"] = int(src["march_speed"])
	if src.has("waves"):
		if typeof(src["waves"]) != TYPE_ARRAY or (src["waves"] as Array).size() > 50:
			return {"error": "waves must be an array of at most 50 waves"}
		var waves: Array = []
		for w: Variant in src["waves"]:
			var parsed: Dictionary = _parse_wave(w)
			if parsed.has("error"):
				return parsed
			waves.append(parsed["wave"])
		out["waves"] = waves
	return {"fixture": out}

static func _parse_wave(w: Variant) -> Dictionary:
	if typeof(w) != TYPE_DICTIONARY or not (w as Dictionary).has("events") or typeof(w["events"]) != TYPE_ARRAY:
		return {"error": "each wave must be {\"events\": [...]}"}
	var events: Array = []
	for e: Variant in w["events"]:
		if typeof(e) != TYPE_DICTIONARY or not _is_int(e.get("t")) or int(e["t"]) < 0 or int(e["t"]) > 36000:
			return {"error": "each event needs an integer t from 0 to 36000"}
		var kind: Variant = e.get("kind")
		if kind == "group":
			for k: String in ["count", "x", "speed"]:
				if not _is_int(e.get(k)):
					return {"error": "group event needs integer %s" % k}
			if int(e["count"]) < 1 or int(e["count"]) > BattleRules.GROUP_CAP or int(e["x"]) < 0 or int(e["x"]) > BattleRules.TRACK_W or int(e["speed"]) < 1 or int(e["speed"]) > BattleRules.ENEMY_MAX_SPEED:
				return {"error": "group event out of range"}
			var enemy: String = String(e.get("enemy", "grunt"))
			if not (enemy in BattleRules.KIND_NAMES):
				return {"error": "enemy must be one of %s" % str(BattleRules.KIND_NAMES)}
			if int(e["count"]) > BattleRules.KIND_GROUP_CAP[BattleRules.KIND_NAMES.find(enemy)]:
				return {"error": "a %s group has at most %d soldiers" % [enemy, BattleRules.KIND_GROUP_CAP[BattleRules.KIND_NAMES.find(enemy)]]}
			events.append({"t": int(e["t"]), "kind": "group", "count": int(e["count"]), "x": int(e["x"]), "speed": int(e["speed"]), "enemy": enemy})
		elif kind == "pickup":
			if not _is_int(e.get("x")) or int(e["x"]) < 0 or int(e["x"]) > BattleRules.TRACK_W:
				return {"error": "pickup needs integer x from 0 to %d" % BattleRules.TRACK_W}
			var weapon: String = String(e.get("weapon", ""))
			if not (weapon in BattleRules.WEAPON_NAMES) or weapon == "rifle":
				return {"error": "pickup weapon must be rapid, spread or heavy"}
			events.append({"t": int(e["t"]), "kind": "pickup", "x": int(e["x"]), "weapon": weapon})
		elif kind == "strip":
			var panels: Variant = e.get("panels")
			if typeof(panels) != TYPE_ARRAY or (panels as Array).size() < 2 or (panels as Array).size() > 3:
				return {"error": "strip needs 2 or 3 panels"}
			var clean: Array = []
			for p: Variant in panels:
				if typeof(p) != TYPE_ARRAY or (p as Array).size() != 2 or not (p[0] in BattleRules.OPS) or not _is_int(p[1]):
					return {"error": "panel must be [op, n] with op in add/sub/mul/div"}
				var n: int = int(p[1])
				if n < 1 or n > 100 or ((p[0] == "mul" or p[0] == "div") and n < 2):
					return {"error": "panel n out of range"}
				clean.append([String(p[0]), n])
			events.append({"t": int(e["t"]), "kind": "strip", "panels": clean})
		else:
			return {"error": "event kind must be group, strip or pickup"}
	return {"wave": {"events": events}}

static func _is_int(v: Variant) -> bool:
	return (typeof(v) == TYPE_INT) or (typeof(v) == TYPE_FLOAT and float(v) == floorf(float(v)) and absf(float(v)) < 1e9)
