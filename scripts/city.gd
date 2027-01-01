class_name City
extends RefCounted
## Cenário "cidade": bairro do Oriente Médio, plano, de ruas estreitas e casas de até dois andares.
## Ruas nos dois sentidos formam quadras; a metade z < 0 é a outra girada 180 graus.
## Um cenário novo segue o mesmo contrato: plan() preenche half, bases, flags (World.set_flags) e builds do World; raise() desenha o resto.

const BLOCKS := {"pequeno": 9, "medio": 11, "grande": 13, "enorme": 15}      ## faixas de casas entre o centro e o spawn
const WIDTHS := [4, 4, 4, 3]         ## larguras de rua, m: na de 4 estaciona um carro; a de 3 é viela, só com objetos pequenos
const ROW := 10                  ## profundidade da quadra, m
const MID := 9                   ## meia largura da faixa do meio, m
const YARD := 14                 ## faixa do spawn, m
const ZONE := 26.0               ## área do spawn onde o adversário não pode ficar, m
const TALL_EVERY := [13.0, 20.0]  ## a cada tantos metros de rua, algo alto corta a linha de visão
const SITES := {"mercado": "Mercado", "praca": "Praça", "oficina": "Oficina"}
const GROUND := {"terra": Color("c8aa7c"), "concreto": Color("8f897d"), "brita": Color("a5977f")}
const PAVE := {"mercado": "terra", "praca": "concreto", "oficina": "brita"}
const RUST := Color("6b3f2a")
const SAND := Color("b9a678")
const CELL := 30.0
const BIN := 10.0                ## maior que o alcance de qualquer objeto em volta do próprio centro, m
const PAINT: Array[Color] = [Color("d8d5cc"), Color("7f8d94"), Color("a8483a"), Color("3f6078"), Color("c2a65a"), Color("5d6b55"), Color("36393b")]
const CLOTHS: Array[Color] = [Color("b5402f"), Color("2f6f8c"), Color("d29a3c"), Color("e2d8c0"), Color("5b7f4b"), Color("7c3f63")]
## Meio comprimento, meia largura, alto (tapa a visão de quem está em pé) e tipo de material.
const PROPS := {"sedan": [2.1, 0.88, false, "metal"], "picape": [2.5, 0.92, false, "metal"], "queimado": [2.1, 0.88, false, "metal"], "van": [2.4, 0.98, true, "metal"],
	"caminhao": [3.2, 1.15, true, "metal"], "conteiner": [3.0, 1.2, true, "metal"], "muro": [1.25, 0.14, true, "parede"], "mureta": [0.75, 0.14, true, "parede"], "jersey": [1.2, 0.3, false, "parede"],
	"sacos": [1.4, 0.32, false, "chao"], "tambores": [0.95, 0.32, false, "metal"], "caixotes": [0.95, 0.6, false, "madeira"], "banca": [1.3, 0.5, false, "madeira"],
	"entulho": [1.2, 0.8, false, "parede"], "pneus": [1.0, 0.36, false, "chao"], "fonte": [1.6, 1.6, false, "parede"], "poste": [0.09, 0.09, true, "madeira"], "palmeira": [0.15, 0.15, true, "madeira"],
	# só na fábrica (factory.gd)
	"muroquebrado": [1.25, 0.14, true, "parede"], "monte": [1.3, 0.9, false, "parede"], "maquina": [1.5, 0.7, true, "metal"], "esteira": [2.4, 0.5, false, "metal"], "prateleira": [1.6, 0.45, true, "madeira"],
	"paletes": [0.65, 0.6, false, "madeira"], "bobina": [0.75, 0.75, false, "madeira"], "empilhadeira": [1.3, 0.6, false, "metal"], "cacamba": [1.7, 0.85, false, "metal"], "tubos": [1.5, 1.0, true, "parede"],
	"escombro": [1.7, 0.85, true, "parede"], "vagao": [4.0, 1.3, true, "metal"], "silo": [2.2, 2.2, true, "metal"], "tanque": [3.0, 1.1, true, "metal"], "chamine": [1.7, 1.7, true, "parede"], "tora": [1.6, 0.56, false, "madeira"]}

## Objetos que protegem menos (Nav.TIERS): madeira, tambores, pneus e troncos.
const FRAIL := ["tambores", "caixotes", "banca", "pneus", "poste", "palmeira", "prateleira", "paletes", "bobina", "tora"]

static var _mat: StandardMaterial3D
var world: World
var lim := 80                    ## muro da cidade, m
var streets: Array = []          ## ruas ao longo de X: [z0, largura], só z > 0
var cross: Array = []            ## ruas ao longo de Z: [x0, largura], só x > 0 (há outra igual em -x)
var gaps: Array = []             ## passagens entre casas: [x0, x1, z0, profundidade]
var rects: Array[Rect2] = []     ## tudo o que é construído, para nada nascer dentro
var plazas: Array = []           ## [Rect2, tipo]
var _fill: Array = []            ## miolos entre casas: [Rect2, altura, cor]
var _doors: Array[Vector2] = []
var lane_low := ["caixotes", "banca", "tambores"]           ## o que se sorteia ao longo das ruas
var road_low := ["sedan", "sedan", "sedan", "picape", "queimado", "jersey", "jersey", "tambores", "caixotes", "pneus", "entulho", "banca"]
var lane_tall := ["mureta"]
var road_tall := ["muro", "muro", "van", "caminhao"]
var _props: Array = []           ## {kind, p, yaw, col, n}
var _bins := {}                  ## rects, portas e objetos por célula de BIN m
var _door_bins := {}
var _prop_bins := {}
var _solid := {}                 ## pontos da malha tomados por objetos
var _kits := {}
var _bodies := {}

func _init(w: World) -> void:
	world = w

## Reboco e areia: a cor vem do vértice; o ruído, igual em todo o mapa, tira o aspecto de plástico.
static func mat() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.95
		if not World.light:
			var n := FastNoiseLite.new()
			n.seed = 3
			n.frequency = 0.045
			n.fractal_octaves = 5
			n.fractal_gain = 0.65
			var a := n.get_seamless_image(256, 256)
			var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
			var g := RandomNumberGenerator.new()
			g.seed = 5
			for y in 256:
				for x in 256:
					var v := 0.89 + 0.11 * smoothstep(0.1, 0.9, a.get_pixel(x, y).r) - g.randf() * 0.055
					img.set_pixel(x, y, Color(v, v, v * 0.985))
			img.generate_mipmaps()
			_mat.albedo_texture = ImageTexture.create_from_image(img)
			_mat.uv1_triplanar = true
			_mat.uv1_world_triplanar = true
			_mat.uv1_scale = Vector3.ONE * 0.27
	return _mat

# ---------- traçado ----------
func plan(opt: Dictionary) -> void:
	var size: String = opt.get("map", "")
	var n: int = BLOCKS[size if BLOCKS.has(size) else ["pequeno", "medio", "grande"].pick_random()]
	var rows: Array[int] = []
	var z := MID
	for i in n + 1:
		var w: int = WIDTHS.pick_random()
		streets.append([z, w])
		z += w
		rows.append(z)
		z += ROW
	lim = rows[n] + YARD
	world.half = lim + 4.0
	world.relief = 0.0
	world.axis = Vector2(0, 1)
	world.spread = 12.0
	World.ZONE_R = ZONE
	# ruas transversais: duas ladeiam a praça do centro; entre elas, quadras de 20 a 26 m; largura par: beco de 2 m tapado; ímpar: beco de 3 m
	var cols := []
	var x := 10
	while true:
		var w: int = WIDTHS.pick_random()
		cross.append([x, w])
		x += w
		var rest := lim - x
		var last := rest < 34
		w = rest if last else [20, 21, 22, 23, 24, 25, 26].filter(func(k: int) -> bool: return rest - k >= 14).pick_random()
		cols.append([x, w])
		x += w
		if last:
			break
	var mids: Array = cols.slice(0, -1).map(func(q: Array) -> int: return q[0] + q[1] / 2)
	var bx: int = ([0] + mids.filter(func(q: int) -> bool: return q < lim * 0.5)).pick_random() * (1 if randf() < 0.5 else -1)
	var three: bool = opt.get("mode", "") == "dominio"
	if three:                        # base no meio da borda: o reflexo de cada ponto fica à mesma distância da outra base
		bx = 0
	var b := Vector2(bx, rows[n] + 6)
	world.bases = [b, -b]
	# pontos: um no centro e um para cada lado, na faixa do meio ou na primeira quadra
	mids.sort_custom(func(p: int, q: int) -> bool: return absf(p - lim * 0.55) < absf(q - lim * 0.55))
	var ax: int = mids[0] * (1 if randf() < 0.5 else -1)
	var mid := randf() < 0.5
	var a := Vector2(ax, 0 if mid else rows[0] + ROW / 2)
	var kinds := SITES.keys()
	kinds.shuffle()
	var spots := [a, Vector2.ZERO, -a]
	if three:
		var xs := [0]
		for q: int in mids:
			xs.append_array([q, -q])
		var zs := []
		for i in n:
			zs.append(rows[i] + ROW / 2)
		spots = _triangle(xs, zs, b, spots)
	var five := []
	if opt.get("mode", "") == "sequencia":      # quadras e a faixa do meio, dos dois lados
		for q: int in [0] + mids:
			for z0: int in [0] + range(n).map(func(i: int) -> int: return rows[i] + ROW / 2):
				if q != 0 or z0 != 0:
					five.append_array([Vector2(q, z0), Vector2(-q, z0)] if q != 0 else [Vector2(q, z0)])
		five = world.chain(five, 68.0)
	if five.is_empty():
		world.set_flags(spots, [SITES[kinds[0]], SITES[kinds[1]]], kinds)
	else:
		world.set_chain(five[0], five[1], kinds.map(func(k: String) -> String: return SITES[k]), kinds)
	for f in world.sites:
		f.pole = f.pos + Vector2(0, -2.4 if f.kind == "praca" else -1.3) * (-1.0 if f.get("flip", false) else 1.0)
		var deep := MID if f.pos.y == 0.0 else ROW / 2
		plazas.append([Rect2(f.pos - Vector2(10, deep), Vector2(20, deep * 2)), f.kind])
	# quadras
	var holes := func(z0: int) -> Array:           # trechos abertos da faixa cujo meio é z0
		return world.sites.filter(func(f: Dictionary) -> bool: return int(f.pos.y) == z0).map(func(f: Dictionary) -> Array: return [int(f.pos.x) - 10, int(f.pos.x) + 10])
	_row(1, MID - 1, holes.call(0))
	for i in n:
		_row(rows[i], ROW, holes.call(rows[i] + ROW / 2))
	_row(rows[n], ROW, [[bx - 13, bx + 13]])
	plazas.append([Rect2(bx - 13, rows[n], 26, YARD), "spawn"])
	plazas.append([Rect2(-bx - 13, -rows[n] - YARD, 26, YARD), "spawn"])
	for q in world.builds:
		if q is Casa:
			_doors.append_array(q.doors())
		else:
			for p in [Vector2(-3, -5.9), Vector2(3, 5.9)]:
				_doors.append(q.to_world(p))
	for g in gaps:                       # boca de beco também fica livre, como porta
		for e: float in [g[2] - 0.6, g[2] + g[3] + 0.6]:
			var c := Vector2((g[0] + g[1]) * 0.5, e)
			_doors.append_array([c, -c])
	_sites()
	_spawn(b)
	_streets()

## Domínio: A numa quadra do lado do Azul, C no reflexo dela e B na faixa do meio, nunca os três em linha.
func _triangle(xs: Array, zs: Array, base: Vector2, old: Array) -> Array:
	var by := {}                     # lugar de B -> opções para A
	for t: int in xs:
		if absf(t) > lim * 0.4:
			continue
		var m := Vector2(t, 0)
		for x: int in xs:
			for z: int in zs:
				var p := Vector2(x, z)
				if x != t and p.distance_to(base) >= ZONE + Match.FLAG_R + 3.0 and p.distance_to(m) >= 64.0 and p.distance_to(base) < p.distance_to(-base) * 0.8 and p.distance_to(base) < m.distance_to(base) - 3.0:
					by[m] = by.get(m, []) + [p]
	if by.is_empty():
		return old
	var b: Vector2 = by.keys().pick_random()
	var a: Vector2 = by[b].pick_random()
	return [a, b, Vector2(a.x, -a.y)]

## Preenche uma faixa de casas, menos os trechos abertos.
func _row(z0: int, deep: int, holes: Array) -> void:
	holes = holes.duplicate()
	for q in cross:
		holes.append_array([[q[0], q[0] + q[1]], [-q[0] - q[1], -q[0]]])
	holes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var x := -lim
	for h: Array in holes + [[lim, lim]]:
		if h[0] > x:
			_houses(x, h[0], z0, deep)
		x = maxi(x, h[1])

func _houses(x0: int, x1: int, z0: int, deep: int) -> void:
	var x := x0
	var run := 0
	var last: Array = []             # as duas cópias da última casa
	if x1 - x0 >= 20 and x1 - x0 <= 26:          # quadra inteira: as casas vão de esquina a esquina
		var sets := []
		for a: int in [8, 10, 12]:
			for b: int in [8, 10, 12]:
				if x1 - x0 - a - b in [2, 3]:
					sets.append([a, x1 - x0 - a - b, b])
		var q: Array = sets.pick_random()
		last = _house(x, q[0], z0, deep, false)
		if q[1] == 2:
			_wedge(x + q[0], 2, z0, deep, last)
		else:
			_gap(x + q[0], q[1], z0, deep)
		_house(x + q[0] + q[1], q[2], z0, deep, q[1] == 2)
		return
	while x1 - x >= 8:
		var w: int = [8, 10, 10, 12].filter(func(k: int) -> bool: return k <= x1 - x).pick_random()
		var joined := run > 0
		last = _house(x, w, z0, deep, joined or x == -lim)
		x += w
		run += 1
		if x1 - x >= 9 and run < 2 and randf() < 0.5:
			_wedge(x, 1, z0, deep, last)
			x += 1
			continue
		run = 0
		if x1 - x > 0:
			var g := mini([3, 3, 3, 4].pick_random(), x1 - x)
			if g < 3:
				_wedge(x, g, z0, deep, last)
				x += g
			else:
				x += _gap(x, g, z0, deep)
		elif x == lim:
			_side(last)
	if x1 - x > 0 and run == 0:
		gaps.append([x, x1, z0, deep])

func _gap(x: int, w: int, z0: int, deep: int) -> int:
	gaps.append([x, x + w, z0, deep])
	return w

func _house(x: int, w: int, z0: int, deep: int, shut: bool) -> Array:
	var r := randf()
	var type := "casa" if r < 0.27 else ("sobrado" if r < 0.52 else ("loja" if r < 0.68 else ("fechada" if r < 0.90 else "patio")))
	var d := deep
	var z := z0
	if deep == ROW and w == 12 and randf() < 0.25:
		type = "ruina"
	elif deep == ROW and randf() < 0.25:         # recuo de 2 m: a fachada da rua fica irregular
		d = 8
		z += 2 * (randi() % 2)
	var at := Vector2(x + w / 2, z + d / 2)
	var turn := 2 * (randi() % 2)
	var s := randi()
	var o := []
	for m: int in [1, -1]:
		var b: Build
		if type == "ruina":
			b = Build.new(world, "ruina", at * m, posmod(turn + 1 - m, 4))
		else:
			b = Casa.new(world, type, at * m, posmod(turn + 1 - m, 4), w, d, s)
			b.shut_l = shut and turn == 0
			b.shut_r = shut and turn == 2
		world.register(b)
		rects.append(Rect2(at * m - Vector2(w, d) * 0.5, Vector2(w, d)))
		o.append(b)
	return o

## A casa ganhou vizinha à direita (na metade z > 0).
func _side(pair: Array) -> void:
	for b in pair:
		if b is Casa:
			if pair[0].yaw < 0.1:
				b.shut_r = true
			else:
				b.shut_l = true

func _wedge(x: int, w: int, z0: int, deep: int, last: Array) -> void:
	_side(last)
	var r := Rect2(x, z0 + 2.5, w, deep - 5) if deep == ROW and w == 1 else Rect2(x, z0 + 0.25, w, deep - 0.5)     # vão de 2 m: raso, para um carro na frente não fechar um buraco
	var h := randf_range(2.3, 3.2)
	var col: Color = Casa.TONES.pick_random().darkened(0.12)
	for m in 2:
		_fill.append([r, h, col])
		rects.append(r)
		r = Rect2(-r.end, r.size)

# ---------- objetos ----------
func _sites() -> void:
	for f in world.prime():
		var deep: bool = f.pos.y == 0.0
		var h := []
		match f.kind:
			"mercado":
				h = [["banca", Vector2(0, 0), 0.0], ["banca", Vector2(3.6, -2.6), 0.0], ["banca", Vector2(-3.6, -2.6), 0.0], ["caixotes", Vector2(7.4, -0.6), PI / 2], ["poste", Vector2(1.9, -4.3), 0.0]]
				if deep:
					h.append_array([["banca", Vector2(2.0, -6.2), 0.0], ["picape", Vector2(-5.5, -6.6), 0.0]])
			"praca":
				h = [["fonte", Vector2(0, 0), 0.0], ["palmeira", Vector2(5.5, -3.8), 0.0], ["palmeira", Vector2(-5.5, -3.8), 0.0], ["sacos", Vector2(5.4, 0.4), PI / 2]]
				if deep:
					h.append_array([["jersey", Vector2(0.5, -5.2), 0.0], ["sedan", Vector2(6.0, -6.6), 0.15]])
				else:
					h.append(["jersey", Vector2(1.5, -4.3), 0.0])
			_:
				h = [["tambores", Vector2(0, 0), 0.0], ["sedan", Vector2(3.6, -2.6), 0.35], ["conteiner", Vector2(-5.6, -3.2), 0.0], ["pneus", Vector2(6.8, 1.2), PI / 2]]
				if deep:
					h.append_array([["queimado", Vector2(1.5, -6.6), 0.1], ["jersey", Vector2(-7.5, 0.0), PI / 2]])
		for q in h:
			_put(q[0], f.pos + q[1], q[2])
			if f.pos != Vector2.ZERO and q[1] != Vector2.ZERO:
				_put(q[0], f.pos - q[1], q[2] + PI)

## Pátio do spawn: barreiras altas viradas para a rua, com três saídas.
func _spawn(b: Vector2) -> void:
	for x: float in [-9.5, 0.0, 9.5]:
		_put("conteiner" if x == 0.0 else "muro", b + Vector2(x, -4.6), 0.0)
		if x != 0.0:
			_put("muro", b + Vector2(x + 2.4, -4.6), 0.0)
	_put("van", b + Vector2(-10.6, 3.0), PI / 2)
	_put("picape", b + Vector2(10.6, 3.0), PI / 2)
	_put("palmeira", b + Vector2(6.0, 6.6), 0.0)

func _streets() -> void:
	_bins = bins(rects)
	for d in _doors:
		_door_bins.get_or_add(Vector2i((d / BIN).floor()), []).append(d)
	for q: Array in streets:
		_line(q, cross, false)
	for q: Array in cross:
		_line(q, streets, true)
	for g: Array in gaps:
		var w: int = g[1] - g[0]
		if w < 4 or w > 7 or randf() < 0.3:
			continue
		var kind: String = "sedan" if w >= 5 and randf() < 0.35 else ["tambores", "pneus", "tambores"].pick_random()
		var hx: float = PROPS[kind][1]
		var x: float = g[0] + 0.3 + hx if randf() < 0.5 else g[1] - 0.3 - hx
		var p := Vector2(x, g[2] + randf_range(3.0, g[3] - 3.0))
		if _clear(kind, p, PI / 2):
			_put(kind, p, PI / 2)

## Objetos ao longo de uma rua. down: a rua corre ao longo de Z.
func _line(s: Array, others: Array, down: bool) -> void:
	var x := -lim + randf_range(1.0, 5.0)
	var lane: bool = s[1] < 4
	var next_tall := x + randf_range(4.0, 14.0)
	var side := 1.0 if randf() < 0.5 else -1.0
	var tall_side := side
	while x < lim - 2.0:
		var tall := x > next_tall
		if tall:                         # altos em lados alternados: a rua vira um zigue-zague
			side = tall_side
		var kind: String = (lane_tall if lane else road_tall).pick_random() if tall else (lane_low if lane else road_low).pick_random()
		var i: Array = PROPS[kind]
		var turn := (kind.begins_with("mur") or kind in ["jersey", "pneus"] or kind == "tambores" and not lane)       # atravessado: tapa quem vem pela rua
		var hx: float = i[1] if turn else i[0]
		var hz: float = i[0] if turn else i[1]
		var edge: float = 0.05 if kind.begins_with("mur") else 0.12
		var z: float = s[0] + edge + hz if side < 0.0 else s[0] + s[1] - edge - hz
		var yaw := (PI / 2 if turn else 0.0) + (0.0 if kind.begins_with("mur") else randf_range(-0.07, 0.07))
		if randf() < 0.5 and not turn:
			yaw += PI
		var u := x + hx
		if kind.begins_with("mur"):      # mais fino que a malha: tem de ficar sobre uma linha dela, senão os bots o atravessam
			u = roundf(u)
		var p := Vector2(z, u) if down else Vector2(u, z)
		if down:
			yaw += PI / 2
		# cruzamento livre
		var open := not others.any(func(o: Array) -> bool: return absf(u) > o[0] - hx - 0.4 and absf(u) < o[0] + o[1] + hx + 0.4)
		if open and _fits(kind, p, yaw, s[0] + 1, s[0] + s[1] - 1, down):
			_put(kind, p, yaw)
			if tall:
				tall_side = -side
				next_tall = x + randf_range(TALL_EVERY[0], TALL_EVERY[1])
			x += hx * 2.0 + randf_range(2.5, 6.5)
			side = -side if randf() < 0.75 else side
		else:
			x += 1.3
			side = -side

## Longe de portas, casas e outros objetos?
func _clear(kind: String, p: Vector2, yaw: float) -> bool:
	var o := _shape(kind, p, yaw)
	for r: Rect2 in _bins.get(Vector2i((p / BIN).floor()), []):
		if r.grow(-0.05).intersects(Rect2(p - Vector2.ONE * 0.2, Vector2.ONE * 0.4)):
			return false
	var c := Vector2i((p / BIN).floor())
	for i in range(-1, 2):
		for j in range(-1, 2):
			for d: Vector2 in _door_bins.get(c + Vector2i(i, j), []):
				if Nav._inside(o, d, 0.9):
					return false
			for q: Dictionary in _prop_bins.get(c + Vector2i(i, j), []):
				if q.p.distance_to(p) < PROPS[kind][0] + PROPS[q.kind][0] + 1.2:
					return false
	return true

## Retângulos por célula de BIN m, com folga, para não percorrer o mapa inteiro a cada consulta.
static func bins(list: Array) -> Dictionary:
	var o := {}
	for r: Rect2 in list:
		var g := r.grow(0.5)
		for i in range(floori(g.position.x / BIN), floori(g.end.x / BIN) + 1):
			for j in range(floori(g.position.y / BIN), floori(g.end.y / BIN) + 1):
				o.get_or_add(Vector2i(i, j), []).append(r)
	return o

static func in_bins(b: Dictionary, p: Vector2, more := 0.0) -> bool:
	for r: Rect2 in b.get(Vector2i((p / BIN).floor()), []):
		if r.grow(more).has_point(p):
			return true
	return false

## Cabe na rua deixando passagem de pelo menos um ponto da malha (1,3 m ou mais) em toda a sua extensão?
func _fits(kind: String, p: Vector2, yaw: float, za: int, zb: int, down: bool) -> bool:
	if not _clear(kind, p, yaw):
		return false
	var o := _shape(kind, p, yaw)
	var r: float = o.half.length() + 0.4
	var along := p.y if down else p.x
	for x in range(floori(along - r), ceili(along + r) + 1):
		var run := 0
		var best := 0
		for z in range(za, zb + 1):
			var c := Vector2i(z, x) if down else Vector2i(x, z)
			run = 0 if _solid.has(c) or Nav._inside(o, Vector2(c), 0.3) else run + 1
			best = maxi(best, run)
		if best < 1:
			return false
	return true

func _shape(kind: String, p: Vector2, yaw: float) -> Dictionary:
	return {"c": p, "half": Vector2(PROPS[kind][0], PROPS[kind][1]), "n": Vector2(sin(yaw), cos(yaw))}

## Reserva o lugar do objeto e da cópia girada do outro lado do mapa.
func _put(kind: String, p: Vector2, yaw: float) -> void:
	var col: Color = PAINT.pick_random()
	var n := randi()
	for s: float in ([1.0, -1.0] if p != Vector2.ZERO else [1.0]):
		var q := {"kind": kind, "p": p * s, "yaw": yaw + (0.0 if s > 0.0 else PI), "col": col, "n": n}
		_props.append(q)
		_prop_bins.get_or_add(Vector2i((q.p / BIN).floor()), []).append(q)
		var o := _shape(kind, q.p, q.yaw)
		var r: float = o.half.length() + 0.4
		for i in range(floori(q.p.x - r), ceili(q.p.x + r) + 1):
			for j in range(floori(q.p.y - r), ceili(q.p.y + r) + 1):
				if Nav._inside(o, Vector2(i, j), 0.3):
					_solid[Vector2i(i, j)] = true

# ---------- desenho ----------
func kind_at(p: Vector2) -> String:
	for q in plazas:
		if q[0].has_point(p):
			return PAVE.get(q[1], "terra")
	for s in streets:
		if absf(p.y) >= s[0] and absf(p.y) < s[0] + s[1]:
			return "concreto"
	for s in cross:
		if absf(p.x) >= s[0] and absf(p.x) < s[0] + s[1]:
			return "concreto"
	return "terra"

func _kit(p: Vector2) -> Kit:
	var k := Vector2i((p / CELL).floor())
	if not _kits.has(k):
		_kits[k] = Kit.new()
	return _kits[k]

func _hull(shape: Shape3D, at: Transform3D, kind: String, thick: bool) -> void:
	var k := [Vector2i(floori(at.origin.x / CELL), floori(at.origin.z / CELL)), kind, thick]
	if not _bodies.has(k):
		var b := StaticBody3D.new()
		b.set_meta("kind", kind)
		if thick:
			b.set_meta("tapa", true)
		world.add_child(b)
		_bodies[k] = b
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = at
	_bodies[k].add_child(cs)

func _solid_box(size: Vector3, at: Transform3D, kind: String, thick := false) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	_hull(sh, at, kind, thick)

func raise() -> void:
	_ground()
	for b: Build in world.builds:
		b.raise()
	# junto ao muro os bots não ficam (Squad.legal)
	world.posts = world.posts.filter(func(q: Dictionary) -> bool: return maxf(absf(q.c.x), absf(q.c.y)) < lim - 3.0)
	for f in _fill:
		var r: Rect2 = f[0]
		var m := r.get_center()
		var at := Vector3(m.x, f[1] * 0.5, m.y)
		_kit(m).box(Vector3(r.size.x, f[1], r.size.y), at, f[2])
		_solid_box(Vector3(r.size.x, f[1], r.size.y), Transform3D(Basis(), at), "parede", true)
		world.obstacles.append({"c": m, "half": r.size * 0.5, "n": Vector2(0, 1), "low": false, "wall": true})
	for q in _props:
		_draw(q)
	_covers()
	_border()
	_above()
	for k: Vector2i in _kits:
		var mi: MeshInstance3D = _kits[k].node(world)
		mi.material_override = mat()
		mi.visibility_range_end = 95.0 if World.light else World.SIGHT[world.place]

func _ground() -> void:
	var k := Kit.new()
	var l := lim + 4.0
	var put := func(x0: float, x1: float, z0: float, z1: float, kind: String) -> void:
		var nx := maxi(1, roundi((x1 - x0) / 8.0))
		for i in nx:
			var a := lerpf(x0, x1, float(i) / nx)
			var b := lerpf(x0, x1, float(i + 1) / nx)
			var col: Color = GROUND[kind].darkened(randf() * 0.06)
			k.quad(Vector3(a, 0, z0), Vector3(b, 0, z0), Vector3(b, 0, z1), Vector3(a, 0, z1), col)
	# em faixas: nada fica sobreposto, para não piscar de longe
	var cuts := [-l, -MID, MID, l]
	for s in streets:
		cuts.append_array([s[0], s[0] + s[1], -s[0], -s[0] - s[1]])
	for q in plazas:
		cuts.append_array([q[0].position.y, q[0].end.y])
	cuts = cuts.map(func(v: Variant) -> float: return float(v))
	cuts.sort()
	for i in cuts.size() - 1:
		var za: float = cuts[i]
		var zb: float = cuts[i + 1]
		if zb - za < 0.01:
			continue
		var m := (za + zb) * 0.5
		var xs := [-l, l]
		for q in cross:
			xs.append_array([q[0], q[0] + q[1], -q[0], -q[0] - q[1]])
		for q in plazas:
			if m > q[0].position.y and m < q[0].end.y:
				xs.append_array([q[0].position.x, q[0].end.x])
		xs = xs.map(func(v: Variant) -> float: return float(v))
		xs.sort()
		for j in xs.size() - 1:
			if xs[j + 1] - xs[j] > 0.01:
				put.call(xs[j], xs[j + 1], za, zb, kind_at(Vector2((xs[j] + xs[j + 1]) * 0.5, m)))
	# deserto em volta
	var out := l + 200.0
	for q: Array in [[-out, out, -out, -l], [-out, out, l, out], [-out, -l, -l, l], [l, out, -l, l]]:
		put.call(q[0], q[1], q[2], q[3], "terra")
	var mi := k.node(world, "", false)
	mi.material_override = mat()
	_solid_box(Vector3(l * 2.0, 2.0, l * 2.0), Transform3D(Basis(), Vector3(0, -1, 0)), "chao")

## Muro da cidade e, atrás dele, casas só de cenário.
func _border() -> void:
	var g := RandomNumberGenerator.new()
	g.seed = world.map_seed
	var w := lim + 0.4
	for s: float in [-1.0, 1.0]:
		for ax in 2:
			var spin := Basis() if ax == 0 else Basis(Vector3.UP, PI / 2)
			var n := ceili(w * 2.0 / 10.0)
			for i in n:
				var u := -w + (i + 0.5) * w * 2.0 / n
				var p := spin * Vector3(u, 1.6, w * s)
				var k := _kit(Vector2(p.x, p.z))
				k.box(Vector3(w * 2.0 / n, 3.2, 0.6), p, Color("c4a97d").darkened(g.randf() * 0.1), spin)
				k.box(Vector3(w * 2.0 / n, 0.12, 0.8), p + Vector3.UP * 1.62, Color("d8c29a"), spin)
				if g.randf() < 0.85:
					var h := g.randf_range(3.2, 6.2)
					var q := spin * Vector3(u + g.randf_range(-1, 1), h * 0.5, (w + g.randf_range(5.0, 8.0)) * s)
					k.box(Vector3(g.randf_range(7, 9.5), h, 7), q, Casa.TONES[g.randi() % Casa.TONES.size()].darkened(0.08), spin)
					for e: float in [-2.2, 1.8]:
						if h > 4.6:
							k.box(Vector3(1.0, 1.1, 7.1), q + spin * Vector3(e, h * 0.5 - 1.3, 0), Color("4a4038"), spin)
			var wall := spin * Vector3(0, 30, w * s)
			_solid_box(Vector3(w * 2.0 + 1.0, 60, 0.6), Transform3D(spin, wall), "parede", true)

## Panos e fios atravessando a rua, acima da cabeça: sombra e cor, sem colisão. E a linha do spawn no chão.
func _above() -> void:
	var g := RandomNumberGenerator.new()
	g.seed = world.map_seed + 9
	var by := bins(rects)
	var built := func(p: Vector2) -> bool: return in_bins(by, p, 0.1)
	for s: Array in streets:
		for m: float in [1.0, -1.0]:
			var x := -lim + 4.0
			while x < lim - 4.0:
				var za: float = s[0] * m
				var zb: float = (s[0] + s[1]) * m
				if built.call(Vector2(x, za - 0.05 * m)) and built.call(Vector2(x, zb + 0.05 * m)) and built.call(Vector2(x + 2.6, za - 0.05 * m)) and built.call(Vector2(x + 2.6, zb + 0.05 * m)):
					var k := _kit(Vector2(x, za))
					if g.randf() < 0.45:
						var col := CLOTHS[g.randi() % CLOTHS.size()]
						var last := 0.0
						for i in 5:
							var t := (i + 1) / 5.0
							var a := Vector3(x, 2.95 - 0.5 * sin(PI * last), lerpf(za, zb, last))
							var b := Vector3(x, 2.95 - 0.5 * sin(PI * t), lerpf(za, zb, t))
							var e := Vector3(2.4, 0.0, 0)
							k.quad(a, a + e, b + e, b, col)
							k.quad(b, b + e, a + e, a, col.darkened(0.2))
							last = t
					elif not World.light:
						for i in 2:
							k.box(Vector3(0.02, 0.02, absf(zb - za)), Vector3(x + i * 0.4, 2.9 + i * 0.25, (za + zb) * 0.5), Color("2a2a2a"))
				x += g.randf_range(5.0, 9.0)
	for t in 2:
		var n := 80
		for i in n:
			var a: Vector2 = world.bases[t] + Vector2.from_angle(i * TAU / n) * ZONE
			var b: Vector2 = world.bases[t] + Vector2.from_angle((i + 1) * TAU / n) * ZONE
			var m := (a + b) * 0.5
			if absf(m.x) > lim or absf(m.y) > lim or built.call(a) or built.call(b):
				continue
			_kit(m).box(Vector3(a.distance_to(b), 0.04, 0.16), Vector3(m.x, 0.02, m.y), Color("e0241c") if i % 2 else Color("f2f2ee"), Basis(Vector3.UP, -(b - a).angle()))

## Abrigos: de cada lado do objeto só vale se houver espaço para alguém ficar.
func _covers() -> void:
	var list := world.obstacles.filter(func(o: Dictionary) -> bool: return o.has("half") and not o.has("wall"))
	var by := {}                         # objetos e paredes por célula: só interessa o que está perto
	var put := func(r: Rect2, what: Variant) -> void:
		for i in range(floori(r.position.x / 8.0), floori(r.end.x / 8.0) + 1):
			for j in range(floori(r.position.y / 8.0), floori(r.end.y / 8.0) + 1):
				by.get_or_add(Vector2i(i, j), []).append(what)
	for o in list:
		put.call(Rect2(o.c, Vector2.ZERO).grow(o.half.length() + 0.2), o)
	for r in rects:
		put.call(r.grow(0.3), r.grow(0.3))
	for o in list:
		var bad: Array[Vector2] = []
		for s: float in [1.0, -1.0]:
			var h: Vector2 = o.c + o.n * s * (o.half.y + 0.42)
			var no := absf(h.x) > lim - 0.3 or absf(h.y) > lim - 0.3
			for q: Variant in by.get(Vector2i((h / 8.0).floor()), []):
				no = no or (q.has_point(h) if q is Rect2 else q.c != o.c and Nav._inside(q, h, 0.2))
			if no:
				bad.append(o.n * s)
		o.bad = bad

func _draw(q: Dictionary) -> void:
	var p: Vector2 = q.p
	var i: Array = PROPS[q.kind]
	var k := _kit(p)
	var bs := Basis(Vector3.UP, q.yaw)
	var o := Vector3(p.x, 0, p.y)
	var g := RandomNumberGenerator.new()
	g.seed = q.n
	var col: Color = q.col
	var box := func(size: Vector3, at: Vector3, c: Color, tilt := Basis()) -> void: k.box(size, o + bs * at, c, bs * tilt)
	var hull := func(size: Vector3, at: Vector3) -> void: _solid_box(size, Transform3D(bs, o + bs * at), i[3], i[2] and q.kind != "poste" and q.kind != "palmeira")
	var n := Vector2(sin(q.yaw), cos(q.yaw))
	if q.kind == "poste" or q.kind == "palmeira":
		world.obstacles.append({"c": p, "r": i[0], "tier": 3})
	else:
		var tier := 3 if q.kind in FRAIL else 2
		world.obstacles.append({"c": p, "half": Vector2(i[0], i[1]), "n": n, "low": not i[2], "tier": tier})
		if i[1] > 0.45:                      # carro ou caixa: também se abriga atrás da ponta
			world.obstacles.append({"c": p, "half": Vector2(i[1], i[0]), "n": n.orthogonal(), "low": not i[2], "tier": tier})
	var glass := Color("26323a")
	var wheel := func(x: float, z: float, r := 0.32) -> void:
		k.cyl(r, r, o + bs * Vector3(x, r, z - 0.1), o + bs * Vector3(x, r, z + 0.1), Color("1d1e1f"), 8 if World.light else 12)
		if not World.light:
			k.cyl(r * 0.55, r * 0.55, o + bs * Vector3(x, r, z - 0.115), o + bs * Vector3(x, r, z + 0.115), Color("9a9c9c"), 8)
	match q.kind:
		"sedan", "queimado":
			var burnt: bool = q.kind == "queimado"
			var y := -0.12 if burnt else 0.0
			if burnt:
				col = RUST.darkened(g.randf() * 0.3)
				glass = Color("15110f")
			box.call(Vector3(4.2, 0.5, 1.74), Vector3(0, 0.52 + y, 0), col)
			box.call(Vector3(1.1, 0.08, 1.6), Vector3(1.5, 0.80 + y, 0), col.lightened(0.05))
			box.call(Vector3(0.8, 0.08, 1.6), Vector3(-1.65, 0.80 + y, 0), col.lightened(0.05))
			box.call(Vector3(2.0, 0.46, 1.5), Vector3(-0.2, 1.0 + y, 0), glass)
			box.call(Vector3(1.6, 0.06, 1.46), Vector3(-0.25, 1.26 + y, 0), col)
			for x: float in [-1.18, -0.25, 0.78]:
				for z: float in [-0.755, 0.755]:
					box.call(Vector3(0.09, 0.46, 0.03), Vector3(x, 1.0 + y, z), col)
			if not burnt:
				for z: float in [-0.62, 0.62]:
					box.call(Vector3(0.04, 0.14, 0.34), Vector3(2.1, 0.6, z), Color("f0ecd8"))
					box.call(Vector3(0.04, 0.12, 0.34), Vector3(-2.1, 0.6, z), Color("9c1f1a"))
				box.call(Vector3(0.1, 0.12, 1.76), Vector3(2.1, 0.36, 0), Color("3a3c3d"))
				box.call(Vector3(0.1, 0.12, 1.76), Vector3(-2.1, 0.36, 0), Color("3a3c3d"))
				for x: float in [-1.3, 1.3]:
					for z: float in [-0.8, 0.8]:
						wheel.call(x, z)
			hull.call(Vector3(4.2, 0.62, 1.74), Vector3(0, 0.53 + y, 0))
			hull.call(Vector3(2.0, 0.5, 1.5), Vector3(-0.2, 1.04 + y, 0))
		"picape":
			box.call(Vector3(5.0, 0.36, 1.8), Vector3(0, 0.55, 0), col)
			box.call(Vector3(1.3, 0.3, 1.74), Vector3(1.8, 0.86, 0), col)
			box.call(Vector3(1.5, 0.5, 1.6), Vector3(0.45, 1.15, 0), glass)
			box.call(Vector3(1.3, 0.07, 1.6), Vector3(0.4, 1.42, 0), col)
			box.call(Vector3(1.6, 0.3, 1.78), Vector3(0.45, 0.86, 0), col)
			for z: float in [-0.86, 0.86]:
				box.call(Vector3(2.1, 0.42, 0.08), Vector3(-1.42, 0.92, z), col)
				box.call(Vector3(0.04, 0.16, 0.3), Vector3(2.5, 0.72, z * 0.75), Color("f0ecd8"))
				for x: float in [-1.55, 1.6]:
					wheel.call(x, z * 0.96, 0.36)
			box.call(Vector3(0.08, 0.42, 1.76), Vector3(-2.44, 0.92, 0), col)
			box.call(Vector3(0.8, 0.4, 0.7), Vector3(-1.5, 0.93, g.randf_range(-0.4, 0.4)), Color("8a6a45"))
			hull.call(Vector3(5.0, 0.8, 1.8), Vector3(0, 0.64, 0))
			hull.call(Vector3(1.5, 0.45, 1.6), Vector3(0.45, 1.24, 0))
		"van":
			box.call(Vector3(4.0, 1.75, 1.9), Vector3(-0.4, 1.3, 0), col)
			box.call(Vector3(0.9, 0.75, 1.86), Vector3(1.95, 0.8, 0), col)
			box.call(Vector3(0.5, 0.7, 1.7), Vector3(1.6, 1.55, 0), glass)
			for z: float in [-0.96, 0.96]:
				box.call(Vector3(0.9, 0.55, 0.02), Vector3(0.95, 1.6, z), glass)
				box.call(Vector3(2.4, 0.1, 0.02), Vector3(-1.0, 1.1, z), col.darkened(0.3))
				for x: float in [-1.5, 1.45]:
					wheel.call(x, z * 0.92, 0.34)
			hull.call(Vector3(4.0, 1.9, 1.9), Vector3(-0.4, 1.22, 0))
			hull.call(Vector3(0.9, 0.9, 1.86), Vector3(1.95, 0.72, 0))
		"caminhao":
			box.call(Vector3(6.2, 0.25, 1.5), Vector3(0, 0.75, 0), Color("2e3031"))
			box.call(Vector3(1.5, 1.7, 2.2), Vector3(2.4, 1.55, 0), col)
			box.call(Vector3(0.05, 0.65, 1.9), Vector3(3.16, 1.95, 0), glass)
			box.call(Vector3(4.5, 0.75, 2.3), Vector3(-0.95, 1.2, 0), WOOD_BED)
			box.call(Vector3(4.4, 1.15, 2.2), Vector3(-0.95, 2.1, 0), Color("7d7a5a"))
			for x: float in [-2.5, -0.95, 0.6]:
				box.call(Vector3(0.07, 1.2, 2.26), Vector3(x, 2.12, 0), Color("66634a"))
			for z: float in [-0.95, 0.95]:
				for x: float in [-2.3, -1.4, 2.3]:
					wheel.call(x, z, 0.45)
			hull.call(Vector3(6.3, 2.2, 2.25), Vector3(0, 1.6, 0))
		"conteiner":
			var c: Color = [Color("8c4a33"), Color("3f6078"), Color("6d7a4a")][g.randi() % 3]
			box.call(Vector3(6.0, 2.5, 2.4), Vector3(0, 1.27, 0), c)
			for x in 11:
				box.call(Vector3(0.22, 2.2, 2.46), Vector3(-2.75 + x * 0.55, 1.27, 0), c.darkened(0.12))
			hull.call(Vector3(6.0, 2.55, 2.42), Vector3(0, 1.27, 0))
		"muro", "mureta":
			var l: float = i[0] * 2.0
			box.call(Vector3(l, 2.3, 0.26), Vector3(0, 1.15, 0), col.lerp(Color("cdb083"), 0.92))
			box.call(Vector3(l + 0.06, 0.1, 0.36), Vector3(0, 2.33, 0), Color("dcc7a8"))
			box.call(Vector3(l + 0.02, 0.3, 0.30), Vector3(0, 0.15, 0), Color("8f7a58"))
			hull.call(Vector3(l, 2.35, 0.26), Vector3(0, 1.17, 0))
		"jersey":
			box.call(Vector3(2.4, 0.3, 0.6), Vector3(0, 0.15, 0), Color("a39c8e"))
			box.call(Vector3(2.4, 0.82, 0.3), Vector3(0, 0.69, 0), Color("aea799"))
			box.call(Vector3(0.5, 0.18, 0.32), Vector3(-0.6, 0.8, 0), Color("c4962f"))
			hull.call(Vector3(2.4, 1.1, 0.34), Vector3(0, 0.55, 0))
		"sacos":
			for y in 5:
				for x in 5:
					box.call(Vector3(0.52, 0.2, 0.56 - y * 0.02), Vector3(-1.12 + x * 0.56 + (0.14 if y % 2 else -0.02), 0.11 + y * 0.22, 0), SAND.darkened(g.randf() * 0.22))
			hull.call(Vector3(2.8, 1.1, 0.56), Vector3(0, 0.55, 0))
		"tambores":
			for x in 3:
				var c: Color = [Color("2f6f8c"), RUST, Color("b5852f"), Color("4c5a4a")][g.randi() % 4]
				var a := o + bs * Vector3(-0.63 + x * 0.63, 0, 0)
				k.cyl(0.29, 0.29, a, a + Vector3.UP * 1.05, c, 8 if World.light else 12)
				k.cyl(0.305, 0.305, a + Vector3.UP * 0.35, a + Vector3.UP * 0.39, c.darkened(0.25), 8 if World.light else 12)
				k.cyl(0.305, 0.305, a + Vector3.UP * 0.70, a + Vector3.UP * 0.74, c.darkened(0.25), 8 if World.light else 12)
				var sh := CylinderShape3D.new()
				sh.radius = 0.3
				sh.height = 1.1
				_hull(sh, Transform3D(Basis(), a + Vector3.UP * 0.55), "metal", false)
			box.call(Vector3(1.8, 0.05, 0.5), Vector3(0, 1.075, 0), Color("8a6a45"))
			box.call(Vector3(1.26, 1.05, 0.06), Vector3(0, 0.525, 0), Color("5f4a31"))      # tábua no meio: fecha as frestas
			hull.call(Vector3(1.26, 1.05, 0.06), Vector3(0, 0.525, 0))
		"caixotes":
			for c in [[Vector3(1.0, 1.1, 1.0), Vector3(-0.42, 0.55, 0.05)], [Vector3(0.88, 1.1, 0.8), Vector3(0.49, 0.55, -0.1)], [Vector3(0.6, 0.3, 0.6), Vector3(-0.4, 1.25, 0)]]:
				box.call(c[0], c[1], Color("9a7a52").darkened(g.randf() * 0.2))
				for y: float in [-0.42, 0.42]:
					box.call(Vector3(c[0].x + 0.04, 0.09, c[0].z + 0.04), c[1] + Vector3.UP * c[0].y * y, Color("6f5436"))
				hull.call(c[0], c[1])
		"banca":
			var c := CLOTHS[g.randi() % CLOTHS.size()]
			box.call(Vector3(2.5, 0.9, 0.9), Vector3(0, 0.45, 0), Color("86683f"))
			box.call(Vector3(2.6, 0.06, 1.0), Vector3(0, 0.93, 0), Color("a98757"))
			for x in 5:                              # frutas e especiarias
				box.call(Vector3(0.42, 0.14, 0.7), Vector3(-1.0 + x * 0.5, 1.02, 0), [Color("c8622c"), Color("d9a531"), Color("7f9a3c"), Color("9c2f2a"), Color("caa36a")][(x + q.n) % 5])
			for x: float in [-1.25, 1.25]:
				for z: float in [-0.8, 0.8]:
					box.call(Vector3(0.05, 2.2, 0.05), Vector3(x, 1.1, z * 0.6), Color("6f5436"))
			for x in 5:
				var a := -1.45 + x * 0.58
				var cc := c if x % 2 == 0 else Color("e6dcc4")
				for z: float in [-1.0, 1.0]:
					var v := [Vector3(a, 2.45, 0), Vector3(a + 0.58, 2.45, 0), Vector3(a + 0.58, 2.1, 0.95 * z), Vector3(a, 2.1, 0.95 * z)].map(func(w: Vector3) -> Vector3: return o + bs * w)
					k.quad(v[0], v[1], v[2], v[3], cc)
					k.quad(v[3], v[2], v[1], v[0], cc.darkened(0.15))
			hull.call(Vector3(2.5, 1.08, 0.94), Vector3(0, 0.54, 0))
		"entulho":
			for x in 9 if World.light else 18:
				var z := g.randf_range(0.25, 0.7)
				var r := Vector3(g.randf_range(-1.0, 1.0), 0, g.randf_range(-0.6, 0.6))
				r.y = g.randf() * (1.0 - r.length() * 0.7) if x % 2 else g.randf_range(0.85, 1.0) - r.length() * 0.1
				box.call(Vector3(z, z * 0.5, z * 0.8), Vector3(r.x, maxf(0.08, r.y), r.z), Color("b7a88c").darkened(g.randf() * 0.35), Basis(Vector3(g.randf(), 1, g.randf()).normalized(), g.randf() * TAU))
			box.call(Vector3(2.0, 1.06, 1.2), Vector3(0, 0.53, 0), Color("a3957b"))
			hull.call(Vector3(2.0, 1.1, 1.3), Vector3(0, 0.55, 0))
		"pneus":
			for x in 3:
				for y in 5:
					var a := o + bs * Vector3(-0.68 + x * 0.68 + g.randf_range(-0.03, 0.03), 0.02 + y * 0.22, 0)
					k.cyl(0.34, 0.34, a, a + Vector3.UP * 0.2, Color("232425").lightened(g.randf() * 0.06), 8 if World.light else 12)
			box.call(Vector3(1.36, 1.06, 0.12), Vector3(0, 0.55, 0), Color("1a1b1b"))      # fecha as frestas
			hull.call(Vector3(2.0, 1.1, 0.62), Vector3(0, 0.55, 0))
		"fonte":
			k.cyl(1.6, 1.6, o, o + Vector3.UP * 1.0, Color("d6c5a0"), 8)
			k.cyl(1.68, 1.68, o + Vector3.UP * 1.0, o + Vector3.UP * 1.1, Color("e8dcc0"), 8)
			k.cyl(1.35, 1.35, o + Vector3.UP * 1.1, o + Vector3.UP * 1.11, Color("3d8a93"), 8)
			k.cyl(0.3, 0.22, o + Vector3.UP * 1.05, o + Vector3.UP * 1.5, Color("d6c5a0"), 8)
			k.cyl(0.3, 0.7, o + Vector3.UP * 1.4, o + Vector3.UP * 1.58, Color("e8dcc0"), 8)
			var sh := CylinderShape3D.new()
			sh.radius = 1.6
			sh.height = 1.1
			_hull(sh, Transform3D(Basis(), o + Vector3.UP * 0.55), "parede", false)
			hull.call(Vector3(0.6, 0.5, 0.6), Vector3(0, 1.33, 0))
		"poste":
			k.cyl(0.09, 0.07, o, o + Vector3.UP * 6.0, Color("6f5436"), 6)
			box.call(Vector3(1.5, 0.1, 0.1), Vector3(0, 5.95, 0), Color("6f5436"))
			for x: float in [-0.65, -0.3, 0.3, 0.65]:
				box.call(Vector3(0.07, 0.16, 0.07), Vector3(x, 6.08, 0), Color("d8d6cc"))
			hull.call(Vector3(0.16, 6.0, 0.16), Vector3(0, 3.0, 0))
		"palmeira":
			palm(k, o, 5.6, g)
			hull.call(Vector3(0.28, 5.4, 0.28), Vector3(0, 2.7, 0))
		_:
			_extra(q, k, o, bs, g)

## Objetos de outros cenários.
func _extra(_q: Dictionary, _k: Kit, _o: Vector3, _bs: Basis, _g: RandomNumberGenerator) -> void:
	pass

const WOOD_BED := Color("7a5a38")

static func palm(k: Kit, o: Vector3, h: float, g: RandomNumberGenerator) -> void:
	var lean := Vector3(g.randf_range(-0.12, 0.12), 0, g.randf_range(-0.12, 0.12))
	var n := 5
	for i in n:
		var a := o + Vector3.UP * h * i / n + lean * i
		k.cyl(0.18, 0.13, a, o + Vector3.UP * h * (i + 1) / n + lean * (i + 1), Color("7d6344").darkened(0.12 * (i % 2)), 7)
	var top := o + Vector3.UP * h + lean * n
	for i in 7 if World.light else 11:
		var d := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 11.0 * (1.0 if not World.light else 11.0 / 7.0) + g.randf() * 0.3)
		var side := d.cross(Vector3.UP) * 0.26
		var rise := g.randf_range(0.1, 0.7)
		var col := Color("5d7a35").darkened(g.randf() * 0.3)
		var p := top
		for s in 3:
			var t := (s + 1) / 3.0
			var q := top + d * 2.3 * t + Vector3.UP * (rise * t - 1.7 * t * t)
			var wa: Vector3 = side * [0.5, 1.0, 0.8][s]
			var wb: Vector3 = side * [1.0, 0.8, 0.05][s]
			k.quad(p - wa, p + wa, q + wb, q - wb, col)
			k.quad(q - wb, q + wb, p + wa, p - wa, col.darkened(0.2))
			p = q
