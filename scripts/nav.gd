class_name Nav
extends RefCounted
## Navegação em grade (A* nativo do Godot) e pontos de abrigo.

static var LIM := 84            ## meia largura útil do mapa, m
const HASH := 10.0

var grid := AStarGrid2D.new()
var covers: Array = []            ## {id, c, r, half, n, low, tier}
## Qualidade do abrigo (tier): 1 construção (quina, janela, parapeito, trincheira); 2 objeto que segura bem
## (veículo, contêiner, muro, concreto, sacos de areia); 3 o que cobre pouco (paletes e tábuas, caixotes, toras, árvores).
## O valor é quantos metros a mais vale a pena andar por um abrigo do nível 1.
const TIERS := [0.0, 0.0, 6.0, 11.0]
var _hash := {}
var _by := {}                     ## o que ocupa lugar, por célula (add_corners)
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
			var k := {"id": covers.size(), "c": c, "r": o.get("r", 0.0), "low": low, "tier": o.get("tier", 3)}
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
		k.merge({"id": covers.size(), "r": 0.0, "low": true, "post": true, "tier": 1})
		_keep(k)

## Quinas das construções, se há chão livre dos dois lados dela para se esconder e espiar.
func add_corners(list: Array) -> void:
	if _by.is_empty():
		for o in walls + covers.filter(func(k: Dictionary) -> bool: return not k.has("post")):
			_by.get_or_add(Vector2i(floori(o.c.x / HASH), floori(o.c.y / HASH)), []).append(o)
	var done: Array = []                  # as quinas de uma mesma construção não se excluem
	for q in list:
		for i in 2:
			var u: Vector2 = q[1 + i]          # fica rente à face que olha para u e espia para o lado v
			var v: Vector2 = q[2 - i]
			if [u - v, u, u + v, u - v * 2.0].any(func(d: Vector2) -> bool: return is_shut(q[0] + d)):
				continue
			var k := {"id": covers.size(), "c": q[0], "r": 0.0, "low": false, "tier": 1, "corner": true, "u": u, "v": v}
			var s := spot(k, q[0] - u * 20.0 + v * 10.0)
			var far := LIM - 6.0             # junto ao limite do mapa ninguém fica (Squad.legal)
			if maxf(absf(s.hide.x), absf(s.hide.y)) < far and maxf(absf(s.peeks[0].x), absf(s.peeks[0].y)) < far and not _taken(s.hide) and not _taken(s.peeks[0]):
				_keep(k)
				done.append(k)
	for k in done:
		_by.get_or_add(Vector2i(floori(k.c.x / HASH), floori(k.c.y / HASH)), []).append(k)

func _taken(p: Vector2) -> bool:
	for i in range(-1, 2):
		for j in range(-1, 2):
			for o in _by.get(Vector2i(floori(p.x / HASH) + i, floori(p.y / HASH) + j), []):
				if _inside(o, p, 0.2):
					return true
	return false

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
	var w := LIM * 2 + 3                # com uma borda fechada em volta: não precisa conferir os limites
	var left := PackedByteArray()       # 1: livre e ainda não alcançado
	left.resize(w * w)
	for j in range(-LIM, LIM + 1):
		for i in range(-LIM, LIM + 1):
			if not grid.is_point_solid(Vector2i(i, j)):
				left[(j + LIM + 1) * w + i + LIM + 1] = 1
	var s := (a.y + LIM + 1) * w + a.x + LIM + 1
	left[s] = 0
	var open := PackedInt32Array([s])
	var at := 0
	while at < open.size():
		var c := open[at]
		at += 1
		if left[c - 1]:
			left[c - 1] = 0
			open.append(c - 1)
		if left[c + 1]:
			left[c + 1] = 0
			open.append(c + 1)
		if left[c - w]:
			left[c - w] = 0
			open.append(c - w)
		if left[c + w]:
			left[c + w] = 0
			open.append(c + w)
	var k := left.find(1)
	while k >= 0:
		grid.set_point_solid(Vector2i(k % w - LIM - 1, k / w - LIM - 1))
		k = left.find(1, k + 1)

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
	var n := ceili(a.distance_to(b) * 4.0)      # de 25 em 25 cm: com menos, a reta passava por cima de quinas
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
	if k.has("corner"):             # a construção inteira fica entre quem se esconde e a ameaça
		var a: float = (t - k.c).dot(k.u)
		var b: float = (t - k.c).dot(k.v)
		if a > -1.0 or b > -a * 2.2 or b < a * 0.5:
			return {}
		var at: Vector2 = k.c + k.u * 0.6
		return {"hide": at - k.v * 0.9, "peeks": [at + k.v * 0.3], "low": false, "corner": true, "blind": b < -a * 0.05}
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
