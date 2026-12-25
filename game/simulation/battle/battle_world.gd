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
	# ADR-0021: generated games play by the blitz rules; a fixture opts in with "blitz": true.
	state.blitz = bool(fixture.get("blitz", not fixture.has("waves")))
	# ADR-0022: generated blitz games have route forks; a fixture opts in with "forks": true.
	state.forks = state.blitz and bool(fixture.get("forks", not fixture.has("waves")))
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
	Clash.update(state)
	Formation.move_soldiers(state)
	Fire.update(state)
	Shells.update(state)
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
		if not (key in ["allies", "squad_x", "waves", "march_speed", "blitz", "forks"]):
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
	if src.has("blitz"):
		if typeof(src["blitz"]) != TYPE_BOOL:
			return {"error": "blitz must be true or false"}
		out["blitz"] = bool(src["blitz"])
	if src.has("forks"):
		if typeof(src["forks"]) != TYPE_BOOL:
			return {"error": "forks must be true or false"}
		out["forks"] = bool(src["forks"])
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
				return {"error": "pickup weapon must be rapid, spread, heavy, laser or rocket"}
			events.append({"t": int(e["t"]), "kind": "pickup", "x": int(e["x"]), "weapon": weapon})
		elif kind == "strip":
			var panels: Variant = e.get("panels")
			if typeof(panels) != TYPE_ARRAY or (panels as Array).size() < 2 or (panels as Array).size() > 3:
				return {"error": "strip needs 2 or 3 panels"}
			var clean: Array = []
			for p: Variant in panels:
				var parsed_panel: Variant = _parse_panel(p)
				if typeof(parsed_panel) == TYPE_STRING:
					return {"error": parsed_panel}
				clean.append(parsed_panel)
			var strip_ev: Dictionary = {"t": int(e["t"]), "kind": "strip", "panels": clean}
			if e.has("slide"):
				var sl: Variant = e["slide"]
				if typeof(sl) != TYPE_ARRAY or (sl as Array).size() != 2 or not _is_int(sl[0]) or not _is_int(sl[1]) \
						or int(sl[0]) < 0 or int(sl[0]) > 2000 or int(sl[1]) < 20 or int(sl[1]) > 600:
					return {"error": "slide must be [amp 0..2000, period 20..600]"}
				strip_ev["slide"] = [int(sl[0]), int(sl[1])]
			events.append(strip_ev)
		else:
			return {"error": "event kind must be group, strip or pickup"}
	return {"wave": {"events": events}}

## [op, n], or {"op", "n", optional "alt": [op, n] with "flip" 10..600 and "flip_offset" 0..1200,
## optional "golden": true} (ADR-0021). Returns the clean panel, or an error String.
static func _parse_panel(p: Variant) -> Variant:
	if typeof(p) == TYPE_ARRAY:
		var err: String = _op_error(p)
		if err != "":
			return err
		return [String(p[0]), int(p[1])]
	if typeof(p) != TYPE_DICTIONARY:
		return "panel must be [op, n] or an object"
	var d: Dictionary = p
	for key: Variant in d.keys():
		if not (key in ["op", "n", "alt", "flip", "flip_offset", "golden"]):
			return "unknown panel key %s" % str(key)
	var base_err: String = _op_error([d.get("op"), d.get("n")])
	if base_err != "":
		return base_err
	var out: Dictionary = {"op": String(d["op"]), "n": int(d["n"])}
	if d.has("flip") or d.has("alt"):
		if not d.has("flip") or not d.has("alt") or not _is_int(d["flip"]) or int(d["flip"]) < 10 or int(d["flip"]) > 600:
			return "a flip panel needs alt [op, n] and flip 10..600"
		var alt_err: String = _op_error(d["alt"])
		if alt_err != "":
			return alt_err
		var off: Variant = d.get("flip_offset", 0)
		if not _is_int(off) or int(off) < 0 or int(off) > 1200:
			return "flip_offset must be 0..1200"
		out["alt"] = [String(d["alt"][0]), int(d["alt"][1])]
		out["flip"] = int(d["flip"])
		out["flip_offset"] = int(off)
	if d.has("golden"):
		if typeof(d["golden"]) != TYPE_BOOL:
			return "golden must be true or false"
		if d["golden"]:
			out["golden"] = true
	return out

static func _op_error(p: Variant) -> String:
	if typeof(p) != TYPE_ARRAY or (p as Array).size() != 2 or not (p[0] in BattleRules.OPS) or not _is_int(p[1]):
		return "panel must be [op, n] with op in add/sub/mul/div"
	var n: int = int(p[1])
	# add/sub reach past 100 with big armies (ADR-0020 sub grows with the army); mul/div stay small.
	var n_max: int = 100 if (p[0] == "mul" or p[0] == "div") else 1000
	if n < 1 or n > n_max or ((p[0] == "mul" or p[0] == "div") and n < 2):
		return "panel n out of range"
	return ""

static func _is_int(v: Variant) -> bool:
	return (typeof(v) == TYPE_INT) or (typeof(v) == TYPE_FLOAT and float(v) == floorf(float(v)) and absf(float(v)) < 1e9)
