extends GdTest


## A diamond with a tail:   3
##                         / \
##                        1   2      1 is nearer the base than 2 (left road shorter)
##                         \ /
##                          0 --- 4 (dead end to the east)
func _diamond() -> RoadGraph:
	var g: RoadGraph = RoadGraph.new()
	g.add_node(5000, 0)
	g.add_node(2000, 4000)
	g.add_node(9000, 4000)
	g.add_node(5000, 8000)
	g.add_node(9000, 0)
	g.add_edge(0, 1)  # e0 len 5000
	g.add_edge(0, 2)  # e1 len 5656
	g.add_edge(1, 3)  # e2 len 5000
	g.add_edge(2, 3)  # e3 len 5656
	g.add_edge(0, 4)  # e4 len 4000
	g.build_tables()
	return g


func test_lengths_are_integer_distances() -> void:
	var g: RoadGraph = _diamond()
	assert_eq(g.edge_len[0], 5000, "3-4-5 triangle")
	assert_eq(g.edge_len[1], 5656, "floor of 4000 * sqrt 2")
	assert_eq(g.edge_len[4], 4000, "flat road")
	assert_eq(RoadGraph.isqrt(0), 0, "isqrt 0")
	assert_eq(RoadGraph.isqrt(99), 9, "isqrt floors")
	assert_eq(RoadGraph.isqrt(100), 10, "isqrt exact")


func test_shortest_routes_and_tie_break() -> void:
	var g: RoadGraph = _diamond()
	assert_eq(g.dist(0, 3), 10000, "left side is shorter")
	assert_eq(g.next_edge(0, 3), 0, "leave by the left road")
	assert_eq(Array(g.route(4, 3)), [4, 0, 2], "dead end, base, left, top")
	assert_eq(g.next_edge(3, 3), -1, "already there")
	assert_eq(g.dist(4, 2), 4000 + 5656, "via the base")


func test_blocked_road_reroutes_and_can_disconnect() -> void:
	var g: RoadGraph = _diamond()
	var blocked: PackedByteArray = PackedByteArray()
	blocked.resize(g.edge_count())
	blocked[0] = 1
	g.build_tables(blocked)
	assert_eq(g.next_edge(0, 3), 1, "now the right road")
	assert_eq(g.dist(0, 1), 5656 + 5656 + 5000, "the long way to node 1")
	blocked[4] = 1
	g.build_tables(blocked)
	assert_eq(g.dist(0, 4), RoadGraph.INF, "cut off")
	assert_eq(g.route(0, 4).size(), 0, "no route")


func test_positions_and_path_distance() -> void:
	var g: RoadGraph = _diamond()
	assert_eq(g.edge_point(4, 1000), Vector2i(6000, 0), "1 m east of the base")
	assert_eq(g.edge_point(0, 2500), Vector2i(3500, 2000), "halfway up the left road")
	assert_eq(g.path_dist(4, 1000, 4, 3500), 2500, "same road")
	assert_eq(g.path_dist(4, 1000, 0, 2000), 3000, "through the base")
	assert_eq(g.path_dist(0, 2000, 4, 1000), 3000, "symmetric")
	assert_eq(g.dist_to_node(2, 1000, 3), 4000, "left road up to the top")
	assert_eq(g.first_node_toward(4, 1000, 0, 2000), 0, "head for the base first")
	assert_eq(g.first_node_toward(4, 1000, 4, 3000), -1, "same road: walk along it")


func test_pick_edge_follows_the_thumb() -> void:
	var g: RoadGraph = _diamond()
	assert_eq(g.pick_edge(0, -1000, 1000), 0, "up-left takes the left road")
	assert_eq(g.pick_edge(0, 1000, 1000), 1, "up-right takes the right road")
	assert_eq(g.pick_edge(0, 1000, 0), 4, "east takes the dead end")
	assert_eq(g.pick_edge(0, 0, -1000), -1, "nothing leads south")
	assert_eq(g.pick_edge(0, 1000, 100, 4), 1, "the road you came on is the last choice")
	assert_eq(g.pick_edge(4, -1000, 0, 4), 4, "a dead end turns you around")


func test_canonical_is_stable() -> void:
	var a: Dictionary = _diamond().canonical()
	var b: Dictionary = _diamond().canonical()
	assert_eq(JSON.stringify(a), JSON.stringify(b), "same build, same rows")
	assert_eq((a["nodes"] as Array).size(), 5, "nodes")
	assert_eq((a["edges"] as Array)[1], [0, 2, 5656], "edge row")
