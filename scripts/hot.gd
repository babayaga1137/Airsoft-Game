class_name HotZones
extends Node3D
## Hot Zones do modo Posse: uma por time, andando devagar pelo mapa. A maleta só rende pontos dentro da zona de quem a carrega.
## As duas são espelhadas em relação ao centro, como o mapa: a mesma distância, o mesmo terreno e o mesmo rumo para os dois times.
## Quem hospeda escolhe o caminho e manda o lugar aos outros (net.gd).

const R := 50.0                  ## raio, m
const R_CITY := 30.0             ## na cidade, que é bem menor: com 50 m a zona cobria quase tudo
const SPEED := 0.5               ## m/s
const BAND := 0.25               ## até quanto do caminho entre o centro e uma base ela se afasta do meio do mapa

var game: Match
var radius := R
var at: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var heading := Vector2.ZERO      ## rumo da zona azul; o da amarela é o oposto
var _way := PackedVector2Array()
var _i := 0
var _ref := Vector2.ZERO
var _rng := RandomNumberGenerator.new()
var _rings: Array[MeshInstance3D] = []
var _draw_t := 0.0
var _turn := 0

func setup(g: Match) -> void:
	game = g
	radius = R_CITY if g.world.place == "cidade" else R
	_rng.seed = game.world.map_seed + 7919
	var side := game.base(0).normalized().orthogonal() * (1.0 if _rng.randf() < 0.5 else -1.0)
	var p := Vector2.ZERO
	for k: float in [0.42, 0.40, 0.44, 0.46, 0.49, 0.52, 0.55, 0.38]:      # começam aos lados do centro: a mesma distância para quem vem de qualquer base
		p = game.nav.free_near(side * game.world.half * k)
		if fits(p) and _open(-p):
			at[0] = p
			_route()
			if _way.size() > 0:          # daqui ela tem para onde ir
				break
	at[0] = Vector2.ZERO
	put(p)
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

func put(p: Vector2) -> void:
	if at[0] == Vector2.ZERO:
		_ref = p
	elif p.distance_to(_ref) > 0.6:      # rumo medido em mais de meio metro: pela rede, a posição vem arredondada
		heading = (p - _ref).normalized()
		_ref = p
	at[0] = p
	at[1] = -p

func has(t: int, p: Vector2) -> bool:
	return p.distance_to(at[t]) < radius

## O centro da zona cabe aqui: longe dos dois spawns, onde a maleta não entra, e da borda do mapa; na faixa do meio, para que
## ninguém defenda ao lado da própria base, com reforço na hora, contra quem atravessa o mapa inteiro; e longe do centro do
## mapa, para as duas não se sobreporem. Num mapa pequeno demais para isso, sobrepõem-se em parte.
func fits(p: Vector2) -> bool:
	var b := game.base(0)
	var edge := Nav.LIM - 9.0
	return p.length() > minf(radius + 1.0, edge * 0.45) and absf(p.dot(b.normalized())) < b.length() * BAND and maxf(absf(p.x), absf(p.y)) < edge \
			and range(2).all(func(t: int) -> bool: return p.distance_to(game.base(t)) > World.ZONE_R + 14.0)

## Só quem hospeda.
func move(dt: float) -> void:
	if _i >= _way.size():
		_route()
	if _i >= _way.size():
		return
	var p := at[0].move_toward(_way[_i], SPEED * dt)
	put(p)
	if p.distance_to(_way[_i]) < 0.05:
		_i += 1

## Chão livre no centro da zona, ou a um passo dele.
func _open(p: Vector2) -> bool:
	return game.nav.free_near(p).distance_to(p) < 1.6

## Próximo trecho: por onde dá para andar, sem passar perto dos spawns.
func _route() -> void:
	_way = PackedVector2Array()
	_i = 1
	for k in 40:
		var to := game.nav.free_near(at[0] + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(20.0, 80.0))
		if not fits(to) or to.distance_to(at[0]) < 20.0:
			continue
		var w := game.nav.path(at[0], to)
		if w.size() < 2 or w[-1].distance_to(to) > 1.0:
			continue
		var good := true
		for i in range(1, w.size()):
			for j in ceili(w[i - 1].distance_to(w[i])):
				var p := w[i].move_toward(w[i - 1], j)
				good = good and fits(p) and _open(p) and _open(-p)      # a outra zona passa pelo ponto espelhado
		if good:
			_way = w
			return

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
