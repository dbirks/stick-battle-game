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

## Index of the route sign the army at squad_x heads for. Signs are drawn in equal widths over the
## track, but the choice maps the army's playable range [half_w, TRACK_W - half_w] onto them, so a
## wide army still reaches the outer signs with a full share of thumb travel (review 2026-12-24).
func route_index_at(x: int, half_w: int = 0) -> int:
	var k: int = routes.size()
	var span: int = BattleRules.TRACK_W - 2 * half_w
	if span <= 0:
		return (k - 1) / 2 if k % 2 == 1 else k / 2
	return clampi((x - half_w) * k / span, 0, k - 1) if x >= half_w else 0

func row() -> Array:
	return [id, z, routes.duplicate()]
