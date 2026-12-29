class_name Nav
extends RefCounted
## Navegação em grade (A* nativo do Godot) e pontos de abrigo.

static var LIM := 84            ## meia largura útil do mapa, m
const HASH := 10.0

var grid := AStarGrid2D.new()
var covers: Array = []            ## {id, c, r, half, n, low}
var _hash := {}
var walls: Array = []             ## paredes das construções: fecham o caminho, mas não servem de abrigo solto
var claims := {}                  ## id do abrigo -> quem ocupa

## posts: postos nas construções (janelas, parapeitos, trincheira). shut: pontos fechados da malha.
func build(obst: Array, posts: Array = [], shut: Array = [], boxes: Array = []) -> void:
	grid.region = Rect2i(-LIM, -LIM, LIM * 2 + 1, LIM * 2 + 1)
	grid.cell_size = Vector2.ONE
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for o in obst:
		var c: Vector2 = o.c
		var reach: float = (o.half.length() if o.has("half") else o.r) + 0.3
		for i in range(floori(c.x - reach), ceili(c.x + reach) + 1):
			for j in range(floori(c.y - reach), ceili(c.y + reach) + 1):
				if grid.is_in_bounds(i, j) and _inside(o, Vector2(i, j), 0.3):
					grid.set_point_solid(Vector2i(i, j))
		if o.has("wall"):
			walls.append(o)
			continue
		var low: bool = o.get("low", false)
		if (o.has("half") or o.r >= 0.17) and absf(c.x) < LIM - 3 and absf(c.y) < LIM - 3:
			var k := {"id": covers.size(), "c": c, "r": o.get("r", 0.0), "low": low}
			if o.has("half"):
				k.half = o.half
				k.n = o.n
				if o.has("bad"):
					k.bad = o.bad
			_keep(k)
	for q in shut:
		if grid.is_in_boundsv(q):
			grid.set_point_solid(q)
	for b: Rect2i in boxes:
		_seal(b.intersection(grid.region))
	for q in posts:
		var k: Dictionary = q.duplicate()
		k.merge({"id": covers.size(), "r": 0.0, "low": true, "post": true})
		_keep(k)

func _keep(k: Dictionary) -> void:
	covers.append(k)
	var h := Vector2i(floori(k.c.x / HASH), floori(k.c.y / HASH))
	if not _hash.has(h):
		_hash[h] = []
	_hash[h].append(k)

## Fecha os bolsões sem saída dentro da área (vão de escada, canto entre móveis).
func _seal(b: Rect2i) -> void:
	var seen := {}
	var open: Array[Vector2i] = []
	for i in range(b.position.x, b.end.x):
		for j in range(b.position.y, b.end.y):
			var p := Vector2i(i, j)
			if (i == b.position.x or j == b.position.y or i == b.end.x - 1 or j == b.end.y - 1) and not grid.is_point_solid(p):
				seen[p] = true
				open.append(p)
	while not open.is_empty():
		var p: Vector2i = open.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var q := p + d
			if b.has_point(q) and not seen.has(q) and not grid.is_point_solid(q):
				seen[q] = true
				open.append(q)
	for i in range(b.position.x, b.end.x):
		for j in range(b.position.y, b.end.y):
			if not seen.has(Vector2i(i, j)):
				grid.set_point_solid(Vector2i(i, j))

## Fecha tudo o que não se alcança a pé a partir de p.
func only_from(p: Vector2) -> void:
	var a := Vector2i(free_near(p))
	var seen := {a: true}
	var open: Array[Vector2i] = [a]
	while not open.is_empty():
		var c: Vector2i = open.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var q := c + d
			if not seen.has(q) and grid.is_in_boundsv(q) and not grid.is_point_solid(q):
				seen[q] = true
				open.append(q)
	for i in range(-LIM, LIM + 1):
		for j in range(-LIM, LIM + 1):
			if not seen.has(Vector2i(i, j)):
				grid.set_point_solid(Vector2i(i, j))

static func _inside(o: Dictionary, p: Vector2, m: float) -> bool:
	var d: Vector2 = p - o.c
	if o.has("half"):
		var n: Vector2 = o.n
		return absf(d.dot(n)) < o.half.y + m and absf(d.dot(n.orthogonal())) < o.half.x + m
	return d.length() < o.r + m

func free_near(p: Vector2) -> Vector2:
	var c := Vector2i(p.round()).clamp(Vector2i(-LIM + 3, -LIM + 3), Vector2i(LIM - 3, LIM - 3))
	for r in 14:                     # o miolo de uma casa fechada fica a até uns 7 m da rua
		for i in range(-r, r + 1):
			for j in range(-r, r + 1):
				if maxi(absi(i), absi(j)) == r and grid.is_in_boundsv(c + Vector2i(i, j)) and not grid.is_point_solid(c + Vector2i(i, j)):
					return Vector2(c + Vector2i(i, j))
	return Vector2(c)

## Caminho suavizado. `avoid`: centro de uma zona perigosa a contornar.
func path(from: Vector2, to: Vector2, avoid := Vector2.INF, radius := 0.0, ban := Vector2.INF) -> PackedVector2Array:
	if ban != Vector2.INF and Geometry2D.get_closest_point_to_segment(ban, from, to).distance_to(ban) < World.ZONE_R + 6.0:
		# o caminho reto cruzaria o spawn adversário: contorna
		avoid = ban
		radius = World.ZONE_R + 2.0
	var a := Vector2i(free_near(from))
	var b := Vector2i(free_near(to))
	var box := Rect2i()
	if avoid != Vector2.INF:
		box = Rect2i(Vector2i(avoid) - Vector2i.ONE * int(radius), Vector2i.ONE * int(radius) * 2).intersection(grid.region)
		grid.fill_weight_scale_region(box, 6.0)
	var raw := grid.get_point_path(a, b)
	if avoid != Vector2.INF:
		grid.fill_weight_scale_region(box, 1.0)
	if raw.size() < 3 or avoid != Vector2.INF:
		if raw.size() > 0 and to.distance_to(raw[-1]) < 1.0:
			raw[-1] = to
		return raw
	var o := PackedVector2Array([raw[0]])
	var i := 0
	while i < raw.size() - 1:
		var j := mini(i + 12, raw.size() - 1)
		while j > i + 1 and not clear(raw[i], raw[j]):
			j -= 1
		o.append(raw[j])
		i = j
	if to.distance_to(o[-1]) < 1.0:
		o[-1] = to
	return o

func clear(a: Vector2, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b) * 2.0)
	for i in n + 1:
		if grid.is_point_solid(Vector2i(a.lerp(b, float(i) / maxi(n, 1)).round())):
			return false
	return true

func is_shut(p: Vector2) -> bool:
	var q := Vector2i(p.round())
	return not grid.is_in_boundsv(q) or grid.is_point_solid(q)

func near(p: Vector2, radius: float) -> Array:
	var o := []
	for i in range(floori((p.x - radius) / HASH), floori((p.x + radius) / HASH) + 1):
		for j in range(floori((p.y - radius) / HASH), floori((p.y + radius) / HASH) + 1):
			for k in _hash.get(Vector2i(i, j), []):
				if k.c.distance_to(p) < radius:
					o.append(k)
	return o

## peeks[0] = lado direito de quem olha para a ameaça, peeks[1] = esquerdo; o resto do
## caminho até a borda é feito com a inclinação do corpo.
## Onde ficar atrás do abrigo k contra uma ameaça em t: {hide, peeks, low} ou {}.
static func spot(k: Dictionary, t: Vector2) -> Dictionary:
	var d: Vector2 = (k.c - t).normalized()
	if k.has("post"):              # só serve para ameaça do lado de fora (na trincheira, dos dois lados)
		var f: float = -k.n.dot(d)
		return {"hide": k.c, "peeks": [k.c], "low": true, "post": true, "y": k.y, "way": k.way} if (absf(f) if k.both else f) > 0.5 else {}
	if k.has("half"):
		var n: Vector2 = k.n
		if absf(n.dot(d)) < 0.45:
			return {}
		if n.dot(d) < 0.0:
			n = -n
		for b: Vector2 in k.get("bad", []):     # desse lado não cabe ninguém (parede, outro objeto)
			if b.dot(n) > 0.9:
				return {}
		var hide: Vector2 = k.c + n * (k.half.y + 0.42)
		var e: Vector2 = n.orthogonal() * (k.half.x - 0.14)
		return {"hide": hide, "peeks": [hide] if k.low else [hide + e, hide - e], "low": k.low}
	var h: Vector2 = k.c + d * (k.r + 0.42)
	var s: Vector2 = d.orthogonal() * (k.r - 0.10)
	return {"hide": h, "peeks": [h + s, h - s], "low": false}
