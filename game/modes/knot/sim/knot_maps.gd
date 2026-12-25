class_name KnotMaps extends RefCounted
## The three hand-written knots (rule 1). Pure data plus the seed draw.
## nodes: [x, z, kind]. edges: [a, b]. gate slot: {edge, at (permille from node a), good, options
## [[op, n, pips]]}. crate slot: {node, values}. The seed picks one option per slot.
##
## Why every route meets a good and a bad gate: each map has one "good cut" and one "bad cut", a set
## of roads that separates the camps, with a gate of that polarity on every road of the cut. Any
## walk between the camps crosses both cuts. test_knot_maps.gd checks it by enumerating routes.

const COUNT: int = 3

const J: int = KnotRules.NODE_JUNCTION
const BC: int = KnotRules.NODE_BLUE_CAMP
const RC: int = KnotRules.NODE_RED_CAMP
const ST: int = KnotRules.NODE_STUMP
const SP: int = KnotRules.NODE_SPUR

const ADD: int = KnotRules.OP_ADD
const SUB: int = KnotRules.OP_SUB
const MUL: int = KnotRules.OP_MUL
const DIV: int = KnotRules.OP_DIV

## Map 0, "Hourglass": red comes down the spine through the stump. Good gates near home, bad gates
## above the waist, so the early game is a race for the home multipliers.
const HOURGLASS: Dictionary = {
	"name": "Hourglass",
	"nodes": [
		[7000, 500, BC], [2600, 5200, J], [11200, 4800, J], [6800, 8200, J],
		[1800, 11800, J], [7400, 13400, ST], [12200, 11200, J], [2400, 18200, J],
		[6600, 18800, J], [11600, 17600, J], [3800, 24400, J], [10200, 23800, J],
		[7000, 29500, RC], [200, 8200, SP], [13900, 14000, SP],
	],
	"edges": [
		[0, 1], [0, 2], [0, 3], [1, 3], [1, 4], [2, 6], [3, 5], [4, 5], [6, 5], [4, 7], [6, 9],
		[5, 8], [7, 8], [9, 8], [7, 10], [9, 11], [8, 10], [8, 11], [10, 12], [11, 12], [1, 13], [6, 14],
	],
	"gates": [
		{"edge": 4, "at": 520, "good": true, "options": [[MUL, 2, 1], [ADD, 10, 2], [ADD, 8, 3]]},
		{"edge": 6, "at": 480, "good": true, "options": [[ADD, 8, 2], [ADD, 6, 3], [MUL, 2, 1]]},
		{"edge": 5, "at": 500, "good": true, "options": [[ADD, 12, 1], [MUL, 2, 2], [ADD, 8, 2]]},
		{"edge": 9, "at": 450, "good": false, "options": [[DIV, 2, 2], [SUB, 8, 2], [DIV, 3, 1]]},
		{"edge": 11, "at": 500, "good": false, "options": [[DIV, 2, 3], [SUB, 6, 3], [DIV, 2, 2]]},
		{"edge": 10, "at": 550, "good": false, "options": [[SUB, 10, 2], [DIV, 2, 1], [DIV, 3, 2]]},
		{"edge": 18, "at": 500, "good": true, "options": [[MUL, 2, 1], [ADD, 14, 1], [MUL, 3, 1]]},
		{"edge": 19, "at": 500, "good": false, "options": [[SUB, 6, 2], [DIV, 2, 1], [SUB, 12, 1]]},
	],
	"crates": [
		{"node": 13, "values": [6, 8, 6]},
		{"node": 14, "values": [10, 8, 12]},
		{"node": 7, "values": [8, 12, 10]},
	],
}

## Map 1, "Twin Rails": a ladder. Red takes the east rail; the stump is the hub of the centre cross,
## off both rails, so it only earns its keep when the flag baits a wave onto it. Bad gates near home
## (a moat with pips), good gates near the red camp (burn them or red grows).
const TWIN_RAILS: Dictionary = {
	"name": "Twin Rails",
	"nodes": [
		[7000, 400, BC], [3000, 4800, J], [11000, 5200, J], [2400, 10400, J],
		[11600, 10800, J], [7000, 13500, ST], [3200, 16000, J], [10800, 16400, J],
		[2600, 21600, J], [11400, 22000, J], [4000, 26400, J], [10000, 26000, J],
		[7000, 29600, RC], [200, 13200, SP], [13800, 19000, SP],
	],
	"edges": [
		[0, 1], [0, 2], [1, 2], [1, 3], [2, 4], [3, 5], [4, 5], [3, 6], [4, 7], [6, 5], [7, 5],
		[6, 8], [7, 9], [8, 9], [8, 10], [9, 11], [10, 11], [10, 12], [11, 12], [3, 13], [7, 14],
	],
	"gates": [
		{"edge": 3, "at": 500, "good": false, "options": [[SUB, 4, 3], [DIV, 2, 2], [SUB, 6, 2]]},
		{"edge": 4, "at": 520, "good": false, "options": [[DIV, 2, 3], [SUB, 8, 2], [DIV, 2, 2]]},
		{"edge": 11, "at": 480, "good": true, "options": [[MUL, 2, 1], [ADD, 12, 2], [MUL, 2, 2]]},
		{"edge": 12, "at": 500, "good": true, "options": [[ADD, 10, 2], [MUL, 2, 1], [ADD, 8, 3]]},
		{"edge": 5, "at": 500, "good": true, "options": [[ADD, 8, 2], [ADD, 6, 3], [MUL, 2, 1]]},
		{"edge": 10, "at": 450, "good": false, "options": [[DIV, 2, 2], [DIV, 3, 1], [SUB, 10, 2]]},
		{"edge": 9, "at": 500, "good": false, "options": [[SUB, 6, 2], [DIV, 2, 1], [SUB, 8, 2]]},
	],
	"crates": [
		{"node": 13, "values": [8, 6, 8]},
		{"node": 14, "values": [12, 10, 10]},
		{"node": 8, "values": [6, 8, 10]},
	],
}

## Map 2, "Three Fingers": three rails with rungs; red takes the west rail. The stump is a knob off
## the west rail, a sniper nest raids walk past without touching unless the flag pulls them in.
const THREE_FINGERS: Dictionary = {
	"name": "Three Fingers",
	"nodes": [
		[6500, 300, BC], [1800, 6000, J], [6800, 6600, J], [12200, 5400, J],
		[1200, 12600, J], [6000, 12800, J], [11800, 11800, J], [2200, 19000, J],
		[7400, 18600, J], [12000, 18400, J], [4000, 24800, J], [10200, 25000, J],
		[7200, 29600, RC], [13900, 14600, SP], [9600, 9400, SP], [4200, 15800, ST],
	],
	"edges": [
		[0, 1], [0, 3], [1, 2], [2, 3], [1, 4], [2, 5], [3, 6], [4, 5], [5, 6], [4, 7], [5, 8],
		[6, 9], [7, 8], [8, 9], [7, 10], [8, 10], [8, 11], [9, 11], [10, 12], [11, 12],
		[6, 13], [2, 14], [7, 15],
	],
	"gates": [
		{"edge": 4, "at": 500, "good": true, "options": [[ADD, 8, 2], [MUL, 2, 1], [ADD, 10, 2]]},
		{"edge": 5, "at": 520, "good": true, "options": [[MUL, 2, 1], [ADD, 6, 3], [ADD, 12, 1]]},
		{"edge": 6, "at": 480, "good": true, "options": [[ADD, 10, 2], [ADD, 8, 3], [MUL, 2, 2]]},
		{"edge": 9, "at": 500, "good": false, "options": [[DIV, 2, 2], [SUB, 8, 2], [DIV, 2, 3]]},
		{"edge": 10, "at": 450, "good": false, "options": [[SUB, 6, 3], [DIV, 3, 1], [DIV, 2, 2]]},
		{"edge": 11, "at": 550, "good": false, "options": [[DIV, 2, 1], [SUB, 10, 2], [DIV, 3, 2]]},
		{"edge": 18, "at": 500, "good": true, "options": [[ADD, 14, 1], [MUL, 2, 1], [MUL, 3, 1]]},
		{"edge": 19, "at": 500, "good": false, "options": [[SUB, 8, 1], [DIV, 2, 1], [SUB, 6, 2]]},
	],
	"crates": [
		{"node": 13, "values": [10, 12, 8]},
		{"node": 14, "values": [6, 6, 8]},
		{"node": 9, "values": [8, 10, 12]},
	],
}


static func data(map_id: int) -> Dictionary:
	match posmod(map_id, COUNT):
		0:
			return HOURGLASS
		1:
			return TWIN_RAILS
	return THREE_FINGERS


## Builds the graph of a map dictionary (or of a fixture's {"nodes", "edges"}), tables included.
static func build_graph(map: Dictionary) -> RoadGraph:
	var g: RoadGraph = RoadGraph.new()
	for n: Array in map["nodes"]:
		g.add_node(int(n[0]), int(n[1]), int(n[2]))
	for e: Array in map["edges"]:
		g.add_edge(int(e[0]), int(e[1]))
	g.build_tables()
	return g


## The gates and crates of one run: one option per slot, drawn with the run's generator in slot order.
## Returns {"gates": [[edge, pos, op, n, pips]], "crates": [[node, value]]}.
static func draw(map: Dictionary, graph: RoadGraph, rng: Xorshift32) -> Dictionary:
	var gates: Array = []
	for slot: Dictionary in map["gates"]:
		var options: Array = slot["options"]
		var pick: Array = options[rng.next() % options.size()]
		var edge: int = int(slot["edge"])
		gates.append([edge, graph.edge_len[edge] * int(slot["at"]) / 1000, int(pick[0]), int(pick[1]), int(pick[2])])
	var crates: Array = []
	for slot: Dictionary in map["crates"]:
		var values: Array = slot["values"]
		crates.append([int(slot["node"]), int(values[rng.next() % values.size()])])
	return {"gates": gates, "crates": crates}


static func find_kind(graph: RoadGraph, kind: int) -> int:
	return graph.node_kind.find(kind)
