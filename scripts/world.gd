class_name World
extends Node3D
## Cenários: "estande" (plano, alvos medidos) e "mata" (relevo, araucárias, sub-bosque).

const SIZE := 270.0
const BASE_Z := 108.0
## Tipos de local que o sorteio espalha pelo mapa.
const SITES := {"cabana": "Cabana", "serraria": "Serraria", "bunker": "Bunker", "trincheira": "Trincheira", "deposito": "Depósito"}
const CHUNK := 45.0             ## a mata é desenhada em blocos, para descartar o que está fora da tela
var mode := "estande"
var paper: StaticBody3D
var paper_dist := 50.0
var flag: Node3D
var obstacles: Array = []       ## para a navegação e os abrigos dos bots
var flags: Array = []            ## [{id, name, kind, pos, turn}], sorteadas a cada partida
var reflect := false            ## metade amarela: espelho em z ou giro de 180 graus
var _amp := 6.5
var _forts: Array = []          ## só barricadas
var _cloth: Array = []
var _hills := FastNoiseLite.new()
var _mats := {}

func height(x: float, z: float) -> float:
	if mode == "estande":
		return 0.0
	# plano junto às bandeiras e às bases
	var k := smoothstep(4.0, 22.0, BASE_Z + 14.0 - absf(z)) if absf(x) < 60.0 else 1.0
	k = lerpf(k, 1.0, smoothstep(40.0, 60.0, absf(x)))
	for f in flags:
		var d: float = Vector2(x, z).distance_to(f.pos)
		if d < 26.0:
			k *= smoothstep(9.0, 26.0, d)
	return (_hills.get_noise_2d(x, z) * _amp + _hills.get_noise_2d(x * 4.0, z * 4.0 + 900.0) * 0.6) * k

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
	if mode == "mata":
		_plan()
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
	var n := 2 if mode == "estande" else 136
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
func _multi(mesh: Mesh, color: Color, xf: Array[Transform3D], vary := 0.12, two_sided := false, far := 0.0) -> void:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	if two_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cells := {}
	for t in xf:
		var k := Vector2i(floori(t.origin.x / CHUNK), floori(t.origin.z / CHUNK))
		if not cells.has(k):
			cells[k] = []
		cells[k].append(t)
	for k: Vector2i in cells:
		var o := Vector3((k.x + 0.5) * CHUNK, 0, (k.y + 0.5) * CHUNK)
		var list: Array = cells[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			var t: Transform3D = list[i]
			mm.set_instance_transform(i, Transform3D(t.basis, t.origin - o))
			mm.set_instance_color(i, color.lightened(randf() * vary).darkened(randf() * vary))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.position = o
		if far > 0.0:
			mi.visibility_range_end = far + CHUNK      # além disso a neblina já esconde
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
	var bodies := {}
	var half := SIZE * 0.5 - 4.0
	for i in randi_range(700, 960):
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
		var key := Vector2i(floori(x / CHUNK), floori(z / CHUNK))
		if not bodies.has(key):
			var sb := StaticBody3D.new()
			sb.set_meta("kind", "madeira")
			add_child(sb)
			bodies[key] = sb
		bodies[key].add_child(cs)
		obstacles.append({"c": Vector2(x, z), "r": rad})
	for i in randi_range(2200, 3000):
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
	_multi(leaf, Color(0.20, 0.32, 0.12), bush, 0.2, true, 105.0)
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
	if absf(z) > BASE_Z - 6.0 and absf(x) < 26.0:
		return true
	for f in flags:
		if p.distance_to(f.pos) < 7.0 + m:
			return true
	for o in _forts:
		if p.distance_to(o.c) < o.half.x + 0.9 + m:
			return true
	return false

## Barricadas e abrigos, espelhados para nenhum lado levar vantagem.
## kind: 0 tábuas, 1 tora, 2 sacos de areia, 3 parede de cabana.
func _place(x: float, z: float, half: float, h: float, yaw: float, kind: int, once := false) -> void:
	for s in (1 if once else 2):
		var c := Vector2(x, z) if s == 0 else _mirror(Vector2(x, z))
		if s == 1:
			yaw = -yaw if reflect else yaw
		var y := height(c.x, c.y)
		var b: Node3D
		var thick: float = [0.16, h, 0.5, 0.22][kind]
		if kind == 1:
			b = _log(half, h * 0.5, Vector3(c.x, y + h * 0.5 - 0.12, c.y))
		else:
			b = StaticBody3D.new()
			b.set_meta("kind", "madeira")
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = Vector3(half * 2.0, h + 0.8, thick)
			cs.shape = sh
			b.add_child(cs)
			var k := Kit.new()              # uma malha por barricada
			var w := Color("9a7a52") if kind == 0 else (Color("b0a47c") if kind == 2 else Color("8a7a66"))
			k.box(sh.size, Vector3.ZERO, w)
			var top := h * 0.5 + 0.4
			if kind == 0:
				for e in [-0.42, 0.42]:
					k.box(Vector3(0.12, h + 0.3, 0.3), Vector3(e * half * 2.0, 0.25, 0.0), w.darkened(0.25))
			elif kind == 2:
				for q in int(h / 0.24):
					k.box(Vector3(half * 2.0 + 0.06, 0.05, 0.56), Vector3(0, top - 0.24 - q * 0.24, 0), w.darkened(0.22))
			else:
				for q in 4:
					k.box(Vector3(half * 2.0 + 0.04, 0.05, thick + 0.05), Vector3(0, top - 0.3 - q * 0.55, 0), w.darkened(0.3))
			k.node(b)
			b.position = Vector3(c.x, y + h * 0.5 - 0.4, c.y)
			add_child(b)
		b.rotation.y = yaw
		var o := {"c": c, "half": Vector2(half, (h * 0.5 if kind == 1 else thick * 0.5)), "n": Vector2(sin(yaw), cos(yaw)), "low": h < 1.5}
		obstacles.append(o)
		_forts.append(o)

func _mirror(p: Vector2) -> Vector2:
	return Vector2(p.x, -p.y) if reflect else -p

## Sorteia relevo e bandeiras. A e B ficam na metade azul, D e E são o reflexo delas,
## C fica à mesma distância das duas bases.
func _plan() -> void:
	reflect = randf() < 0.5
	_amp = randf_range(3.5, 9.0)
	_hills.frequency = randf_range(0.009, 0.015)
	var kinds := SITES.keys()
	kinds.shuffle()
	var c := Vector2(randf_range(-38, 38), 0) if reflect else Vector2.ZERO
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	for i in 200:
		a = Vector2(randf_range(-98, -26), randf_range(24, 74))
		b = Vector2(randf_range(26, 98), randf_range(24, 74))
		if a.distance_to(b) > 70.0 and a.distance_to(c) > 46.0 and b.distance_to(c) > 46.0 and absf(a.distance_to(base_pos()) - b.distance_to(base_pos())) < 40.0:
			break
	var ta := randi() % 4
	var tb := randi() % 4
	flags = [{"id": "A", "pos": a, "kind": kinds[0], "turn": ta}, {"id": "B", "pos": b, "kind": kinds[1], "turn": tb},
		{"id": "C", "pos": c, "kind": kinds[2], "turn": randi() % 2}]
	var rest := [{"pos": _mirror(a), "kind": kinds[0]}, {"pos": _mirror(b), "kind": kinds[1]}]
	rest.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.pos.x < q.pos.x)
	for i in 2:
		rest[i].id = ["D", "E"][i]
		flags.append(rest[i])
	for f in flags:
		f.name = SITES[f.kind]

func base_pos() -> Vector2:
	return Vector2(0, BASE_Z)

## Peças de cada local, em volta da bandeira: [x, z, meia largura, altura, giro, tipo].
func _pieces(kind: String) -> Array:
	match kind:
		"cabana":       # ruína com portas e janelas
			return [[-4.2, 5.0, 1.7, 2.3, 0.0, 3], [3.6, 5.0, 2.3, 2.3, 0.0, 3], [0.2, 5.0, 1.1, 1.0, 0.0, 3], [-4.0, -5.0, 2.0, 2.3, 0.0, 3], [4.2, -5.0, 1.7, 2.3, 0.0, 3],
				[-6.0, 2.6, 2.3, 2.3, PI / 2, 3], [-6.0, -3.4, 1.5, 2.3, PI / 2, 3], [-6.0, -0.8, 1.0, 1.0, PI / 2, 3], [6.0, 3.4, 1.5, 2.3, PI / 2, 3], [6.0, -2.6, 2.3, 2.3, PI / 2, 3]]
		"serraria":     # pilhas de toras e tábuas
			return [[-5.5, 4.5, 2.4, 0.95, 0.3, 1], [5.0, 5.5, 2.2, 0.95, -0.4, 1], [-6.5, -3.0, 2.2, 0.95, 1.3, 1], [6.8, -2.0, 1.8, 2.1, 1.7, 0],
				[0.5, -6.5, 2.0, 2.1, 0.1, 0], [0.0, 8.8, 1.8, 2.1, -0.1, 0], [-10.5, 1.0, 1.6, 1.1, 1.5, 2]]
		"bunker":       # sacos de areia em volta e quebra-vento
			return [[0.0, 6.5, 2.2, 1.1, 0.0, 2], [0.0, -6.5, 2.2, 1.1, 0.0, 2], [6.5, 0.0, 2.2, 1.1, PI / 2, 2], [-6.5, 0.0, 2.2, 1.1, PI / 2, 2],
				[7.5, 8.0, 1.5, 2.1, 0.7, 0], [-7.5, -8.0, 1.5, 2.1, 0.7, 0]]
		"trincheira":   # duas linhas de sacos com passagens
			return [[-6.0, 4.2, 2.6, 1.1, 0.0, 2], [1.0, 4.2, 2.4, 1.1, 0.0, 2], [7.6, 4.2, 1.8, 1.1, 0.0, 2], [-7.6, -4.2, 1.8, 1.1, 0.0, 2], [-1.0, -4.2, 2.4, 1.1, 0.0, 2], [6.0, -4.2, 2.6, 1.1, 0.0, 2],
				[-10.6, 0.0, 1.4, 2.1, PI / 2, 0], [10.6, 0.0, 1.4, 2.1, PI / 2, 0]]
	return [[-5.0, 5.0, 2.6, 2.4, 0.0, 3], [-7.4, 2.8, 2.0, 2.4, PI / 2, 3], [5.0, -5.0, 2.6, 2.4, 0.0, 3], [7.4, -2.8, 2.0, 2.4, PI / 2, 3],
		[4.5, 4.0, 1.1, 1.1, 0.5, 3], [-4.5, -4.0, 1.1, 1.1, 0.5, 3], [0.5, 8.5, 1.4, 2.1, 0.2, 0], [-0.5, -8.5, 1.4, 2.1, 0.2, 0]]      # depósito

func _fort() -> void:
	for i in 3:
		var f: Dictionary = flags[i]
		for q in _pieces(f.kind):
			var p := Vector2(q[0], q[1])
			for k in f.turn:
				p = p.orthogonal()            # (x, z) -> (z, -x): giro de +90 graus em torno de y
			p += f.pos
			if i == 2:                    # C: só metade das peças; o reflexo faz a outra
				if p.y < -0.5 or absf(p.y) <= 0.5 and not reflect and p.x < f.pos.x:
					continue
				if absf(p.y) <= 0.5 and reflect:
					_place(p.x, 0.0, q[2], q[3], q[4] + f.turn * PI / 2, q[5], true)
					continue
			_place(p.x, p.y, q[2], q[3], q[4] + f.turn * PI / 2, q[5])
	# saída de cada base
	for x in [-30.0, -18.0, -7.0, 7.0, 18.0, 30.0]:
		_place(x, BASE_Z - 11.0 + absf(x) * 0.12, 1.5, 2.1, 0.0, 0)
	# resto do mapa: malha com variação
	var dens := randf_range(0.55, 0.85)
	for i in range(-7, 8):
		for j in 6:
			var x := i * 16.5 + randf_range(-6, 6)
			var z := 9.0 + j * 15.0 + randf_range(-5, 5)
			var free := randf() < dens
			for q in flags:
				if Vector2(x, z).distance_to(q.pos) < 15.0:
					free = false
			if free:
				var k := randi() % 3
				_place(x, z, randf_range(1.1, 1.9), [2.1, 0.9, 1.1][k], randf_range(-0.6, 0.6), k)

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

## Mastros e círculos de captura (modo Domínio).
func add_flags() -> void:
	for f in flags:
		var p: Vector2 = f.pos
		var y := height(p.x, p.y)
		box(Vector3(0.07, 6.5, 0.07), Vector3(p.x, y + 3.25, p.y), Color("c9ccd0"))
		var c := box(Vector3(0.03, 1.1, 1.8), Vector3(p.x, y + 5.9, p.y + 0.95), Color.WHITE) as MeshInstance3D
		c.material_override = StandardMaterial3D.new()
		_cloth.append(c)
		var ring := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = Match.FLAG_R - 0.06
		t.outer_radius = Match.FLAG_R + 0.06
		t.rings = 60
		t.ring_segments = 4
		t.material = mat(Color("e8e4d0"))
		ring.mesh = t
		ring.position = Vector3(p.x, y + 0.1, p.y)
		add_child(ring)

func set_flag(i: int, c: Color) -> void:
	if i < _cloth.size():
		(_cloth[i].material_override as StandardMaterial3D).albedo_color = c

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
