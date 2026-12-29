class_name LabView
extends SubViewportContainer
## Vista 3D do laboratório. Mesmos eixos do jogo: -Z é a linha de tiro.

signal picked(time: float)

const LINE := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float width = 3.0;
void vertex() {
	mat4 m = PROJECTION_MATRIX * MODELVIEW_MATRIX;
	vec4 a = m * vec4(VERTEX, 1.0);
	vec4 b = m * vec4(VERTEX + NORMAL * 0.05, 1.0);
	vec2 d = (b.xy / b.w - a.xy / a.w) * VIEWPORT_SIZE;
	d = length(d) > 1e-6 ? normalize(d) : vec2(1.0, 0.0);
	a.xy += vec2(-d.y, d.x) * UV.y * width / VIEWPORT_SIZE * a.w;
	POSITION = a;
}
void fragment() { ALBEDO = COLOR.rgb; ALPHA = COLOR.a; }"""

var lab: Lab
var vp := SubViewport.new()
var cam := Camera3D.new()
var root := Node3D.new()
var tracks := Node3D.new()
var grid := Node3D.new()
var windn := Node3D.new()
var ball := Node3D.new()
var arrows := {}
var show_vectors := true
var show_wind := true
var show_mc := true
var vex := 5.0               ## ampliação vertical
var lateral_too := false
var target := Vector3(0, 3, -35)
var yaw := 0.9
var pitch := 0.28
var dist := 60.0
var ortho := false
var _mat := ShaderMaterial.new()
var _thin := ShaderMaterial.new()
var _drag := Vector2.ZERO
var _orient := Basis()
var _last_t := 0.0
const SLOW := 1.0 / 60.0     ## a rotação é mostrada 60x mais lenta

func setup(l: Lab) -> void:
	lab = l
	stretch = true
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(300, 180)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED if World.light else Viewport.MSAA_4X
	add_child(vp)
	vp.add_child(root)
	for n in [cam, tracks, grid, windn, ball]:
		root.add_child(n)
	cam.far = 1500.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1b2025")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 40, 0)
	root.add_child(sun)
	var sh := Shader.new()
	sh.code = LINE
	_mat.shader = sh
	_mat.set_shader_parameter("width", 4.0)
	_thin.shader = sh
	_thin.set_shader_parameter("width", 1.4)
	_ball()
	for a in [["peso", "e8edf2"], ["arrasto", "ff5a4d"], ["sust", "7ddc6a"], ["total", "f2d24b"]]:
		arrows[a[0]] = _arrow(Color(a[1]))
	arrows["eixo"] = _arrow(Color("a08bff"))
	rebuild_grid()

func warp(p: Vector3) -> Vector3:
	return Vector3(p.x * (vex if lateral_too else 1.0), p.y * vex, p.z)

func _ball() -> void:
	# esfera em gomos de duas cores, para a rotação ser visível
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		for j in 8:
			var q := []
			for o in [[0, 0], [1, 0], [1, 1], [0, 1]]:
				var a: float = (i + o[0]) * TAU / 16.0
				var b: float = (j + o[1]) * PI / 8.0
				q.append(Vector3(cos(b), sin(b) * cos(a), sin(b) * sin(a)))   # polos no eixo X
			st.set_color(Color("f4f1e6") if (i / 4) % 2 == 0 else Color("ff8a2a"))
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(q[k])
				st.add_vertex(q[k])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	ball.add_child(mi)

func _arrow(c: Color) -> Node3D:
	var n := Node3D.new()
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = true
	for d in [[0.025, 0.025, 0.8, 0.4], [0.0, 0.075, 0.2, 0.9]]:
		var mi := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = d[0]
		cy.bottom_radius = d[1]
		cy.height = d[2]
		cy.radial_segments = 8
		mi.mesh = cy
		mi.position.y = d[3]
		mi.material_override = m
		n.add_child(mi)
	root.add_child(n)
	return n

func _place(n: Node3D, at: Vector3, v: Vector3, length: float, thick: float) -> void:
	n.visible = length > 1e-4 and v.length() > 1e-12
	if not n.visible:
		return
	var y := v.normalized()
	var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.UP).normalized()
	n.transform = Transform3D(Basis(x * thick, y * length, x.cross(y) * thick), at)

## Linha de espessura constante na tela.
func line(pts: PackedVector3Array, cols: PackedColorArray, mat: Material, parent: Node3D) -> void:
	if pts.size() < 2:
		return
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	for i in pts.size():
		var t := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		for s in [-1.0, 1.0]:
			v.append(pts[i])
			n.append(t)
			c.append(cols[mini(i, cols.size() - 1)])
			uv.append(Vector2(0, s))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = uv
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, a)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	parent.add_child(mi)

static func speed_color(f: float) -> Color:
	var stops: Array[Color] = [Color("2f5fd0"), Color("22c3e6"), Color("7ddc6a"), Color("f2d24b"), Color("ff5a2a")]
	var x := clampf(f, 0.0, 0.9999) * 4.0
	return stops[int(x)].lerp(stops[int(x) + 1], x - int(x))

func _clear(n: Node3D) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()

func rebuild_tracks() -> void:
	_clear(tracks)
	for s in lab.scenarios:
		if s.track == null or not (s.shown or s == lab.cur):
			continue
		if show_mc and s.mc and s == lab.cur:
			for p in s.mc.paths:
				var q := PackedVector3Array()
				for u in p:
					q.append(warp(u))
				line(q, PackedColorArray([Color(s.color, 0.22)]), _thin, tracks)
		var pts := PackedVector3Array()
		var cols := PackedColorArray()
		var st := maxi(1, s.track.t.size() / 300)
		var vmax: float = s.track.value("vel", 0)
		var idx := range(0, s.track.t.size(), st)
		idx.append(s.track.t.size() - 1)
		for i: int in idx:
			pts.append(warp(s.track.pos[i]))
			cols.append(speed_color(s.track.value("vel", i) / vmax) if s == lab.cur else Color(s.color, 0.85))
		line(pts, cols, _mat, tracks)
	if lab.cur.mc:
		_target_ring()

func _target_ring() -> void:
	var r := lab.target_cm * 0.005
	var c := Vector3(lab.cur.mc.mean.x, lab.cur.mc.mean.y + lab.cur.height, -lab.cur.mc.dist)
	var pts := PackedVector3Array()
	for i in 41:
		pts.append(warp(c + Vector3(cos(i * TAU / 40), sin(i * TAU / 40), 0) * r))
	line(pts, PackedColorArray([Color.WHITE]), _thin, tracks)

func _text(t: String, p: Vector3, c := Color(1, 1, 1, 0.75)) -> void:
	var l := Label3D.new()
	l.text = t
	l.position = p
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.font_size = 22
	l.outline_size = 6
	l.outline_modulate = Color("1b2025")
	l.modulate = c
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	grid.add_child(l)

func rebuild_grid() -> void:
	_clear(grid)
	var far := 120.0
	var c1 := PackedColorArray([Color(1, 1, 1, 0.10)])
	var c2 := PackedColorArray([Color(1, 1, 1, 0.28)])
	for d in range(0, 121, 5):
		line(PackedVector3Array([Vector3(-4, 0, -d), Vector3(4, 0, -d)]), c2 if d % 10 == 0 else c1, _thin, grid)
		if d % 10 == 0:
			_text("%d m" % d, Vector3(4.6, 0, -d))
	for x in range(-4, 5):
		line(PackedVector3Array([Vector3(x, 0, 0), Vector3(x, 0, -far)]), c2 if x == 0 else c1, _thin, grid)
	# parede de altura
	for i in range(1, 7):
		var h := i * 0.5
		line(PackedVector3Array([Vector3(-4, h * vex, 0), Vector3(-4, h * vex, -far)]), c1, _thin, grid)
		if i % 2 == 0:
			_text("%d m alt." % h, Vector3(-4, h * vex, 1.5), Color("22c3e6"))
	rebuild_tracks()
	update_cam()

func view(which: String) -> void:
	var len := 60.0
	if lab.cur.track:
		len = maxf(5.0, lab.cur.track.value("dist", lab.cur.track.t.size() - 1))
	var asp := size.x / maxf(size.y, 1.0)
	ortho = which != "livre"
	var h := lab.cur.height * vex
	match which:
		"livre": yaw = 0.95; pitch = 0.3; dist = len * 0.85; target = Vector3(0, h * 0.4, -len * 0.48)
		"lateral": yaw = PI / 2; pitch = 0.0; dist = len * 1.12 / asp; target = Vector3(0, h * 0.6, -len * 0.5)
		"superior": yaw = PI / 2; pitch = PI / 2 - 0.0001; dist = len * 1.12 / asp; target = Vector3(0, 0, -len * 0.5)
		"frontal": yaw = 0.0; pitch = 0.0; dist = maxf(h * 1.7, 4.0); target = Vector3(0, h * 0.7, -len * 0.5)
	update_cam()

func update_cam() -> void:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL if ortho else Camera3D.PROJECTION_PERSPECTIVE
	cam.size = dist
	cam.fov = 50.0
	for l in grid.get_children():
		if l is Label3D:
			var is_h: bool = l.text.ends_with("alt.")
			l.visible = not ortho or (pitch < 1.0 if is_h else yaw != 0.0)   # evita rótulos empilhados
			l.fixed_size = not ortho
			l.pixel_size = _px(target) * 0.62 if ortho else 0.0011
	cam.transform = Transform3D(b, target + b.z * (400.0 if ortho else dist))

## Metros do mundo por pixel, na posição p.
func _px(p: Vector3) -> float:
	if ortho:
		return dist / maxf(size.y, 1.0)
	return cam.position.distance_to(p) * 2.0 * tan(deg_to_rad(25.0)) / maxf(size.y, 1.0)

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		if ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist = maxf(dist * 0.88, 0.5)
			update_cam()
			accept_event()
		elif ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist = minf(dist * 1.14, 500.0)
			update_cam()
			accept_event()
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_drag = ev.position
			elif ev.position.distance_to(_drag) < 4.0:
				_pick(ev.position)
	elif ev is InputEventMouseMotion:
		if ev.button_mask & MOUSE_BUTTON_MASK_LEFT and not ev.shift_pressed:
			if ortho:
				_pan(ev.relative)
			else:
				yaw -= ev.relative.x * 0.006
				pitch = clampf(pitch + ev.relative.y * 0.006, -0.2, PI / 2 - 0.001)
				update_cam()
		elif ev.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			_pan(ev.relative)

func _pan(r: Vector2) -> void:
	var k := _px(target)
	target += (-cam.basis.x * r.x + cam.basis.y * r.y) * k
	update_cam()

## Clique perto da trajetória: vai para aquele ponto.
func _pick(p: Vector2) -> void:
	var tr := lab.cur.track
	if tr == null:
		return
	var best := 22.0
	var at := -1
	for i in range(0, tr.t.size(), 2):
		var w := warp(tr.pos[i])
		if cam.is_position_behind(w):
			continue
		var d := cam.unproject_position(w).distance_to(p)
		if d < best:
			best = d
			at = i
	if at >= 0:
		picked.emit(tr.t[at])

func rebuild_wind() -> void:
	_clear(windn)
	if not show_wind:
		return
	for d in range(0, 101, 10):
		for h: float in [0.5, 1.5, 2.5]:
			for x: float in [-2.5, 2.5]:
				var p := Vector3(x, h, -d)
				var w := lab.cur.air.mean(p, h) + lab.cur.air.fluct(p, lab.time)
				if w.length() < 0.03:
					continue
				var a := warp(p)
				var e := a + w * 0.5
				var c := PackedColorArray([Color(0.13, 0.76, 0.9, 0.15), Color(0.13, 0.76, 0.9, 0.9)])
				line(PackedVector3Array([a, e]), c, _thin, windn)
				var sd := w.cross(Vector3.UP).normalized() * 0.12
				var back := e - w.normalized() * 0.3
				line(PackedVector3Array([back + sd, e, back - sd]), PackedColorArray([c[1]]), _thin, windn)

var _wt := 0.0
func _process(dt: float) -> void:
	if lab == null or not lab.visible or lab.cur.track == null:
		return
	var tr := lab.cur.track
	var f := tr.find(lab.time)
	var p := warp(tr.vec(tr.pos, f))
	var px := _px(p)
	var w := tr.vec(tr.omega, f)
	var step := lab.time - _last_t
	_last_t = lab.time
	if absf(step) > 0.0 and w.length() > 0.01:
		_orient = (Basis(w.normalized(), w.length() * step * SLOW) * _orient).orthonormalized()
	ball.transform = Transform3D(_orient.scaled(Vector3.ONE * px * 8.0), p)
	var unit := tr.mass * 9.80665               # comprimento ∝ raiz da força: o arrasto inicial é ~15x o peso
	var g := Vector3(0, -tr.weight, 0)
	var dr := tr.vec(tr.drag, f)
	var li := tr.vec(tr.lift, f)
	for a in [["peso", g], ["arrasto", dr], ["sust", li], ["total", g + dr + li]]:
		if show_vectors:
			_place(arrows[a[0]], p, a[1], sqrt(a[1].length() / maxf(unit, 1e-9)) * px * 34.0, px * 34.0)
		else:
			arrows[a[0]].visible = false
	if show_vectors:
		_place(arrows["eixo"], p, w, px * 26.0, px * 26.0)
	else:
		arrows["eixo"].visible = false
	_wt += dt
	if show_wind and _wt > 0.12 and (lab.playing or step != 0.0):
		_wt = 0.0
		rebuild_wind()
