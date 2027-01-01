class_name BBManager
extends Node3D
## Todas as BBs em voo: integra, colide com o mundo e com a folhagem, desenha.

signal impact(info: Dictionary)
signal launched(shot: Shot, origin: String)   ## para a rede; origin = quem mandou, "" se local

const SUBSTEPS := 2              ## BB do jogador: 60 Hz x 2 -> dt = 8,3 ms (erro < 0,1 mm)
const MAX := 700                 ## BBs desenhadas ao mesmo tempo
## Todo arbusto no caminho desvia a BB [valores arbitrados]: ângulo médio de uma BB de 0,25 g a 109 m/s em 1 m de mato.
const LEAF_TURN := 0.08          ## rad (4,6 graus)
const LEAF_P := 0.0273           ## quantidade de movimento dessa BB, kg.m/s
const LEAF_CELL := 4.0
## Supressão por raspão [valores arbitrados]: distância da BB ao eixo do corpo, em m.
const GRAZE_R := 1.5
const ROLL_V := 1.2              ## m/s contra o piso: abaixo disto a BB da granada rola [arbitrado]
const ROLL_DRAG := 0.8           ## m/s perdidos a cada contato rolando [arbitrado]
const GRAZE_MIN := 0.3           ## raio do corpo: mais perto que isso é hit

var air: Air
var clock := 0.0
var _rng := RandomNumberGenerator.new()
var _leaf_rng := RandomNumberGenerator.new()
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
	var leaf_seed := 0             ## sorteio dos desvios: igual em todas as máquinas da sala
	var leafed := {}               ## arbustos que já desviaram esta BB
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
	mi.custom_aabb = AABB(Vector3(-650, -50, -650), Vector3(1300, 200, 1300))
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
	if from and "unrest" in from:        # atirar andando abre o grupo; vale igual para pessoas e bots
		var w := Roster.of(l.name)
		from.heat = Roster.cool(from.heat, clock - from.shot_at, l.cycle)      # rajada longa também abre
		var sd := Vector2(Roster.move_spread(w, from.unrest), Roster.heat_spread(w, from.heat)).length() * (Roster.DRUM_SPREAD if l.drum else 1.0)
		from.heat = minf(1.0, from.heat + l.cycle / Roster.HEAT_UP)
		from.shot_at = clock
		if sd > 0.0:
			barrel = barrel * Basis(Vector3.UP, _rng.randfn(0.0, sd)) * Basis(Vector3.RIGHT, _rng.randfn(0.0, sd))
	var b := l.launch(air, muzzle, barrel, _rng)
	b.ground_ref = ground
	var s := _add(b, l, muzzle, from, player)
	s.leaf_seed = randi() & 0xffff
	launched.emit(s, "")
	return s

## BB disparada em outra máquina: já vem com o estado na boca do cano.
func spawn(l: Loadout, w: String, muzzle: Vector3, vel: Vector3, omega: Vector3, from: Node3D, ground: float, age: float, leaf_seed: int, origin: String) -> Shot:
	var b := BB.new()
	b.setup(l.mass(), l.diameter_mm * 1e-3, air)
	b.k_cd = l.k_cd
	b.k_cl = l.k_cl
	b.k_decay = l.k_decay
	b.pos = muzzle
	b.vel = vel
	b.omega = omega
	b.ground_ref = ground
	var s := _add(b, l, muzzle, from, false)
	s.weapon = w
	s.leaf_seed = leaf_seed
	s.lag = clampf(age, 0.0, 0.3)
	if w == "granada":               # as 50 nascem juntas: metade anda num passo, metade no outro
		s.phase = shots.size() % 2
	launched.emit(s, origin)
	return s

func _add(b: BB, l: Loadout, muzzle: Vector3, from: Node3D, player: bool) -> Shot:
	var s := Shot.new()
	s.bb = b
	s.from = from
	s.is_player = player
	s.med = l.med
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

## Raspão: cada BB conta uma vez por pessoa, no ponto do caminho real em que passou mais perto.
## `stopped`: a BB parou neste trecho (bateu no abrigo); vale metade.
func _near_miss(s: Shot, p0: Vector3, p1: Vector3, stopped: bool) -> void:
	for i in range(s.near_to.size() - 1, -1, -1):
		var u: Variant = s.near_to[i]
		if not is_instance_valid(u) or not u.alive:
			s.near_to.remove_at(i)
			continue
		# do quadril ao alto da cabeça, com a inclinação do corpo
		var lo: Vector3 = u.global_position + Vector3.UP * u.eye * 0.55 + u.side(u.eye * 0.55)
		var hi: Vector3 = u.global_position + Vector3.UP * (u.eye + 0.08) + u.side(u.eye)
		var q := Geometry3D.get_closest_points_between_segments(p0, p1, lo, hi)
		if not stopped and q[0].distance_squared_to(p1) < 1e-6:
			continue                       # ainda se aproximando: decide no próximo trecho
		s.near_to.remove_at(i)
		var k := graze(q[0].distance_to(q[1]))
		if k <= 0.0:
			continue
		var from: Node3D = s.from if is_instance_valid(s.from) else null
		u.suppress(k * (0.5 if stopped else 1.0), from, q[0], from.cls if from else "")

## Força do raspão (0 a 1) pela distância da BB ao eixo do corpo: 1 colada no corpo, 0 a partir de GRAZE_R.
static func graze(d: float) -> float:
	return pow(clampf((GRAZE_R - d) / (GRAZE_R - GRAZE_MIN), 0.0, 1.0), 1.5)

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
		# o passo é dividido em trechos retos, um até cada arbusto
		var dead := false
		var bump := Vector3.INF          # onde bateu neste passo
		var a := p0
		var left := h_t
		while true:
			var leaf := next_leaf(s, a, b.pos)
			var to := a.lerp(b.pos, leaf[0]) if not leaf.is_empty() else b.pos
			if a.distance_squared_to(to) > 1e-10:
				var q := PhysicsRayQueryParameters3D.create(a, to, 3)
				if is_instance_valid(s.from) and s.from is CollisionObject3D and s.bounces == 0 and s.weapon != "granada":
					q.exclude = [s.from.get_rid()]
				# granada debaixo dos pés: a BB já nasce dentro do corpo, e sem isto ela o atravessaria
				q.hit_from_inside = s.weapon == "granada" and s.bounces == 0 and a == s.muzzle
				var h := space.intersect_ray(q)
				if not h.is_empty():
					var f := a.distance_to(h.position) / maxf(a.distance_to(b.pos), 1e-6)
					b.vel = v0.lerp(b.vel, f)
					b.time -= left * (1.0 - f)
					bump = h.position
					s.near_to.erase(h.collider)      # hit não é raspão
					dead = _hit(s, h)
					if s.weapon == "granada" and not dead:
						_unstick(space, b, a)
					break
			if leaf.is_empty():
				break
			left = through_leaf(s, leaf, to, v0, left)
			a = to
			v0 = b.vel
			impact.emit({"kind": "folhagem", "shot": s, "pos": to, "energy": 0.0, "node": null})
			b.step(left)
		if not s.near_to.is_empty():
			_near_miss(s, p0, bump if bump != Vector3.INF else b.pos, bump != Vector3.INF)
		if s.slow and s.bounces > 0:
			s.near_to.clear()                # ricochete de BB alheia não suprime
		s.prev = p0
		if s == newest and s.bounces < 2:
			_trail_pts.append(b.pos)
		s.rest = s.rest + h_t if b.vel.length_squared() < 1.0 else 0.0
		if dead or (s.slow and s.bounces > 0 and s.weapon != "granada") or b.time > (25.0 if s.weapon == "granada" else 12.0) or s.rest > 0.5 or b.pos.y < -60.0:
			shots.remove_at(i)
	_draw_trail()

## Quique encostado num tronco ou parede não pode empurrar a BB para dentro do chão. a: de onde ela vinha.
func _unstick(space: PhysicsDirectSpaceState3D, b: BB, a: Vector3) -> void:
	if a.distance_squared_to(b.pos) > 1e-10 and not space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b.pos, 1)).is_empty():
		b.pos = a
	var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(b.pos + Vector3.UP * b.r * 3.0, b.pos + Vector3.DOWN * b.r, 1))
	if not h.is_empty() and h.normal.y > 0.3:
		b.pos = h.position + Vector3.UP * (b.r + 0.001)

## Primeiro arbusto ainda não atravessado entre a e b: [fração do trecho, arbusto, caminho lá dentro em m]; vazio se não há.
func next_leaf(s: Shot, a: Vector3, b: Vector3) -> Array:
	var o := []
	var len := a.distance_to(b)
	if leaves.is_empty() or len < 1e-5:
		return o
	var d := (b - a) / len
	var best := INF
	for i in range(floori(minf(a.x, b.x) / LEAF_CELL), floori(maxf(a.x, b.x) / LEAF_CELL) + 1):
		for j in range(floori(minf(a.z, b.z) / LEAF_CELL), floori(maxf(a.z, b.z) / LEAF_CELL) + 1):
			for c: Vector4 in leaves.get(Vector2i(i, j), []):
				var r := a - Vector3(c.x, c.y, c.z)
				var m := -r.dot(d)                      # ponto mais próximo do centro
				var k := m * m - r.length_squared() + c.w * c.w
				if k <= 0.0:
					continue
				k = sqrt(k)
				var enter := maxf(0.0, m - k)
				if m + k > 0.0 and enter <= len and enter < best and not s.leafed.has(c):
					best = enter
					o = [enter / len, c, m + k - enter]
	return o

## A BB entra num arbusto no ponto `at`: sempre muda de direção e perde velocidade e rotação.
## O ângulo cai com a quantidade de movimento e, de novo, com o peso: BB leve desvia mais. Devolve o tempo que resta do passo.
func through_leaf(s: Shot, leaf: Array, at: Vector3, v0: Vector3, left: float) -> float:
	var b := s.bb
	var c: Vector4 = leaf[1]
	s.leafed[c] = true
	_leaf_rng.seed = hash([s.leaf_seed, roundi(c.x * 100.0), roundi(c.z * 100.0)])
	b.pos = at
	b.vel = v0.lerp(b.vel, leaf[0])
	b.time -= left * (1.0 - leaf[0])
	var v := b.vel.length()
	var light := 0.25e-3 / b.m
	var deep := clampf(sqrt(leaf[2]), 0.4, 1.4)
	var ang := minf(0.5, LEAF_TURN * _leaf_rng.randf_range(0.6, 1.4) * deep * light * LEAF_P / maxf(b.m * v, 1e-6))
	var side := b.vel.cross(Vector3.UP)
	if side.length_squared() > 1e-8:
		side = side.normalized().rotated(b.vel / v, _leaf_rng.randf() * TAU)
		b.vel = b.vel.rotated(side, ang)
	b.vel *= 1.0 - _leaf_rng.randf_range(0.10, 0.35) * minf(1.5, light) * deep
	b.omega *= 1.0 - _leaf_rng.randf_range(0.10, 0.50) * minf(1.5, light) * deep
	return left * (1.0 - leaf[0])

## Quanto um corpo de altura h, com os pés em p, está dentro de um arbusto (0 a 1).
func brush(p: Vector3, h: float) -> float:
	var o := 0.0
	for c: Vector4 in leaves.get(Vector2i(floori(p.x / LEAF_CELL), floori(p.z / LEAF_CELL)), []):
		var y := clampf(c.y, p.y, p.y + h)
		o = maxf(o, 1.0 - Vector3(p.x, y, p.z).distance_to(Vector3(c.x, c.y, c.z)) / c.w)
	return o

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
	if h.normal == Vector3.ZERO:         # granada: a BB nasceu dentro de algo
		impact.emit(info)
		s.bounces += 1
		b.vel *= 0.05                    # no corpo, perde a força e cai ali mesmo
		return kind != "corpo"
	var e := 0.3
	var fr := 0.5
	match kind:
		"aco": e = 0.55; fr = 0.15
		"madeira": e = 0.45; fr = 0.35
		"parede": e = 0.5; fr = 0.4
		"metal": e = 0.5; fr = 0.2
		"corpo": e = 0.12; fr = 0.6
		"chao": e = 0.22; fr = 0.6
	# velocidade maior = mais deformação plástica = menos quique
	e *= clampf(1.15 - 0.004 * absf(b.vel.dot(h.normal)), 0.5, 1.1)
	var soft := -b.vel.dot(h.normal)
	b.bounce(h.normal, e, fr)
	if s.weapon == "granada" and h.normal.y > 0.6 and soft < ROLL_V:      # já não quica: rola e o piso segura
		b.vel = b.vel.move_toward(Vector3.ZERO, ROLL_DRAG)
		b.omega *= 0.6
	b.pos = h.position + h.normal * (b.r + 0.001)
	if s.bounces == 0 or kind == "corpo":
		impact.emit(info)
	s.bounces += 1
	return s.weapon != "granada" and s.bounces > 6      # as da granada só somem paradas no chão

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
	# sem BB no ar, desenha uma de tamanho zero: a placa de vídeo já fica pronta antes da primeira
	_mm.visible_instance_count = maxi(n, 1)
	if n == 0:
		_mm.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ZERO), cam.global_position - cam.global_basis.z * 4.0))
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
