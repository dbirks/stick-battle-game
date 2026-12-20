extends Node3D
## 3D feasibility spike: N animated stick figures per team on one MultiMesh each.

var allies := 400
var enemies := 600
var _mm: Array[MultiMesh] = []
var _frames := 0
var _t := 0.0
var _hud: Label

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--allies="): allies = int(a.get_slice("=", 1))
		if a.begins_with("--enemies="): enemies = int(a.get_slice("=", 1))
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#8fd3ff")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.8, 0.9)
	e.fog_enabled = true
	e.fog_light_color = Color("#8fd3ff")
	e.fog_density = 0.012
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 55
	cam.position = Vector3(0, 9, 12)
	cam.rotation_degrees = Vector3(-30, 0, 0)
	add_child(cam)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(14, 120)
	ground.mesh = pm; ground.position = Vector3(0, 0, -50)
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color("#6cc46c")
	ground.material_override = gm
	add_child(ground)
	var mat := ShaderMaterial.new(); mat.shader = load("res://stick.gdshader")
	var mesh := _stick_mesh()
	_mm.append(_crowd(mesh, mat, allies, Color("#2f7dff"), 4.0, 0.0))
	_mm.append(_crowd(mesh, mat, enemies, Color("#ff3b3b"), -22.0, 1.0))
	_gate(Vector3(-2.6, 0, -8), "+12", Color(0.2, 0.6, 1.0, 0.45))
	_gate(Vector3(2.6, 0, -8), "x2", Color(0.2, 1.0, 0.4, 0.45))
	_hud = Label.new(); _hud.position = Vector2(12, 12)
	_hud.add_theme_font_size_override("font_size", 28)
	var cl := CanvasLayer.new(); cl.add_child(_hud); add_child(cl)

func _crowd(mesh: Mesh, mat: Material, n: int, col: Color, z0: float, atk: float) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	var cols := int(ceil(sqrt(n * 1.6)))
	for i in n:
		var x := (i % cols - cols / 2.0) * 0.45
		var z := z0 - (i / cols) * 0.45 * (1.0 if atk > 0.5 else -1.0) * -1.0
		var basis := Basis(Vector3.UP, PI if atk > 0.5 else 0.0).scaled(Vector3.ONE * 0.5)
		mm.set_instance_transform(i, Transform3D(basis, Vector3(x, 0, z)))
		mm.set_instance_color(i, col)
		mm.set_instance_custom_data(i, Color(randf(), atk * float(i % 3 == 0), 0, 0))
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mat
	add_child(mi)
	return mm

func _gate(p: Vector3, text: String, c: Color) -> void:
	var m := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(4.8, 2.6, 0.15); m.mesh = bm
	var sm := StandardMaterial3D.new(); sm.albedo_color = c; sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material_override = sm; m.position = p + Vector3(0, 1.3, 0); add_child(m)
	var l := Label3D.new(); l.text = text; l.font_size = 160; l.outline_size = 24
	l.position = p + Vector3(0, 1.4, 0.1); l.billboard = BaseMaterial3D.BILLBOARD_DISABLED; add_child(l)

func _limb(st: SurfaceTool, a: Vector3, b: Vector3, r: float, part: int) -> void:
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.FORWARD if abs(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	var up := axis.cross(side)
	var seg := 6
	st.set_color(Color.WHITE); st.set_uv(Vector2(part / 5.0, 0))
	for k in seg:
		var a0 := TAU * k / seg; var a1 := TAU * (k + 1) / seg
		var o0 := (side * cos(a0) + up * sin(a0)) * r; var o1 := (side * cos(a1) + up * sin(a1)) * r
		for v in [a + o0, b + o0, b + o1, a + o0, b + o1, a + o1]:
			st.set_normal(((v - a) - axis * (v - a).dot(axis)).normalized()); st.add_vertex(v)

func _stick_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := 0.09
	_limb(st, Vector3(0, 0.8, 0), Vector3(0, 1.45, 0), r * 1.2, 0)
	_limb(st, Vector3(0, 1.35, 0), Vector3(-0.32, 0.9, 0.05), r, 1)
	_limb(st, Vector3(0, 1.35, 0), Vector3(0.32, 0.9, 0.05), r, 2)
	_limb(st, Vector3(0, 0.8, 0), Vector3(-0.18, 0.0, 0), r, 3)
	_limb(st, Vector3(0, 0.8, 0), Vector3(0.18, 0.0, 0), r, 4)
	var sph := SphereMesh.new(); sph.radius = 0.2; sph.height = 0.4; sph.radial_segments = 10; sph.rings = 6
	var arr := sph.get_mesh_arrays()
	st.set_color(Color.WHITE); st.set_uv(Vector2.ZERO)
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in idx: st.set_normal(nrm[i]); st.add_vertex(verts[i] + Vector3(0, 1.68, 0))
	return st.commit()

func _process(delta: float) -> void:
	_frames += 1; _t += delta
	for k in _mm.size():
		pass
	if _t >= 1.0:
		var fps := _frames / _t
		_hud.text = "%d fps  %d+%d figures" % [fps, allies, enemies]
		if OS.get_cmdline_user_args().has("--shot") and Engine.get_process_frames() > 120 and not has_meta("shot"):
			set_meta("shot", true); get_viewport().get_texture().get_image().save_png("user://shot.png"); print("SHOT ", ProjectSettings.globalize_path("user://shot.png"))
		print("FPS %.1f allies=%d enemies=%d" % [fps, allies, enemies])
		_frames = 0; _t = 0.0
