class_name Build
extends RefCounted
## Uma construção do mapa (casarão, galpão, torre, ruína, casebre, trincheira): malha, colisão, pisos em
## vários níveis, bloqueio dos caminhos e postos de tiro dos bots.
## Tudo é desenhado em coordenadas locais (x, z) e pousa na malha de 1 m da navegação: centro inteiro e giro de 90 graus.

const STOREY := 2.7              ## do piso de um andar ao do outro, m
const TOWER := 3.6               ## altura da plataforma da torre, m
const DEPTH := 1.3               ## fundo da trincheira: agachado some, em pé atira por cima
const HALF_W := 0.9              ## meia largura da trincheira, m
const RAMP := 3.0                ## comprimento da rampa de cada ponta da trincheira, m
const STEP := 0.6                ## degrau máximo ao procurar o piso, m
const SILL := 1.05               ## peitoril das janelas, m
## Raio plano em volta de cada tipo, m.
const PAD := {"cabana": 9.0, "serraria": 9.0, "clareira": 8.0, "trincheira": 13.0, "ruina": 9.0, "casebre": 6.5, "torre": 8.5, "vala": 10.0, "casa": 5.0, "galpao": 38.0}
const PATHS := {"trincheira": [Vector2(-11, -2), Vector2(-3, -2), Vector2(-3, 0), Vector2(3, 0), Vector2(3, 2), Vector2(11, 2)],
	"vala": [Vector2(-8, -1), Vector2(0, -1), Vector2(0, 1), Vector2(8, 1)]}
const FOOT := {"cabana": Vector2(5, 4), "serraria": Vector2(6, 4), "ruina": Vector2(6, 5), "casebre": Vector2(3, 3), "torre": Vector2(2, 2)}

const WOOD := Color("8a6a45")
const EARTH := Color("5a4632")

var world: World
var kind := ""
var c := Vector2.ZERO
var yaw := 0.0
var y0 := 0.0                    ## nível do terreno plano
var decks: Array = []            ## pisos acima do chão: {c, half, ya, yb, along, kind}; along = eixo da rampa
var path: Array = []             ## trincheira: linha do meio, local
var solid: Array[Vector2i] = []  ## pontos da malha fechados (bordas da trincheira)
var _r2 := 0.0
var _root: Node3D
var _kit: Kit
var _bodies := {}
var _rng := RandomNumberGenerator.new()

func _init(w: World, k: String, at: Vector2, quarter: int) -> void:
	world = w
	kind = k
	c = at
	yaw = quarter * PI * 0.5
	path = PATHS.get(k, [])
	_r2 = pow(PAD[k] + 5.0, 2)
	_rng.seed = hash([w.map_seed, k, roundi(absf(at.x)), roundi(absf(at.y))])     # igual nas duas cópias espelhadas

func to_world(q: Vector2) -> Vector2:
	return c + q.rotated(-yaw)

func to_local(p: Vector2) -> Vector2:
	return (p - c).rotated(yaw)

## Quinas de fora das construções de parede inteira: [canto, eixo para fora, outro eixo para fora].
func corners() -> Array:
	return _quoins(FOOT[kind]) if kind in ["cabana", "casebre", "ruina"] else []

func _quoins(f: Vector2) -> Array:
	var o := []
	for s: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		o.append([to_world(f * s), Vector2(s.x, 0).rotated(-yaw), Vector2(0, s.y).rotated(-yaw)])
	return o

func near(p: Vector2) -> bool:
	return p.distance_squared_to(c) < _r2

## O ponto está sobre a construção, com folga m?
func holds(p: Vector2, m: float) -> bool:
	var q := to_local(p)
	for i in path.size() - 1:
		if Geometry2D.get_closest_point_to_segment(q, path[i], path[i + 1]).distance_to(q) < HALF_W + 0.6 + m:
			return true
	if FOOT.has(kind):
		var h: Vector2 = FOOT[kind]
		if absf(q.x) < h.x + 0.8 + m and absf(q.y) < h.y + 0.8 + m:
			return true
		if kind == "torre" and absf(q.x - 1.0) < 1.2 + m and q.y > 0.0 and q.y < 8.6 + m:     # escada
			return true
	return false

# ---------- pisos ----------
## Piso mais alto em p que se alcança de quem está na altura y; -INF se não há.
func deck(p: Vector2, y: float) -> Array:
	var o := [-INF, ""]
	var q := to_local(p)
	for d in decks:
		var r: Vector2 = q - d.c
		if absf(r.x) <= d.half.x and absf(r.y) <= d.half.y:
			var h: float = y0 + d.ya
			if d.along != Vector2.ZERO:
				var len: float = absf(d.half.dot(d.along))
				h = y0 + lerpf(d.ya, d.yb, (r.dot(d.along) + len) / (2.0 * len))
			if h <= y + STEP and h > o[0]:
				o = [h, d.kind]
	return o

## Profundidade da trincheira em p (0 fora dela), com a rampa nas pontas.
func depth(p: Vector2) -> float:
	if path.is_empty() or not near(p):
		return 0.0
	return _depth(to_local(p))

func _depth(q: Vector2) -> float:
	var best := 0.0
	var last := path.size() - 2
	for i in last + 1:
		var a: Vector2 = path[i]
		var d: Vector2 = path[i + 1] - a
		var len := d.length()
		d /= len
		var s := (q - a).dot(d)
		if absf((q - a).dot(d.orthogonal())) > HALF_W or s < (0.0 if i == 0 else -HALF_W) or s > len + (0.0 if i == last else HALF_W):
			continue
		var h := DEPTH
		if i == 0:
			h = minf(h, s / RAMP * DEPTH)
		if i == last:
			h = minf(h, (len - s) / RAMP * DEPTH)
		best = maxf(best, h)
	return best

## Contorno da trincheira no mapa.
func outline() -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in path.size() - 1:
		var a: Vector2 = path[i]
		var b: Vector2 = path[i + 1]
		var d := (b - a).normalized()
		var n := d.orthogonal() * HALF_W
		if i > 0:
			a -= d * HALF_W
		if i < path.size() - 2:
			b += d * HALF_W
		var r := PackedVector2Array([to_world(a + n), to_world(b + n), to_world(b - n), to_world(a - n)])
		o = r if o.is_empty() else Geometry2D.merge_polygons(o, r)[0]
	return o

## Escava: devolve triângulos [a, b, c] do fundo e das paredes, em coordenadas do mapa.
func dig(edge: PackedVector2Array) -> Array:
	var o := []
	var p3 := func(p: Vector2, h: float) -> Vector3: return Vector3(p.x, y0 - h, p.y)
	for i in path.size() - 1:                      # fundo, em faixas de 0,5 m
		var a: Vector2 = path[i]
		var d: Vector2 = path[i + 1] - a
		var len := d.length()
		d /= len
		var s := 0.0 if i == 0 else HALF_W
		var end := len if i == path.size() - 2 else len + HALF_W
		var n := ceili((end - s) / 0.5)
		for k in n:
			var u := a + d * lerpf(s, end, float(k) / n)
			var v := a + d * lerpf(s, end, float(k + 1) / n)
			var w := d.orthogonal() * HALF_W
			var hu := _depth(u + d * 1e-3)
			var hv := _depth(v - d * 1e-3)
			var q := [p3.call(to_world(u - w), hu), p3.call(to_world(v - w), hv), p3.call(to_world(v + w), hv), p3.call(to_world(u + w), hu)]
			o.append(_up([q[0], q[1], q[2]], Vector3.UP))
			o.append(_up([q[0], q[2], q[3]], Vector3.UP))
	for i in edge.size():                          # paredes
		var a := edge[i]
		var b := edge[(i + 1) % edge.size()]
		var inw := (b - a).normalized().orthogonal() * 0.01
		if depth((a + b) * 0.5 + inw) < depth((a + b) * 0.5 - inw):
			inw = -inw
		var n := ceili(a.distance_to(b) / 0.5)
		for k in n:
			var u := a.lerp(b, float(k) / n)
			var v := a.lerp(b, float(k + 1) / n)
			var e := (b - a).normalized() * 0.01
			var hu := depth(u + inw + e)
			var hv := depth(v + inw - e)
			if hu + hv < 0.05:
				continue
			var face := Vector3(inw.x, 0, inw.y)
			o.append(_up([p3.call(u, 0.0), p3.call(v, 0.0), p3.call(v, hv)], face))
			o.append(_up([p3.call(u, 0.0), p3.call(v, hv), p3.call(u, hu)], face))
	return o

## Ordem dos vértices para a face apontar para n.
static func _up(t: Array, n: Vector3) -> Array:
	return t if (t[2] - t[0]).cross(t[1] - t[0]).dot(n) > 0.0 else [t[0], t[2], t[1]]

# ---------- peças ----------
func _body(k: String) -> StaticBody3D:
	if not _bodies.has(k):
		var b := StaticBody3D.new()
		b.set_meta("kind", k)
		b.set_meta("tapa", true)                   # segura o som (Sfx)
		_root.add_child(b)
		_bodies[k] = b
	return _bodies[k]

func _hull(shape: Shape3D, at: Transform3D, k: String) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = at
	_body(k).add_child(cs)

## Caixa com colisão; ground fecha o lugar para os caminhos dos bots.
func _box(size: Vector3, pos: Vector3, col: Color, k := "madeira", b := Basis(), ground := false) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	_hull(sh, Transform3D(b, pos), k)
	_kit.box(size, pos, col, b)
	if ground:
		_block(Vector2(pos.x, pos.z), Vector2(size.x, size.z) * 0.5)

func _block(at: Vector2, half: Vector2) -> void:
	world.obstacles.append({"c": to_world(at), "half": half, "n": Vector2(0, 1).rotated(-yaw), "low": false, "wall": true})

## Prancha de a até b (eixo da face de cima): rampas e águas do telhado.
func _slope(a: Vector3, b: Vector3, width: float, thick: float, col: Color, k: String, draw := true) -> Basis:
	var d := (b - a).normalized()
	var side := d.cross(Vector3.UP).normalized()
	var n := side.cross(d)
	var bs := Basis(side, n, -d)
	var size := Vector3(width, thick, a.distance_to(b))
	var at := (a + b) * 0.5 - n * thick * 0.5
	var sh := BoxShape3D.new()
	sh.size = size
	_hull(sh, Transform3D(bs, at), k)
	if draw:
		_kit.box(size, at, col, bs)
	return bs

## Laje ou assoalho: retângulo local x0..x1, z0..z1, com o topo em y.
func _slab(x0: float, x1: float, z0: float, z1: float, y: float, col: Color, floor_kind: String, k: String, thick := 0.15) -> void:
	var at := Vector2(x0 + x1, z0 + z1) * 0.5
	var half := Vector2(x1 - x0, z1 - z0) * 0.5
	_box(Vector3(half.x * 2.0, thick, half.y * 2.0), Vector3(at.x, y - thick * 0.5, at.y), col, k)
	decks.append({"c": at, "half": half + Vector2.ONE * 0.05, "ya": y, "yb": y, "along": Vector2.ZERO, "kind": floor_kind})
	if floor_kind == "madeira":
		var n := ceili(half.x * 2.0 / 0.3)
		for i in range(1, n):
			_kit.box(Vector3(0.02, 0.012, half.y * 2.0), Vector3(x0 + i * half.x * 2.0 / n, y, at.y), col.darkened(0.35))

## Escada: por baixo é uma rampa lisa, por cima degraus.
func _stairs(a: Vector2, b: Vector2, ya: float, yb: float, width: float, col: Color, floor_kind: String, k: String) -> void:
	var a3 := Vector3(a.x, ya, a.y)
	var b3 := Vector3(b.x, yb, b.y)
	_slope(a3, b3, width, 0.12, col, k, false)
	var d := (b - a).normalized()
	var side := d.orthogonal()
	var n := roundi((yb - ya) / 0.2)
	var run := a.distance_to(b) / n
	var flat := Vector3(width, 0.05, run + 0.03) if absf(d.y) > 0.5 else Vector3(run + 0.03, 0.05, width)
	for i in n:
		var p := a3.lerp(b3, (i + 0.5) / n)
		_kit.box(flat, p + Vector3.UP * 0.03, col.lightened(0.06 * (i % 2)))
	for s: float in [-1.0, 1.0]:
		var off := Vector3(side.x, 0, side.y) * s * (width * 0.5 + 0.03)
		var u := (b3 - a3).normalized()
		var x := u.cross(Vector3.UP).normalized()
		_kit.box(Vector3(0.06, 0.24, a3.distance_to(b3)), (a3 + b3) * 0.5 + off - Vector3.UP * 0.1, col.darkened(0.3), Basis(x, x.cross(u), -u))
	decks.append({"c": (a + b) * 0.5, "half": Vector2(absf(d.x) * a.distance_to(b) + absf(d.y) * width, absf(d.y) * a.distance_to(b) + absf(d.x) * width) * 0.5,
		"ya": ya, "yb": yb, "along": d, "kind": floor_kind})
	_block((a + b) * 0.5, decks[-1].half)

## Parede de a até b, da altura y a y + h. ops: aberturas [posição a partir de a, largura, peitoril, topo], em ordem.
## out = +1 ou -1: de que lado da parede fica a rua. broken: ruína, com o topo quebrado.
func _wall(a: Vector2, b: Vector2, y: float, h: float, ops: Array, out: float, col: Color, inner: Color, k := "parede", broken := false) -> void:
	var len := a.distance_to(b)
	var s := 0.0
	for o in ops:
		var l: float = o[0] - o[1] * 0.5
		var r: float = o[0] + o[1] * 0.5
		_span(a, b, s, l, y, y + h, out, col, inner, k, broken)
		if o[2] > 0.01:
			_span(a, b, l, r, y, y + o[2], out, col, inner, k, false)
		if o[3] < h - 0.05 and not (broken and _rng.randf() < 0.5):
			_span(a, b, l, r, y + o[3], y + h, out, col, inner, k, false)
		if not broken:
			_frame(a, b, l, r, y + o[2], y + o[3], o[2] > 0.01)
		s = r
	_span(a, b, s, len, y, y + h, out, col, inner, k, broken)

func _span(a: Vector2, b: Vector2, s0: float, s1: float, ya: float, yb: float, out: float, col: Color, inner: Color, k: String, broken: bool) -> void:
	if s1 - s0 < 0.03:
		return
	if broken:                                  # em blocos de cerca de 1 m, cada um com a sua altura
		var n := maxi(1, roundi(s1 - s0))
		for i in n:
			_span(a, b, lerpf(s0, s1, float(i) / n), lerpf(s0, s1, float(i + 1) / n), ya, lerpf(ya, yb, _rng.randf_range(0.55, 1.0)), out, col, inner, k, false)
		return
	var d := (b - a).normalized()
	var n := -d.orthogonal()
	var m := a + d * (s0 + s1) * 0.5
	var along := absf(d.x) > 0.5
	var size := func(t: float) -> Vector3: return Vector3(s1 - s0, yb - ya, t) if along else Vector3(t, yb - ya, s1 - s0)
	var sh := BoxShape3D.new()
	sh.size = size.call(0.2)
	_hull(sh, Transform3D(Basis(), Vector3(m.x, (ya + yb) * 0.5, m.y)), k)
	for f: float in [1.0, -1.0]:                # a face de fora e a de dentro têm cores próprias
		var q := m + n * f * 0.05
		_kit.box(size.call(0.1), Vector3(q.x, (ya + yb) * 0.5, q.y), col if f == out else inner)
	if ya < 0.1:
		_block(m, Vector2(s1 - s0, 0.2) * 0.5 if along else Vector2(0.2, s1 - s0) * 0.5)
		if yb > 0.5:
			var q := m + n * out * 0.11
			var base := Vector3(s1 - s0, 0.3, 0.03) if along else Vector3(0.03, 0.3, s1 - s0)
			_kit.box(base, Vector3(q.x, 0.15, q.y), col.darkened(0.4))

func _frame(a: Vector2, b: Vector2, l: float, r: float, ya: float, yb: float, sill: bool) -> void:
	var d := (b - a).normalized()
	var along := absf(d.x) > 0.5
	var put := func(s: float, y: float, w: float, h: float) -> void:
		var p := a + d * s
		_kit.box(Vector3(w, h, 0.26) if along else Vector3(0.26, h, w), Vector3(p.x, y, p.y), Color("e8e2d2") if sill else WOOD.darkened(0.2))
	put.call(l + 0.03, (ya + yb) * 0.5, 0.06, yb - ya)
	put.call(r - 0.03, (ya + yb) * 0.5, 0.06, yb - ya)
	put.call((l + r) * 0.5, yb - 0.03, r - l, 0.06)
	if sill:
		put.call((l + r) * 0.5, ya + 0.02, r - l + 0.12, 0.05)

## Posto de tiro: agachado se esconde, em pé atira por cima. n = para onde se olha; way = subida desde o chão, local (x, y, z).
func _post(hide: Vector2, n: Vector2, y := 0.0, way := [], both := false) -> void:
	var o := []
	for q: Vector3 in way:
		var p := to_world(Vector2(q.x, q.z))
		o.append(Vector3(p.x, y0 + q.y, p.y))
	world.posts.append({"c": to_world(hide), "n": n.rotated(-yaw), "y": y0 + y, "way": o, "both": both})

# ---------- construções ----------
func raise() -> void:
	_root = Node3D.new()
	_root.position = Vector3(c.x, y0, c.y)
	_root.rotation.y = yaw
	world.add_child(_root)
	_kit = Kit.new()
	match kind:
		"cabana": _house()
		"serraria": _shed()
		"ruina": _ruin()
		"casebre": _hut()
		"torre": _tower()
		"clareira": return
		_: _trench()
	var mi := _kit.node(_root)
	mi.visibility_range_end = 150.0 if World.light else World.SIGHT[world.place]

## Casarão de dois andares: 10 x 8 m, quatro cômodos ligados, duas escadas, seis janelas em cima.
## Igual a si mesmo girado 180 graus, para poder ficar no centro do mapa.
func _house() -> void:
	var tone: Color = [Color("c9b892"), Color("a9b7a4"), Color("bfa08a"), Color("b9b9b0")][_rng.randi() % 4]
	var inner := Color("b9ad98")
	var top := STOREY
	for s: float in [1.0, -1.0]:
		var f := func(x: float, z: float) -> Vector2: return Vector2(x, z) * s
		# térreo: porta e janela em cada lado comprido, janela em cada lado curto
		_wall(f.call(-5.1, -4), f.call(5.1, -4), 0.0, top, [[3.1, 1.4, 0.0, 2.1], [8.1, 1.4, SILL, 2.0]], -1.0, tone, inner)
		_wall(f.call(5, -4), f.call(5, 4), 0.0, top, [[2.0, 1.4, SILL, 2.0]], -1.0, tone, inner)
		_wall(f.call(0, -4), f.call(0, 0), 0.0, top - 0.15, [[3.65, 0.7, 0.0, 2.1]], 1.0, inner, inner)
		_stairs(f.call(4, 2.6), f.call(4, -1.0), 0.0, top, 1.0, WOOD, "madeira", "madeira")
		# andar de cima
		_wall(f.call(-5.1, -4), f.call(5.1, -4), top, 2.2, [[2.1, 1.4, SILL, 1.9], [8.1, 1.4, SILL, 1.9]], -1.0, tone, inner)
		_wall(f.call(5, -4), f.call(5, 4), top, 2.2, [[1.5, 1.4, SILL, 1.9]], -1.0, tone, inner)
		_box(Vector3(0.08, 0.9, 2.8), Vector3(3.42 * s, top + 0.45, 0.4 * s), WOOD.darkened(0.15))          # guarda-corpo da escada
		_box(Vector3(1.5, 0.9, 0.08), Vector3(4.15 * s, top + 0.45, 1.84 * s), WOOD.darkened(0.15))
		# assoalho: a metade de cada lado, com o vão da escada
		var z := [Vector2(-4, -1.0), Vector2(1.8, 4)]
		for r: Vector2 in z:
			var q := r * s
			_slab(minf(3.4 * s, 4.9 * s), maxf(3.4 * s, 4.9 * s), minf(q.x, q.y), maxf(q.x, q.y), top, WOOD, "madeira", "madeira")
		_slab(minf(0.0, 3.4 * s), maxf(0.0, 3.4 * s), -4, 4, top, WOOD, "madeira", "madeira")
		# telhado
		_slope(Vector3(0, top + 2.15, 4.6 * s), Vector3(0, top + 3.7, 0), 11.0, 0.12, Color("8a4a34"), "madeira")
		for i in 6:
			var t := (i + 0.5) / 6.0
			_kit.box(Vector3(11.0, 0.05, 0.10), Vector3(0, lerpf(top + 2.15, top + 3.7, t) + 0.03, lerpf(4.6, 0.0, t) * s), Color("6d3827"))
		_gable(5.0 * s, top + 2.2, top + 3.6, 4.1, tone)
		# móveis
		_box(Vector3(1.0, 0.95, 1.0), Vector3(1.0 * s, 0.475, -3.0 * s), WOOD.darkened(0.2), "madeira", Basis(), true)
		_box(Vector3(1.6, 0.8, 0.7), Vector3(0.9 * s, top + 0.4, 0.9 * s), WOOD.darkened(0.1))
		# postos
		var up := [Vector3(4 * s, 0, 3 * s), Vector3(4 * s, top, -1.6 * s)]
		var n: Vector2 = f.call(0, -1)
		_post(f.call(3, -3.45), n)
		_post(f.call(4.45, -2), f.call(1, 0))
		_post(f.call(3, -3.45), n, top, up + [Vector3(3 * s, top, -3.45 * s)])
		_post(f.call(-3, -3.45), n, top, up + [Vector3(-3 * s, top, -3.45 * s)])
		_post(f.call(4.45, -2.5), f.call(1, 0), top, up + [Vector3(4.45 * s, top, -2.5 * s)])

## Oitão: o triângulo entre a parede e o telhado.
func _gable(x: float, ya: float, yb: float, half: float, col: Color) -> void:
	var sh := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for e: float in [-0.1, 0.1]:
		var t := [Vector3(x + e, ya, -half), Vector3(x + e, yb, 0), Vector3(x + e, ya, half)]
		pts.append_array(PackedVector3Array(t))
		t = _up(t, Vector3(e, 0, 0))
		_kit.tri(t[0], t[1], t[2], col)
	sh.points = pts
	_hull(sh, Transform3D(), "parede")

## Galpão aberto da serraria: 12 x 8 m, telha de metal, meias paredes e pilhas de madeira.
func _shed() -> void:
	var steel := Color("7d868c")
	for s: float in [1.0, -1.0]:
		var f := func(x: float, z: float) -> Vector2: return Vector2(x, z) * s
		_wall(f.call(-6.1, -4), f.call(1, -4), 0.0, 2.6, [[2.1, 1.4, SILL, 2.0], [5.1, 1.4, 0.0, 2.1]], -1.0, steel, steel.darkened(0.2), "metal")
		_wall(f.call(6, -4), f.call(6, 0), 0.0, 1.05, [], -1.0, steel, steel.darkened(0.2), "metal")
		for x: float in [-6.0, 0.0, 6.0]:
			_box(Vector3(0.22, 3.4, 0.22), Vector3(x * s, 1.7, -4.0 * s), WOOD.darkened(0.35), "madeira", Basis(), true)
		_slope(Vector3(0, 3.35, 4.8 * s), Vector3(0, 4.5, 0), 13.4, 0.06, Color("8b6f5c"), "metal")
		for i in 14:
			var x := -6.5 + i
			var d := Vector3(0, 1.15, -4.8 * s).normalized()
			var side := d.cross(Vector3.UP).normalized()
			_kit.box(Vector3(0.08, 0.04, 4.93), Vector3(x, 3.945, 2.4 * s), Color("725a4a"), Basis(side, side.cross(d), -d))
		# pilha de tábuas e bancada da serra
		for i in 5:
			_kit.box(Vector3(2.8, 0.2, 0.9), Vector3(-3.0 * s, 0.12 + i * 0.22, 1.0 * s), WOOD.lightened(0.08 * (i % 2)))
		var sh := BoxShape3D.new()
		sh.size = Vector3(2.8, 1.12, 0.9)
		_hull(sh, Transform3D(Basis(), Vector3(-3.0 * s, 0.56, 1.0 * s)), "madeira")
		_block(f.call(-3, 1), Vector2(1.4, 0.45))
		_post(f.call(-4, -3.45), f.call(0, -1))
		_post(f.call(5.45, -2), f.call(1, 0))
		_post(f.call(-3, 1.98), f.call(0, -1))

## Ruína de dois andares: paredes quebradas, dois pedaços de laje com escada de concreto.
func _ruin() -> void:
	var tone := Color("a39c8e")
	var inner := Color("8f8a80")
	var grey := Color("8d8d86")
	for s: float in [1.0, -1.0]:
		var f := func(x: float, z: float) -> Vector2: return Vector2(x, z) * s
		_wall(f.call(-6.1, -5), f.call(1, -5), 0.0, 2.6, [[3.1, 1.6, 0.0, 2.1]], -1.0, tone, inner, "parede", true)
		_wall(f.call(1, -5), f.call(6.1, -5), 0.0, STOREY - 0.2, [[2.0, 1.4, SILL, 2.0]], -1.0, tone, inner)
		_wall(f.call(6, -5), f.call(6, 0), 0.0, STOREY - 0.2, [[2.0, 1.4, SILL, 2.0]], -1.0, tone, inner)
		_wall(f.call(6, 0), f.call(6, 5), 0.0, 2.6, [], -1.0, tone, inner, "parede", true)
		_wall(f.call(1, -5), f.call(1, -1), 0.0, STOREY - 0.2, [[2.0, 1.4, 0.0, 2.1]], 1.0, inner, inner)
		_slab(minf(0.8 * s, 6.1 * s), maxf(0.8 * s, 6.1 * s), minf(-5.1 * s, 0.0), maxf(-5.1 * s, 0.0), STOREY, grey, "concreto", "parede", 0.2)
		_stairs(f.call(5, 3.6), f.call(5, 0), 0.0, STOREY, 1.0, grey, "concreto", "parede")
		# parapeito quebrado do andar de cima
		_wall(f.call(0.8, -5), f.call(6.1, -5), STOREY, SILL, [], -1.0, tone, inner)
		_wall(f.call(6, -5), f.call(6, 0), STOREY, 1.9, [[2.0, 1.6, SILL, 1.9]], -1.0, tone, inner, "parede", true)
		_box(Vector3(0.5, 2.0, 0.2), Vector3(1.1 * s, STOREY + 1.0, -5.0 * s), tone, "parede")
		for i in 5:                               # entulho
			var z := _rng.randf_range(0.25, 0.5)
			_kit.box(Vector3(z, z * 0.6, z * 0.8), Vector3(_rng.randf_range(-3.5, -1.5) * s, z * 0.2, _rng.randf_range(-3.5, -2.0) * s), grey.darkened(_rng.randf() * 0.2), Basis(Vector3.UP, _rng.randf() * TAU))
		var up := [Vector3(5 * s, 0, 4 * s), Vector3(5 * s, STOREY, -0.6 * s)]
		_post(f.call(3, -4.45), f.call(0, -1))
		_post(f.call(5.45, -3), f.call(1, 0))
		_post(f.call(3, -4.45), f.call(0, -1), STOREY, up + [Vector3(3 * s, STOREY, -4.45 * s)])
		_post(f.call(5.45, -3), f.call(1, 0), STOREY, up + [Vector3(5.45 * s, STOREY, -3 * s)])

## Casebre: um cômodo de 6 x 6 m com duas portas e quatro janelas.
func _hut() -> void:
	var tone: Color = [Color("8a7a66"), Color("7d8a78"), Color("9a7a5a")][_rng.randi() % 3]
	var inner := WOOD.lightened(0.1)
	_wall(Vector2(-3.1, 3), Vector2(3.1, 3), 0.0, 2.5, [[1.1, 1.4, SILL, 2.0], [4.1, 1.4, 0.0, 2.1]], 1.0, tone, inner, "madeira")
	_wall(Vector2(-3.1, -3), Vector2(3.1, -3), 0.0, 2.5, [[2.1, 1.4, 0.0, 2.1], [5.1, 1.4, SILL, 2.0]], -1.0, tone, inner, "madeira")
	_wall(Vector2(3, -3), Vector2(3, 3), 0.0, 2.5, [[3.0, 1.4, SILL, 2.0]], -1.0, tone, inner, "madeira")
	_wall(Vector2(-3, -3), Vector2(-3, 3), 0.0, 2.5, [[3.0, 1.4, SILL, 2.0]], 1.0, tone, inner, "madeira")
	for s: float in [1.0, -1.0]:
		_slope(Vector3(0, 2.4, 3.6 * s), Vector3(0, 3.7, 0), 7.0, 0.08, Color("6f7478"), "metal")
		_gable(3.0 * s, 2.45, 3.6, 3.1, tone)
		_post(Vector2(2.45 * s, 0), Vector2(s, 0))
		_post(Vector2(-2.0 * s, 2.45 * s), Vector2(0, s))
	for i in 24:
		_kit.box(Vector3(0.23, 0.05, 5.8), Vector3(-2.88 + i * 0.25, 0.015, 0), WOOD.darkened(_rng.randf() * 0.25))
	_box(Vector3(0.9, 0.9, 0.9), Vector3(0, 0.45, 0), WOOD.darkened(0.2), "madeira", Basis(), true)

## Torre de vigia: plataforma de 4 x 4 m a 3,6 m do chão, com parapeito, telhado e escada.
func _tower() -> void:
	var h := TOWER
	var dark := WOOD.darkened(0.3)
	for x: float in [-1.9, 1.9]:
		for z: float in [-1.9, 1.9]:
			_box(Vector3(0.2, h + 2.4, 0.2), Vector3(x, (h + 2.4) * 0.5, z), dark, "madeira", Basis(), true)
	for s: float in [1.0, -1.0]:                 # travas em X
		for t: float in [1.0, -1.0]:
			var a := atan2(h - 0.6, 3.8) * t
			_kit.box(Vector3(5.0, 0.1, 0.06), Vector3(0, h * 0.5, -1.9), dark, Basis(Vector3.BACK, a))
			_kit.box(Vector3(0.06, 0.1, 5.0), Vector3(1.9 * s, h * 0.5, 0), dark, Basis(Vector3.RIGHT, a))
	_slab(-2, 2, -2, 2, h, WOOD, "madeira", "madeira")
	_stairs(Vector2(1, 6.8), Vector2(1, 2), 0.0, h, 1.0, WOOD, "madeira", "madeira")
	var top := WOOD.lightened(0.05)
	for q in [[Vector3(4, SILL, 0.1), Vector3(0, 0, -1.95)], [Vector3(0.1, SILL, 4), Vector3(1.95, 0, 0)], [Vector3(0.1, SILL, 4), Vector3(-1.95, 0, 0)],
		[Vector3(2.4, SILL, 0.1), Vector3(-0.8, 0, 1.95)], [Vector3(0.35, SILL, 0.1), Vector3(1.8, 0, 1.95)]]:
		_box(q[0], q[1] + Vector3.UP * (h + SILL * 0.5), top)
		_kit.box(q[0] * Vector3(1, 0, 1) + Vector3(0.04, 0.06, 0.04), q[1] + Vector3.UP * (h + SILL), dark)
	for s: float in [1.0, -1.0]:
		_slope(Vector3(0, h + 2.25, 2.5 * s), Vector3(0, h + 3.0, 0), 5.0, 0.08, Color("6f7478"), "metal")
	var up := [Vector3(1, 0, 8), Vector3(1, h, 1.4)]
	for q in [[Vector2(0, -1.45), Vector2(0, -1)], [Vector2(1.45, -0.3), Vector2(1, 0)], [Vector2(-1.45, 0), Vector2(-1, 0)]]:
		_post(q[0], q[1], h, up + [Vector3(q[0].x, h, q[0].y)])

## Trincheira escavada (a vala está na malha do chão): escoras, estrado e, na maior, um abrigo coberto no meio.
func _trench() -> void:
	var line := {}
	var pts: Array[Vector2] = []
	for i in path.size() - 1:
		var n := roundi(path[i].distance_to(path[i + 1]))
		for k in range(0 if i == 0 else 1, n + 1):
			var p: Vector2 = path[i].lerp(path[i + 1], float(k) / n)
			pts.append(p)
			line[Vector2i(p.round())] = true
	for i in pts.size():
		var d := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var end := i == 0 or i == pts.size() - 1
		for x in range(-1, 2):
			for z in range(-1, 2):
				var q := Vector2i(pts[i].round()) + Vector2i(x, z)
				if not line.has(q) and (not end or absf(Vector2(x, z).dot(d)) < 0.1):
					solid.append(Vector2i(to_world(Vector2(q)).round()))
		var full := _depth(pts[i])
		if full >= DEPTH - 0.01 and i % 2 == 0 and absf(d.x * d.y) < 0.01:
			_post(pts[i], d.orthogonal(), -DEPTH, [], true)
	# estrado
	for i in path.size() - 1:
		var a: Vector2 = path[i]
		var d: Vector2 = (path[i + 1] - a).normalized()
		var s := 0.15
		while s < a.distance_to(path[i + 1]):
			var p := a + d * s
			var h := _depth(p)
			if h > DEPTH - 0.02:
				_kit.box(Vector3(0.24, 0.04, 1.3) if absf(d.x) > 0.5 else Vector3(1.3, 0.04, 0.24), Vector3(p.x, 0.02 - h, p.y), WOOD.darkened(0.1 + _rng.randf() * 0.25))
			s += 0.3
	# escoras e tábuas nas paredes, pelo contorno
	var edge := outline()
	for i in edge.size():
		var a := to_local(edge[i])
		var b := to_local(edge[(i + 1) % edge.size()])
		var d := (b - a).normalized()
		var inw := d.orthogonal() * 0.03
		if _depth((a + b) * 0.5 + inw) < _depth((a + b) * 0.5 - inw):
			inw = -inw
		var n := maxi(1, roundi(a.distance_to(b)))
		for k in n:
			var p := a.lerp(b, (k + 0.5) / n) + inw
			var h := _depth(p)
			if h < DEPTH - 0.05:
				continue
			var w := a.distance_to(b) / n
			for t in 4:
				_kit.box(Vector3(w, 0.24, 0.04) if absf(d.x) > 0.5 else Vector3(0.04, 0.24, w), Vector3(p.x, -h + 0.2 + t * 0.29, p.y), WOOD.darkened(0.15 + _rng.randf() * 0.25))
			_kit.box(Vector3(0.1, h, 0.1), Vector3(p.x, -h * 0.5, p.y), WOOD.darkened(0.45))
	if kind == "trincheira":                     # abrigo: toras e terra sobre pilhas de sacos
		var bag := Color("b0a47c")
		for x: float in [-1.6, 1.6]:
			for z: float in [-1.25, 1.25]:
				_box(Vector3(0.7, 1.0, 0.5), Vector3(x, 0.5, z), bag, "madeira")
				for t in 3:
					_kit.box(Vector3(0.76, 0.04, 0.56), Vector3(x, 0.25 + t * 0.25, z), bag.darkened(0.25))
		_box(Vector3(4.4, 0.35, 3.4), Vector3(0, 1.17, 0), Color("4d3d2e"), "madeira")
		_kit.box(Vector3(4.0, 0.12, 3.0), Vector3(0, 1.4, 0), EARTH)
