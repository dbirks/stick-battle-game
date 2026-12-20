class_name StickMesh
extends RefCounted
## Low-poly, UV-tagged painted-toy figures. The base figure is 1.88 m tall;
## CrowdView applies its 0.48 instance scale. Faces point toward -Z.

const SEGMENTS: int = 6
const SMALL_SEGMENTS: int = 4


static func build() -> ArrayMesh:
	return build_ally()


static func build_ally() -> ArrayMesh:
	return _build(false)


static func build_enemy() -> ArrayMesh:
	return _build(true)


static func _build(enemy: bool) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.WHITE)
	var chest_y: float = 1.34 if enemy else 1.45
	var chest_z: float = -0.16 if enemy else 0.0
	var head_y: float = 1.54 if enemy else 1.68
	var head_z: float = -0.22 if enemy else 0.0
	var head_radius: float = 0.18 if enemy else 0.20
	var waist_radius: float = 0.15 if enemy else 0.14
	var chest_radius: float = 0.27 if enemy else 0.25
	_tube(st, Vector3(0.0, 0.78, 0.0), Vector3(0.0, chest_y, chest_z),
			waist_radius, chest_radius, 0, 0.0, 0.5, SEGMENTS)
	_sphere(st, Vector3(0.0, head_y, head_z), head_radius, 0, 0.5, 1.0, 8, 4)
	var visor_center: Vector3 = Vector3(0.0, head_y + 0.02, head_z - head_radius - 0.006)
	_box(st, visor_center, Vector3(0.30, 0.065, 0.035), 5, 0,
			-0.15, 0.15, 0.0, 1.0)

	var shoulders: Array[Vector3] = [Vector3(-0.24, 1.38, 0.0), Vector3(0.24, 1.38, 0.0)]
	var elbows: Array[Vector3] = [Vector3(-0.28, 1.15, -0.20), Vector3(0.32, 1.15, -0.18)]
	var hands: Array[Vector3] = [Vector3(0.02, 1.20, -0.50), Vector3(0.10, 1.20, -0.44)]
	var hips: Array[Vector3] = [Vector3(-0.13, 0.78, 0.0), Vector3(0.13, 0.78, 0.0)]
	var knees: Array[Vector3] = [Vector3(-0.18, 0.42, -0.04), Vector3(0.18, 0.42, -0.04)]
	var feet: Array[Vector3] = [Vector3(-0.18, 0.01, -0.10), Vector3(0.18, 0.01, -0.10)]
	var arm_radius: float = 0.065
	if enemy:
		shoulders = [Vector3(-0.25, 1.30, -0.14), Vector3(0.25, 1.30, -0.14)]
		elbows = [Vector3(-0.43, 1.10, -0.36), Vector3(0.43, 1.10, -0.36)]
		hands = [Vector3(-0.34, 1.12, -0.68), Vector3(0.34, 1.12, -0.68)]
		hips = [Vector3(-0.14, 0.78, 0.0), Vector3(0.14, 0.78, 0.0)]
		knees = [Vector3(-0.22, 0.40, -0.06), Vector3(0.22, 0.40, -0.06)]
		feet = [Vector3(-0.24, 0.01, -0.12), Vector3(0.24, 0.01, -0.12)]
		arm_radius = 0.075
	for i: int in 2:
		var part: int = i + 1
		_tube(st, shoulders[i], elbows[i], arm_radius, arm_radius * 0.88,
				part, 0.0, 0.5, SEGMENTS)
		_tube(st, elbows[i], hands[i], arm_radius * 0.88, arm_radius * 0.72,
				part, 0.5, 1.0, SEGMENTS)
		var leg_part: int = i + 3
		_tube(st, hips[i], knees[i], 0.080, 0.070, leg_part, 0.0, 0.5, SEGMENTS)
		_tube(st, knees[i], feet[i], 0.070, 0.060, leg_part, 0.5, 1.0, SEGMENTS)
	if not enemy:
		# The carbine runs from the rear grip (UV.y=0) to the muzzle (1).
		_box(st, Vector3(0.10, 1.20, -0.56), Vector3(0.13, 0.14, 0.52),
				6, 2, -0.30, -1.04, 0.0, 1.0)
		_tube(st, Vector3(0.10, 1.20, -0.82), Vector3(0.10, 1.20, -1.04),
				0.035, 0.025, 6, 0.70, 1.0, SEGMENTS)
		_box(st, Vector3(0.10, 1.08, -0.52), Vector3(0.08, 0.16, 0.10),
				6, 2, -0.30, -1.04, 0.0, 1.0)
	else:
		_armor(st, shoulders, head_y, head_z, head_radius)
	return st.commit()


static func _armor(st: SurfaceTool, shoulders: Array[Vector3], head_y: float,
		head_z: float, head_radius: float) -> void:
	for i: int in 2:
		var center: Vector3 = Vector3(shoulders[i].x * 1.25, shoulders[i].y + 0.06, shoulders[i].z)
		_box(st, center, Vector3(0.24, 0.13, 0.30), 7, 1,
				1.28, 1.44, 0.0, 0.30)
	_box(st, Vector3(0.0, head_y + 0.08, head_z - head_radius - 0.01),
			Vector3(0.34, 0.07, 0.06), 7, 1, head_y + 0.02, head_y + 0.16, 0.36, 0.64)
	_tube(st, Vector3(-0.14, head_y + 0.10, head_z),
			Vector3(-0.29, head_y + 0.25, head_z - 0.02), 0.045, 0.012,
			7, 0.36, 0.64, SMALL_SEGMENTS)
	_tube(st, Vector3(0.14, head_y + 0.10, head_z),
			Vector3(0.29, head_y + 0.25, head_z - 0.02), 0.045, 0.012,
			7, 0.36, 0.64, SMALL_SEGMENTS)
	_box(st, Vector3(0.0, head_y + 0.16, head_z), Vector3(0.30, 0.055, 0.24),
			7, 1, head_y + 0.12, head_y + 0.20, 0.70, 0.82)
	for i: int in 5:
		var x: float = (float(i) - 2.0) * 0.06
		_tube(st, Vector3(x, head_y + 0.18, head_z + 0.02),
				Vector3(x, head_y + 0.34, head_z + 0.02), 0.026, 0.003,
				7, 0.70, 1.0, SMALL_SEGMENTS)


static func _tube(st: SurfaceTool, a: Vector3, b: Vector3, radius_a: float,
		radius_b: float, part: int, uv0: float, uv1: float, segments: int) -> void:
	var axis: Vector3 = (b - a).normalized()
	var reference: Vector3 = Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT
	var side: Vector3 = axis.cross(reference).normalized()
	var up: Vector3 = axis.cross(side).normalized()
	var uv_x: float = float(part) / 8.0
	for k: int in segments:
		var angle0: float = TAU * float(k) / float(segments)
		var angle1: float = TAU * float(k + 1) / float(segments)
		var offset0: Vector3 = side * cos(angle0) + up * sin(angle0)
		var offset1: Vector3 = side * cos(angle1) + up * sin(angle1)
		var a0: Vector3 = a + offset0 * radius_a
		var a1: Vector3 = a + offset1 * radius_a
		var b0: Vector3 = b + offset0 * radius_b
		var b1: Vector3 = b + offset1 * radius_b
		var na0: Vector3 = offset0.normalized()
		var na1: Vector3 = offset1.normalized()
		_tri(st, a0, na0, Vector2(uv_x, uv0), b0, na0, Vector2(uv_x, uv1), b1, na1, Vector2(uv_x, uv1))
		_tri(st, a0, na0, Vector2(uv_x, uv0), b1, na1, Vector2(uv_x, uv1), a1, na1, Vector2(uv_x, uv0))
		_tri(st, a, -axis, Vector2(uv_x, uv0), a1, -axis, Vector2(uv_x, uv0), a0, -axis, Vector2(uv_x, uv0))
		_tri(st, b, axis, Vector2(uv_x, uv1), b0, axis, Vector2(uv_x, uv1), b1, axis, Vector2(uv_x, uv1))


static func _sphere(st: SurfaceTool, center: Vector3, radius: float, part: int,
		uv0: float, uv1: float, segments: int, rings: int) -> void:
	var uv_x: float = float(part) / 8.0
	for ring: int in rings:
		var phi0: float = PI * float(ring) / float(rings)
		var phi1: float = PI * float(ring + 1) / float(rings)
		var y0: float = center.y - radius * cos(phi0)
		var y1: float = center.y - radius * cos(phi1)
		var r0: float = radius * sin(phi0)
		var r1: float = radius * sin(phi1)
		var v0: float = lerpf(uv0, uv1, float(ring) / float(rings))
		var v1: float = lerpf(uv0, uv1, float(ring + 1) / float(rings))
		for k: int in segments:
			var angle0: float = TAU * float(k) / float(segments)
			var angle1: float = TAU * float(k + 1) / float(segments)
			var lower0: Vector3 = Vector3(center.x + r0 * cos(angle0), y0, center.z + r0 * sin(angle0))
			var lower1: Vector3 = Vector3(center.x + r0 * cos(angle1), y0, center.z + r0 * sin(angle1))
			var upper0: Vector3 = Vector3(center.x + r1 * cos(angle0), y1, center.z + r1 * sin(angle0))
			var upper1: Vector3 = Vector3(center.x + r1 * cos(angle1), y1, center.z + r1 * sin(angle1))
			var normal0: Vector3 = Vector3.DOWN if ring == 0 else (lower0 - center).normalized()
			var normal1: Vector3 = Vector3.DOWN if ring == 0 else (lower1 - center).normalized()
			var normal2: Vector3 = Vector3.UP if ring == rings - 1 else (upper0 - center).normalized()
			var normal3: Vector3 = Vector3.UP if ring == rings - 1 else (upper1 - center).normalized()
			if ring == 0:
				_tri(st, lower0, normal0, Vector2(uv_x, v0), upper0, normal2, Vector2(uv_x, v1), upper1, normal3, Vector2(uv_x, v1))
			elif ring == rings - 1:
				_tri(st, lower0, normal0, Vector2(uv_x, v0), upper0, normal2, Vector2(uv_x, v1), upper1, normal3, Vector2(uv_x, v1))
			else:
				_tri(st, lower0, normal0, Vector2(uv_x, v0), upper0, normal2, Vector2(uv_x, v1), upper1, normal3, Vector2(uv_x, v1))
				_tri(st, lower0, normal0, Vector2(uv_x, v0), upper1, normal3, Vector2(uv_x, v1), lower1, normal1, Vector2(uv_x, v0))


static func _box(st: SurfaceTool, center: Vector3, size: Vector3, part: int,
		uv_axis: int, uv_a: float, uv_b: float, uv0: float, uv1: float) -> void:
	var x: float = size.x * 0.5
	var y: float = size.y * 0.5
	var z: float = size.z * 0.5
	var faces: Array = [
		[Vector3(x, -y, -z), Vector3(x, y, -z), Vector3(x, y, z), Vector3(x, -y, z), Vector3.RIGHT],
		[Vector3(-x, -y, z), Vector3(-x, y, z), Vector3(-x, y, -z), Vector3(-x, -y, -z), Vector3.LEFT],
		[Vector3(-x, y, -z), Vector3(-x, y, z), Vector3(x, y, z), Vector3(x, y, -z), Vector3.UP],
		[Vector3(-x, -y, z), Vector3(-x, -y, -z), Vector3(x, -y, -z), Vector3(x, -y, z), Vector3.DOWN],
		[Vector3(-x, -y, z), Vector3(x, -y, z), Vector3(x, y, z), Vector3(-x, y, z), Vector3.BACK],
		[Vector3(x, -y, -z), Vector3(-x, -y, -z), Vector3(-x, y, -z), Vector3(x, y, -z), Vector3.FORWARD],
	]
	for face: Array in faces:
		var normal: Vector3 = face[4]
		var p0: Vector3 = center + face[0]
		var p1: Vector3 = center + face[1]
		var p2: Vector3 = center + face[2]
		var p3: Vector3 = center + face[3]
		var uv_p0: Vector2 = _box_uv(p0, part, uv_axis, uv_a, uv_b, uv0, uv1)
		var uv_p1: Vector2 = _box_uv(p1, part, uv_axis, uv_a, uv_b, uv0, uv1)
		var uv_p2: Vector2 = _box_uv(p2, part, uv_axis, uv_a, uv_b, uv0, uv1)
		var uv_p3: Vector2 = _box_uv(p3, part, uv_axis, uv_a, uv_b, uv0, uv1)
		_tri(st, p0, normal, uv_p0, p1, normal, uv_p1, p2, normal, uv_p2)
		_tri(st, p0, normal, uv_p0, p2, normal, uv_p2, p3, normal, uv_p3)


static func _box_uv(point: Vector3, part: int, uv_axis: int, uv_a: float,
		uv_b: float, uv0: float, uv1: float) -> Vector2:
	var coordinate: float = point.x
	if uv_axis == 1:
		coordinate = point.y
	elif uv_axis == 2:
		coordinate = point.z
	var factor: float = clampf((coordinate - uv_a) / (uv_b - uv_a), 0.0, 1.0)
	return Vector2(float(part) / 8.0, lerpf(uv0, uv1, factor))


## Godot 4 SurfaceTool front-faces use clockwise winding (cross product points
## opposite the outward normal). Flip any triangle wound backwards so cull_back
## never renders hollow inside-out limbs or boxes.
static func _tri(st: SurfaceTool, p0: Vector3, n0: Vector3, uv0: Vector2,
		p1: Vector3, n1: Vector3, uv1: Vector2,
		p2: Vector3, n2: Vector3, uv2: Vector2) -> void:
	var avg_n: Vector3 = n0 + n1 + n2
	var cross: Vector3 = (p1 - p0).cross(p2 - p0)
	if avg_n.dot(cross) > 0.0:
		_vertex(st, p0, n0, uv0)
		_vertex(st, p2, n2, uv2)
		_vertex(st, p1, n1, uv1)
	else:
		_vertex(st, p0, n0, uv0)
		_vertex(st, p1, n1, uv1)
		_vertex(st, p2, n2, uv2)


static func _vertex(st: SurfaceTool, point: Vector3, normal: Vector3, uv: Vector2) -> void:
	st.set_normal(normal)
	st.set_uv(uv)
	st.add_vertex(point)
