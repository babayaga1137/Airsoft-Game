class_name HotZones
extends Node3D
## Hot Zones do modo Posse: uma por time, andando devagar pelo mapa. A maleta só rende pontos dentro da zona de quem a carrega.
## O mapa é dividido em camadas a partir do spawn de cada time, como ondas. Quanto mais tempo um time fica com a maleta, mais camadas
## próximas do próprio spawn a zona dele perde: ela se afasta. Sem a maleta, perde as mais distantes e a zona volta.
## Quando a posse troca, as duas zonas invertem o rumo na hora, e a exclusão recomeça do outro lado, de onde estava.
## Com a maleta no chão, a contagem para. Nenhuma zona chega perto do spawn adversário.
## Quem hospeda escolhe o caminho e manda o lugar aos outros (net.gd).

const R := 50.0                  ## raio, m
## Raio nos mapas bem menores, onde 50 m cobririam quase tudo.
const R_IN := {"cidade": 30.0, "fabrica": 40.0}
const SPEED := 0.5               ## m/s
const HURRY := 1.5               ## m/s, ao sair de uma camada excluída; quem leva a maleta anda a mais de 2
const TURN := 1.0                ## m/s, no primeiro trecho depois que a posse troca
const STEP_T := 45.0             ## s de posse para excluir uma camada
const SPAWN := 14.0              ## a que distância da área do próprio spawn chega o centro da zona, m
const CLEAR := 10.0              ## folga entre a borda da zona e a área do spawn adversário, m

var game: Match
var radius := R
var layers := 3                  ## 4 nos mapas em que os spawns ficam a mais de 200 m um do outro
var level := 0.0                 ## camadas que a posse já tirou da zona azul, de 0 a layers - 1; a amarela tem o resto
var lead := -1                   ## quem está ou esteve por último com a maleta
var at: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var heading: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _ref: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _way: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
var _i := [0, 0]
var _wait := [0.0, 0.0]
var _was := [0, 0]
var _pull := [false, false]      ## a posse trocou: o próximo trecho já vai para o novo lado
var _rng := RandomNumberGenerator.new()
var _rings: Array[MeshInstance3D] = []
var _turning := [false, false]   ## o trecho em curso é essa volta
var _draw_t := 0.0
var _turn := 0

func setup(g: Match) -> void:
	game = g
	radius = R_IN.get(g.world.place, R)
	layers = 4 if g.base(0).distance_to(g.base(1)) > 200.0 else 3
	level = (layers - 1) * 0.5
	_rng.seed = game.world.map_seed + 7919
	var side := game.base(0).normalized().orthogonal() * (1.0 if _rng.randf() < 0.5 else -1.0)
	var p := Vector2.ZERO
	for k: float in [0.42, 0.40, 0.44, 0.46, 0.49, 0.52, 0.55, 0.38]:      # começam espelhadas, aos lados do centro: a mesma distância para quem vem de qualquer base
		p = game.nav.free_near(side * game.world.half * k)
		at[0] = p
		at[1] = -p
		if fits(0, p) and fits(1, -p) and _open(p) and _open(-p) and _route(0) and _route(1):      # daqui as duas têm para onde ir
			break
	put(0, p)
	put(1, -p)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	for t in 2:
		var n := MeshInstance3D.new()
		n.material_override = m
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
		_rings.append(n)
		_ring(t)

func put(t: int, p: Vector2) -> void:
	if _ref[t] == Vector2.ZERO:
		_ref[t] = p
	elif p.distance_to(_ref[t]) > 0.6:      # rumo medido em mais de meio metro: pela rede, a posição vem arredondada
		heading[t] = (p - _ref[t]).normalized()
		_ref[t] = p
	at[t] = p

func has(t: int, p: Vector2) -> bool:
	return p.distance_to(at[t]) < radius

## Camadas excluídas do time: + as mais próximas do spawn dele, - as mais distantes.
func shut(t: int) -> int:
	if lead < 0:
		return 0
	var n := floori((level if lead == 0 else layers - 1.0 - level) + 1e-3)
	return n if t == lead else -n

## Onde acaba a camada n (de 1 a layers - 1), em metros a partir do spawn.
func edge(n: int) -> float:
	var near := World.ZONE_R + SPAWN
	return near + (game.base(0).distance_to(game.base(1)) - near - clear()) * n / layers

## Distância mínima entre o centro da zona e o spawn adversário. Nos mapas pequenos não cabe a folga toda.
func clear() -> float:
	return minf(World.ZONE_R + radius + CLEAR, game.base(0).distance_to(game.base(1)) * 0.45)

## Distâncias do próprio spawn em que o centro da zona pode ficar.
func band(t: int) -> Vector2:
	var e := shut(t)
	return Vector2(edge(e) if e > 0 else 0.0, edge(layers + e) if e < 0 else INF)

## Metros que faltam para p chegar a uma camada liberada.
func excess(t: int, p: Vector2) -> float:
	var d := p.distance_to(game.base(t))
	var b := band(t)
	return maxf(0.0, maxf(b.x - d, d - b.y))

## O centro da zona do time cabe aqui: longe dos dois spawns, onde a maleta não entra, e da borda do mapa.
func fits(t: int, p: Vector2) -> bool:
	return maxf(absf(p.x), absf(p.y)) < Nav.LIM - 9.0 and p.distance_to(game.base(t)) > World.ZONE_R + SPAWN \
			and p.distance_to(game.base(1 - t)) > clear()

## Só quem hospeda.
func move(dt: float) -> void:
	var own := game.case_team()
	if own >= 0:
		if own != lead:
			lead = own
			_pull = [true, true]
		level = clampf(level + (dt if own == 0 else -dt) / STEP_T, 0.0, layers - 1.0)
	for t in 2:
		_wait[t] -= dt
		if shut(t) != _was[t]:           # mudaram as camadas: o caminho em curso ainda serve?
			_was[t] = shut(t)
			if excess(t, at[t]) > 0.0 or _way[t].size() > 0 and excess(t, _way[t][-1]) > 0.0:
				_way[t] = PackedVector2Array()
				_wait[t] = 0.0
		if _pull[t]:
			_way[t] = PackedVector2Array()
			_wait[t] = 0.0
		if _i[t] >= _way[t].size():
			if _wait[t] > 0.0:
				continue
			_turning[t] = _pull[t]
			_pull[t] = false
			if not _route(t):
				_turning[t] = false
				_wait[t] = 0.5
				continue
		var to: Vector2 = _way[t][_i[t]]
		put(t, at[t].move_toward(to, (HURRY if excess(t, at[t]) > 0.0 else TURN if _turning[t] else SPEED) * dt))
		if at[t].distance_to(to) < 0.05:
			_i[t] += 1

## Chão livre no centro da zona, ou a um passo dele.
func _open(p: Vector2) -> bool:
	return game.nav.free_near(p).distance_to(p) < 1.6

## Próximo trecho: por onde dá para andar, sem passar perto dos spawns nem entrar numa camada excluída. Numa delas, sai pelo
## lado liberado. Prefere não se sobrepor à outra zona, se houver espaço.
func _route(t: int) -> bool:
	_way[t] = PackedVector2Array()
	_i[t] = 1
	var from := at[t]
	var out := excess(t, from)
	var rumo := (from - game.base(t)).angle() + (0.0 if t == lead else PI)      # para longe do spawn, ou de volta a ele
	var turn: bool = _turning[t] and out <= 0.0
	var here := from.distance_to(game.base(t))
	var best := 0.0
	var found := 0
	var slack := 2.0                     # m: o caminho desvia de uma parede
	for k in 40:
		var a := rumo + _rng.randf_range(-1.0, 1.0) if out > 0.0 or turn and k < 25 else _rng.randf() * TAU
		var to := game.nav.free_near(from + Vector2.from_angle(a) * _rng.randf_range(20.0 if k < 25 else 10.0, 80.0))
		if out > 0.0 and k >= 20:            # nada direto: qualquer lugar liberado, mesmo com uma volta maior
			if best > 0.0:
				break
			slack = 20.0
			var lim := band(t)
			var far := game.base(0).distance_to(game.base(1))
			to = game.nav.free_near(game.base(t) + Vector2.from_angle(rumo + (0.0 if t == lead else PI) + _rng.randf_range(-1.3, 1.3)) * _rng.randf_range(maxf(lim.x, World.ZONE_R + SPAWN), minf(lim.y, far)))
		if not fits(t, to) or to.distance_to(from) < 9.0 or excess(t, to) > maxf(0.0, out - 8.0):
			continue
		if turn and k < 25:                  # uma camada por vez
			var gone := (to.distance_to(game.base(t)) - here) * (1.0 if t == lead else -1.0)
			if gone < 5.0 or gone > edge(2) - edge(1) + 5.0:
				continue
		if k < 25 and to.distance_to(at[1 - t]) < minf(radius * 2.0, from.distance_to(at[1 - t])):
			continue
		var w := game.nav.path(from, to)
		if w.size() < 2 or w[-1].distance_to(to) > 1.0:
			continue
		var good := true
		for i in range(1, w.size()):
			for j in ceili(w[i - 1].distance_to(w[i])):
				var p := w[i].move_toward(w[i - 1], j)
				if good and not (fits(t, p) and _open(p) and excess(t, p) <= out + slack):
					good = false
		if not good:
			continue
		if out <= 0.0:
			_way[t] = w
			return true
		var long := 0.0                      # saindo de uma camada: dos primeiros caminhos que servem, o mais direto
		for i in range(1, w.size()):
			long += w[i - 1].distance_to(w[i])
		var gain := (out - excess(t, to)) / long
		if gain > best:
			best = gain
			_way[t] = w
		found += 1
		if found == 4:
			break
	return best > 0.0

func _process(dt: float) -> void:
	_draw_t -= dt
	if _draw_t <= 0.0:
		_draw_t = 0.12
		_turn = 1 - _turn
		_ring(_turn)

## Faixa de luz na cor do time, rente ao terreno.
func _ring(t: int) -> void:
	var n := 150
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var col := Match.COLORS[t]
	for i in n + 1:
		var p := at[t] + Vector2.from_angle(i * TAU / n) * radius
		var y := game.world.height(p.x, p.y)
		v.append(Vector3(p.x, y - 0.1, p.y))
		c.append(Color(col, 0.55))
		v.append(Vector3(p.x, y + 1.1, p.y))
		c.append(Color(col, 0.0))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, a)
	_rings[t].mesh = m
