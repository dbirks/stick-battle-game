class_name ArenaScenery
extends RefCounted
## Fixed-capacity, tick-driven scenery layers. Each layer is one MultiMesh;
## only instance origins are rewritten after the initial transform upload.

const NEAR_Z: float = 24.0
const FAR_Z: float = -180.0
const SPAN: float = NEAR_Z - FAR_Z
const CLOUD_SPEED: float = 0.004
const CLOUD_SPAN: float = 90.0
const TRANSFORM_FLOATS: int = 12


class Layer:
	var mm: MultiMesh
	var buffer: PackedFloat32Array = PackedFloat32Array()
	var base_x: PackedFloat32Array = PackedFloat32Array()
	var base_y: PackedFloat32Array = PackedFloat32Array()
	var base_z: PackedFloat32Array = PackedFloat32Array()
	var cloud: bool = false


var _layers: Array[Layer] = []
var _scroll: float = 0.0
var _cloud_scroll: float = 0.0
var _last_tick: int = -1


func setup(parent: Node3D) -> void:
	var ridge: MeshInstance3D = MeshInstance3D.new()
	ridge.name = "HorizonRidge"
	ridge.mesh = ArenaGeometry.ridge_mesh()
	ridge.material_override = ArenaGeometry.ridge_material()
	ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ridge)

	var curb_positions: Array[Vector3] = []
	var curb_bases: Array[Basis] = []
	for side: float in [-1.0, 1.0]:
		for row: int in range(41):
			_spec(curb_positions, curb_bases, side * 5.12, 0.17, 20.0 - float(row) * 5.0, 1.0)
	var curb_mesh: BoxMesh = BoxMesh.new()
	curb_mesh.size = Vector3(0.24, 0.34, 4.8)
	_make_layer(parent, "RoadCurbs", curb_mesh, ArenaGeometry.solid_material(Color("#b7a37f")), curb_positions, curb_bases, false)

	var tree_positions: Array[Vector3] = []
	var tree_bases: Array[Basis] = []
	for i: int in range(24):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var row: int = i / 2
		var x: float = side * (7.0 + float((row * 3) % 4) * 1.25)
		var z: float = 16.0 - float(row) * 16.0 - float((row * 7) % 5)
		_spec(tree_positions, tree_bases, x, ArenaGeometry.terrain_height(x), z, 0.85 + float((row * 11) % 5) * 0.07, float(i * 29) * 0.017)

	var rock_positions: Array[Vector3] = []
	var rock_bases: Array[Basis] = []
	for i: int in range(16):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var row: int = i / 2
		var x: float = side * (6.1 + float(row % 3) * 0.75)
		var z: float = 8.0 - float(row) * 22.0 - float(row % 3)
		_spec(rock_positions, rock_bases, x, ArenaGeometry.terrain_height(x), z, 0.70 + float(row % 4) * 0.12, float(i * 37) * 0.021)

	var fence_positions: Array[Vector3] = []
	var fence_bases: Array[Basis] = []
	for i: int in range(64):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var row: int = i / 2
		var x: float = side * 6.0
		_spec(fence_positions, fence_bases, x, ArenaGeometry.terrain_height(x), 20.0 - float(row) * 6.0, 1.0)

	var house_positions: Array[Vector3] = []
	var house_bases: Array[Basis] = []
	for i: int in range(8):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var row: int = i / 2
		var x: float = side * (10.5 + float(row % 2) * 2.0)
		var z: float = 2.0 - float(row) * 45.0 - float(row % 2) * 8.0
		_spec(house_positions, house_bases, x, ArenaGeometry.terrain_height(x), z, 0.90 + float(row % 3) * 0.10, -side * PI * 0.5)

	var pennant_positions: Array[Vector3] = []
	var pennant_bases: Array[Basis] = []
	for i: int in range(28):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var row: int = i / 2
		var x: float = side * (5.75 + float(row % 2) * 0.45)
		var z: float = 18.0 - float(row) * 15.0 - float((row * 5) % 4)
		var yaw: float = 0.0 if side > 0.0 else PI
		_spec(pennant_positions, pennant_bases, x, ArenaGeometry.terrain_height(x), z, 0.90 + float(row % 3) * 0.08, yaw)

	var bush_positions: Array[Vector3] = []
	var bush_bases: Array[Basis] = []
	for i: int in range(32):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var row: int = i / 2
		var x: float = side * (5.7 + float((row * 7) % 5) * 0.55)
		var z: float = 14.0 - float(row) * 11.0 - float((row * 3) % 4)
		_spec(bush_positions, bush_bases, x, ArenaGeometry.terrain_height(x), z, 0.75 + float(row % 4) * 0.12, float(i * 17) * 0.013)

	var flower_positions: Array[Vector3] = []
	var flower_bases: Array[Basis] = []
	for i: int in range(96):
		var flower_side: float = -1.0 if i % 2 == 0 else 1.0
		var flower_row: int = i / 2
		var flower_spread: float = _noise01(i, 101)
		var flower_x: float = flower_side * lerpf(6.2, 24.0, flower_spread * flower_spread)
		var flower_z: float = 22.0 - float(flower_row) * 4.2 - _noise01(i, 103) * 2.4
		var flower_scale: float = 0.78 + _noise01(i, 107) * 0.52
		_spec(flower_positions, flower_bases, flower_x, ArenaGeometry.terrain_height(flower_x), flower_z, flower_scale, _noise01(i, 109) * TAU)

	var pine_positions: Array[Vector3] = []
	var pine_bases: Array[Basis] = []
	for i: int in range(28):
		var pine_side: float = -1.0 if i % 2 == 0 else 1.0
		var pine_row: int = i / 2
		var pine_x: float = pine_side * lerpf(13.5, 38.0, _noise01(i, 211))
		var pine_z: float = 18.0 - float(pine_row) * 14.0 - _noise01(i, 223) * 5.0
		var pine_scale: float = 0.9 + _noise01(i, 227) * 0.7
		_spec(pine_positions, pine_bases, pine_x, ArenaGeometry.terrain_height(pine_x), pine_z, pine_scale, _noise01(i, 229) * TAU)

	var cloud_positions: Array[Vector3] = []
	var cloud_bases: Array[Basis] = []
	for i: int in range(7):
		var x: float = -36.0 + float((i * 13) % 72)
		var y: float = 17.0 + float(i % 3) * 3.0
		var z: float = 5.0 - float(i) * 25.0
		_spec(cloud_positions, cloud_bases, x, y, z, 1.8 + float(i % 3) * 0.5)

	var prop_material: StandardMaterial3D = ArenaGeometry.prop_material()
	var tree_sway_material: ShaderMaterial = ArenaGeometry.sway_material(0.0)
	var pine_sway_material: ShaderMaterial = ArenaGeometry.sway_material(0.45)
	var pennant_sway_material: ShaderMaterial = ArenaGeometry.sway_material(1.0)
	_make_layer(parent, "Trees", ArenaGeometry.tree_mesh(), tree_sway_material, tree_positions, tree_bases, false)
	_make_layer(parent, "Wildflowers", ArenaGeometry.wildflower_mesh(), prop_material, flower_positions, flower_bases, false)
	_make_layer(parent, "Pines", ArenaGeometry.pine_mesh(), pine_sway_material, pine_positions, pine_bases, false)
	_make_layer(parent, "Pennants", ArenaGeometry.pennant_mesh(), pennant_sway_material, pennant_positions, pennant_bases, false)
	_make_layer(parent, "Bushes", ArenaGeometry.bush_mesh(), prop_material, bush_positions, bush_bases, false)
	_make_layer(parent, "Rocks", ArenaGeometry.rock_mesh(), prop_material, rock_positions, rock_bases, false)
	_make_layer(parent, "Fences", ArenaGeometry.fence_mesh(), prop_material, fence_positions, fence_bases, false)
	_make_layer(parent, "Houses", ArenaGeometry.house_mesh(), prop_material, house_positions, house_bases, false)
	_make_layer(parent, "Clouds", ArenaGeometry.cloud_mesh(), ArenaGeometry.cloud_material(), cloud_positions, cloud_bases, true)
	refresh(0, 0.0)


func refresh(tick: int, scroll: float) -> void:
	var wrapped_scroll: float = fposmod(scroll, SPAN)
	if tick == _last_tick and is_equal_approx(wrapped_scroll, _scroll):
		return
	_last_tick = tick
	_scroll = wrapped_scroll
	_cloud_scroll = fposmod(float(tick) * CLOUD_SPEED, CLOUD_SPAN)
	for layer: Layer in _layers:
		for i: int in layer.base_z.size():
			var offset: int = i * TRANSFORM_FLOATS
			if layer.cloud:
				layer.buffer[offset + 3] = fposmod(layer.base_x[i] + _cloud_scroll + 45.0, CLOUD_SPAN) - 45.0
			else:
				layer.buffer[offset + 11] = fposmod(layer.base_z[i] + _scroll - FAR_Z, SPAN) + FAR_Z
		layer.mm.buffer = layer.buffer


static func _spec(positions: Array[Vector3], bases: Array[Basis], x: float, y: float, z: float, scale_amount: float, yaw: float = 0.0) -> void:
	positions.append(Vector3(x, y, z))
	bases.append(Basis.from_euler(Vector3(0.0, yaw, 0.0)).scaled(Vector3.ONE * scale_amount))


func _make_layer(parent: Node3D, node_name: String, mesh: Mesh, material: Material, positions: Array[Vector3], bases: Array[Basis], cloud: bool) -> void:
	var layer: Layer = Layer.new()
	layer.cloud = cloud
	layer.mm = MultiMesh.new()
	layer.mm.transform_format = MultiMesh.TRANSFORM_3D
	layer.mm.mesh = mesh
	layer.mm.custom_aabb = AABB(Vector3(-50.0, -15.0, -190.0), Vector3(100.0, 55.0, 230.0))
	layer.mm.instance_count = positions.size()
	layer.mm.visible_instance_count = positions.size()
	layer.buffer.resize(positions.size() * TRANSFORM_FLOATS)
	for i: int in positions.size():
		var point: Vector3 = positions[i]
		layer.base_x.append(point.x)
		layer.base_y.append(point.y)
		layer.base_z.append(point.z)
		_write_transform(layer, i, bases[i], point)
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = layer.mm
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	layer.mm.buffer = layer.buffer
	_layers.append(layer)


static func _noise01(index: int, salt: int) -> float:
	var value: int = (index + 1) * 1664525 + salt * 1013904223
	value = (value ^ (value >> 13)) * 1274126177
	value = (value ^ (value >> 16)) & 0x7fffffff
	return float(value) / 2147483647.0


static func _write_transform(layer: Layer, index: int, basis: Basis, point: Vector3) -> void:
	var offset: int = index * TRANSFORM_FLOATS
	layer.buffer[offset + 0] = basis.x.x
	layer.buffer[offset + 1] = basis.y.x
	layer.buffer[offset + 2] = basis.z.x
	layer.buffer[offset + 3] = point.x
	layer.buffer[offset + 4] = basis.x.y
	layer.buffer[offset + 5] = basis.y.y
	layer.buffer[offset + 6] = basis.z.y
	layer.buffer[offset + 7] = point.y
	layer.buffer[offset + 8] = basis.x.z
	layer.buffer[offset + 9] = basis.y.z
	layer.buffer[offset + 10] = basis.z.z
	layer.buffer[offset + 11] = point.z
