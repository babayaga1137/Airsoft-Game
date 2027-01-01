class_name HotZones
extends Node3D
## Hot Zones do modo Posse: uma por time, andando devagar pelo mapa. A maleta só rende pontos dentro da zona de quem a carrega.
## O mapa é dividido em camadas a partir do spawn de cada time, como ondas. Quanto mais tempo um time fica com a maleta, mais camadas
## próximas do próprio spawn a zona dele perde: ela se afasta. Sem a maleta, perde as mais distantes e a zona volta.
## Quando a posse troca, as duas zonas invertem o rumo na hora, e a exclusão recomeça do outro lado, de onde estava.
## Com a maleta no chão, a contagem para. Nenhuma zona chega perto do spawn adversário.
## Quem hospeda escolhe o caminho e manda o lugar aos outros (net.gd).
##
## Modo Zona única (single): uma zona só, a de índice 0, e no lugar da posse conta quem tem mais gente dentro dela. As mesmas camadas
## valem para os dois times ao mesmo tempo: ela perde as próximas do spawn de quem domina, que são as distantes do outro, e vai para lá.

const R := 50.0                  ## raio, m
## Raio nos mapas bem menores, onde 50 m cobririam quase tudo.
const R_IN := {"cidade": 30.0, "fabrica": 40.0}
const SPEED := 1.0               ## m/s
const HURRY := 3.0               ## m/s, ao sair de uma camada excluída; quem leva a maleta anda de 2,2 a 3,8
const TURN := 2.0                ## m/s, no primeiro trecho depois que a posse troca
const STEP_T := 45.0             ## s de posse para excluir uma camada
const SPAWN := 14.0              ## a que distância da área do próprio spawn chega o centro da zona, m
const CLEAR := 10.0              ## folga entre a borda da zona e a área do spawn adversário, m
const TAKE := 5.0                ## Zona única: s seguidos com mais gente dentro para a zona passar a fugir do novo dono

var game: Match
var radius := R
var single := false              ## modo Zona única
var _claim := 0.0                ## s seguidos com a maioria de quem ainda não a domina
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
	single = g.mode == "zona"
	_rng.seed = game.world.map_seed + 7919
	var side := game.base(0).normalized().orthogonal() * (1.0 if _rng.randf() < 0.5 else -1.0)
	var p := Vector2.ZERO
	if single:                           # começa na faixa do meio do mapa, à mesma distância dos dois spawns
		for i in 30:
			p = game.nav.free_near(side * game.world.half * _rng.randf_range(0.0, 0.45) * (1.0 if i % 2 else -1.0))
			at[0] = p
			if fits(0, p) and _open(p) and _route(0):
				break
		put(0, p)
	else:
		_mirror(side)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	for t in count():
		var n := MeshInstance3D.new()
		n.material_override = m
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
		_rings.append(n)
		_ring(t)

## Posse: as duas zonas começam espelhadas.
func _mirror(side: Vector2) -> void:
	var p := Vector2.ZERO
	for k: float in [0.42, 0.40, 0.44, 0.46, 0.49, 0.52, 0.55, 0.38]:      # começam espelhadas, aos lados do centro: a mesma distância para quem vem de qualquer base
		p = game.nav.free_near(side * game.world.half * k)
		at[0] = p
		at[1] = -p
		if fits(0, p) and fits(1, -p) and _open(p) and _open(-p) and _route(0) and _route(1):      # daqui as duas têm para onde ir
			break
	put(0, p)
	put(1, -p)

func count() -> int:
	return 1 if single else 2

## Time de cujo spawn se contam as camadas da zona t: o dono dela ou, na Zona única, quem a domina.
func of(t: int) -> int:
	return maxi(lead, 0) if single else t

## Cor da zona: a do dono ou, na Zona única, a de quem pontua; branca se ninguém pontua.
func tint(t: int) -> Color:
	var o := game.zone_team() if single else t
	return Match.COLORS[o] if o >= 0 else Color.WHITE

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
	return n if of(t) == lead else -n

## Onde acaba a camada n (de 1 a layers - 1), em metros a partir do spawn.
func edge(n: int) -> float:
	var near := clear() if single else World.ZONE_R + SPAWN
	return near + (game.base(0).distance_to(game.base(1)) - near - clear()) * n / layers

## Distância mínima entre o centro da zona e o spawn adversário. Nos mapas pequenos não cabe a folga toda.
func clear() -> float:
	if single:                           # mais curta: esse lado também é o do time que precisa dela
		return minf(World.ZONE_R + radius, game.base(0).distance_to(game.base(1)) * 0.3)
	return minf(World.ZONE_R + radius + CLEAR, game.base(0).distance_to(game.base(1)) * 0.45)

## Distâncias do próprio spawn em que o centro da zona pode ficar.
func band(t: int) -> Vector2:
	var e := shut(t)
	return Vector2(edge(e) if e > 0 else 0.0, edge(layers + e) if e < 0 else INF)

## Metros que faltam para p chegar a uma camada liberada.
func excess(t: int, p: Vector2) -> float:
	var d := p.distance_to(game.base(of(t)))
	var b := band(t)
	var x := maxf(b.x - d, d - b.y)
	if single and shut(t) > 0:           # a mesma camada, contada do outro spawn: sem isso ela poderia só ir para um canto
		x = maxf(x, p.distance_to(game.base(1 - of(t))) - edge(layers - shut(t)))
	return maxf(0.0, x)

## Limites das camadas excluídas que interessam ao time, para o mapa: [[centro, raio]].
func rims(team: int) -> Array:
	var o := []
	if single:
		if shut(0) > 0:
			o = [[game.base(lead), edge(shut(0))], [game.base(1 - lead), edge(layers - shut(0))]]
		return o
	var b := band(team)
	for d: float in [b.x, b.y]:
		if d > 0.0 and d < INF:
			o.append([game.base(team), d])
	return o

## O centro da zona do time cabe aqui: longe dos dois spawns, onde a maleta não entra, e da borda do mapa.
func fits(t: int, p: Vector2) -> bool:
	return maxf(absf(p.x), absf(p.y)) < Nav.LIM - 9.0 and p.distance_to(game.base(t)) > (clear() if single else World.ZONE_R + SPAWN) \
			and p.distance_to(game.base(1 - t)) > clear()

## Só quem hospeda.
func move(dt: float) -> void:
	var own := game.zone_team() if single else game.case_team()
	if single:
		_claim = _claim + dt if own >= 0 and own != lead else 0.0
		if own != lead and _claim < TAKE:      # maioria de um instante não inverte a zona
			own = -1
	if own >= 0:
		if own != lead:
			lead = own
			_pull = [true, not single]
		level = clampf(level + (dt if own == 0 else -dt) / STEP_T, 0.0, layers - 1.0)
	for t in count():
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
	var own := of(t)
	var away := 0.0 if own == lead else PI
	var rumo := (from - game.base(own)).angle() + away      # para longe do spawn, ou de volta a ele
	if single:
		rumo = (game.base(1 - own) - from).angle()
	var turn: bool = _turning[t] and out <= 0.0
	var here := from.distance_to(game.base(own))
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
			to = game.nav.free_near(game.base(own) + Vector2.from_angle(rumo + away + _rng.randf_range(-1.3, 1.3)) * _rng.randf_range(maxf(lim.x, World.ZONE_R + SPAWN), minf(lim.y, far)))
		if not fits(t, to) or to.distance_to(from) < 9.0 or excess(t, to) > maxf(0.0, out - 8.0):
			continue
		if turn and k < 25:                  # uma camada por vez
			var gone := (to.distance_to(game.base(own)) - here) * (1.0 if own == lead else -1.0)
			if gone < 5.0 or gone > edge(2) - edge(1) + 5.0:
				continue
		if not single and k < 25 and to.distance_to(at[1 - t]) < minf(radius * 2.0, from.distance_to(at[1 - t])):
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
		_turn = (_turn + 1) % count()
		_ring(_turn)

## Faixa de luz na cor do time, rente ao terreno.
func _ring(t: int) -> void:
	var n := 150
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var col := tint(t)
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
