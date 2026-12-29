class_name World
extends Node3D
## Cenários: "estande" (plano, alvos medidos) e "mata" (relevo, araucárias, sub-bosque).

const SIZE := 170.0
var mode := "estande"
var paper: StaticBody3D
var paper_dist := 50.0
var flag: Node3D
var obstacles: Array = []       ## para a navegação e os abrigos dos bots
var _cloth: MeshInstance3D
var _hills := FastNoiseLite.new()
var _mats := {}

func height(x: float, z: float) -> float:
	if mode == "estande":
		return 0.0
	# plano junto à bandeira e às bases
	var k := smoothstep(9.0, 26.0, Vector2(x, z).length()) * smoothstep(4.0, 20.0, 82.0 - absf(z))
	return (_hills.get_noise_2d(x, z) * 5.0 + _hills.get_noise_2d(x * 4.0, z * 4.0 + 900.0) * 0.6) * k

func mat(c: Color, rough := 0.95) -> StandardMaterial3D:
	if not _mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		_mats[c] = m
	return _mats[c]

func build(which: String, bbs: BBManager, rng_seed: int) -> void:
	mode = which
	seed(rng_seed)
	_hills.seed = rng_seed
	_hills.frequency = 0.012
	_light()
	_ground()
	if mode == "estande":
		_range()
	else:
		_forest(bbs)
	randomize()

func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 1.1 if mode == "estande" else 0.85
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 55.0
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.70, 0.78, 0.84)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.76, 0.80)
	env.ambient_light_energy = 0.65
	if mode == "mata":
		env.fog_enabled = true
		env.fog_light_color = Color(0.66, 0.74, 0.76)
		env.fog_density = 0.007
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _ground() -> void:
	var n := 2 if mode == "estande" else 86
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := SIZE * 0.5
	var step := SIZE / (n - 1)
	var base := Color(0.17, 0.23, 0.10) if mode == "estande" else Color(0.27, 0.25, 0.16)
	for j in n:
		for i in n:
			var x := -half + i * step
			var z := -half + j * step
			st.set_color(base.lightened(randf() * 0.10).lerp(Color(0.22, 0.31, 0.15), randf() * 0.5 if mode == "mata" else 0.0))
			st.add_vertex(Vector3(x, height(x, z), z))
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			for k in [a, a + 1, a + n, a + 1, a + n + 1, a + n]:
				st.add_index(k)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	mi.material_override = m
	add_child(mi)
	var body := StaticBody3D.new()
	body.set_meta("kind", "chao")
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)

func box(size: Vector3, pos: Vector3, color: Color, kind := "", parent: Node3D = self) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat(color)
	mi.mesh = bm
	if kind == "":
		mi.position = pos
		parent.add_child(mi)
		return mi
	var b := StaticBody3D.new()
	b.set_meta("kind", kind)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	b.add_child(mi)
	b.position = pos
	parent.add_child(b)
	return b

func label(text: String, pos: Vector3, size := 0.012) -> void:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = size
	l.font_size = 64
	l.outline_size = 14
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = pos
	add_child(l)

# ---------- ESTANDE ----------
func _range() -> void:
	# O jogador fica em z = +75 e atira para -Z.
	box(Vector3(6, 0.9, 0.1), Vector3(0, 0.45, 74.2), Color(0.45, 0.33, 0.2), "madeira")
	for d in range(20, 121, 10):
		var x := -d * (0.42 - (d - 20) * 0.0036)   # separadas em ângulo, para não se cobrirem
		_plate(Vector3(x, 1.3, 75.0 - d), 0.15, d)
		_plate(Vector3(x + 1.2, 1.1, 75.0 - d), 0.075, d)
		label("%d m" % d, Vector3(x + 0.5, 1.95, 75.0 - d), 0.004 + d * 0.00006)
		box(Vector3(24, 0.02, 0.08), Vector3(0, 0.01, 75.0 - d), Color(0.75, 0.75, 0.7))
	box(Vector3(60, 7, 2), Vector3(0, 3.5, -62), Color(0.36, 0.29, 0.19), "chao")
	# silhuetas
	for d in [35, 55, 75]:
		box(Vector3(0.45, 1.0, 0.04), Vector3(6, 0.95, 75.0 - d), Color(0.3, 0.33, 0.2), "madeira")
		box(Vector3(0.2, 0.24, 0.04), Vector3(6, 1.6, 75.0 - d), Color(0.3, 0.33, 0.2), "madeira")
		label("silhueta %d m" % d, Vector3(6, 2.1, 75.0 - d), 0.005)
	_flag(Vector3(3.5, 0, 45))
	set_paper(paper_dist)

func _plate(p: Vector3, radius: float, d: int) -> void:
	var b := StaticBody3D.new()
	b.set_meta("kind", "aco")
	b.set_meta("nome", "placa %d cm a %d m" % [roundi(radius * 200), d])
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = 0.01
	c.radial_segments = 24
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.92, 0.55, 0.12) if radius > 0.1 else Color(0.9, 0.9, 0.9)
	c.material = m
	mi.mesh = c
	mi.rotation_degrees.x = 90
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = 0.01
	cs.shape = sh
	cs.rotation_degrees.x = 90
	b.add_child(mi)
	b.add_child(cs)
	b.position = p
	add_child(b)
	box(Vector3(0.04, p.y - radius, 0.04), Vector3(p.x, (p.y - radius) * 0.5, p.z - 0.04), Color(0.3, 0.3, 0.3))

func swing(plate: Node3D, energy: float) -> void:
	var tw := create_tween()
	var a := clampf(energy * 0.9, 0.08, 0.7)
	tw.tween_property(plate, "rotation:x", -a, 0.05)
	tw.tween_property(plate, "rotation:x", a * 0.5, 0.16)
	tw.tween_property(plate, "rotation:x", 0.0, 0.2)

func set_paper(d: float) -> void:
	paper_dist = d
	if is_instance_valid(paper):
		paper.free()
	paper = box(Vector3(1.4, 1.4, 0.01), Vector3(0, 1.5, 75.0 - d), Color(0.93, 0.92, 0.86), "papel") as StaticBody3D
	for r in [0.6, 0.45, 0.3, 0.15, 0.05]:
		var mi := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = r - 0.006
		t.outer_radius = r + 0.006
		t.rings = 40
		t.ring_segments = 4
		t.material = mat(Color(0.12, 0.12, 0.12) if r > 0.05 else Color(0.8, 0.1, 0.1))
		mi.mesh = t
		mi.rotation_degrees.x = 90
		mi.scale.y = 0.2
		mi.position.z = 0.006
		paper.add_child(mi)

func hole(p: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.009
	s.height = 0.018
	s.radial_segments = 8
	s.rings = 4
	s.material = mat(Color(0.85, 0.05, 0.05))
	mi.mesh = s
	mi.position = paper.to_local(p) * Vector3(1, 1, 0) + Vector3(0, 0, 0.008)
	mi.set_meta("furo", true)
	paper.add_child(mi)

func _flag(p: Vector3) -> void:
	box(Vector3(0.04, 2.2, 0.04), p + Vector3(0, 1.1, 0), Color(0.8, 0.8, 0.8))
	flag = Node3D.new()
	flag.position = p + Vector3(0, 2.15, 0)
	add_child(flag)
	box(Vector3(0.02, 0.12, 0.9), Vector3(0, 0, -0.45), Color(0.95, 0.25, 0.1), "", flag)

## Fita de vento: aponta para onde o vento vai e levanta conforme a velocidade.
func update_flag(w: Vector3) -> void:
	if not is_instance_valid(flag):
		return
	var s := w.length()
	if s > 0.05:
		flag.rotation.y = lerp_angle(flag.rotation.y, atan2(-w.x, -w.z), 0.05)
	flag.rotation.x = lerpf(flag.rotation.x, -deg_to_rad(85.0 * exp(-s * 0.35)), 0.05)

# ---------- MATA ----------
func _multi(mesh: Mesh, color: Color, xf: Array[Transform3D], vary := 0.12, two_sided := false) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, color.lightened(randf() * vary).darkened(randf() * vary))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	if two_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	add_child(mi)

func _forest(bbs: BBManager) -> void:
	_fort()
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.75; trunk.bottom_radius = 1.0; trunk.height = 1.0
	trunk.radial_segments = 9; trunk.rings = 1
	var crown := CylinderMesh.new()          # copa em taça da araucária
	crown.top_radius = 1.0; crown.bottom_radius = 0.35; crown.height = 1.0
	crown.radial_segments = 10; crown.rings = 1
	var tuft := SphereMesh.new()
	tuft.radius = 1.0; tuft.height = 2.0; tuft.radial_segments = 7; tuft.rings = 4
	var leaf := _leaf_cluster()
	var t: Array[Transform3D] = []
	var c: Array[Transform3D] = []
	var bush: Array[Transform3D] = []
	var small: Array[Transform3D] = []
	var trees := StaticBody3D.new()
	trees.set_meta("kind", "madeira")
	add_child(trees)
	var half := SIZE * 0.5 - 4.0
	for i in 330:
		var x := randf_range(-half, half)
		var z := randf_range(-half, half)
		if _reserved(x, z, 0.8):
			continue
		var big := randf() < 0.45
		var rad := randf_range(0.2, 0.42) if big else randf_range(0.06, 0.16)
		var h := randf_range(13, 20) if big else randf_range(5, 9)
		var y := height(x, z) - 0.3
		t.append(Transform3D(Basis.from_scale(Vector3(rad, h, rad)), Vector3(x, y + h * 0.5, z)))
		if big:
			for k in 3:
				var w := randf_range(2.6, 3.8) * (1.0 - 0.18 * k)
				c.append(Transform3D(Basis.from_scale(Vector3(w, 0.9, w)), Vector3(x, y + h - k * 1.4, z)))
		else:
			small.append(Transform3D(Basis.from_scale(Vector3(1.5, 1.7, 1.5)), Vector3(x, y + h, z)))
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = rad * 0.95
		sh.height = h
		cs.shape = sh
		cs.position = Vector3(x, y + h * 0.5, z)
		trees.add_child(cs)
		obstacles.append({"c": Vector2(x, z), "r": rad})
	for i in 1050:
		var x := randf_range(-half, half)
		var z := randf_range(-half, half)
		if _reserved(x, z, -1.0):
			continue
		var tall := randf() < 0.38            # moitas altas quebram as linhas de visão longas
		var r := randf_range(1.0, 1.7) if tall else randf_range(0.45, 1.1)
		var p := Vector3(x, height(x, z) + r * (0.75 if tall else 0.5), z)
		bush.append(Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * r), p))
		bbs.add_leaf(p, r)
	_multi(trunk, Color(0.30, 0.24, 0.19), t)
	_multi(crown, Color(0.13, 0.24, 0.13), c)
	_multi(tuft, Color(0.20, 0.33, 0.14), small)
	_multi(leaf, Color(0.20, 0.32, 0.12), bush, 0.2, true)
	# limites
	for s in [-1.0, 1.0]:
		for ax in 2:
			var w := StaticBody3D.new()
			w.set_meta("kind", "chao")
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = Vector3(1, 40, SIZE) if ax == 0 else Vector3(SIZE, 40, 1)
			cs.shape = sh
			w.add_child(cs)
			w.position = Vector3(s * (half + 2.0), 0, 0) if ax == 0 else Vector3(0, 0, s * (half + 2.0))
			add_child(w)

## Áreas livres: bases, bandeira e volta das barricadas.
func _reserved(x: float, z: float, m: float) -> bool:
	var p := Vector2(x, z)
	if p.length() < 6.0 + m or absf(z) > 62.0 and absf(x) < 26.0:
		return true
	for o in obstacles:
		if o.has("half") and p.distance_to(o.c) < o.half.x + 0.9 + m:
			return true
	return false

## Barricadas e abrigos, espelhados para nenhum lado levar vantagem.
func _fort() -> void:
	var w := Color("6f5638")
	var place := func(x: float, z: float, half: float, h: float, yaw: float, kind: int) -> void:
		for s in ([1.0, -1.0] if absf(z) + absf(x) > 0.1 else [1.0]):
			var c: Vector2 = Vector2(x, z) * s
			var y := height(c.x, c.y)
			var low := h < 1.5
			var b: Node3D
			if kind == 1:           # tora caída
				b = _log(half, h * 0.5, Vector3(c.x, y + h * 0.5 - 0.12, c.y))
			else:
				b = box(Vector3(half * 2.0, h + 0.8, 0.16 if kind == 0 else 0.5), Vector3(c.x, y + h * 0.5 - 0.4, c.y), w if kind == 0 else Color("8d8260"), "madeira")
				if kind == 0:
					for e in [-0.42, 0.42]:
						box(Vector3(0.12, h + 0.3, 0.3), Vector3(e * half * 2.0, 0.25, 0.0), w.darkened(0.25), "", b)
				else:
					for k in int(h / 0.24):       # sacos de areia
						box(Vector3(half * 2.0 + 0.06, 0.05, 0.56), Vector3(0, -h * 0.5 + 0.4 + k * 0.24, 0), Color("6e6547"), "", b)
			b.rotation.y = yaw
			obstacles.append({"c": c, "half": Vector2(half, (h * 0.5 if kind == 1 else (0.16 if kind == 0 else 0.28))), "n": Vector2(sin(yaw), cos(yaw)), "low": low})
	# bandeira central: sacos de areia em volta
	for a in [0.5, 1.5]:
		place.call(sin(a * PI * 0.5) * 7.0, cos(a * PI * 0.5) * 7.0, 1.6, 1.1, a * PI * 0.5, 2)
	place.call(11.0, 1.0, 1.4, 2.1, 1.45, 0)
	# saída de cada base
	for x in [-18.0, -7.0, 7.0, 18.0]:
		place.call(x, 58.0 + absf(x) * 0.12, 1.5, 2.1, 0.0, 0)
	# faixas do meio: posições fixas com pequena variação
	for q in [[-46, 40], [-30, 44], [-12, 40], [10, 43], [28, 38], [47, 42], [-56, 24], [-38, 27], [-21, 25], [-4, 28], [17, 26], [36, 22], [57, 27],
			[-48, 9], [-31, 12], [-17, 13], [6, 17], [24, 11], [40, 8], [60, 10], [-66, 2], [31, 1]]:
		var k := randi() % 3
		place.call(q[0] + randf_range(-3, 3), q[1] + randf_range(-3, 3), randf_range(1.1, 1.9), [2.1, 0.9, 1.1][k], randf_range(-0.6, 0.6), k)

func _log(half: float, r: float, p: Vector3) -> Node3D:
	var b := StaticBody3D.new()
	b.set_meta("kind", "madeira")
	var n := Node3D.new()
	n.rotation.z = PI * 0.5
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r * 0.92
	c.bottom_radius = r
	c.height = half * 2.0
	c.radial_segments = 11
	c.material = mat(Color("4d3d2e"))
	mi.mesh = c
	n.add_child(mi)
	b.add_child(n)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = half * 2.0
	cs.shape = sh
	cs.rotation.z = PI * 0.5
	b.add_child(cs)
	b.position = p
	add_child(b)
	return b

## Mastro da bandeira no centro (modo Domínio).
func add_flag() -> void:
	var y := height(0, 0)
	box(Vector3(0.07, 5.0, 0.07), Vector3(0, y + 2.5, 0), Color("c9ccd0"))
	_cloth = box(Vector3(0.03, 0.9, 1.5), Vector3(0, y + 4.5, 0.8), Color.WHITE) as MeshInstance3D
	_cloth.material_override = StandardMaterial3D.new()
	var ring := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = Match.FLAG_R - 0.06
	t.outer_radius = Match.FLAG_R + 0.06
	t.rings = 60
	t.ring_segments = 4
	t.material = mat(Color("e8e4d0"))
	ring.mesh = t
	ring.position.y = y + 0.1
	add_child(ring)

func set_flag(c: Color) -> void:
	if is_instance_valid(_cloth):
		(_cloth.material_override as StandardMaterial3D).albedo_color = c

## Arbusto: folhas soltas dentro de uma esfera unitária (dá para ver através dele).
func _leaf_cluster() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 64:
		var d := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()
		var p := d * pow(randf(), 0.45)
		var a := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()
		var b := a.cross(d).normalized()
		var s := randf_range(0.18, 0.34)
		var q := [p + a * s, p + b * s * 0.45, p - a * s, p - b * s * 0.45]
		var shade := Color.WHITE * randf_range(0.75, 1.15)
		for tri in [[0, 1, 2], [0, 2, 3]]:
			for k in tri:
				st.set_color(Color(shade.r, shade.g, shade.b))
				st.set_normal((d + Vector3.UP).normalized())
				st.add_vertex(q[k])
	return st.commit()
