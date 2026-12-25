class_name GateStrip extends RefCounted
## A row of panels spanning the track, moving toward -z.

var id: int
var z: int
var wave: int
var panels: Array[GatePanel] = []
## ADR-0014 per-soldier crossing: crossers seen so far per panel, per team (running counters
## that make sub/div/add apply across ticks). ally_crossed: some ally has crossed this strip.
var ally_seen: PackedInt32Array = PackedInt32Array()
var enemy_seen: PackedInt32Array = PackedInt32Array()
var ally_crossed: bool = false
## ADR-0021 (serialised only when slide or flip is used): spawn tick, slide [amp, period],
## and the tick of the first ally crossing, which freezes the slide offset and the allies' flip phase.
var spawn_tick: int = 0
var slide_amp: int = 0
var slide_period: int = 0
var ally_cross_tick: int = -1
var sabotaged: bool = false  # blitz: a sabotage was credited for this strip
## blitz: group id -> [size at its first crossing of this strip, soldiers it has lost to sub/div here],
## so sabotage is judged over all of a group's rows, not one tick of crossers.
var sab_track: Dictionary = {}

func _init(p_id: int, p_z: int, p_wave: int) -> void:
	id = p_id
	z = p_z
	wave = p_wave

## Builds k equal panels from [[op, n], ...] per the contract's panel geometry.
## A spec is [op, n] or {"op", "n", optional "alt": [op, n], "flip": period, "flip_offset": k, "golden": true}.
## ADR-0023: span_x0/span_x1 lay the panels over one branch road instead of the whole track; soldiers
## outside a narrow strip's span pass it untouched (panel_index -1).
static func make(p_id: int, p_z: int, p_wave: int, specs: Array, span_x0: int = 0,
		span_x1: int = BattleRules.TRACK_W) -> GateStrip:
	var strip := GateStrip.new(p_id, p_z, p_wave)
	var k: int = specs.size()
	var w: int = span_x1 - span_x0
	for j: int in k:
		var x0: int = span_x0 + j * w / k
		var x1: int = span_x0 + (j + 1) * w / k
		var panel: GatePanel
		if typeof(specs[j]) == TYPE_DICTIONARY:
			var d: Dictionary = specs[j]
			panel = GatePanel.new(x0, x1, String(d["op"]), int(d["n"]))
			if d.has("flip"):
				var alt: Array = d["alt"]
				panel.alt_op = String(alt[0])
				panel.alt_n = int(alt[1])
				panel.flip_period = int(d["flip"])
				panel.flip_offset = int(d.get("flip_offset", 0))
			panel.golden = bool(d.get("golden", false))
		else:
			var spec: Array = specs[j]
			panel = GatePanel.new(x0, x1, String(spec[0]), int(spec[1]))
		strip.panels.append(panel)
	strip.ally_seen.resize(k)
	strip.enemy_seen.resize(k)
	return strip

## ADR-0021 slide offset at tick: a triangle wave in [-amp, amp] over the strip's age, frozen
## at the first ally crossing. 0 for a strip without slide.
func offset_at(tick: int) -> int:
	if slide_amp <= 0 or slide_period < 2:
		return 0
	var age: int = (ally_cross_tick if ally_cross_tick >= 0 else tick) - spawn_tick
	age = maxi(age, 0)
	var p: int = age % slide_period
	var half: int = slide_period / 2
	var v: int = p if p < half else slide_period - p
	v = mini(v, half)
	return -slide_amp + 2 * slide_amp * v / half

## Panel index for x at tick, with the slide offset applied (inner boundaries move; edges don't).
func panel_index_at(x: int, tick: int) -> int:
	return panel_index(x - offset_at(tick))

## [op, n] that panel j applies to team at tick: allies use the first ally crossing's tick.
func active_op(j: int, team: int, tick: int) -> Array:
	var t: int = tick
	if team == BattleRules.ALLY and ally_cross_tick >= 0:
		t = ally_cross_tick
	return panels[j].active(maxi(0, t - spawn_tick))

func has_motion() -> bool:
	if slide_amp > 0:
		return true
	for p: GatePanel in panels:
		if p.flip_period > 0:
			return true
	return false

## Index of the panel whose [x0, x1) holds x; x < 0 is the first panel, x >= TRACK_W the last.
## ADR-0023: true when the panels cover one branch road, not the whole track.
func is_narrow() -> bool:
	return not panels.is_empty() and (panels[0].x0 > 0 or panels[panels.size() - 1].x1 < BattleRules.TRACK_W)

func panel_index(x: int) -> int:
	if is_narrow() and (x < panels[0].x0 or x >= panels[panels.size() - 1].x1):
		return -1  # beside a branch strip: passes it untouched
	if x < 0:
		return 0
	for j: int in panels.size():
		if x >= panels[j].x0 and x < panels[j].x1:
			return j
	return panels.size() - 1

func panel_at(x: int) -> GatePanel:
	for p: GatePanel in panels:
		if x >= p.x0 and x < p.x1:
			return p
	return panels[panels.size() - 1]

func canonical() -> Dictionary:
	var rows: Array = []
	for p: GatePanel in panels:
		rows.append(p.row())
	var out: Dictionary = {"id": id, "z": z, "wave": wave, "ally_crossed": ally_crossed, "ally_seen": Array(ally_seen), "enemy_seen": Array(enemy_seen), "panels": rows}
	if has_motion():
		out["spawn_tick"] = spawn_tick
		out["ally_cross_tick"] = ally_cross_tick
		if slide_amp > 0:
			out["slide"] = [slide_amp, slide_period]
	if sabotaged:
		out["sabotaged"] = true
	if not sab_track.is_empty():
		var track_rows: Array = []
		var keys: Array = sab_track.keys()
		keys.sort()
		for k: Variant in keys:
			track_rows.append([int(k), int(sab_track[k][0]), int(sab_track[k][1])])
		out["sab_track"] = track_rows
	return out
