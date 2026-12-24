class_name RouteFork extends RefCounted
## ADR-0022: a fork in the road. Equal-width route signs across the track; the army takes the
## route under squad_x when the fork reaches ALLY_FRONT_Z.

var id: int
var z: int
var routes: Array[int] = []

func _init(p_id: int, p_z: int, p_routes: Array[int]) -> void:
	id = p_id
	z = p_z
	routes = p_routes.duplicate()

## Index of the route sign that covers x (equal widths over TRACK_W).
func route_index_at(x: int) -> int:
	var k: int = routes.size()
	return clampi(x * k / BattleRules.TRACK_W, 0, k - 1)

func row() -> Array:
	return [id, z, routes.duplicate()]
