class_name TrekMapGen extends RefCounted
## Seeded trail maps for Switchback Hunt (docs/modes/trek.md rule 1) and their validator.
## A map is plain data, the same shape a fixture may carry:
##   {"nodes": [[x, z, kind, row]], "edges": [[a, b, rope]], "gates": [[edge, op, n]],
##    "patrols": [[edge, count, pos, dir]], "camp": id, "beacon": id, "rows": n, "attempts": n}
## Nodes are ordered by row, then left to right; the camp is node 0 and the Beacon the last node.


## The map of `map_seed` with `rows` rows. Retries with the next draws of the same stream until the
## validator accepts; "attempts" is how many it took (0 marks the plain ladder fallback).
static func generate(map_seed: int, rows: int = TrekRules.ROWS) -> Dictionary:
	var rng: Xorshift32 = Xorshift32.new((map_seed * 2654435761 + 0x5bd1e995) & Xorshift32.MASK)
	# Small seeds leave xorshift's first outputs correlated; burn them.
	for _i: int in 8:
		rng.next()
	for attempt: int in TrekRules.GEN_ATTEMPTS:
		var m: Dictionary = _attempt(rng, rows)
		if not m.is_empty() and validate(m) == "":
			m["attempts"] = attempt + 1
			return m
	var ladder: Dictionary = _ladder(rows)
	ladder["attempts"] = 0
	return ladder


## "" when the map obeys rule 1, else the first reason it does not.
static func validate(m: Dictionary) -> String:
	var g: RoadGraph = build_graph(m)
	var n: int = g.node_count()
	var camp: int = int(m["camp"])
	var beacon: int = int(m["beacon"])
	g.build_tables()
	for v: int in n:
		if g.dist(camp, v) >= RoadGraph.INF:
			return "junction %d is cut off" % v
	var fork: String = narrow_fork(g)
	if fork != "":
		return fork
	var nodes: Array = m["nodes"]
	var edges: Array = m["edges"]
	# Without its rope bridges the map must still climb: every junction below the Beacon has a
	# plain trail to the next row, so a bridge is never the only way up.
	var has_up: PackedByteArray = PackedByteArray()
	has_up.resize(n)
	var ropes: int = 0
	for e: Array in edges:
		var ra: int = int(nodes[int(e[0])][3])
		var rb: int = int(nodes[int(e[1])][3])
		if int(e[2]) != 0:
			ropes += 1
			if absi(ra - rb) != 2:
				return "a rope bridge must skip exactly one row"
			continue
		if absi(ra - rb) != 1:
			return "a trail must join neighbouring rows"
		has_up[int(e[0]) if ra < rb else int(e[1])] = 1
	for v: int in n:
		if v != beacon and has_up[v] == 0:
			return "junction %d has no trail up" % v
	if ropes != TrekRules.ROPE_BRIDGES:
		return "needs %d rope bridges" % TrekRules.ROPE_BRIDGES
	var rings: int = 0
	var patches: int = 0
	var route: PackedByteArray = _route_nodes(g, camp, beacon)
	for v: int in n:
		var kind: int = int(nodes[v][2])
		if kind == TrekRules.RING:
			rings += 1
		elif kind == TrekRules.PATCH:
			patches += 1
			if route[v] != 0:
				return "a recruit patch sits on the shortest route"
	if rings != TrekRules.WATCH_RINGS or patches != TrekRules.RECRUIT_PATCHES:
		return "needs %d watch rings and %d recruit patches" % [TrekRules.WATCH_RINGS, TrekRules.RECRUIT_PATCHES]
	var patrols: int = (m["patrols"] as Array).size()
	if patrols < TrekRules.PATROLS_MIN or patrols > TrekRules.PATROLS_MAX:
		return "needs 2 or 3 patrols"
	return ""


## A RoadGraph (no tables) from a map dictionary.
static func build_graph(m: Dictionary) -> RoadGraph:
	var g: RoadGraph = RoadGraph.new()
	for nd: Array in m["nodes"]:
		g.add_node(int(nd[0]), int(nd[1]), int(nd[2]))
	for e: Array in m["edges"]:
		g.add_edge(int(e[0]), int(e[1]))
	return g


## "" when no two trails at one junction are closer than 35 degrees, else which junction fails.
static func narrow_fork(g: RoadGraph) -> String:
	for v: int in g.node_count():
		var es: PackedInt32Array = g.adj[v]
		for i: int in es.size():
			var d1: Vector2i = g.edge_dir(es[i], v)
			for j: int in range(i + 1, es.size()):
				var d2: Vector2i = g.edge_dir(es[j], v)
				if too_close(d1.x, d1.y, d2.x, d2.y):
					return "fork at junction %d is narrower than 35 degrees" % v
	return ""


## True when the two directions are less than 35 degrees apart. Exact integers: compares
## cos^2 by cross-multiplying, on decimetres so the products fit in 64 bits.
static func too_close(ax: int, az: int, bx: int, bz: int) -> bool:
	var ux: int = _tenth(ax)
	var uz: int = _tenth(az)
	var vx: int = _tenth(bx)
	var vz: int = _tenth(bz)
	var dot: int = ux * vx + uz * vz
	if dot <= 0:
		return false
	return dot * dot * 10000 > TrekRules.FORK_COS2_E4 * (ux * ux + uz * uz) * (vx * vx + vz * vz)


# Division that never has a negative dividend.
static func _tenth(v: int) -> int:
	return v / 10 if v >= 0 else -((-v) / 10)


static func _r(rng: Xorshift32, n: int) -> int:
	return rng.next() % n


static func _attempt(rng: Xorshift32, rows: int) -> Dictionary:
	var sizes: PackedInt32Array = PackedInt32Array()
	sizes.resize(rows)
	for r: int in rows:
		sizes[r] = 2 + _r(rng, 2)
	sizes[0] = 1
	# The camp has two trails at most, so the first row above it has two junctions.
	sizes[1] = 2
	sizes[rows - 1] = 1
	var nodes: Array = []
	var row_first: PackedInt32Array = PackedInt32Array()
	var z: int = 0
	for r: int in rows:
		row_first.append(nodes.size())
		var k: int = sizes[r]
		for i: int in k:
			var x: int = TrekRules.MAP_W / 2
			var nz: int = z
			if k > 1:
				# Lane centres spread over the map width, away from its borders.
				x = TrekRules.MAP_W * (2 * i + 1) / (2 * k) + (i * 2 - (k - 1)) * 400
				x += _r(rng, 2 * TrekRules.JITTER_X + 1) - TrekRules.JITTER_X
				nz += _r(rng, 2 * TrekRules.JITTER_Z + 1)
			nodes.append([clampi(x, 600, TrekRules.MAP_W - 600), nz, TrekRules.PLAIN, r])
		# Junction jitter can stretch or squeeze a gap by 2 * JITTER_Z; the base gap leaves room for it.
		z += TrekRules.ROW_GAP_MIN + 2 * TrekRules.JITTER_Z + _r(rng, TrekRules.ROW_GAP_MAX - TrekRules.ROW_GAP_MIN - 4 * TrekRules.JITTER_Z + 1)
	nodes[0][2] = TrekRules.CAMP
	nodes[nodes.size() - 1][2] = TrekRules.BEACON
	var edges: Array = []
	for r: int in rows - 1:
		var link: PackedInt32Array = _pick_link(rng, nodes, row_first[r], sizes[r], row_first[r + 1], sizes[r + 1])
		if link.is_empty():
			return {}
		for code: int in link:
			edges.append([row_first[r] + code / 8, row_first[r + 1] + code % 8, 0])
	if not _add_ropes(rng, nodes, edges, rows):
		return {}
	var m: Dictionary = {"nodes": nodes, "edges": edges, "gates": [], "patrols": [],
		"camp": 0, "beacon": nodes.size() - 1, "rows": rows}
	if not _place_kinds(rng, m):
		return {}
	_draw_gates(rng, m)
	_draw_patrols(rng, m)
	return m


## Every non-crossing way to join a row of m junctions to a row of n: a monotone staircase from
## (0, 0) to (m-1, n-1), so each junction below links up and each above is reached. A junction
## links to at most two above. Pairs are coded i * 8 + j.
static func staircases(m: int, n: int) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	_stair(m, n, 0, 0, 1, PackedInt32Array([0]), out)
	return out


static func _stair(m: int, n: int, i: int, j: int, out_deg: int, path: PackedInt32Array, out: Array[PackedInt32Array]) -> void:
	if i == m - 1 and j == n - 1:
		out.append(path)
		return
	if j + 1 < n and out_deg < 2:
		var p1: PackedInt32Array = path.duplicate()
		p1.append(i * 8 + j + 1)
		_stair(m, n, i, j + 1, out_deg + 1, p1, out)
	if i + 1 < m:
		var p2: PackedInt32Array = path.duplicate()
		p2.append((i + 1) * 8 + j)
		_stair(m, n, i + 1, j, 1, p2, out)
	if i + 1 < m and j + 1 < n:
		var p3: PackedInt32Array = path.duplicate()
		p3.append((i + 1) * 8 + j + 1)
		_stair(m, n, i + 1, j + 1, 1, p3, out)


## One staircase whose forks (up from a junction, and down into one) are all at least 35 degrees
## wide; mostly one with the most trails, so there are forks to choose between. Empty when none.
static func _pick_link(rng: Xorshift32, nodes: Array, lo: int, m: int, hi: int, n: int) -> PackedInt32Array:
	var good: Array[PackedInt32Array] = []
	var most: int = 0
	for link: PackedInt32Array in staircases(m, n):
		if _link_ok(nodes, lo, hi, link):
			good.append(link)
			most = maxi(most, link.size())
	if good.is_empty():
		return PackedInt32Array()
	if _r(rng, 4) != 0:
		var rich: Array[PackedInt32Array] = []
		for link: PackedInt32Array in good:
			if link.size() == most:
				rich.append(link)
		good = rich
	return good[_r(rng, good.size())]


static func _link_ok(nodes: Array, lo: int, hi: int, link: PackedInt32Array) -> bool:
	for p: int in link.size():
		for q: int in range(p + 1, link.size()):
			var a1: int = lo + link[p] / 8
			var b1: int = hi + link[p] % 8
			var a2: int = lo + link[q] / 8
			var b2: int = hi + link[q] % 8
			if a1 == a2 and _pair_close(nodes, a1, b1, b2):
				return false
			if b1 == b2 and _pair_close(nodes, b1, a1, a2):
				return false
	return true


static func _pair_close(nodes: Array, at: int, to1: int, to2: int) -> bool:
	return too_close(int(nodes[to1][0]) - int(nodes[at][0]), int(nodes[to1][1]) - int(nodes[at][1]),
		int(nodes[to2][0]) - int(nodes[at][0]), int(nodes[to2][1]) - int(nodes[at][1]))


## Adds the rope bridges: diagonals that skip one row, cross no trail, pass clear of every other
## junction and open at least 35 degrees from the trails at both ends. False when the map has no
## room for them.
static func _add_ropes(rng: Xorshift32, nodes: Array, edges: Array, rows: int) -> bool:
	var cands: Array[Vector2i] = []
	for u: int in nodes.size():
		var ru: int = int(nodes[u][3])
		if ru < TrekRules.ROPE_FROM_ROW or ru + 2 > rows - 2:
			continue
		for v: int in nodes.size():
			if int(nodes[v][3]) == ru + 2 and _rope_ok(nodes, edges, u, v):
				cands.append(Vector2i(u, v))
	var picked: Array[Vector2i] = []
	while picked.size() < TrekRules.ROPE_BRIDGES and not cands.is_empty():
		var c: Vector2i = cands[_r(rng, cands.size())]
		picked.append(c)
		var rc: int = int(nodes[c.x][3])
		var rest: Array[Vector2i] = []
		for o: Vector2i in cands:
			# Bridges never overlap in rows, so each is its own decision.
			if absi(int(nodes[o.x][3]) - rc) >= 2:
				rest.append(o)
		cands = rest
	if picked.size() < TrekRules.ROPE_BRIDGES:
		return false
	picked.sort()
	for c: Vector2i in picked:
		edges.append([c.x, c.y, 1])
	return true


static func _rope_ok(nodes: Array, edges: Array, u: int, v: int) -> bool:
	var ux: int = int(nodes[u][0])
	var uz: int = int(nodes[u][1])
	var vx: int = int(nodes[v][0])
	var vz: int = int(nodes[v][1])
	for e: Array in edges:
		var a: int = int(e[0])
		var b: int = int(e[1])
		if a == u or b == u:
			var o: int = b if a == u else a
			if too_close(vx - ux, vz - uz, int(nodes[o][0]) - ux, int(nodes[o][1]) - uz):
				return false
		elif a == v or b == v:
			var o2: int = b if a == v else a
			if too_close(ux - vx, uz - vz, int(nodes[o2][0]) - vx, int(nodes[o2][1]) - vz):
				return false
		elif _crosses(ux, uz, vx, vz, int(nodes[a][0]), int(nodes[a][1]), int(nodes[b][0]), int(nodes[b][1])):
			return false
	for w: int in nodes.size():
		if w != u and w != v and _near_segment(int(nodes[w][0]), int(nodes[w][1]), ux, uz, vx, vz, TrekRules.ROPE_CLEARANCE):
			return false
	return true


static func _side(ax: int, az: int, bx: int, bz: int, px: int, pz: int) -> int:
	return signi((bx - ax) * (pz - az) - (bz - az) * (px - ax))


static func _crosses(ax: int, az: int, bx: int, bz: int, cx: int, cz: int, dx: int, dz: int) -> bool:
	var s1: int = _side(ax, az, bx, bz, cx, cz)
	var s2: int = _side(ax, az, bx, bz, dx, dz)
	var s3: int = _side(cx, cz, dx, dz, ax, az)
	var s4: int = _side(cx, cz, dx, dz, bx, bz)
	return s1 * s2 <= 0 and s3 * s4 <= 0


static func _near_segment(px: int, pz: int, ax: int, az: int, bx: int, bz: int, reach: int) -> bool:
	var abx: int = bx - ax
	var abz: int = bz - az
	var apx: int = px - ax
	var apz: int = pz - az
	var len2: int = abx * abx + abz * abz
	var dot: int = apx * abx + apz * abz
	if dot <= 0:
		return apx * apx + apz * apz < reach * reach
	if dot >= len2:
		return (px - bx) * (px - bx) + (pz - bz) * (pz - bz) < reach * reach
	var cross: int = abx * apz - abz * apx
	return cross * cross < reach * reach * len2


static func _route_nodes(g: RoadGraph, camp: int, beacon: int) -> PackedByteArray:
	var on: PackedByteArray = PackedByteArray()
	on.resize(g.node_count())
	var at: int = camp
	on[at] = 1
	for e: int in g.route(camp, beacon):
		at = g.other(e, at)
		on[at] = 1
	return on


## Watch rings and recruit patches. Patches go off the shortest camp-to-Beacon route, so a
## detour is what they cost. Each lot is spread over different rows where it can be.
static func _place_kinds(rng: Xorshift32, m: Dictionary) -> bool:
	var nodes: Array = m["nodes"]
	var rows: int = int(m["rows"])
	var g: RoadGraph = build_graph(m)
	g.build_tables()
	var route: PackedByteArray = _route_nodes(g, int(m["camp"]), int(m["beacon"]))
	var off: PackedInt32Array = PackedInt32Array()
	for v: int in nodes.size():
		var r: int = int(nodes[v][3])
		if r >= 1 and r <= rows - 2 and route[v] == 0:
			off.append(v)
	var patches: PackedInt32Array = _spread(rng, nodes, off, TrekRules.RECRUIT_PATCHES)
	if patches.size() < TrekRules.RECRUIT_PATCHES:
		return false
	for v: int in patches:
		nodes[v][2] = TrekRules.PATCH
	var plain: PackedInt32Array = PackedInt32Array()
	for v: int in nodes.size():
		var r2: int = int(nodes[v][3])
		if r2 >= 2 and r2 <= rows - 2 and int(nodes[v][2]) == TrekRules.PLAIN:
			plain.append(v)
	var rings: PackedInt32Array = _spread(rng, nodes, plain, TrekRules.WATCH_RINGS)
	if rings.size() < TrekRules.WATCH_RINGS:
		return false
	for v: int in rings:
		nodes[v][2] = TrekRules.RING
	return true


## Up to `want` junctions from `pool`, drawn at random, different rows first.
static func _spread(rng: Xorshift32, nodes: Array, pool: PackedInt32Array, want: int) -> PackedInt32Array:
	var left: PackedInt32Array = pool.duplicate()
	var out: PackedInt32Array = PackedInt32Array()
	var used_rows: Dictionary = {}
	for pass_no: int in 2:
		while out.size() < want and not left.is_empty():
			var fresh: PackedInt32Array = PackedInt32Array()
			for v: int in left:
				if pass_no == 1 or not used_rows.has(int(nodes[v][3])):
					fresh.append(v)
			if fresh.is_empty():
				break
			var pick: int = fresh[_r(rng, fresh.size())]
			out.append(pick)
			used_rows[int(nodes[pick][3])] = true
			left.remove_at(left.find(pick))
	return out


## Rule 3. Row gap r's forced helping gate sits on its leftmost trail when r is even and its
## rightmost when r is odd, so the best line weaves. Sibling trails never offer the same trade.
static func _draw_gates(rng: Xorshift32, m: Dictionary) -> void:
	var nodes: Array = m["nodes"]
	var edges: Array = m["edges"]
	var rows: int = int(m["rows"])
	var gates: Array = []
	for r: int in rows - 1:
		var gap: Array[Vector2i] = []
		for e: int in edges.size():
			var ed: Array = edges[e]
			if int(ed[2]) == 0 and mini(int(nodes[int(ed[0])][3]), int(nodes[int(ed[1])][3])) == r:
				gap.append(Vector2i(int(nodes[int(ed[0])][0]) + int(nodes[int(ed[1])][0]), e))
		gap.sort()
		var forced: int = 0 if r % 2 == 0 else gap.size() - 1
		var div_ok: bool = r * 1000 >= TrekRules.DIV_FROM_PM * (rows - 1)
		var row_gates: Array = []
		for i: int in gap.size():
			var e2: int = gap[i].y
			var lower: int = mini(int(edges[e2][0]), int(edges[e2][1]))
			var gate: Array = []
			for _try: int in 8:
				gate = _draw_gate(rng, e2, i == forced, div_ok)
				if gate.is_empty() or not _same_trade(edges, row_gates, lower, gate):
					break
			if not gate.is_empty():
				row_gates.append(gate)
		gates.append_array(row_gates)
	m["gates"] = gates


static func _same_trade(edges: Array, row_gates: Array, lower: int, gate: Array) -> bool:
	for other: Array in row_gates:
		var oe: Array = edges[int(other[0])]
		if mini(int(oe[0]), int(oe[1])) == lower and other[1] == gate[1] and other[2] == gate[2]:
			return true
	return false


static func _draw_gate(rng: Xorshift32, edge: int, helping: bool, div_ok: bool) -> Array:
	var roll: int = _r(rng, 100)
	if not helping and _r(rng, 6) >= TrekRules.GATE_DENSITY_6:
		return []
	var add_steps: int = (TrekRules.GATE_ADD_MAX - TrekRules.GATE_ADD_MIN) / TrekRules.GATE_STEP + 1
	var sub_steps: int = (TrekRules.GATE_SUB_MAX - TrekRules.GATE_SUB_MIN) / TrekRules.GATE_STEP + 1
	if helping:
		roll = roll * 45 / 100
	if roll < 30:
		return [edge, TrekRules.ADD, TrekRules.GATE_ADD_MIN + TrekRules.GATE_STEP * _r(rng, add_steps)]
	if roll < 45:
		return [edge, TrekRules.MUL, 3 if _r(rng, 4) == 0 else 2]
	if div_ok and _r(rng, 5) < 3:
		return [edge, TrekRules.DIV, 3 if _r(rng, 3) == 0 else 2]
	return [edge, TrekRules.SUB, TrekRules.GATE_SUB_MIN + TrekRules.GATE_STEP * _r(rng, sub_steps)]


## Rule 5. Patrols pace plain trails in the middle rows, each in its own row gap; the lowest is
## small, so the first one met is a lesson and not a wall.
static func _draw_patrols(rng: Xorshift32, m: Dictionary) -> void:
	var nodes: Array = m["nodes"]
	var edges: Array = m["edges"]
	var rows: int = int(m["rows"])
	var g: RoadGraph = build_graph(m)
	var by_gap: Dictionary = {}
	for e: int in edges.size():
		var ed: Array = edges[e]
		var r: int = mini(int(nodes[int(ed[0])][3]), int(nodes[int(ed[1])][3]))
		if int(ed[2]) == 0 and r >= TrekRules.PATROL_FROM_ROW and r + 1 <= rows - 2:
			if not by_gap.has(r):
				by_gap[r] = PackedInt32Array()
			var list: PackedInt32Array = by_gap[r]
			list.append(e)
			by_gap[r] = list
	var gaps: Array = by_gap.keys()
	gaps.sort()
	var want: int = TrekRules.PATROLS_MIN + _r(rng, TrekRules.PATROLS_MAX - TrekRules.PATROLS_MIN + 1)
	var patrols: Array = []
	# The first patrol sits low on the trail; the rest are spread over what is left.
	var slots: Array = []
	if not gaps.is_empty():
		slots.append(gaps.pop_front())
	while slots.size() < want and not gaps.is_empty():
		slots.append(gaps.pop_at(_r(rng, gaps.size())))
	slots.sort()
	for i: int in slots.size():
		var list2: PackedInt32Array = by_gap[slots[i]]
		var edge: int = list2[_r(rng, list2.size())]
		var span: int = TrekRules.PATROL_MAX - TrekRules.PATROL_MIN + 1
		var count: int = TrekRules.PATROL_MIN + _r(rng, span / 3 + 1 if i == 0 else span)
		var room: int = maxi(1, g.edge_len[edge] - 2 * TrekRules.PATROL_MARGIN)
		patrols.append([edge, count, TrekRules.PATROL_MARGIN + _r(rng, room), 1 if _r(rng, 2) == 0 else -1])
	m["patrols"] = patrols


## A plain two-lane ladder that always validates: the last resort when no draw passed.
static func _ladder(rows: int) -> Dictionary:
	var nodes: Array = [[TrekRules.MAP_W / 2, 0, TrekRules.CAMP, 0]]
	var edges: Array = []
	var gap: int = (TrekRules.ROW_GAP_MIN + TrekRules.ROW_GAP_MAX) / 2
	for r: int in range(1, rows - 1):
		nodes.append([TrekRules.MAP_W / 4, r * gap, TrekRules.PLAIN, r])
		nodes.append([TrekRules.MAP_W * 3 / 4, r * gap, TrekRules.PLAIN, r])
	nodes.append([TrekRules.MAP_W / 2, (rows - 1) * gap, TrekRules.BEACON, rows - 1])
	var last: int = nodes.size() - 1
	edges.append([0, 1, 0])
	edges.append([0, 2, 0])
	for r: int in range(1, rows - 2):
		var a: int = 2 * r - 1
		edges.append([a, a + 2, 0])
		# The cross trail alternates sides so both lanes fork in turn.
		if r % 2 == 1:
			edges.append([a, a + 3, 0])
		else:
			edges.append([a + 1, a + 2, 0])
		edges.append([a + 1, a + 3, 0])
	edges.append([last - 2, last, 0])
	edges.append([last - 1, last, 0])
	var m: Dictionary = {"nodes": nodes, "edges": edges, "gates": [], "patrols": [],
		"camp": 0, "beacon": last, "rows": rows}
	var rng: Xorshift32 = Xorshift32.new(rows * 7919 + 17)
	_draw_gates(rng, m)
	_draw_patrols(rng, m)
	return m
