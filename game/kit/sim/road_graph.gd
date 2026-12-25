class_name RoadGraph extends RefCounted
## A static road network shared by the road modes (docs/contracts/modes.md "RoadGraph").
## Integers only: 1000 units = 1 m, x runs across the map, z runs up it (north is +z).
## A road is a straight edge between two nodes; a position on a road is (edge, pos) with
## pos in [0, len] measured from node `a`. Deterministic: ties break toward the lower id.

const INF: int = 1 << 30

var node_x: PackedInt32Array = PackedInt32Array()
var node_z: PackedInt32Array = PackedInt32Array()
var node_kind: PackedInt32Array = PackedInt32Array()
var edge_a: PackedInt32Array = PackedInt32Array()
var edge_b: PackedInt32Array = PackedInt32Array()
var edge_len: PackedInt32Array = PackedInt32Array()
## Per node: its edge ids in ascending order.
var adj: Array[PackedInt32Array] = []

var _dist: PackedInt32Array = PackedInt32Array()
var _next: PackedInt32Array = PackedInt32Array()
var _blocked: PackedByteArray = PackedByteArray()


func node_count() -> int:
	return node_x.size()


func edge_count() -> int:
	return edge_a.size()


func add_node(x: int, z: int, kind: int = 0) -> int:
	node_x.append(x)
	node_z.append(z)
	node_kind.append(kind)
	adj.append(PackedInt32Array())
	return node_x.size() - 1


## Adds an undirected road; its length is the rounded-down straight distance, at least 1.
func add_edge(a: int, b: int) -> int:
	var id: int = edge_a.size()
	edge_a.append(a)
	edge_b.append(b)
	var dx: int = node_x[b] - node_x[a]
	var dz: int = node_z[b] - node_z[a]
	edge_len.append(maxi(1, isqrt(dx * dx + dz * dz)))
	adj[a].append(id)
	adj[b].append(id)
	return id


static func isqrt(v: int) -> int:
	if v <= 0:
		return 0
	var r: int = int(sqrt(float(v)))
	while r * r > v:
		r -= 1
	while (r + 1) * (r + 1) <= v:
		r += 1
	return r


func other(edge: int, node: int) -> int:
	return edge_b[edge] if edge_a[edge] == node else edge_a[edge]


func is_blocked(edge: int) -> bool:
	return edge < _blocked.size() and _blocked[edge] != 0


## The point at `pos` along the edge, measured from node a.
func edge_point(edge: int, pos: int) -> Vector2i:
	var a: int = edge_a[edge]
	var b: int = edge_b[edge]
	var l: int = edge_len[edge]
	var p: int = clampi(pos, 0, l)
	return Vector2i(node_x[a] + (node_x[b] - node_x[a]) * p / l, node_z[a] + (node_z[b] - node_z[a]) * p / l)


## Direction of travel along the edge leaving `from_node` (not normalised).
func edge_dir(edge: int, from_node: int) -> Vector2i:
	var to: int = other(edge, from_node)
	return Vector2i(node_x[to] - node_x[from_node], node_z[to] - node_z[from_node])


## (Re)builds the all-pairs tables. `blocked[edge] != 0` removes that road (a fallen bridge).
func build_tables(blocked: PackedByteArray = PackedByteArray()) -> void:
	var n: int = node_count()
	_blocked = blocked.duplicate()
	_dist = PackedInt32Array()
	_dist.resize(n * n)
	_dist.fill(INF)
	_next = PackedInt32Array()
	_next.resize(n * n)
	_next.fill(-1)
	# One Dijkstra per target, so _next[from * n + target] is the first edge to take from `from`.
	for target: int in n:
		var done: PackedByteArray = PackedByteArray()
		done.resize(n)
		_dist[target * n + target] = 0
		for _round: int in n:
			var best: int = -1
			var best_d: int = INF
			for v: int in n:
				if done[v] == 0 and _dist[v * n + target] < best_d:
					best_d = _dist[v * n + target]
					best = v
			if best == -1:
				break
			done[best] = 1
			for e: int in adj[best]:
				if is_blocked(e):
					continue
				var u: int = other(e, best)
				var nd: int = best_d + edge_len[e]
				var cur: int = _dist[u * n + target]
				if nd < cur or (nd == cur and _next[u * n + target] > e):
					_dist[u * n + target] = nd
					_next[u * n + target] = e


## Shortest road distance between two nodes, or INF when unreachable.
func dist(a: int, b: int) -> int:
	return _dist[a * node_count() + b]


## First edge on the shortest route from `from_node` to `to_node`; -1 when there or unreachable.
func next_edge(from_node: int, to_node: int) -> int:
	return _next[from_node * node_count() + to_node]


## The edges of the shortest route between two nodes, in travel order (empty when none).
func route(from_node: int, to_node: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var at: int = from_node
	while at != to_node:
		var e: int = next_edge(at, to_node)
		if e == -1:
			return PackedInt32Array()
		out.append(e)
		at = other(e, at)
	return out


## Shortest distance from a road position to a node.
func dist_to_node(edge: int, pos: int, node: int) -> int:
	var via_a: int = pos + dist(edge_a[edge], node)
	var via_b: int = edge_len[edge] - pos + dist(edge_b[edge], node)
	return mini(mini(via_a, via_b), INF)


## Shortest distance between two road positions (along the road when they share one).
func path_dist(e1: int, p1: int, e2: int, p2: int) -> int:
	var best: int = INF
	if e1 == e2:
		best = absi(p1 - p2)
	var a1: int = edge_a[e1]
	var b1: int = edge_b[e1]
	var to_a2: int = mini(p1 + dist(a1, edge_a[e2]), edge_len[e1] - p1 + dist(b1, edge_a[e2]))
	var to_b2: int = mini(p1 + dist(a1, edge_b[e2]), edge_len[e1] - p1 + dist(b1, edge_b[e2]))
	best = mini(best, mini(to_a2 + p2, to_b2 + edge_len[e2] - p2))
	return mini(best, INF)


## The node to head for first when travelling from a road position to another: edge_a or edge_b of e1,
## or -1 when the target is on the same road and nearer along it (then just walk toward p2).
func first_node_toward(e1: int, p1: int, e2: int, p2: int) -> int:
	var total: int = path_dist(e1, p1, e2, p2)
	if e1 == e2 and absi(p1 - p2) == total:
		return -1
	var a1: int = edge_a[e1]
	var via_a: int = p1 + mini(dist(a1, edge_a[e2]) + p2, dist(a1, edge_b[e2]) + edge_len[e2] - p2)
	return a1 if via_a == total else edge_b[e1]


## Steering: the unblocked edge at `node` whose direction best matches (dir_x, dir_z); -1 when none
## points within 90 degrees. `exclude_edge` (the road you arrived on) is only chosen when it is the
## sole match. Compares cosines exactly by cross-multiplying, so no floats.
func pick_edge(node: int, dir_x: int, dir_z: int, exclude_edge: int = -1) -> int:
	var best: int = -1
	var best_dot: int = 0
	var best_len: int = 1
	var fallback: int = -1
	for e: int in adj[node]:
		if is_blocked(e):
			continue
		var d: Vector2i = edge_dir(e, node)
		var dot: int = d.x * dir_x + d.y * dir_z
		if dot <= 0:
			continue
		if e == exclude_edge:
			fallback = e
			continue
		# dot / len(e) > best_dot / best_len  <=>  dot * best_len > best_dot * len(e)
		if best == -1 or dot * best_len > best_dot * edge_len[e]:
			best = e
			best_dot = dot
			best_len = edge_len[e]
	return best if best != -1 else fallback


## Canonical rows for hashing and fixtures: {"nodes": [[x, z, kind]], "edges": [[a, b, len]]}.
func canonical() -> Dictionary:
	var nodes: Array = []
	for i: int in node_count():
		nodes.append([node_x[i], node_z[i], node_kind[i]])
	var edges: Array = []
	for e: int in edge_count():
		edges.append([edge_a[e], edge_b[e], edge_len[e]])
	return {"nodes": nodes, "edges": edges}
