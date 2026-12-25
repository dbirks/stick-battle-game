class_name StickCrowdMesh
extends RefCounted
## Builds the one mesh every StickCrowd figure shares: a chunky 1 m toy figure facing -Z,
## with every optional prop (tool, hat, brute armour, flag) present and tagged by part so the
## shader can hide what a figure's kind does not wear. A second copy of the silhouette parts
## with reversed winding is the outline hull, so body and outline are a single draw call.
##
## Vertex tags: UV.x = (part + 0.5) / 16, UV.y = (paint + 0.5) / 8, UV2.x = 1 on hull
## vertices, UV2.y = 0..1 along the flag cloth (0 at the pole).
## The joint positions below are repeated in stick_crowd.gdshader; change both together.

const PART_BODY: int = 0
const PART_HEAD: int = 1
const PART_ARM_L: int = 2
const PART_ARM_R: int = 3
const PART_LEG_L: int = 4
const PART_LEG_R: int = 5
const PART_TOOL: int = 6
const PART_FACE: int = 7
const PART_HAT: int = 8
const PART_BRUTE: int = 9
const PART_POLE: int = 10
const PART_CLOTH: int = 11
const PART_COUNT: int = 12

const PAINT_TEAM: int = 0
const PAINT_TEAM_DARK: int = 1
const PAINT_INK: int = 2
const PAINT_PAPER: int = 3
const PAINT_GOLD: int = 4
const PAINT_TEAM_LIGHT: int = 5
const PAINT_STEEL: int = 6
const PAINT_HAT: int = 7

const HIP_Y: float = 0.34
const HIP_X: float = 0.07
const SHOULDER_Y: float = 0.60
const SHOULDER_X: float = 0.155
const HEAD_Y: float = 0.80
const HEAD_R: float = 0.185
const HAND: Vector3 = Vector3(0.205, 0.33, 0.0)
const POLE_X: float = -0.235
const POLE_TOP: float = 1.95


## Mutable arrays live on an instance so the part helpers append in place
## (packed arrays passed as arguments would be copied on every write).
var _verts: PackedVector3Array = PackedVector3Array()
var _normals: PackedVector3Array = PackedVector3Array()
var _uvs: PackedVector2Array = PackedVector2Array()
var _uv2s: PackedVector2Array = PackedVector2Array()
var _indices: PackedInt32Array = PackedInt32Array()
var _hull: bool = false


static func build() -> ArrayMesh:
	var builder: StickCrowdMesh = StickCrowdMesh.new()
	builder._figure()
	builder._hull = true
	builder._figure()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = builder._verts
	arrays[Mesh.ARRAY_NORMAL] = builder._normals
	arrays[Mesh.ARRAY_TEX_UV] = builder._uvs
	arrays[Mesh.ARRAY_TEX_UV2] = builder._uv2s
	arrays[Mesh.ARRAY_INDEX] = builder._indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A flat unit quad on the ground (XZ, centred) for the blob shadows.
static func build_shadow_quad() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-0.5, 0.0, -0.5), Vector3(0.5, 0.0, -0.5),
		Vector3(0.5, 0.0, 0.5), Vector3(-0.5, 0.0, 0.5)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([
		Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _figure() -> void:
	# Torso: a bean that widens to the shoulders, capped top and bottom.
	_lathe(PackedVector3Array([
			Vector3(0.0, 0.29, 0.0), Vector3(0.0, 0.40, 0.0),
			Vector3(0.0, 0.62, 0.0), Vector3(0.0, 0.66, 0.0)]),
			PackedFloat32Array([0.095, 0.130, 0.150, 0.110]),
			7, PART_BODY, PAINT_TEAM, true, true)
	_ellipsoid(Vector3(0.0, HEAD_Y, 0.0), Vector3(HEAD_R, HEAD_R, HEAD_R),
			8, 5, PART_HEAD, PAINT_TEAM_LIGHT, 0.0, PI)
	for side: int in [-1, 1]:
		var sx: float = float(side)
		var arm_part: int = PART_ARM_L if side < 0 else PART_ARM_R
		var leg_part: int = PART_LEG_L if side < 0 else PART_LEG_R
		var hand: Vector3 = Vector3(HAND.x * sx, HAND.y, HAND.z)
		# The shoulder end starts inside the torso so no cap is needed at any arm angle.
		_lathe(PackedVector3Array([Vector3(SHOULDER_X * sx * 0.80, SHOULDER_Y, 0.0), hand]),
				PackedFloat32Array([0.048, 0.052]), 5, arm_part, PAINT_TEAM_DARK, false, false)
		_ellipsoid(hand, Vector3(0.072, 0.072, 0.072), 5, 3, arm_part, PAINT_PAPER, 0.0, PI)
		_lathe(PackedVector3Array([Vector3(HIP_X * sx, HIP_Y + 0.02, 0.0),
				Vector3(HIP_X * sx * 1.15, 0.05, 0.0)]),
				PackedFloat32Array([0.060, 0.054]), 5, leg_part, PAINT_TEAM_DARK, false, false)
		if not _hull:
			# Boots are ink already, so they need no outline hull.
			_ellipsoid(Vector3(HIP_X * sx * 1.15, 0.045, -0.035), Vector3(0.066, 0.046, 0.100),
					5, 3, leg_part, PAINT_INK, 0.0, PI)
			_ellipsoid(Vector3(0.068 * sx, HEAD_Y + 0.025, -HEAD_R + 0.012),
					Vector3(0.034, 0.046, 0.022), 4, 2, PART_FACE, PAINT_INK, 0.0, PI)
	_props()


func _props() -> void:
	if not _hull:
		# Tool: a rod continuing past the right hand along the arm, so one prop is a blaster
		# when the arm points forward and a club when it swings.
		var shoulder: Vector3 = Vector3(SHOULDER_X, SHOULDER_Y, 0.0)
		var dir: Vector3 = (HAND - shoulder).normalized()
		_lathe(PackedVector3Array([HAND + dir * 0.03, HAND + dir * 0.34]),
				PackedFloat32Array([0.040, 0.034]), 4, PART_TOOL, PAINT_INK, false, true)
		_ellipsoid(HAND + dir * 0.34, Vector3(0.05, 0.05, 0.05), 4, 2,
				PART_TOOL, PAINT_GOLD, 0.0, PI)
	# Hat: a dome over the top of the head with a brim (hard hat or helmet by kind).
	_ellipsoid(Vector3(0.0, HEAD_Y + 0.02, 0.0), Vector3(0.212, 0.205, 0.212),
			8, 3, PART_HAT, PAINT_HAT, PI * 0.47, PI)
	_lathe(PackedVector3Array([Vector3(0.0, HEAD_Y + 0.030, 0.0), Vector3(0.0, HEAD_Y + 0.065, 0.0)]),
			PackedFloat32Array([0.275, 0.200]), 8, PART_HAT, PAINT_HAT, true, false)
	# Brute: pauldrons and horns change the silhouette, which is what reads at 30 px.
	for side: int in [-1, 1]:
		var sx: float = float(side)
		_ellipsoid(Vector3(0.185 * sx, SHOULDER_Y + 0.045, 0.0), Vector3(0.105, 0.080, 0.115),
				6, 3, PART_BRUTE, PAINT_STEEL, 0.0, PI)
		_lathe(PackedVector3Array([Vector3(0.150 * sx, HEAD_Y + 0.10, 0.0),
				Vector3(0.270 * sx, HEAD_Y + 0.21, -0.01), Vector3(0.300 * sx, HEAD_Y + 0.36, -0.02)]),
				PackedFloat32Array([0.058, 0.044, 0.006]), 5, PART_BRUTE, PAINT_PAPER, false, false)
	# Flag: pole in the left hand, finial, and a two-band banner trailing behind (+Z).
	if not _hull:
		_lathe(PackedVector3Array([Vector3(POLE_X, 0.22, -0.02), Vector3(POLE_X, POLE_TOP, -0.02)]),
				PackedFloat32Array([0.026, 0.024]), 4, PART_POLE, PAINT_INK, false, false)
	_ellipsoid(Vector3(POLE_X, POLE_TOP + 0.03, -0.02), Vector3(0.055, 0.055, 0.055),
			5, 3, PART_POLE, PAINT_GOLD, 0.0, PI)
	if not _hull:
		_cloth(POLE_TOP - 0.02, POLE_TOP - 0.30, PAINT_TEAM)
		_cloth(POLE_TOP - 0.30, POLE_TOP - 0.46, PAINT_PAPER)
		# An ink hem under the banner gives the cloth an outline without a hull.
		_cloth(POLE_TOP - 0.46, POLE_TOP - 0.50, PAINT_INK)
		_cloth(POLE_TOP + 0.02, POLE_TOP - 0.02, PAINT_INK)


## Rings of `segments` vertices around a polyline; neighbouring rings share vertices.
func _lathe(centres: PackedVector3Array, radii: PackedFloat32Array, segments: int,
		part: int, paint: int, cap_start: bool, cap_end: bool) -> void:
	var first: Vector3 = centres[0]
	var last: Vector3 = centres[centres.size() - 1]
	var axis: Vector3 = (last - first).normalized()
	var reference: Vector3 = Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT
	var side: Vector3 = axis.cross(reference).normalized()
	var up: Vector3 = axis.cross(side).normalized()
	var base: int = _verts.size()
	for ring: int in centres.size():
		for k: int in segments:
			var angle: float = TAU * float(k) / float(segments)
			var offset: Vector3 = side * cos(angle) + up * sin(angle)
			_vertex(centres[ring] + offset * radii[ring], offset, part, paint, 0.0)
	for ring: int in centres.size() - 1:
		for k: int in segments:
			var k1: int = (k + 1) % segments
			var a0: int = base + ring * segments + k
			var a1: int = base + ring * segments + k1
			var b0: int = base + (ring + 1) * segments + k
			var b1: int = base + (ring + 1) * segments + k1
			_tri(a0, b0, b1)
			_tri(a0, b1, a1)
	if cap_start:
		var centre: int = _verts.size()
		_vertex(first, -axis, part, paint, 0.0)
		for k: int in segments:
			_tri(centre, base + k, base + (k + 1) % segments)
	if cap_end:
		var centre_end: int = _verts.size()
		var end_base: int = base + (centres.size() - 1) * segments
		_vertex(last, axis, part, paint, 0.0)
		for k: int in segments:
			_tri(centre_end, end_base + k, end_base + (k + 1) % segments)


## Latitude-longitude ellipsoid with shared vertices. phi runs from 0 (bottom pole)
## to PI (top pole), so a dome is (PI / 2, PI).
func _ellipsoid(centre: Vector3, radii: Vector3, segments: int, rings: int,
		part: int, paint: int, phi0: float, phi1: float) -> void:
	var base: int = _verts.size()
	for ring: int in rings + 1:
		var phi: float = lerpf(phi0, phi1, float(ring) / float(rings))
		for k: int in segments:
			var angle: float = TAU * float(k) / float(segments)
			var unit: Vector3 = Vector3(sin(phi) * cos(angle), -cos(phi), sin(phi) * sin(angle))
			_vertex(centre + unit * radii, unit, part, paint, 0.0)
	for ring: int in rings:
		for k: int in segments:
			var k1: int = (k + 1) % segments
			var a0: int = base + ring * segments + k
			var a1: int = base + ring * segments + k1
			var b0: int = base + (ring + 1) * segments + k
			var b1: int = base + (ring + 1) * segments + k1
			_tri(a0, b0, b1)
			_tri(a0, b1, a1)


## One horizontal band of the banner between heights y0 and y1, drawn double-sided.
func _cloth(y0: float, y1: float, paint: int) -> void:
	var columns: int = 4
	var length: float = 0.62
	var base: int = _verts.size()
	for column: int in columns + 1:
		var f: float = float(column) / float(columns)
		# The banner tapers slightly toward its free end like a pennant.
		var taper: float = (y0 - y1) * 0.18 * f
		var z: float = -0.02 + length * f
		_vertex(Vector3(POLE_X, y0 - taper, z), Vector3.UP, PART_CLOTH, paint, f)
		_vertex(Vector3(POLE_X, y1 + taper, z), Vector3.UP, PART_CLOTH, paint, f)
	for column: int in columns:
		var a: int = base + column * 2
		_indices.append_array(PackedInt32Array([a, a + 1, a + 3, a, a + 3, a + 2]))
		_indices.append_array(PackedInt32Array([a, a + 3, a + 1, a, a + 2, a + 3]))


func _vertex(point: Vector3, normal: Vector3, part: int, paint: int, along: float) -> void:
	_verts.append(point)
	_normals.append(normal.normalized())
	_uvs.append(Vector2((float(part) + 0.5) / 16.0, (float(paint) + 0.5) / 8.0))
	_uv2s.append(Vector2(1.0 if _hull else 0.0, along))


## Godot front faces wind clockwise: the geometric cross product points against the
## outward normal. Body triangles are fixed up to face out; hull triangles face in,
## so cull_back leaves only the far side of the fattened hull visible as the outline.
func _tri(i0: int, i1: int, i2: int) -> void:
	var cross: Vector3 = (_verts[i1] - _verts[i0]).cross(_verts[i2] - _verts[i0])
	if cross.length_squared() < 1.0e-14:
		return
	var outward: Vector3 = _normals[i0] + _normals[i1] + _normals[i2]
	var flip: bool = outward.dot(cross) > 0.0
	if _hull:
		flip = not flip
	if flip:
		_indices.append_array(PackedInt32Array([i0, i2, i1]))
	else:
		_indices.append_array(PackedInt32Array([i0, i1, i2]))
