class_name ArenaGeometry
extends RefCounted
## Small procedural meshes shared by the arena's instanced scenery layers.

static func prop_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	return material


static func terrain_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = prop_material()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func cloud_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = prop_material()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 1.0, 1.0, 0.84)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func solid_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	return material


static func terrain_height(x: float) -> float:
	var distance: float = maxf(absf(x) - 5.0, 0.0)
	return -0.12 - 0.16 * distance - 0.003 * distance * distance


static func terrain_mesh() -> ArrayMesh:
	var xs: PackedFloat32Array = PackedFloat32Array([-45.0, -28.0, -18.0, -12.0, -8.0, -5.0, 5.0, 8.0, 12.0, 18.0, 28.0, 45.0])
	var zs: PackedFloat32Array = PackedFloat32Array([35.0, 15.0, -5.0, -25.0, -45.0, -65.0, -85.0, -105.0, -125.0, -145.0, -165.0, -185.0])
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row: int in range(zs.size() - 1):
		for col: int in range(xs.size() - 1):
			var p00: Vector3 = _terrain_point(xs[col], zs[row])
			var p01: Vector3 = _terrain_point(xs[col], zs[row + 1])
			var p10: Vector3 = _terrain_point(xs[col + 1], zs[row])
			var p11: Vector3 = _terrain_point(xs[col + 1], zs[row + 1])
			_triangle(st, p00, p01, p11)
			_triangle(st, p00, p11, p10)
	return st.commit()


static func _terrain_point(x: float, z: float) -> Vector3:
	return Vector3(x, terrain_height(x), z)


static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for point: Vector3 in [a, b, c]:
		var tint: float = 0.5 + 0.5 * sin(point.x * 0.37 + point.z * 0.11)
		st.set_color(Color("#6f9f58").lerp(Color("#4f7f4c"), tint * 0.45))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(point.x * 0.05, point.z * 0.05))
		st.add_vertex(point)


static func tree_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk: CylinderMesh = CylinderMesh.new()
	trunk.top_radius = 0.13
	trunk.bottom_radius = 0.20
	trunk.height = 1.5
	trunk.radial_segments = 6
	trunk.rings = 1
	_append(st, trunk, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.75, 0.0)), Color("#76513a"))
	_sphere(st, 0.85, 1.7, 7, 3, Vector3(0.0, 1.75, 0.0), Vector3(1.0, 1.15, 1.0), Color("#3c9b58"))
	_sphere(st, 0.65, 1.3, 6, 3, Vector3(-0.38, 2.15, 0.1), Vector3(0.8, 0.9, 0.8), Color("#62b94f"))
	_sphere(st, 0.60, 1.2, 6, 3, Vector3(0.42, 2.0, -0.12), Vector3(0.85, 0.9, 0.85), Color("#2f8750"))
	return st.commit()


static func rock_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_sphere(st, 0.55, 0.55, 5, 3, Vector3(0.0, 0.28, 0.0), Vector3(1.25, 0.70, 1.0), Color("#89958f"))
	_sphere(st, 0.32, 0.32, 5, 2, Vector3(0.45, 0.18, 0.15), Vector3(1.0, 0.65, 0.9), Color("#b0a58a"))
	return st.commit()


static func fence_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z: float in [-2.6, 0.0, 2.6]:
		_box(st, Vector3(0.14, 0.9, 0.14), Vector3(0.0, 0.45, z), Color("#8b6545"))
	_box(st, Vector3(0.12, 0.12, 5.5), Vector3(0.0, 0.35, 0.0), Color("#a77a50"))
	_box(st, Vector3(0.12, 0.12, 5.5), Vector3(0.0, 0.72, 0.0), Color("#a77a50"))
	return st.commit()


static func house_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(2.4, 1.5, 2.0), Vector3(0.0, 0.75, 0.0), Color("#e5c892"))
	_box(st, Vector3(1.45, 0.16, 2.25), Vector3(-0.55, 1.75, 0.0), Color("#a85442"), Vector3(0.0, 0.0, 0.55))
	_box(st, Vector3(1.45, 0.16, 2.25), Vector3(0.55, 1.75, 0.0), Color("#a85442"), Vector3(0.0, 0.0, -0.55))
	_box(st, Vector3(0.45, 0.8, 0.06), Vector3(0.0, 0.4, 1.01), Color("#65483b"))
	_box(st, Vector3(0.35, 0.35, 0.06), Vector3(-0.72, 0.9, 1.02), Color("#8fc7df"))
	_box(st, Vector3(0.35, 0.35, 0.06), Vector3(0.72, 0.9, 1.02), Color("#8fc7df"))
	_box(st, Vector3(0.3, 0.8, 0.3), Vector3(0.65, 2.1, -0.4), Color("#8b5a4a"))
	return st.commit()


static func cloud_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_sphere(st, 1.0, 1.0, 7, 3, Vector3(-1.0, 0.0, 0.0), Vector3(1.4, 0.65, 1.0), Color.WHITE)
	_sphere(st, 1.0, 1.0, 7, 3, Vector3(0.0, 0.25, 0.0), Vector3(1.6, 0.8, 1.1), Color.WHITE)
	_sphere(st, 1.0, 1.0, 7, 3, Vector3(1.2, 0.0, 0.1), Vector3(1.3, 0.65, 1.0), Color("#eef7ff"))
	_sphere(st, 1.0, 1.0, 7, 3, Vector3(0.2, -0.15, 0.2), Vector3(1.5, 0.55, 1.0), Color("#f8fbff"))
	return st.commit()


static func _box(st: SurfaceTool, size: Vector3, at: Vector3, color: Color, rotation: Vector3 = Vector3.ZERO) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	_append(st, mesh, Transform3D(Basis.from_euler(rotation), at), color)


static func _sphere(st: SurfaceTool, radius: float, height: float, segments: int, rings: int, at: Vector3, scale_amount: Vector3, color: Color) -> void:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = rings
	_append(st, mesh, Transform3D(Basis.IDENTITY.scaled(scale_amount), at), color)


static func _append(st: SurfaceTool, mesh: Mesh, transform: Transform3D, color: Color) -> void:
	var arrays: Array = mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	st.set_color(color)
	st.set_uv(Vector2.ZERO)
	for index: int in indices:
		st.set_normal((transform.basis * normals[index]).normalized())
		st.add_vertex(transform * vertices[index])
