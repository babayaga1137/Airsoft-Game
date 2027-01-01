class_name Casa
extends Build
## Construção da cidade, de no máximo dois andares: casa térrea ou loja com terraço, sobrado, casa fechada e pátio murado.
## Frente = -Z local, paredes em linhas inteiras da malha, porta na frente e nos fundos: dá para atravessar.

const TONES: Array[Color] = [Color("d9c39a"), Color("cdb083"), Color("e4d6b8"), Color("c9a27a"), Color("dcc7a8"), Color("bfa57e"), Color("e8dfcb")]
const DOORS: Array[Color] = [Color("2f7f86"), Color("3f6f9c"), Color("7a4a2c"), Color("4f7a58"), Color("8c3b2e")]
const TIN := Color("8d8f8c")
const ROOF_H := 2.5              ## pé-direito do andar de cima, m

var type := "casa"               ## casa, loja, sobrado, fechada, patio
var hw := 4                      ## meia largura e meia profundidade, m
var hd := 4
var floors := 1
var df := 0                      ## porta da frente e dos fundos: 0 esquerda, 1 direita; a outra vaga é janela
var db := 0
var shut_l := false              ## lado encostado em outra construção: sem janela
var shut_r := false
var _tone := Color.WHITE
var _inner := Color.WHITE

func _init(w: World, t: String, at: Vector2, quarter: int, width: int, deep: int, seed_: int) -> void:
	super(w, "casa", at, quarter)
	type = t
	hw = width / 2
	hd = deep / 2
	_rng.seed = seed_
	df = _rng.randi() % 2
	db = _rng.randi() % 2
	floors = 2 if t == "sobrado" or t == "fechada" and _rng.randf() < 0.5 else 1
	_tone = TONES[_rng.randi() % TONES.size()]
	_inner = _tone.lerp(Color("cfc8b8"), 0.6).darkened(0.12)

## As duas vagas de porta ou janela em cada fachada.
func _slot(i: int) -> int:
	return -hw + 2 if i == 0 else hw - 3

func corners() -> Array:
	return _quoins(Vector2(hw, hd))

func open() -> bool:
	return type != "fechada"

func holds(p: Vector2, m: float) -> bool:
	var q := to_local(p)
	return absf(q.x) < hw + 0.1 + m and absf(q.y) < hd + 0.1 + m

## Portas, no mapa: o lugar logo do lado de fora de cada uma.
func doors() -> Array[Vector2]:
	var o: Array[Vector2] = []
	if open():
		o.append(to_world(Vector2(_slot(df), -hd - 0.9)))
		o.append(to_world(Vector2(_slot(db), hd + 0.9)))
	return o

func rect() -> Rect2:
	return Rect2(c - Vector2(hw, hd), Vector2(hw, hd) * 2.0)

func raise() -> void:
	_root = Node3D.new()
	_root.position = Vector3(c.x, y0, c.y)
	_root.rotation.y = yaw
	world.add_child(_root)
	_kit = Kit.new()
	match type:
		"fechada": _closed()
		"patio": _yard()
		_: _home()
	var mi := _kit.node(_root)
	mi.material_override = City.mat()
	mi.visibility_range_end = 95.0 if World.light else World.SIGHT[world.place]

## Quatro paredes. As aberturas vêm em coordenadas locais: [centro, largura, peitoril, topo].
func _shell(y: float, h: float, front: Array, back: Array, left: Array, right: Array) -> void:
	var at := func(l: Array, off: float) -> Array:
		var o := l.map(func(q: Array) -> Array: return [q[0] + off, q[1], q[2], q[3]])
		o.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		return o
	_wall(Vector2(-hw - 0.1, -hd), Vector2(hw + 0.1, -hd), y, h, at.call(front, hw + 0.1), -1.0, _tone, _inner)
	_wall(Vector2(-hw - 0.1, hd), Vector2(hw + 0.1, hd), y, h, at.call(back, hw + 0.1), 1.0, _tone, _inner)
	_wall(Vector2(-hw, -hd), Vector2(-hw, hd), y, h, at.call(left, hd), 1.0, _tone, _inner)
	_wall(Vector2(hw, -hd), Vector2(hw, hd), y, h, at.call(right, hd), -1.0, _tone, _inner)

func _home() -> void:
	var top := STOREY
	var shop := type == "loja"
	var a := _slot(df)
	var b := _slot(db)
	var wf := _slot(1 - df)
	var wb := _slot(1 - db)
	var paint := DOORS[_rng.randi() % DOORS.size()]
	var door := [a, 2.4 if shop else 1.4, 0.0, 2.2]
	_shell(0.0, top, [door, [wf, 1.4, SILL, 2.0]], [[b, 1.4, 0.0, 2.1], [wb, 1.4, SILL, 2.0]],
		[] if shut_l else [[-1.0, 1.4, SILL, 2.0]], [] if shut_r else [[1.5 - hd, 1.2, SILL, 2.0]])
	if hw >= 5:                      # divisória com passagem no meio
		_wall(Vector2(0, -hd), Vector2(0, hd), 0.0, top - 0.15, [[float(hd), 1.6, 0.0, 2.1]], 1.0, _inner, _inner)
	_stairs(Vector2(hw - 1, 2.6), Vector2(hw - 1, -1), 0.0, top, 1.0, _inner.darkened(0.1), "concreto", "parede")
	# laje com o vão da escada
	var slab := Color("b3a78f")
	_slab(-hw, hw - 1.6, -hd, hd, top, slab, "concreto", "parede")
	_slab(hw - 1.6, hw, -hd, -1.0, top, slab, "concreto", "parede")
	_slab(hw - 1.6, hw, 1.8, hd, top, slab, "concreto", "parede")
	_box(Vector3(0.1, 0.9, 2.8), Vector3(hw - 1.58, top + 0.45, 0.4), _inner, "parede")
	_box(Vector3(1.5, 0.9, 0.1), Vector3(hw - 0.85, top + 0.45, 1.84), _inner, "parede")
	# folhas da porta abertas para dentro, tapete e móveis
	if not shop:
		_kit.box(Vector3(0.05, 2.0, 0.66), Vector3(a - 0.72, 1.0, -hd + 0.45), paint)
		_kit.box(Vector3(0.05, 2.0, 0.66), Vector3(a + 0.72, 1.0, -hd + 0.45), paint)
	_rug()
	_box(Vector3(0.9, 0.9, 0.9), Vector3(-hw + 0.65, 0.45, hd - 0.65 if wb > b else 0.6), WOOD.darkened(0.2), "madeira", Basis(), true)
	# postos do térreo
	var fr := Vector2(0, -1)
	var bk := Vector2(0, 1)
	_post(Vector2(wf, -hd + 0.55), fr)
	_post(Vector2(wb, hd - 0.55), bk)
	if not shut_l:
		_post(Vector2(-hw + 0.55, -1), Vector2(-1, 0))
	# andar de cima ou terraço: a subida é a mesma
	var up := [Vector3(hw - 1, 0, 3), Vector3(hw - 1, top, -1.6)]
	var round_ := up + [Vector3(hw - 2.3, top, -1.6), Vector3(hw - 2.3, top, hd - 0.9)]
	for x: int in [_slot(0), _slot(1)]:
		_post(Vector2(x, -hd + 0.55), fr, top, up + [Vector3(x, top, -hd + 0.55)])
		_post(Vector2(x, hd - 0.55), bk, top, round_ + [Vector3(x, top, hd - 0.55)])
	if floors == 2:
		_shell(top, ROOF_H, [[_slot(0), 1.4, SILL, 1.95], [_slot(1), 1.4, SILL, 1.95]], [[_slot(0), 1.4, SILL, 1.95], [_slot(1), 1.4, SILL, 1.95]],
			[] if shut_l else [[-1.0, 1.4, SILL, 1.95]], [])
		if not shut_l:
			_post(Vector2(-hw + 0.55, -1), Vector2(-1, 0), top, up + [Vector3(hw - 2.3, top, -1.6), Vector3(-hw + 0.55, top, -1)])
		_box(Vector3(1.0, 0.8, 1.0), Vector3(-0.5, top + 0.4, 0.9), WOOD.darkened(0.1))
		_box(Vector3(hw * 2.0, 0.15, hd * 2.0), Vector3(0, top + ROOF_H + 0.07, 0), slab, "parede")
		_rim(top + ROOF_H + 0.15, 0.45)
		_roof_gear(top + ROOF_H + 0.15)
	else:
		_shell(top, SILL, [], [], [], [])
		_rim_cap(top + SILL)
		# telheiro sobre a escada
		for z: float in [-1.0, 3.0]:
			for x: float in [hw - 1.7, hw - 0.2]:
				_kit.box(Vector3(0.07, 2.2, 0.07), Vector3(x, top + 1.1, z), WOOD.darkened(0.3))
		_box(Vector3(2.0, 0.06, 4.6), Vector3(hw - 0.95, top + 2.23, 1.0), TIN, "metal")
		_box(Vector3(1.1, 1.1, 0.9), Vector3(-0.8, top + 0.55, 1.0), Color("a9a08c"), "parede")      # caixa de alvenaria no terraço
		_tank(Vector3(-0.8, top + 1.1, 1.0))
	_beams(top - 0.25)
	if shop:
		_awning(a, 2.35)
		_kit.box(Vector3(2.5, 0.28, 0.24), Vector3(a, 2.32, -hd), TIN)            # porta de enrolar recolhida
		_kit.box(Vector3(3.2, 0.5, 0.05), Vector3(a, top + 0.55, -hd - 0.13), paint)       # letreiro
		_kit.box(Vector3(2.6, 0.1, 0.02), Vector3(a, top + 0.6, -hd - 0.165), Color("ece4d0"))
		_kit.box(Vector3(1.8, 0.1, 0.02), Vector3(a - 0.2, top + 0.45, -hd - 0.165), Color("ece4d0"))
	elif _rng.randf() < 0.5:
		_awning(wf, 2.1)
	if _rng.randf() < 0.6:
		_ac(Vector3(clampf(_slot(1) + 1.2, -hw, hw - 0.6), 2.25, -hd - 0.3))

## Casa trancada: volume único, com porta e janelas fechadas.
func _closed() -> void:
	var h := STOREY * floors + 0.45
	var sh := BoxShape3D.new()
	sh.size = Vector3(hw * 2.0 + 0.2, h, hd * 2.0 + 0.2)
	_hull(sh, Transform3D(Basis(), Vector3(0, h * 0.5, 0)), "parede")
	_kit.box(sh.size, Vector3(0, h * 0.5, 0), _tone)
	_kit.box(sh.size * Vector3(1, 0, 1) + Vector3(-0.5, 0.02, -0.5), Vector3(0, h, 0), _tone.darkened(0.45))
	_block(Vector2.ZERO, Vector2(hw, hd))
	_rim_cap(h)
	var paint := DOORS[_rng.randi() % DOORS.size()]
	for s: float in [-1.0, 1.0]:
		var z := (hd + 0.1) * s
		var d := _slot(df if s < 0 else db)
		_kit.box(Vector3(hw * 2.0 + 0.24, 0.35, 0.04), Vector3(0, 0.17, z), _tone.darkened(0.35))
		_kit.box(Vector3(1.5, 2.25, 0.06), Vector3(d, 1.12, z), _tone.darkened(0.3))
		_kit.box(Vector3(1.24, 2.1, 0.1), Vector3(d, 1.05, z), paint)
		_kit.box(Vector3(0.03, 2.0, 0.12), Vector3(d, 1.05, z), paint.darkened(0.4))
		for f in floors:
			for i in 2:
				var x := _slot(i)
				if f == 0 and x == d:
					continue
				var y := f * STOREY + 1.5
				_kit.box(Vector3(1.3, 1.2, 0.06), Vector3(x, y, z), _tone.lightened(0.25))
				_kit.box(Vector3(1.1, 1.0, 0.09), Vector3(x, y, z), paint.darkened(0.15))
				for k in 4:
					_kit.box(Vector3(1.06, 0.03, 0.12), Vector3(x, y - 0.36 + k * 0.24, z), paint.darkened(0.4))
	_beams(h - 0.7)
	_roof_gear(h)
	if _rng.randf() < 0.7:
		_ac(Vector3(0.6, STOREY - 0.4, -hd - 0.35))

## Pátio murado com palmeira e poço.
func _yard() -> void:
	var a := _slot(df)
	var b := _slot(db)
	_shell(0.0, 2.2, [[a, 1.8, 0.0, 2.2]], [[b, 1.8, 0.0, 2.2]], [], [])
	_rim_cap(2.2, [a, b])
	City.palm(_kit, Vector3(-hw + 1.4, 0, 0.4), 4.6, _rng)
	_hull_box(Vector3(0.3, 4.6, 0.3), Vector3(-hw + 1.4, 2.3, 0.4), "madeira")
	_block(Vector2(-hw + 1.4, 0.4), Vector2(0.15, 0.15))
	# muretas no meio: abrigo baixo
	_box(Vector3(2.4, 1.05, 0.4), Vector3(0.5, 0.52, -0.2), _tone.darkened(0.15), "parede", Basis(), true)
	_post(Vector2(0.5, 0.55), Vector2(0, -1))
	_post(Vector2(0.5, -0.95), Vector2(0, 1))
	_box(Vector3(1.1, 0.8, 1.1), Vector3(hw - 1.0, 0.4, hd - 1.0), Color("a2937a"), "parede", Basis(), true)
	_kit.box(Vector3(0.8, 0.02, 0.8), Vector3(hw - 1.0, 0.81, hd - 1.0), Color("1f2a2c"))

# ---------- detalhes ----------
func _rug() -> void:
	_kit.box(Vector3(1.8, 0.02, 1.2), Vector3(-hw + 1.6, 0.03, 1.2), Color("8c2f2a"))
	_kit.box(Vector3(1.5, 0.022, 0.9), Vector3(-hw + 1.6, 0.03, 1.2), Color("c98a3a"))

func _hull_box(size: Vector3, pos: Vector3, k: String) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	_hull(sh, Transform3D(Basis(), pos), k)

## Platibanda do sobrado: só aparência e colisão, ninguém sobe ali.
func _rim(y: float, h: float) -> void:
	for s: float in [-1.0, 1.0]:
		_box(Vector3(hw * 2.0 + 0.2, h, 0.2), Vector3(0, y + h * 0.5, hd * s), _tone, "parede")
		_box(Vector3(0.2, h, hd * 2.0 - 0.2), Vector3(hw * s, y + h * 0.5, 0), _tone, "parede")
	_rim_cap(y + h)

func _rim_cap(y: float, gates := []) -> void:
	var col := _tone.lightened(0.2)
	for s: float in [-1.0, 1.0]:
		if gates.is_empty():
			_kit.box(Vector3(hw * 2.0 + 0.3, 0.07, 0.3), Vector3(0, y + 0.03, hd * s), col)
		else:
			var g: float = gates[0 if s < 0 else 1]
			for q in [[-hw - 0.15, g - 0.9], [g + 0.9, hw + 0.15]]:
				_kit.box(Vector3(q[1] - q[0], 0.07, 0.3), Vector3((q[0] + q[1]) * 0.5, y + 0.03, hd * s), col)
		_kit.box(Vector3(0.3, 0.07, hd * 2.0 - 0.3), Vector3(hw * s, y + 0.03, 0), col)

## Pontas de vigas de madeira na fachada.
func _beams(y: float) -> void:
	if _rng.randf() < 0.35 or World.light:      # o sorteio vem antes: o mapa tem de ser igual no celular
		return
	for i in hw * 2 - 1:
		for s: float in [-1.0, 1.0]:
			_kit.box(Vector3(0.12, 0.12, 0.3), Vector3(-hw + 1.0 + i, y, (hd + 0.2) * s), WOOD.darkened(0.35))

func _awning(x: float, w: float) -> void:
	var c0: Color = [Color("a63d2f"), Color("2f6f8c"), Color("c98a3a"), Color("4c7a4a")][_rng.randi() % 4]
	var n := 6
	for i in n:
		var l := x - w * 0.5 + i * w / n
		var r := l + w / n
		var p := [Vector3(l, 2.72, -hd - 0.1), Vector3(r, 2.72, -hd - 0.1), Vector3(r, 2.32, -hd - 1.3), Vector3(l, 2.32, -hd - 1.3)]
		var col := c0 if i % 2 == 0 else Color("e6dcc4")
		_kit.quad(p[0], p[1], p[2], p[3], col)
		_kit.quad(p[3], p[2], p[1], p[0], col.darkened(0.25))

func _ac(p: Vector3) -> void:
	_kit.box(Vector3(0.75, 0.5, 0.35), p, Color("d8d6cc"))
	_kit.box(Vector3(0.45, 0.38, 0.02), p + Vector3(-0.08, 0, -0.18), Color("6c6e6a"))

func _tank(p: Vector3) -> void:
	_kit.cyl(0.42, 0.42, p, p + Vector3.UP * 0.8, [Color("2b2d2e"), Color("d9d7ce"), Color("3d6d8c")][_rng.randi() % 3], 8 if World.light else 12)
	_hull_box(Vector3(0.7, 0.8, 0.7), p + Vector3.UP * 0.4, "metal")

func _roof_gear(y: float) -> void:
	if _rng.randf() < 0.7:
		_tank(Vector3(_rng.randf_range(-hw + 1.0, hw - 1.0), y, _rng.randf_range(-1.5, 1.5)))
	if _rng.randf() < 0.6 and not World.light:            # antena parabólica
		var p := Vector3(_rng.randf_range(-hw + 0.8, hw - 0.8), y, -hd + 0.8)
		_kit.box(Vector3(0.05, 0.7, 0.05), p + Vector3.UP * 0.35, TIN)
		_kit.cyl(0.05, 0.42, p + Vector3(0, 0.75, 0), p + Vector3(0.05, 0.9, -0.16), Color("d9d9d4"), 10)
