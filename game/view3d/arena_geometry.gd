class_name ArenaGeometry
extends RefCounted
## Small procedural meshes shared by the arena's instanced scenery layers.

# ADR-0023 branch roads: the grass median between two branch roads is
# BRANCH_MEDIAN_UNITS (1200 sim units = 1.2 m) wide, a low raised strip with
# a wedge nose at the split and a wedge tail at the rejoin.
const MEDIAN_WIDTH: float = float(BattleRules.BRANCH_MEDIAN_W) / 1000.0
const MEDIAN_HEIGHT: float = 0.18
const MEDIAN_NOSE_LEN: float = 2.5

static func prop_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	return material


static func sway_material(flutter: float) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load("res://view3d/prop_sway.gdshader") as Shader
	material.set_shader_parameter("flutter", flutter)
	return material


static func terrain_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = prop_material()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func ridge_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = prop_material()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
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
	# The road bed stays just below the road; only the outer valley rises.
	var distance: float = absf(x)
	var foothill: float = smoothstep(18.0, 90.0, distance)
	var roll: float = 0.42 * sin((distance - 18.0) * 0.17) + 0.18 * sin(distance * 0.41)
	return -0.12 + foothill * (3.6 + roll)


static func terrain_mesh() -> ArrayMesh:
	var xs: PackedFloat32Array = PackedFloat32Array([-90.0, -78.0, -64.0, -50.0, -38.0, -28.0, -18.0, -12.0, -8.0, -5.2, 5.2, 8.0, 12.0, 18.0, 28.0, 38.0, 50.0, 64.0, 78.0, 90.0])
	var zs: PackedFloat32Array = PackedFloat32Array([35.0, 15.0, -5.0, -25.0, -45.0, -65.0, -85.0, -105.0, -125.0, -145.0, -165.0, -185.0, -205.0, -225.0, -235.0])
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


static func ridge_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The ridge wraps the far valley, with a low central pass for the road.
	# Its feet follow the terrain so no sky-colored strip can show underneath.
	var segments: int = 28
	var previous_base: Vector3 = Vector3.ZERO
	var previous_peak: Vector3 = Vector3.ZERO
	for i: int in range(segments + 1):
		var angle: float = PI + PI * float(i) / float(segments)
		var x: float = cos(angle) * 78.0
		var z: float = -187.5 + sin(angle) * 17.5
		var height: float = 7.0 + 6.0 * (0.5 + 0.5 * sin(float(i) * 1.37)) + 3.0 * (0.5 + 0.5 * cos(float(i) * 0.61))
		var base_y: float = terrain_height(x) - 4.0
		var pass_mask: float = smoothstep(9.0, 30.0, absf(x))
		var peak_y: float = lerpf(terrain_height(x) - 1.0, height, pass_mask)
		var base: Vector3 = Vector3(x, base_y, z)
		var peak: Vector3 = Vector3(x, peak_y, z)
		if i > 0:
			var tint: float = 0.5 + 0.5 * sin(float(i) * 0.43)
			var color: Color = Color("#7385b5").lerp(Color("#c18e96"), tint * 0.55)
			_ridge_segment(st, previous_base, previous_peak, base, peak, color)
		previous_base = base
		previous_peak = peak
	for side: float in [-1.0, 1.0]:
		var end_base: Vector3 = Vector3(side * 78.0, terrain_height(side * 78.0) - 4.0, -187.5)
		var end_peak: Vector3 = Vector3(side * 78.0, 13.0, -187.5)
		var near_base: Vector3 = Vector3(side * 78.0, terrain_height(side * 78.0) - 4.0, -170.0)
		var near_peak: Vector3 = Vector3(side * 78.0, 10.0, -170.0)
		_ridge_segment(st, end_base, end_peak, near_base, near_peak, Color("#9a88ad"))
	return st.commit()


static func _terrain_point(x: float, z: float) -> Vector3:
	return Vector3(x, terrain_height(x), z)


static func _ridge_segment(st: SurfaceTool, base_a: Vector3, peak_a: Vector3, base_b: Vector3, peak_b: Vector3, color: Color) -> void:
	_colored_triangle(st, base_a, peak_a, peak_b, color)
	_colored_triangle(st, base_a, peak_b, base_b, color.darkened(0.08))


static func _colored_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	for point: Vector3 in [a, b, c]:
		st.set_color(color)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(point.x * 0.8, point.y))
		st.add_vertex(point)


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


static func wildflower_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grass_colors: Array[Color] = [Color("#4f9468"), Color("#3b8059"), Color("#6f9f58")]
	for i: int in range(3):
		var angle: float = float(i) * TAU / 3.0
		var offset: Vector3 = Vector3(cos(angle) * 0.075, 0.0, sin(angle) * 0.075)
		var sideways: Vector3 = Vector3(cos(angle + PI * 0.5) * 0.025, 0.0, sin(angle + PI * 0.5) * 0.025)
		var tip: Vector3 = offset + Vector3(cos(angle) * 0.055, 0.26 + float(i % 2) * 0.07, sin(angle) * 0.055)
		_colored_triangle(st, offset - sideways, tip, offset + sideways, grass_colors[i])
		_colored_triangle(st, offset + sideways, tip, offset - sideways, grass_colors[i].darkened(0.08))
	var blossom_colors: Array[Color] = [Color("#ffd95a"), Color("#fffdf5"), Color("#ff8c7a")]
	var blossom_offsets: Array[Vector3] = [
		Vector3(-0.11, 0.25, 0.02),
		Vector3(0.10, 0.31, -0.04),
		Vector3(0.0, 0.38, 0.09),
	]
	for i: int in range(3):
		_sphere(st, 0.065, 0.11, 5, 2, blossom_offsets[i], Vector3.ONE, blossom_colors[i])
	return st.commit()


static func pine_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk: CylinderMesh = CylinderMesh.new()
	trunk.top_radius = 0.10
	trunk.bottom_radius = 0.16
	trunk.height = 0.8
	trunk.radial_segments = 6
	trunk.rings = 1
	_append(st, trunk, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.4, 0.0)), Color("#76513a"))
	var radii: PackedFloat32Array = PackedFloat32Array([0.82, 0.60, 0.40])
	var heights: PackedFloat32Array = PackedFloat32Array([1.25, 1.10, 1.0])
	var centers: PackedFloat32Array = PackedFloat32Array([1.35, 1.95, 2.50])
	var cone_colors: Array[Color] = [Color("#2d6a4f"), Color("#3b8059"), Color("#4f9468")]
	for i: int in range(3):
		var cone: CylinderMesh = CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = radii[i]
		cone.height = heights[i]
		cone.radial_segments = 7
		cone.rings = 1
		var rotation: Basis = Basis.from_euler(Vector3(0.0, float(i) * 0.35, 0.0))
		_append(st, cone, Transform3D(rotation, Vector3(0.0, centers[i], 0.0)), cone_colors[i])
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


## ADR-0023: one whole branch median as a lofted prism along local -Z from the
## nose tip (z=0) to the rejoin tip (z=-length): the width ramps up over the
## nose, stays full, then ramps back to a point. Grass top, darker sides so
## the strip reads as an edge line against the dirt. Built once per rig.
static func median_mesh(length: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half: float = MEDIAN_WIDTH * 0.5
	var stations: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.05),
		Vector3(-0.9, 0.24, 0.12),
		Vector3(-1.8, 0.44, 0.16),
		Vector3(-MEDIAN_NOSE_LEN, half, MEDIAN_HEIGHT),
		Vector3(-(length - MEDIAN_NOSE_LEN), half, MEDIAN_HEIGHT),
		Vector3(-(length - 1.8), 0.44, 0.16),
		Vector3(-(length - 0.9), 0.24, 0.12),
		Vector3(-length, 0.0, 0.05),
	]
	var top_color: Color = Color("#5f9e52")
	var side_color: Color = Color("#4c7a40")
	for i: int in range(stations.size() - 1):
		var a: Vector3 = stations[i]
		var b: Vector3 = stations[i + 1]
		var tint: float = 0.5 + 0.5 * sin(float(i) * 1.7)
		var top: Color = top_color.lerp(top_color.darkened(0.14), tint)
		_median_band(st, a, b, top, side_color)
	return st.commit()


static func median_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = prop_material()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## Deterministic 0..1 noise for prop placement (same LCG as the scenery layer).
static func noise01(index: int, salt: int) -> float:
	var value: int = (index + 1) * 1664525 + salt * 1013904223
	value = (value ^ (value >> 13)) * 1274126177
	value = (value ^ (value >> 16)) & 0x7fffffff
	return float(value) / 2147483647.0


static func _median_band(st: SurfaceTool, a: Vector3, b: Vector3, top: Color, side: Color) -> void:
	# One lofted segment between stations a (z, half-width, top height) and b.
	_median_quad(st,
			Vector3(-a.y, a.z, a.x), Vector3(a.y, a.z, a.x),
			Vector3(b.y, b.z, b.x), Vector3(-b.y, b.z, b.x),
			top, Vector3.UP)
	_median_quad(st,
			Vector3(-a.y, 0.0, a.x), Vector3(-a.y, a.z, a.x),
			Vector3(-b.y, b.z, b.x), Vector3(-b.y, 0.0, b.x),
			side, Vector3(-1.0, 0.0, 0.0))
	_median_quad(st,
			Vector3(a.y, 0.0, a.x), Vector3(a.y, a.z, a.x),
			Vector3(b.y, b.z, b.x), Vector3(b.y, 0.0, b.x),
			side, Vector3(1.0, 0.0, 0.0))


static func _median_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
		color: Color, normal: Vector3) -> void:
	for point: Vector3 in [p0, p1, p2, p0, p2, p3]:
		st.set_color(color)
		st.set_normal(normal)
		st.set_uv(Vector2(point.x, point.z) * 0.25)
		st.add_vertex(point)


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


static func pennant_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0.12, 2.0, 0.12), Vector3(0.0, 1.0, 0.0), Color("#8b6545"))
	_colored_triangle(st, Vector3(0.0, 1.45, 0.0), Vector3(1.35, 1.35, 0.0), Vector3(0.85, 2.0, 0.0), Color("#f2c14e"))
	_colored_triangle(st, Vector3(0.0, 1.45, 0.0), Vector3(0.85, 2.0, 0.0), Vector3(0.0, 2.1, 0.0), Color("#e76f51"))
	return st.commit()


static func bush_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_sphere(st, 0.45, 0.9, 6, 3, Vector3(0.0, 0.42, 0.0), Vector3(1.25, 0.75, 1.0), Color("#3c9b58"))
	_sphere(st, 0.34, 0.68, 6, 3, Vector3(-0.42, 0.34, 0.08), Vector3(1.0, 0.8, 1.0), Color("#62b94f"))
	_sphere(st, 0.36, 0.72, 6, 3, Vector3(0.42, 0.36, -0.08), Vector3(1.0, 0.85, 1.0), Color("#2f8750"))
	_colored_triangle(st, Vector3(-0.65, 0.02, 0.0), Vector3(-0.48, 0.9, 0.08), Vector3(-0.25, 0.02, 0.0), Color("#79b94f"))
	_colored_triangle(st, Vector3(0.25, 0.02, 0.0), Vector3(0.52, 0.82, -0.08), Vector3(0.68, 0.02, 0.0), Color("#8ac65a"))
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
