class_name StickMesh
extends RefCounted
## Procedural, UV-tagged stick figure used by the instanced crowd shader.
## The mesh is 1.88 m tall before the crowd's 0.48 instance scale.

const SEGMENTS: int = 6


static func build() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radius: float = 0.09
	# UV.x selects a body part: torso/head, left arm, right arm, left leg, right leg.
	_limb(st, Vector3(0.0, 0.8, 0.0), Vector3(0.0, 1.45, 0.0), radius * 1.2, 0)
	_limb(st, Vector3(0.0, 1.35, 0.0), Vector3(-0.32, 0.9, 0.05), radius, 1)
	_limb(st, Vector3(0.0, 1.35, 0.0), Vector3(0.32, 0.9, 0.05), radius, 2)
	_limb(st, Vector3(0.0, 0.8, 0.0), Vector3(-0.18, 0.0, 0.0), radius, 3)
	_limb(st, Vector3(0.0, 0.8, 0.0), Vector3(0.18, 0.0, 0.0), radius, 4)

	var sphere := SphereMesh.new()
	sphere.radius = 0.2
	sphere.height = 0.4
	sphere.radial_segments = 10
	sphere.rings = 6
	var arrays: Array = sphere.get_mesh_arrays()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	st.set_color(Color.WHITE)
	st.set_uv(Vector2.ZERO)
	for index: int in indices:
		st.set_normal(normals[index])
		st.add_vertex(vertices[index] + Vector3(0.0, 1.68, 0.0))
	return st.commit()


static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, radius: float, part: int) -> void:
	var axis: Vector3 = (b - a).normalized()
	var side_axis: Vector3 = Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT
	var side: Vector3 = axis.cross(side_axis).normalized()
	var up: Vector3 = axis.cross(side)
	st.set_color(Color.WHITE)
	st.set_uv(Vector2(float(part) / 5.0, 0.0))
	for k: int in SEGMENTS:
		var a0: float = TAU * float(k) / float(SEGMENTS)
		var a1: float = TAU * float(k + 1) / float(SEGMENTS)
		var o0: Vector3 = (side * cos(a0) + up * sin(a0)) * radius
		var o1: Vector3 = (side * cos(a1) + up * sin(a1)) * radius
		var points: Array[Vector3] = [a + o0, b + o0, b + o1, a + o0, b + o1, a + o1]
		for vertex: Vector3 in points:
			var radial: Vector3 = vertex - a
			st.set_normal((radial - axis * radial.dot(axis)).normalized())
			st.add_vertex(vertex)
