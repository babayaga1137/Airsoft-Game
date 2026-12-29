class_name BBManager
extends Node3D
## Todas as BBs em voo: integra, colide com o mundo e com a folhagem, desenha.

signal impact(info: Dictionary)
signal launched(shot: Shot, origin: String)   ## para a rede; origin = quem mandou, "" se local

const SUBSTEPS := 2              ## BB do jogador: 60 Hz x 2 -> dt = 8,3 ms (erro < 0,1 mm)
const MAX := 700                 ## BBs desenhadas ao mesmo tempo
const LEAF_PATH := 0.9           ## m de folhagem percorridos, em média, até tocar numa folha
const LEAF_CELL := 4.0

var air: Air
var clock := 0.0
var _rng := RandomNumberGenerator.new()
var shots: Array = []
var leaves := {}                 ## célula -> [Vector4(x,y,z,raio)]
var show_trail := true
var viewer: Player
var units: Array = []            ## quem pode ser suprimido por BB que passa perto
var _tick := 0
var _mm := MultiMesh.new()
var _mesh := SphereMesh.new()
var _mat := StandardMaterial3D.new()
var _trail := MeshInstance3D.new()
var _im := ImmediateMesh.new()
var _trail_pts := PackedVector3Array()

class Shot:
	var bb: BB
	var from: Node3D
	var is_player := false
	var med := 0.0                 ## distância mínima para o hit valer
	var pen := 1.0
	var weapon := "assault"
	var lag := 0.0                 ## atraso de rede a recuperar, s
	var slow := false              ## BB de bot: um passo RK4 de 1/30 s, erro < 0,1 mm
	var phase := 0
	var near_to: Array = []
	var draw_pos := Vector3.ZERO
	var prev := Vector3.ZERO
	var muzzle := Vector3.ZERO
	var v0 := 0.0
	var e0 := 0.0
	var spin0 := 0.0
	var bounces := 0
	var rest := 0.0

func _ready() -> void:
	_mesh.radius = 0.5
	_mesh.height = 1.0
	_mesh.radial_segments = 8
	_mesh.rings = 4
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = Color(0.97, 0.98, 0.92)
	_mesh.material = _mat
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.albedo_color = Color(1.0, 0.75, 0.2, 0.55)
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail.mesh = _im
	_trail.material_override = tm
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail)
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = _mesh
	_mm.instance_count = MAX
	_mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-200, -50, -200), Vector3(400, 200, 400))
	add_child(mi)

func clear() -> void:
	shots.clear()
	units = []
	leaves.clear()
	_trail_pts.clear()
	_im.clear_surfaces()

var hide_trail := false            ## partida: sem rastro

func add_leaf(c: Vector3, radius: float) -> void:
	var v := Vector4(c.x, c.y, c.z, radius)
	for i in range(floori((c.x - radius) / LEAF_CELL), floori((c.x + radius) / LEAF_CELL) + 1):
		for j in range(floori((c.z - radius) / LEAF_CELL), floori((c.z + radius) / LEAF_CELL) + 1):
			var k := Vector2i(i, j)
			if not leaves.has(k):
				leaves[k] = []
			leaves[k].append(v)

## Dispara uma BB. `barrel`: base cuja frente (-Z) é o eixo do cano.
func fire(l: Loadout, muzzle: Vector3, barrel: Basis, from: Node3D, player: bool, ground: float) -> Shot:
	var b := l.launch(air, muzzle, barrel, _rng)
	b.ground_ref = ground
	var s := _add(b, l, muzzle, from, player)
	launched.emit(s, "")
	return s

## BB disparada em outra máquina: já vem com o estado na boca do cano.
func spawn(l: Loadout, w: String, muzzle: Vector3, vel: Vector3, omega: Vector3, from: Node3D, ground: float, age: float, origin: String) -> Shot:
	var b := BB.new()
	b.setup(l.mass(), l.diameter_mm * 1e-3, air)
	b.pos = muzzle
	b.vel = vel
	b.omega = omega
	b.ground_ref = ground
	var s := _add(b, l, muzzle, from, false)
	s.weapon = w
	s.lag = clampf(age, 0.0, 0.3)
	launched.emit(s, origin)
	return s

func _add(b: BB, l: Loadout, muzzle: Vector3, from: Node3D, player: bool) -> Shot:
	var s := Shot.new()
	s.bb = b
	s.from = from
	s.is_player = player
	s.med = l.med
	s.pen = maxf(l.pen, 0.05)
	s.weapon = Roster.of(l.name)
	s.prev = muzzle
	s.muzzle = muzzle
	s.v0 = b.vel.length()
	s.e0 = b.energy()
	s.spin0 = b.omega.length()
	s.draw_pos = muzzle
	s.slow = not player
	s.phase = _tick % 2
	if not units.is_empty():
		_mark_near(s)
	shots.append(s)
	if player:
		_trail_pts = PackedVector3Array([muzzle])
	return s

## Quem está perto da linha de tiro: só esses são testados durante o voo.
func _mark_near(s: Shot) -> void:
	var a := Vector2(s.muzzle.x, s.muzzle.z)
	var d := Vector2(s.bb.vel.x, s.bb.vel.z).normalized()
	for u in units:
		if is_instance_valid(u) and u.alive and u != s.from and u.team != s.from.team:
			var r: Vector2 = u.p2() - a
			var x := r.dot(d)
			if x > 2.0 and x < 85.0 and absf(r.dot(d.orthogonal())) < 1.6 + x * 0.03:
				s.near_to.append(u)

func _near_miss(s: Shot, p0: Vector3) -> void:
	for i in range(s.near_to.size() - 1, -1, -1):
		var u: Variant = s.near_to[i]
		if not is_instance_valid(u) or not u.alive:
			s.near_to.remove_at(i)
			continue
		var c: Vector3 = u.global_position + Vector3.UP * u.eye * 0.8 + u.side(u.eye * 0.8)
		var at := Geometry3D.get_closest_point_to_segment(c, p0, s.bb.pos)
		if at.distance_squared_to(c) < 2.0:
			s.near_to.remove_at(i)
			var from: Node3D = s.from if is_instance_valid(s.from) else null
			u.suppress(0.2 if from and from.cls in ["sniper", "dmr"] else 0.085, from, at)

func last_player_shot() -> Shot:
	for i in range(shots.size() - 1, -1, -1):
		if shots[i].is_player:
			return shots[i]
	return null

func _physics_process(dt: float) -> void:
	clock += dt
	_tick += 1
	var space := get_world_3d().direct_space_state
	var newest := last_player_shot()
	for i in range(shots.size() - 1, -1, -1):
		var s: Shot = shots[i]
		var h_t := dt
		if s.slow:
			if (_tick + s.phase) % 2 == 0:
				continue
			h_t = dt * 2.0
			if s.lag > 0.0:              # alcança o instante real em poucos passos
				h_t *= 2.0
				s.lag -= dt * 2.0
		var b := s.bb
		var p0 := b.pos
		var v0 := b.vel
		b.extra_wind = air.fluct(p0, clock)
		if s.slow:
			b.step(h_t)
		else:
			for k in SUBSTEPS:
				b.step(dt / SUBSTEPS)
		if not s.near_to.is_empty():
			_near_miss(s, p0)
		if not leaves.is_empty():
			_foliage(s, p0)
		var q := PhysicsRayQueryParameters3D.create(p0, b.pos, 3)
		if is_instance_valid(s.from) and s.from is CollisionObject3D and s.bounces == 0:
			q.exclude = [s.from.get_rid()]
		var h := space.intersect_ray(q)
		var dead := false
		if not h.is_empty():
			var f := p0.distance_to(h.position) / maxf(p0.distance_to(b.pos), 1e-6)
			b.vel = v0.lerp(b.vel, f)
			b.time -= h_t * (1.0 - f)
			dead = _hit(s, h)
		s.prev = p0
		if s == newest and s.bounces < 2:
			_trail_pts.append(b.pos)
		s.rest = s.rest + h_t if b.vel.length_squared() < 1.0 else 0.0
		if dead or (s.slow and s.bounces > 0) or b.time > 12.0 or s.rest > 0.5 or b.pos.y < -60.0:
			shots.remove_at(i)
	_draw_trail()

func _foliage(s: Shot, p0: Vector3) -> void:
	var b := s.bb
	var mid := (p0 + b.pos) * 0.5
	var cell: Variant = leaves.get(Vector2i(floori(mid.x / LEAF_CELL), floori(mid.z / LEAF_CELL)))
	if cell == null:
		return
	var seg := b.pos - p0
	var len := seg.length()
	if len < 1e-5:
		return
	var inside := 0.0
	for c: Vector4 in cell:
		inside += chord(p0, seg / len, len, c)
	if inside > 0.0 and randf() < 1.0 - exp(-inside / (LEAF_PATH * s.pen)):
		# Toque em folha/galho fino: perde velocidade, desvia e perde parte da rotação.
		# BB mais pesada empurra a folha: toca menos, perde menos e desvia menos.
		var hard := 1.0 / (1.0 + s.pen)             # 0,63 no Assault, 0,31 na DMR, 0,17 no Sniper
		var keep := 1.0 - randf_range(0.2, 1.1) * hard
		var j := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 0.14 * (1.1 - keep) / 0.5 * minf(1.0, hard * 1.6)
		b.vel = (b.vel.normalized() + j).normalized() * b.vel.length() * keep
		b.omega *= 1.0 - randf_range(0.1, 1.1) * hard
		if s.is_player:
			impact.emit({"kind": "folhagem", "shot": s, "pos": b.pos, "energy": 0.0, "node": null})

## Fração da vista livre de folhas entre dois pontos (0 a 1).
func view(a: Vector3, b: Vector3) -> float:
	var d := b - a
	var len := d.length()
	var n := d / maxf(len, 0.01)
	var inside := 0.0
	var last := Vector2i(9999, 9999)
	var t := 0.0
	while t < len:
		var c := a + n * t
		t += 2.5
		var key := Vector2i(floori(c.x / LEAF_CELL), floori(c.z / LEAF_CELL))
		if key == last:
			continue
		last = key
		for l: Vector4 in leaves.get(key, []):
			# folhas entram em várias células: o fator 0,6 desconta a repetição
			inside += chord(a, n, len, l) * 0.6
	return exp(-inside / 0.9)

## Comprimento de um segmento dentro de uma esfera.
static func chord(p: Vector3, d: Vector3, len: float, c: Vector4) -> float:
	var o := p - Vector3(c.x, c.y, c.z)
	var bq := o.dot(d)
	var disc := bq * bq - o.length_squared() + c.w * c.w
	if disc <= 0.0:
		return 0.0
	var r := sqrt(disc)
	return maxf(0.0, minf(-bq + r, len) - maxf(-bq - r, 0.0))

## true = a BB para aqui.
func _hit(s: Shot, h: Dictionary) -> bool:
	var b := s.bb
	var col: Node = h.collider
	var kind: String = col.get_meta("kind", "chao")
	var info := {"kind": kind, "shot": s, "pos": h.position, "node": col, "energy": b.energy(),
		"speed": b.vel.length(), "time": b.time, "dir": b.vel.normalized()}
	if kind == "papel":
		if s.bounces == 0:
			impact.emit(info)
		b.pos = h.position + b.vel.normalized() * 0.02      # fura e segue
		b.vel *= 0.9
		return false
	var e := 0.3
	var fr := 0.5
	match kind:
		"aco": e = 0.55; fr = 0.15
		"madeira": e = 0.45; fr = 0.35
		"corpo": e = 0.12; fr = 0.6
		"chao": e = 0.22; fr = 0.6
	# velocidade maior = mais deformação plástica = menos quique
	e *= clampf(1.15 - 0.004 * absf(b.vel.dot(h.normal)), 0.5, 1.1)
	b.bounce(h.normal, e, fr)
	b.pos = h.position + h.normal * (b.r + 0.001)
	if s.bounces == 0 or kind == "corpo":
		impact.emit(info)
	s.bounces += 1
	return s.bounces > 6

func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# Tamanho real (6 mm), mas nunca menor que ~2 px, para enxergar a BB como em jogo.
	var boost := 1.0
	if viewer and is_instance_valid(viewer) and viewer.scope_on() and viewer.cam == cam:
		boost = 1.0 / viewer.zoom      # a lente amplia de novo
	var px := boost * 2.0 * tan(deg_to_rad(cam.fov) * 0.5) / get_viewport().get_visible_rect().size.y
	var frac := Engine.get_physics_interpolation_fraction()
	var n := mini(shots.size(), MAX)
	_mm.visible_instance_count = n
	for i in shots.size():
		var s: Shot = shots[i]
		var f := frac
		if s.slow:
			f = (frac + (0.0 if (_tick + s.phase) % 2 == 1 else 1.0)) * 0.5
		s.draw_pos = s.prev.lerp(s.bb.pos, f)
		if i < n:
			var k := maxf(s.bb.r * 2.0, cam.global_position.distance_to(s.draw_pos) * px * 2.2)
			_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * k), s.draw_pos))

func _draw_trail() -> void:
	_im.clear_surfaces()
	if hide_trail or not show_trail or _trail_pts.size() < 2:
		return
	_im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p in _trail_pts:
		_im.surface_add_vertex(p)
	_im.surface_end()
