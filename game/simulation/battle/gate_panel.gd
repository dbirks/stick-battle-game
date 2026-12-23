class_name GatePanel extends RefCounted
## One gate in a strip: covers [x0, x1) of the track (shifted by the strip's slide offset) and
## applies op n. ADR-0021 options: a flip panel alternates with alt_op alt_n every flip_period
## ticks; a golden panel works only for the first team that crosses it (claimed_team).

var x0: int
var x1: int
var op: String
var n: int
var alt_op: String = ""
var alt_n: int = 0
var flip_period: int = 0  # 0: not a flip panel
var flip_offset: int = 0
var golden: bool = false
var claimed_team: int = -1  # golden only: -1 unclaimed, else BattleRules.ALLY / ENEMY

func _init(p_x0: int, p_x1: int, p_op: String, p_n: int) -> void:
	x0 = p_x0
	x1 = p_x1
	op = p_op
	n = p_n

## [op, n] in force at age ticks after the strip spawned (age >= 0).
func active(age: int) -> Array:
	if flip_period <= 0 or ((age + flip_offset) / flip_period) % 2 == 0:
		return [op, n]
	return [alt_op, alt_n]

static func is_good(p_op: String) -> bool:
	return p_op == "add" or p_op == "mul"

func row() -> Array:
	var r: Array = [x0, x1, op, n]
	# ADR-0021: extra fields only when used, so plain panels keep their canonical shape.
	if flip_period > 0:
		r.append({"alt": [alt_op, alt_n], "flip": flip_period, "flip_offset": flip_offset})
	if golden:
		r.append({"golden": true, "claimed": claimed_team})
	return r
