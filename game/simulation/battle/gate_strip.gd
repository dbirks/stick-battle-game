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

func _init(p_id: int, p_z: int, p_wave: int) -> void:
	id = p_id
	z = p_z
	wave = p_wave

## Builds k equal panels from [[op, n], ...] per the contract's panel geometry.
static func make(p_id: int, p_z: int, p_wave: int, specs: Array) -> GateStrip:
	var strip := GateStrip.new(p_id, p_z, p_wave)
	var k: int = specs.size()
	for j: int in k:
		var spec: Array = specs[j]
		strip.panels.append(GatePanel.new(j * BattleRules.TRACK_W / k, (j + 1) * BattleRules.TRACK_W / k, String(spec[0]), int(spec[1])))
	strip.ally_seen.resize(k)
	strip.enemy_seen.resize(k)
	return strip

## Index of the panel whose [x0, x1) holds x; x < 0 is the first panel, x >= TRACK_W the last.
func panel_index(x: int) -> int:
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
	return {"id": id, "z": z, "wave": wave, "ally_crossed": ally_crossed, "ally_seen": Array(ally_seen), "enemy_seen": Array(enemy_seen), "panels": rows}
