class_name Galpao
extends Build
## O grande galpão da fábrica, no centro do mapa: paredes de tijolo e telha, telhado em dentes de serra com telhas faltando,
## pilares, portões nos quatro lados e, em dois cantos opostos, uma sala com mezanino em cima.
## Igual a si mesmo girado 180 graus. O comprimento corre ao longo do X local; as máquinas vêm de factory.gd.

const LOW := 3.0                 ## altura da parede de tijolo, m
const HIGH := 6.6                ## altura do beiral, m
const TOOTH := 2.1               ## altura de cada dente do telhado, m
const BRICK := Color("8c5a45")
const SHEET := Color("7f8a8b")
const RUST := Color("7a4a32")
const GLASS := Color("8fa3a3")

var a := 20                      ## meio comprimento e meia largura, m
var b := 11
var gate := 6                    ## portões das paredes longas: de gate a gate + 4, dos dois lados do centro
var bay := 6.0                   ## distância entre pilares, m

func _init(w: World, quarter: int, half_long: int, half_wide: int, gate_: int) -> void:
	super(w, "galpao", Vector2.ZERO, quarter)
	a = half_long
	b = half_wide
	gate = gate_
	bay = a / float(roundi(a / 6.0))

func corners() -> Array:
	return _quoins(Vector2(a, b))

func holds(p: Vector2, m: float) -> bool:
	var q := to_local(p)
	return absf(q.x) < a + 0.1 + m and absf(q.y) < b + 0.1 + m

func rect() -> Rect2:
	var h := Vector2(a, b).rotated(yaw).abs().round()
	return Rect2(-h, h * 2.0)

## Lugares que não recebem objetos: salas, escadas e o caminho de quem sobe.
func keep() -> Array[Rect2]:
	var o: Array[Rect2] = []
	for s: float in [1.0, -1.0]:
		var p := to_world(Vector2(a - 7.5, -b) * s)
		o.append(Rect2(p, Vector2.ZERO).expand(to_world(Vector2(a, -2) * s)))
	return o

## Frente de cada passagem, dos dois lados da parede.
func doors() -> Array[Vector2]:
	var o: Array[Vector2] = []
	for s: float in [1.0, -1.0]:
		for e: float in [-0.9, 0.9]:
			for q: Vector2 in [Vector2(gate + 2, -b + e), Vector2(-gate - 2, -b + e), Vector2(a + e, -1), Vector2(a + e, 1), Vector2(a + e, -b + 4)]:
				o.append(to_world(q * s))
	return o

func pillars() -> Array[Vector2]:
	var o: Array[Vector2] = []
	var z := roundi(b * 0.45)
	var n := roundi(a / bay)
	for i in range(1, n):
		var x := roundf(i * bay)
		for s: float in [1.0, -1.0]:
			for t: float in [1.0, -1.0]:
				if t > 0.0 or x < a - 8.5:       # no canto da sala e da escada não cabe
					o.append(Vector2(x, z * t) * s)
	return o

func raise() -> void:
	_root = Node3D.new()
	_root.position = Vector3(c.x, y0, c.y)
	_root.rotation.y = yaw
	world.add_child(_root)
	_kit = Kit.new()
	var steel := SHEET.lerp(RUST, _rng.randf_range(0.1, 0.45))
	var inner := Color("9c8f80")
	# aberturas da parede longa, em x local; a outra parede é a mesma girada
	var ops := [[gate + 2.0, 4.0, 0.0, LOW], [-gate - 2.0, 4.0, 0.0, LOW]]
	for x in range(-a + 3, a - 7, 3):
		if ops.all(func(q: Array) -> bool: return absf(q[0] - x) > q[1] * 0.5 + 1.2):
			var r := _rng.randf()
			if r < 0.62:
				ops.append([float(x), 1.4, SILL, 2.1])
			elif r < 0.74:
				ops.append([float(x), 1.4, 0.0, 2.2])
	ops.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var side := []                       # partes altas: true = telha caída
	for i in a:
		side.append(_rng.randf() < 0.13)
	var ends := []
	for i in b:
		ends.append(_rng.randf() < 0.13)
	var roof := []
	for i in 200:
		roof.append(_rng.randf())
	for s: float in [1.0, -1.0]:
		var f := func(x: float, z: float) -> Vector2: return Vector2(x, z) * s
		_wall(f.call(-a - 0.1, -b), f.call(a + 0.1, -b), 0.0, LOW, ops.map(func(q: Array) -> Array: return [q[0] + a + 0.1, q[1], q[2], q[3]]), -1.0, BRICK, inner)
		for q in ops:
			if q[2] > 0.1:
				_post(f.call(q[0], -b + 0.55), f.call(0, -1))
		# parede curta: porta e janela da sala, portão no meio, janelas do outro lado
		var short := [[4.0, 1.4, 0.0, 2.1], [float(b), 4.0, 0.0, LOW], [b + 5.0, 1.4, SILL, 2.1]]
		_wall(f.call(a, -b), f.call(a, b), 0.0, LOW, short, -1.0, BRICK, inner)
		_post(f.call(a - 0.55, 5), f.call(1, 0))
		for x: float in [-a, -gate - 4.2, -gate + 0.2, gate - 0.2, gate + 4.2, a]:       # pilastras
			_kit.box(Vector3(0.45, HIGH, 0.36), Vector3(x * s, HIGH * 0.5, -b * s), Color("8d8d86"))
		_high(s, side, ends, steel)
		_mezzanine(s, inner)
	_roof(roof, steel)
	_marks()
	var mi := _kit.node(_root)
	mi.material_override = City.mat()

## Parte alta das paredes: telha de metal com uma faixa de vidros quebrados.
func _high(s: float, side: Array, ends: Array, steel: Color) -> void:
	var piece := func(at: Vector2, along: bool, gone: bool, open: bool) -> void:
		if gone:
			return
		var size := func(h: float, t: float) -> Vector3: return Vector3(2.0, h, t) if along else Vector3(t, h, 2.0)
		var y := LOW
		var p := Vector3(at.x, 0, at.y)
		if open:                          # janela do mezanino, para atirar para fora
			var d := Vector3(1, 0, 0) if along else Vector3(0, 0, 1)
			_box(size.call(STOREY + SILL - LOW, 0.12), p + Vector3.UP * (LOW + STOREY + SILL) * 0.5, steel, "metal")
			_box(size.call(HIGH - 4.7, 0.12), p + Vector3.UP * (HIGH + 4.7) * 0.5, steel, "metal")
			for e: float in [-0.85, 0.85]:
				_box(Vector3(0.3, 4.7 - STOREY - SILL, 0.12) if along else Vector3(0.12, 4.7 - STOREY - SILL, 0.3), p + d * e + Vector3.UP * (4.7 + STOREY + SILL) * 0.5, steel, "metal")
			return
		var sh := BoxShape3D.new()
		sh.size = size.call(HIGH - LOW, 0.12)
		_hull(sh, Transform3D(Basis(), p + Vector3.UP * (HIGH + LOW) * 0.5), "metal")
		var col := steel.lerp(RUST, _rng.randf() * 0.5)
		_kit.box(size.call(1.2, 0.08), p + Vector3.UP * (y + 0.6), col)
		_kit.box(size.call(0.9, 0.08), p + Vector3.UP * (HIGH - 0.45), col.darkened(0.06))
		for i in 2 if World.light else 4:   # ondas da telha
			var w := (i + 0.5) * 2.0 / (2 if World.light else 4) - 1.0
			_kit.box(Vector3(0.1, 1.2, 0.14) if along else Vector3(0.14, 1.2, 0.1), p + (Vector3(w, 0, 0) if along else Vector3(0, 0, w)) + Vector3.UP * (y + 0.6), col.darkened(0.12))
		for i in 3:                       # vidros: três colunas, duas fileiras
			for j in 2:
				var w := (i - 1) * 0.66
				if _rng.randf() < 0.55:
					_kit.box(Vector3(0.62, 0.7, 0.03) if along else Vector3(0.03, 0.7, 0.62), p + (Vector3(w, 0, 0) if along else Vector3(0, 0, w)) + Vector3.UP * (y + 1.58 + j * 0.75), GLASS.darkened(_rng.randf() * 0.45))
		for i in 4:
			var w := (i - 1.5) * 0.66
			_kit.box(Vector3(0.05, 1.5, 0.08) if along else Vector3(0.08, 1.5, 0.05), p + (Vector3(w, 0, 0) if along else Vector3(0, 0, w)) + Vector3.UP * (y + 1.95), Color("4a4f50"))
		_kit.box(size.call(0.05, 0.08), p + Vector3.UP * (y + 1.95), Color("4a4f50"))
	for i in a:
		piece.call(Vector2(-a + 1 + i * 2, -b) * s, true, side[i], false)
	for i in b:
		var z := -b + 1 + i * 2
		var open := z > -b + 2 and z < -b + 5          # a janela fica no trecho do mezanino
		piece.call(Vector2(a, z) * s, false, ends[i] and not open, open)

## Sala no canto (x de a - 5 a a, z de -b a -3), com piso de tiro em cima e escada por dentro do galpão.
func _mezzanine(s: float, inner: Color) -> void:
	var f := func(x: float, z: float) -> Vector2: return Vector2(x, z) * s
	var v := func(x: float, y: float, z: float) -> Vector3: return Vector3(x * s, y, z * s)
	var top := STOREY
	var grey := Color("8b8b84")
	_wall(f.call(a - 5, -b), f.call(a - 5, -2.9), 0.0, top - 0.15, [], 1.0, inner, inner.darkened(0.1))
	_wall(f.call(a - 5, -3), f.call(a, -3), 0.0, top - 0.15, [[3.0, 1.4, 0.0, 2.1]], 1.0, inner, inner.darkened(0.1))
	_slab(minf((a - 5.1) * s, a * s), maxf((a - 5.1) * s, a * s), minf(-b * s, -2.9 * s), maxf(-b * s, -2.9 * s), top, grey, "concreto", "parede", 0.2)
	_slab(minf((a - 6.6) * s, (a - 5.1) * s), maxf((a - 6.6) * s, (a - 5.1) * s), minf(-b * s, (-b + 1.8) * s), maxf(-b * s, (-b + 1.8) * s), top, grey, "metal", "metal", 0.12)
	_stairs(f.call(a - 6, -b + 5.4), f.call(a - 6, -b + 1.8), 0.0, top, 1.0, Color("5e6466"), "metal", "metal")
	# guarda-corpo de chapa: agachado, some
	var plate := Color("a8842f").lerp(RUST, 0.35)
	var l := b - 1.8 - 2.9
	_box(Vector3(0.08, SILL, l), v.call(a - 5.06, top + SILL * 0.5, -b + 1.8 + l * 0.5), plate, "metal")
	_box(Vector3(5.1, SILL, 0.08), v.call(a - 2.55, top + SILL * 0.5, -2.94), plate, "metal")
	_box(Vector3(0.08, SILL, 1.8), v.call(a - 6.58, top + SILL * 0.5, -b + 0.9), plate, "metal")
	_box(Vector3(1.6, 0.8, 0.7), v.call(a - 2.0, 0.4, -b + 1.0), Color("6d5a44"), "madeira", Basis(), true)       # mesa da sala
	var up := [v.call(a - 6, 0, -b + 6), v.call(a - 6, top, -b + 1.2), v.call(a - 4.45, top, -b + 1.2)]
	for q: Array in [[a - 4.45, -b + 3.5, Vector2(-1, 0)], [a - 4.45, -4.6, Vector2(-1, 0)], [a - 2.5, -3.5, Vector2(0, 1)], [a - 0.55, -b + 3.0, Vector2(1, 0)]]:
		_post(f.call(q[0], q[1]), q[2] * s, top, up + [v.call(q[0], top, q[1])])

## Dentes de serra: de cada lado do centro, a água sobe para fora e termina num vidro em pé.
func _roof(luck: Array, steel: Color) -> void:
	var n := roundi(a / bay)
	var rows := maxi(4, roundi(b * 2.0 / 4.5))
	var w := (b * 2.0 + 0.8) / rows
	for s: float in [1.0, -1.0]:
		for i in n:
			var x0 := i * bay
			var x1 := x0 + bay
			for j in rows:
				if luck[(i * rows + j) % luck.size()] < 0.17:
					continue
				var z := (-b - 0.4 + (j + 0.5) * w) * s
				_slope(Vector3(x0 * s, HIGH + 0.1, z), Vector3(x1 * s, HIGH + TOOTH, z), w, 0.07, steel.lerp(RUST, luck[(i * 31 + j * 7) % luck.size()] * 0.8), "metal")
			for z: float in [-b, b]:       # triângulo entre a parede e a água
				var t := [Vector3(x0 * s, HIGH, z), Vector3(x1 * s, HIGH, z), Vector3(x1 * s, HIGH + TOOTH, z)]
				_kit.tri(t[0], t[1], t[2], steel.darkened(0.12))
				_kit.tri(t[0], t[2], t[1], steel.darkened(0.2))
			# vidro do dente e tesoura que o sustenta
			for j in int(b * 2 / 2.0):
				if luck[(i * 17 + j * 5) % luck.size()] < 0.6:
					_kit.box(Vector3(0.04, TOOTH - 0.25, 1.84), Vector3((x1 - 0.05) * s, HIGH + TOOTH * 0.5, (-b + 1.0 + j * 2.0) * s), GLASS.darkened(luck[(j * 3 + i) % luck.size()] * 0.4))
				_kit.box(Vector3(0.08, TOOTH, 0.08), Vector3((x1 - 0.05) * s, HIGH + TOOTH * 0.5, (-b + j * 2.0) * s), Color("4a4f50"))
			_kit.box(Vector3(0.22, 0.35, b * 2.0), Vector3(x1 * s if i < n - 1 else (x1 - 0.2) * s, HIGH - 0.1, 0), Color("565b5c"))
			_kit.box(Vector3(0.12, 0.12, b * 2.0), Vector3((x1 - 0.05) * s, HIGH + TOOTH - 0.05, 0), Color("565b5c"))
	_kit.box(Vector3(0.22, 0.35, b * 2.0), Vector3(0, HIGH - 0.1, 0), Color("565b5c"))
	for q in pillars():
		_box(Vector3(0.5, HIGH, 0.5), Vector3(q.x, HIGH * 0.5, q.y), Color("90908a"), "parede")
		_kit.box(Vector3(0.54, 0.5, 0.54), Vector3(q.x, 0.9, q.y), Color("b8922f"))
		for k in 2:                       # cada pilar serve de abrigo nas quatro faces
			world.obstacles.append({"c": to_world(q), "half": Vector2(0.25, 0.25), "n": Vector2(0, 1).rotated(k * PI * 0.5 - yaw), "low": false, "tier": 2})
	for z: float in [-1.0, 1.0]:           # trilhos da ponte rolante, no alto dos pilares
		_kit.box(Vector3(a * 2.0, 0.3, 0.2), Vector3(0, HIGH - 0.9, roundi(b * 0.45) * z), Color("b08a2c").darkened(0.2))
	var x := bay * 0.5
	_kit.box(Vector3(0.6, 0.5, roundi(b * 0.45) * 2.0), Vector3(x, HIGH - 0.6, 0), Color("b08a2c"))
	_kit.box(Vector3(0.05, 1.6, 0.05), Vector3(x, HIGH - 1.6, 1.0), Color("2c2e2f"))

## Faixas de segurança no piso, gastas.
func _marks() -> void:
	for s: float in [1.0, -1.0]:
		for x in range(-a + 2, a - 7, 2):
			if _rng.randf() < 0.65:
				_kit.box(Vector3(1.5, 0.012, 0.12), Vector3(x * s, 0.008, -2.2 * s), Color("b59a3a"))
