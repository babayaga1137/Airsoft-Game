class_name Factory
extends City
## Cenário "fabrica": fábrica abandonada. O grande galpão fica sempre no centro; em volta, ruas nos dois sentidos separam lotes.
## Todo sorteio tem mata, construções e entulho (NEED); o resto dos lotes varia (MORE). A metade z < 0 é a outra girada 180 graus.

const LIMS := {"pequeno": 140, "medio": 168, "grande": 196, "enorme": 228}      ## do centro ao muro, m
const HALL := {"pequeno": [18, 21, 11, 12], "medio": [22, 26, 12, 14], "grande": [26, 30, 14, 16], "enorme": [30, 34, 16, 18]}   ## meio comprimento e meia largura do galpão: mínimo e máximo de cada, m
const STRIP := 16                ## faixa do spawn, m
const NEED := ["mata", "predio", "entulho", "mata", "predio"]      ## lotes de cada metade que nunca faltam
const MORE := ["mata", "mata", "predio", "predio", "patio", "patio", "entulho", "tanques"]
const YARDS := {"silos": "Silos", "carga": "Pátio de Carga", "sucata": "Ferro-velho", "caldeira": "Caldeiras"}
const FLOOR := {"mata": "folhas", "predio": "concreto", "entulho": "terra", "patio": "brita", "tanques": "concreto", "ponto": "brita", "spawn": "brita"}
const TONE := {"folhas": Color("5b5232"), "grama": Color("56682f"), "terra": Color("7a6a50"), "brita": Color("85827a"), "concreto": Color("8c8c85")}
const STUFF := {"mata": ["tora", "tora", "tora", "monte", "muroquebrado"],
	"predio": ["monte", "monte", "tambores", "paletes", "cacamba", "escombro", "jersey"],
	"entulho": ["monte", "monte", "monte", "escombro", "escombro", "muroquebrado", "tubos", "cacamba", "bobina"],
	"patio": ["conteiner", "conteiner", "vagao", "caminhao", "bobina", "paletes", "paletes", "queimado", "tubos", "empilhadeira"],
	"tanques": ["silo", "silo", "tanque", "tanque", "jersey", "tambores", "monte"],
	"ponto": ["monte", "tambores", "jersey", "paletes"]}
## Uma coisa a cada tantos m² de lote.
const SPACE := {"mata": 75.0, "predio": 45.0, "entulho": 26.0, "patio": 36.0, "tanques": 42.0, "ponto": 60.0}
## O que há dentro do galpão: um tema por partida.
const INSIDE := {"producao": ["maquina", "maquina", "esteira", "esteira", "tambores", "paletes", "monte"],
	"deposito": ["prateleira", "prateleira", "prateleira", "paletes", "paletes", "caixotes", "empilhadeira", "bobina"],
	"desmonte": ["escombro", "monte", "monte", "maquina", "tambores", "queimado", "caixotes", "cacamba"]}
const GAP := 1.7                 ## entre dois objetos sobra sempre um ponto da malha, m
const TREE := 0.036              ## árvores e arbustos por m² de mata
const BUSH := 0.11

var bbs: BBManager
var hall: Galpao
var lots: Array = []             ## [Rect2, tipo]
var theme := ""
var trees: Array = []            ## [lugar, raio, altura, grande]
var bushes: Array = []           ## [lugar, raio, altura do centro]
var _boxes: Array[Rect2] = []
var _noise := FastNoiseLite.new()
var _lot_bins := {}

func _init(w: World, b: BBManager) -> void:
	super(w)
	bbs = b
	road_low = ["queimado", "sedan", "jersey", "jersey", "tambores", "monte", "monte", "bobina", "paletes", "cacamba", "pneus"]
	road_tall = ["muroquebrado", "muroquebrado", "muroquebrado", "caminhao"]
	_noise.seed = w.map_seed
	_noise.frequency = 0.11

# ---------- traçado ----------
func plan(opt: Dictionary) -> void:
	var size: String = opt.get("map", "")
	size = size if LIMS.has(size) else ["pequeno", "medio", "grande"].pick_random()
	lim = LIMS[size] + randi_range(-3, 3)
	world.half = lim + 4.0
	world.relief = 0.0
	world.axis = Vector2(0, 1)
	world.spread = 12.0
	World.ZONE_R = ZONE
	# galpão atravessado ou apontado para os spawns
	var h: Array = HALL[size]
	var a := randi_range(h[0], h[1])
	var b := randi_range(h[2], h[3])
	var along := randf() < 0.4
	hall = Galpao.new(world, 1 if along else 0, a, b, randi_range(3, a - 13))
	world.register(hall)
	var g := [hall.gate, 4]           # rua que entra pelos portões
	if along:
		cross = _cuts(b, lim, false)
		streets = [g] + _cuts(a, lim - STRIP, true)
	else:
		cross = [g] + _cuts(a, lim, false)
		streets = _cuts(b, lim - STRIP, true)
	_split()
	var side := hall.rect()
	var bx := roundi(randf_range(-0.4, 0.4) * lim)
	var three: bool = opt.get("mode", "") == "dominio"
	if three:                        # base no meio da borda, como na cidade
		bx = 0
	var base := Vector2(bx, lim - 8)
	world.bases = [base, -base]
	for s: float in [1.0, -1.0]:
		plazas.append([Rect2(base * s - Vector2(13, 8), Vector2(26, 16)), "spawn"])
	# pontos: o galpão no centro e um pátio de cada lado
	var near := lots.filter(func(q: Array) -> bool:
		var m: Vector2 = q[0].get_center()
		return q[1] == "" and absf(m.x) > lim * 0.4 and absf(m.x) < lim * 0.85 and m.y < lim * 0.36 and minf(q[0].size.x, q[0].size.y) > 12.0)
	if near.is_empty():
		near = lots.filter(func(q: Array) -> bool: return q[1] == "" and absf(q[0].get_center().x) > lim * 0.35 and q[0].get_center().y < lim * 0.5)
	var site: Array = near.pick_random()
	var at: Vector2 = site[0].get_center().round()
	var c := -at
	if three:
		var free := lots.filter(func(q: Array) -> bool:
			var m: Vector2 = q[0].get_center()
			return q[1] == "" and m.y > 1.0 and absf(m.x) > lim * 0.2 and minf(q[0].size.x, q[0].size.y) > 12.0 \
				and m.distance_to(base) >= ZONE + Match.FLAG_R + 3.0 and m.length() >= 64.0 and m.distance_to(base) < m.distance_to(-base) * 0.8 and m.distance_to(base) < base.length() - 1.0)
		if not free.is_empty():
			site = free.pick_random()
			at = site[0].get_center().round()
			c = Vector2(at.x, -at.y)
			for q in lots:               # a cópia de C, do lado do Azul, ocupa o lote refletido
				if q[0].has_point(-c):
					q[1] = "ponto"
	var kind: String = YARDS.keys().pick_random()
	var more := ""                   # a segunda zona de cada lado, na Dominação em sequência
	var five := []
	if opt.get("mode", "") == "sequencia":
		var open := {}
		for q in lots:
			var m: Vector2 = q[0].get_center().round()
			if q[1] == "" and minf(q[0].size.x, q[0].size.y) > 11.0:
				open[m] = q
		five = world.chain(open.keys(), 68.0)
		if not five.is_empty():
			site = open[five[0]]
			at = five[0]
			c = -at
			open[five[1]][1] = "ponto"
			more = YARDS.keys().filter(func(k: String) -> bool: return k != kind).pick_random()
	site[1] = "ponto"
	if more == "":
		world.set_flags([at, Vector2.ZERO, c], [YARDS[kind], "Galpão"], [kind, "galpao"])
	else:
		world.set_chain(at, five[1], [YARDS[kind], YARDS[more], "Galpão"], [kind, more, "galpao"])
	for f in world.sites:
		f.pole = f.pos + Vector2(0, -1.3) * (-1.0 if f.get("flip", false) else 1.0)
	_kinds()
	_doors.append_array(hall.doors())
	_inside()
	rects.append(side)
	for q in lots:
		if q[1] == "predio":
			_raise_in(q[0])
	var turn := randi() % 4
	_yard(kind, at, turn)
	if c != -at:
		_yard(kind, -c, turn)
	if more != "":
		_yard(more, five[1], randi() % 4)
	_spawn(base)
	_streets()
	for q in lots:
		if STUFF.has(q[1]):
			_drop(STUFF[q[1]], q[0], maxi(1, roundi(q[0].get_area() / SPACE[q[1]])))
	_wild()
	# daqui em diante só interessa a parede do galpão: por dentro dele há abrigos
	rects.erase(side)
	for s: float in [1.0, -1.0]:
		rects.append(Rect2(side.position.x, side.get_center().y + side.size.y * 0.5 * s - 0.1, side.size.x, 0.2))
		rects.append(Rect2(side.get_center().x + side.size.x * 0.5 * s - 0.1, side.position.y, 0.2, side.size.y))
	for q in lots.duplicate():
		lots.append([Rect2(-q[0].end, q[0].size), q[1]])

## Ruas de um eixo, do galpão até end. last: a última rua fica depois do último lote.
func _cuts(half: int, end: int, last: bool) -> Array:
	var o := [[half + 1, 4]]
	var x := half + 5
	var rest := end - x + (0 if last else 4)
	var n := maxi(1, roundi(rest / 21.0))
	for i in n:
		var d := roundi(float(end - x + (0 if last else 4)) / (n - i)) - 4
		if i < n - 1:
			d += randi_range(-2, 2)
		x += d
		if i < n - 1 or last:
			o.append([x, 4])
		x += 4
	return o

## Lotes entre as ruas, só os da metade z > 0; os da faixa do meio, só com x > 0.
func _split() -> void:
	var spans := func(roads: Array) -> Array:
		var p := [-lim]
		for q in roads:
			p.append_array([-q[0] - q[1], -q[0], q[0], q[0] + q[1]])
		p.append(lim)
		p.sort()
		var o := []
		for i in range(0, p.size(), 2):
			o.append([p[i], p[i + 1]])
		return o
	var box := hall.rect().grow(-0.1)
	for z: Array in spans.call(streets):
		for x: Array in spans.call(cross):
			var r := Rect2(x[0], z[0], x[1] - x[0], z[1] - z[0])
			var m := r.get_center()
			if m.y < -0.1 or absf(m.y) < 0.1 and m.x < 0.1 or r.intersects(box) or r.size.x < 3.0 or r.size.y < 3.0:
				continue
			lots.append([r, "mata" if z[1] == lim else ""])

## Tipo de cada lote: primeiro os que nunca faltam, nos lotes maiores.
func _kinds() -> void:
	var free := lots.filter(func(q: Array) -> bool: return q[1] == "")
	free.shuffle()
	var big := free.filter(func(q: Array) -> bool: return minf(q[0].size.x, q[0].size.y) >= 12.0)
	var small := free.filter(func(q: Array) -> bool: return minf(q[0].size.x, q[0].size.y) < 12.0)
	var list := big + small
	for i in list.size():
		list[i][1] = NEED[i] if i < NEED.size() else (MORE.pick_random() if i < big.size() else ["mata", "entulho", "patio"].pick_random())

# ---------- construções e objetos ----------
const ENTRIES := {"ruina": [Vector2(-3, -5.9), Vector2(3, 5.9)], "serraria": [Vector2(-1, -4.9), Vector2(1, 4.9), Vector2(6.9, 2), Vector2(-6.9, -2)],
	"casebre": [Vector2(1, 3.9), Vector2(-1, -3.9)], "torre": [Vector2(1, 7.8)]}

## Uma ou duas construções sorteadas no lote.
func _raise_in(r: Rect2) -> void:
	var made := 0
	for i in 40:
		if made >= (2 if r.get_area() > 380.0 else 1):
			return
		var kind: String = ["casa", "sobrado", "sobrado", "fechada", "ruina", "ruina", "serraria", "casebre", "torre"].pick_random()
		var turn := randi() % 4
		var w: int = [8, 10, 12].pick_random()
		var d: int = [8, 8, 10].pick_random()
		var s := randi()
		var own := kind in ["casa", "sobrado", "fechada"]
		var foot: Rect2 = Rect2(-w * 0.5, -d * 0.5, w, d) if own else (Rect2(-2, -2, 4, 9) if kind == "torre" else Rect2(-Build.FOOT[kind], Build.FOOT[kind] * 2.0))
		var p := foot.position.rotated(-turn * PI * 0.5)
		var q := foot.end.rotated(-turn * PI * 0.5)
		foot = Rect2(p, Vector2.ZERO).expand(q)
		foot = Rect2(foot.position.round(), foot.size.round())
		var room := r.size - foot.size - Vector2.ONE * 2.0
		if room.x < 0.0 or room.y < 0.0:
			continue
		var at := (r.position + Vector2.ONE + Vector2(randf() * room.x, randf() * room.y) - foot.position).round()
		foot.position += at
		if rects.any(func(k: Rect2) -> bool: return k.grow(3.0).intersects(foot)) or plazas.any(func(k: Array) -> bool: return k[0].intersects(foot)) or foot.grow(3.0).intersects(Rect2(-foot.end, foot.size)):
			continue
		for m: int in [1, -1]:
			var b: Build = Predio.new(world, kind, at * m, posmod(turn + 1 - m, 4), w, d, s) if own else Build.new(world, kind, at * m, posmod(turn + 1 - m, 4))
			world.register(b)
			rects.append(foot if m == 1 else Rect2(-foot.end, foot.size))
			if own:
				_doors.append_array(b.doors())
			else:
				for e: Vector2 in ENTRIES[kind]:
					_doors.append(b.to_world(e))
		made += 1

func _aabb(kind: String, p: Vector2, yaw: float) -> Rect2:
	var c := absf(cos(yaw))
	var s := absf(sin(yaw))
	var e := Vector2(PROPS[kind][0] * c + PROPS[kind][1] * s, PROPS[kind][0] * s + PROPS[kind][1] * c)
	return Rect2(p - e, e * 2.0)

## Encosta as faces na malha: uma face a mais de meio metro do último ponto fechado seria atravessada pelos bots na diagonal.
func _settle(kind: String, p: Vector2, yaw: float) -> Vector2:
	if PROPS[kind][1] < 0.25:            # mais fino que a malha: sobre uma linha dela
		return Vector2(roundf(p.x), p.y) if absf(sin(yaw)) > 0.5 else Vector2(p.x, roundf(p.y))
	var e := _aabb(kind, Vector2.ZERO, yaw).size * 0.5
	for ax in 2:
		for d: float in [0.0, 0.08, -0.08, 0.16, -0.16, 0.24, -0.24, 0.32, -0.32]:
			var u := p[ax] + d
			if [u + e[ax], e[ax] - u].all(func(v: float) -> bool: return fposmod(v, 1.0) < 0.46 or fposmod(v, 1.0) > 0.7):
				p[ax] = u
				break
	return p

func _put(kind: String, p: Vector2, yaw: float) -> void:
	if p != Vector2.ZERO:
		p = _settle(kind, p, yaw)
	super(kind, p, yaw)
	for q: Dictionary in _props.slice(-2 if p != Vector2.ZERO else -1):
		q.col = q.col.lerp(RUST, 0.55).darkened(0.1)      # pintura velha
	var r := _aabb(kind, p, yaw)
	_boxes.append(r)
	if p != Vector2.ZERO:
		_boxes.append(Rect2(-r.end, r.size))

## Espalha n objetos em r, sempre com passagem entre eles.
func _drop(list: Array, r: Rect2, n: int, keep: Array[Rect2] = []) -> void:
	for i in n:
		var kind: String = list.pick_random()
		for k in 10:
			var yaw := (randi() % 2) * PI * 0.5 + (0.0 if PROPS[kind][1] < 0.25 else randf_range(-0.08, 0.08))
			var e := _aabb(kind, Vector2.ZERO, yaw).size * 0.5
			var room := r.size - e * 2.0 - Vector2.ONE * 0.6
			if room.x < 0.0 or room.y < 0.0:
				continue
			var p := r.position + Vector2.ONE * 0.3 + e + Vector2(randf() * room.x, randf() * room.y)
			p = _settle(kind, p, yaw)
			if _open(kind, p, yaw, keep):
				_put(kind, p, yaw)
				break

func _open(kind: String, p: Vector2, yaw: float, keep: Array[Rect2]) -> bool:
	var box := _aabb(kind, p, yaw)
	var wide := box.grow(GAP)
	if wide.intersects(Rect2(-box.end, box.size)):
		return false
	for q in _boxes:
		if wide.intersects(q):
			return false
	for q in rects:
		if wide.intersects(q):
			return false
	for q in keep:
		if box.grow(0.9).intersects(q):
			return false
	for q in plazas:
		if box.intersects(q[0]):
			return false
	var way := box.grow(1.0)
	for d in _doors:
		if way.has_point(d):
			return false
	return true

## Máquinas, prateleiras ou destroços dentro do galpão.
func _inside() -> void:
	theme = INSIDE.keys().pick_random()
	_put({"producao": "tambores", "deposito": "caixotes", "desmonte": "monte"}[theme], Vector2.ZERO, 0.0)
	var keep := hall.keep()
	for q in hall.pillars():
		keep.append(Rect2(hall.to_world(q), Vector2.ZERO).grow(0.7))
	var r := hall.rect().grow(-2.0)
	_drop(INSIDE[theme], r, roundi(r.get_area() / 24.0), keep)

## Objetos fixos de cada ponto lateral, girados por sorteio.
func _yard(kind: String, at: Vector2, turn: int) -> void:
	var h: Array = {"silos": [["tambores", 0, 0, 0], ["silo", -5, -3, 0], ["silo", 5, 3, 0], ["tanque", 4, -4.4, 0], ["sacos", -4.6, 3.4, 0], ["jersey", 0, 5.4, 0]],
		"carga": [["caixotes", 0, 0, 0], ["conteiner", -5, -3.6, 0], ["conteiner", 5, 3.6, 0], ["jersey", 4, -3, 1], ["paletes", -4.2, 2.8, 0], ["bobina", 0.6, 5.2, 0]],
		"sucata": [["monte", 0, 0, 0], ["queimado", -4.6, -3.4, 0], ["queimado", 4.6, 3.6, 0], ["cacamba", 4.4, -3.4, 0], ["escombro", -4.8, 3.2, 1], ["pneus", 0.4, 5.2, 0]],
		"caldeira": [["tambores", 0, 0, 0], ["chamine", -5, -3.6, 0], ["tanque", 4.4, 4, 0], ["maquina", 4.6, -3.2, 1], ["maquina", -4.8, 3, 0], ["monte", 0.2, 5.4, 0]]}[kind]
	for q in h:
		_put(q[0], at + Vector2(q[1], q[2]).rotated(-turn * PI * 0.5), (q[3] + turn) * PI * 0.5)

func _spawn(b: Vector2) -> void:
	_put("conteiner", b + Vector2(0, -5), 0.0)
	for x: int in [-11, -8, 8, 11]:
		_put("muroquebrado", b + Vector2(x + signf(x) * 0.4, -5), 0.0)
	_put("van", b + Vector2(-10.6, 3.0), PI / 2)
	_put("cacamba", b + Vector2(10.6, 3.0), PI / 2)

## Árvores e arbustos: fechados nos lotes de mata, soltos no resto da fábrica.
func _wild() -> void:
	var solid := _boxes.map(func(r: Rect2) -> Rect2: return r.grow(1.0)) + rects.map(func(r: Rect2) -> Rect2: return r.grow(1.3)) + plazas.map(func(q: Array) -> Rect2: return q[0])
	var by := bins(solid + _doors.map(func(d: Vector2) -> Rect2: return Rect2(d, Vector2.ZERO).grow(1.79)))
	var free := func(p: Vector2) -> bool: return not in_bins(by, p)
	var grown := {}                      # troncos por célula de 3 m, também os da cópia girada
	var tight := func(p: Vector2) -> bool:
		var c := Vector2i((p / 3.0).floor())
		for a in range(-1, 2):
			for b in range(-1, 2):
				for t: Vector2 in grown.get(c + Vector2i(a, b), []):
					if t.distance_squared_to(p) < 5.0:
						return true
		return false
	for q in lots:
		var r: Rect2 = q[0].grow(-0.4)
		var wood: bool = q[1] == "mata"
		for i in roundi(r.get_area() * (TREE if wood else 0.004)):
			var p := (r.position + Vector2(randf(), randf()) * r.size).round() + Vector2(randf_range(-0.12, 0.12), randf_range(-0.12, 0.12))      # tronco em cima da malha, senão os bots o atravessam
			var big := randf() < 0.4
			var rad := randf_range(0.2, 0.36) if big else randf_range(0.08, 0.17)
			var h := randf_range(12, 18) if big else randf_range(5, 9)
			if p.length() > 3.0 and free.call(p) and not tight.call(p):
				trees.append([p, rad, h, big])
				for t: Vector2 in [p, -p]:
					grown.get_or_add(Vector2i((t / 3.0).floor()), []).append(t)
		for i in roundi(r.get_area() * (BUSH if wood else 0.012)):
			var p := r.position + Vector2(randf(), randf()) * r.size
			var tall := wood and randf() < 0.34
			var s := randf_range(1.0, 1.6) if tall else randf_range(0.4, 1.0)
			if free.call(p):
				bushes.append([p, s, s * (0.75 if tall else 0.5)])

# ---------- desenho ----------
func kind_at(p: Vector2) -> String:
	if hall.rect().has_point(p):
		return "concreto"
	for q in plazas:
		if q[0].has_point(p):
			return "brita"
	if _lot_bins.is_empty():             # só se consulta depois do traçado pronto
		for q in lots:
			for i in range(floori(q[0].position.x / BIN), floori(q[0].end.x / BIN) + 1):
				for j in range(floori(q[0].position.y / BIN), floori(q[0].end.y / BIN) + 1):
					_lot_bins.get_or_add(Vector2i(i, j), []).append(q)
	for q: Array in _lot_bins.get(Vector2i((p / BIN).floor()), []):
		if q[0].has_point(p):
			var k: String = FLOOR[q[1]]
			return "grama" if k == "folhas" and _noise.get_noise_2d(p.x, p.y) + _noise.get_noise_2d(-p.x, -p.y) > 0.12 else k
	return "concreto"

## Uma malha só, com a cor em cada vértice: mato e terra avançam sobre o concreto sem linha reta.
func _ground() -> void:
	var l := lim + 4
	var step := 2.0 if World.light else 1.0
	var n := int(l * 2 / step) + 1
	var cols := PackedColorArray()
	cols.resize(n * n)
	var box := hall.rect().grow(0.5)
	for j in n:
		for i in n:
			var p := Vector2(-l + i * step, -l + j * step)
			var v := _noise.get_noise_2d(p.x * 3.0, p.y * 3.0)
			var c: Color
			if box.has_point(p):
				c = TONE.concreto.darkened(0.12 + v * 0.15)
			else:
				var q := p + Vector2(v, _noise.get_noise_2d(p.y * 3.0 + 90.0, p.x * 3.0)) * 3.0
				var k := kind_at(q.clampf(-lim + 0.1, lim - 0.1))
				c = TONE[k].darkened(0.10 + v * 0.22)
				var moss := _noise.get_noise_2d(p.x * 1.7 + 40.0, p.y * 1.7)
				if k != "folhas" and k != "grama" and moss > 0.18:
					c = c.lerp(TONE.grama, minf(0.75, (moss - 0.18) * 3.5))
			cols[j * n + i] = Color(pow(c.r, 1.4), pow(c.g, 1.4), pow(c.b, 1.4))
	for pj in range(0, n - 1, World.PATCH):   # em blocos: o que está fora da tela não é desenhado
		for pi in range(0, n - 1, World.PATCH):
			var wi := mini(World.PATCH, n - 1 - pi) + 1
			var wj := mini(World.PATCH, n - 1 - pj) + 1
			var pv := PackedVector3Array()
			var pc := PackedColorArray()
			var ix := PackedInt32Array()
			for j in wj:
				pc.append_array(cols.slice((pj + j) * n + pi, (pj + j) * n + pi + wi))
				for i in wi:
					pv.append(Vector3(-l + (pi + i) * step, 0, -l + (pj + j) * step))
					if i < wi - 1 and j < wj - 1:
						var a := j * wi + i
						ix.append_array([a, a + 1, a + wi, a + 1, a + wi + 1, a + wi])
			var pn := PackedVector3Array()
			pn.resize(pv.size())
			pn.fill(Vector3.UP)
			world._patch(pv, pn, pc, ix, mat(), null).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var k := Kit.new()                     # campo em volta
	var f := float(l)
	var out := f + 200.0
	for q: Array in [[-out, out, -out, -f], [-out, out, f, out], [-out, -f, -f, f], [f, out, -f, f]]:
		k.quad(Vector3(q[0], 0, q[2]), Vector3(q[1], 0, q[2]), Vector3(q[1], 0, q[3]), Vector3(q[0], 0, q[3]), TONE.grama.darkened(0.1))
	k.node(world, "", false).material_override = mat()
	_solid_box(Vector3(f * 2.0, 2.0, f * 2.0), Transform3D(Basis(), Vector3(0, -1, 0)), "chao")

## Muro de placas de concreto com arame, e a mata do lado de fora.
func _border() -> void:
	var g := RandomNumberGenerator.new()
	g.seed = world.map_seed
	var w := lim + 0.4
	for s: float in [-1.0, 1.0]:
		for ax in 2:
			var spin := Basis() if ax == 0 else Basis(Vector3.UP, PI / 2)
			var n := ceili(w * 2.0 / 3.0)
			for i in n:
				var u := -w + (i + 0.5) * w * 2.0 / n
				var p := spin * Vector3(u, 1.4, w * s)
				var k := _kit(Vector2(p.x, p.z))
				var c := Color("8f8d84").darkened(g.randf() * 0.18)
				k.box(Vector3(w * 2.0 / n - 0.16, 2.8, 0.12), p, c, spin)
				k.box(Vector3(0.2, 3.3, 0.24), p + spin * Vector3(w / n, 0.25, 0), c.darkened(0.15), spin)
				if g.randf() < 0.3:             # musgo
					k.box(Vector3(g.randf_range(0.8, 2.2), g.randf_range(0.3, 1.0), 0.15), p + spin * Vector3(0, -1.1, 0), TONE.grama.darkened(0.2), spin)
				if not World.light:
					for y: float in [1.55, 1.72]:
						k.box(Vector3(w * 2.0 / n, 0.02, 0.02), p + Vector3.UP * y, Color("4a4a48"), spin)
			_solid_box(Vector3(w * 2.0 + 1.0, 60, 0.6), Transform3D(spin, spin * Vector3(0, 30, w * s)), "parede", true)

## Vegetação, colisão dos troncos e a linha do spawn.
func _above() -> void:
	var t: Array[Transform3D] = []
	var c: Array[Transform3D] = []
	var small: Array[Transform3D] = []
	var bush: Array[Transform3D] = []
	var g := RandomNumberGenerator.new()
	g.seed = world.map_seed + 9
	var grow := func(p: Vector3, rad: float, h: float, big: bool) -> void:
		t.append(Transform3D(Basis.from_scale(Vector3(rad, h, rad)), p + Vector3.UP * h * 0.5))
		if big:
			for k in 3:
				var w := (2.6 + rad * 3.3) * (1.0 - 0.18 * k)
				c.append(Transform3D(Basis.from_scale(Vector3(w, 0.9, w)), p + Vector3.UP * (h - k * 1.4)))
		else:
			small.append(Transform3D(Basis.from_scale(Vector3(1.5, 1.7, 1.5)), p + Vector3.UP * h))
	for m: float in [1.0, -1.0]:
		for q in trees:
			var p := Vector3(q[0].x * m, 0, q[0].y * m)
			grow.call(p, q[1], q[2], q[3])
			var sh := CylinderShape3D.new()
			sh.radius = q[1] * 0.95
			sh.height = q[2]
			_hull(sh, Transform3D(Basis(), p + Vector3.UP * q[2] * 0.5), "madeira", false)
			world.obstacles.append({"c": q[0] * m, "r": q[1], "tier": 3})
		for q in bushes:
			var p := Vector3(q[0].x * m, q[2], q[0].y * m)
			bush.append(Transform3D(Basis(Vector3.UP, g.randf() * TAU).scaled(Vector3.ONE * q[1]), p))
			bbs.add_leaf(p, q[1])
	for i in 240 if World.light else 680:      # fora do muro, só cenário
		var a := g.randf() * TAU
		var p := Vector2.from_angle(a) * (lim * 1.05 + g.randf() * 45.0) / maxf(absf(cos(a)), absf(sin(a)))
		var big := g.randf() < 0.55
		grow.call(Vector3(p.x, 0, p.y), g.randf_range(0.2, 0.36) if big else 0.14, g.randf_range(12, 18) if big else g.randf_range(6, 9), big)
	var by := bins(rects)
	if not World.light:                        # capim nas rachaduras: rasteiro, não desvia BB nem esconde ninguém
		for i in int(lim * lim * 0.14):
			var p := Vector2(g.randf_range(-lim, lim), g.randf_range(-lim, lim))
			if not hall.rect().grow(0.3).has_point(p) and not in_bins(by, p):
				bush.append(Transform3D(Basis(Vector3.UP, g.randf() * TAU).scaled(Vector3(0.45, 0.22, 0.45) * g.randf_range(0.6, 1.2)), Vector3(p.x, 0.06, p.y)))
	world.draw_trees(t, c, small, bush, world._leaf_cluster())
	for s in 2:                                # linha do spawn
		for i in 80:
			var a: Vector2 = world.bases[s] + Vector2.from_angle(i * TAU / 80) * ZONE
			var b: Vector2 = world.bases[s] + Vector2.from_angle((i + 1) * TAU / 80) * ZONE
			var m := (a + b) * 0.5
			if absf(m.x) < lim and absf(m.y) < lim and not in_bins(by, a) and not in_bins(by, b):
				_kit(m).box(Vector3(a.distance_to(b), 0.04, 0.16), Vector3(m.x, 0.02, m.y), Color("e0241c") if i % 2 else Color("f2f2ee"), Basis(Vector3.UP, -(b - a).angle()))

const CONCRETE := Color("96958c")
const PAINTED: Array[Color] = [Color("5f7a70"), Color("7a7f58"), Color("546a7c"), Color("8a6a3a")]

func _extra(q: Dictionary, k: Kit, o: Vector3, bs: Basis, g: RandomNumberGenerator) -> void:
	var i: Array = PROPS[q.kind]
	var seg := 10 if World.light else 18
	var box := func(size: Vector3, at: Vector3, c: Color, tilt := Basis()) -> void: k.box(size, o + bs * at, c, bs * tilt)
	var cyl := func(r: float, a: Vector3, b: Vector3, c: Color, n := 12) -> void: k.cyl(r, r, o + bs * a, o + bs * b, c, n)
	var hull := func(size: Vector3, at: Vector3) -> void: _solid_box(size, Transform3D(bs, o + bs * at), i[3], i[2])
	var paint := PAINTED[g.randi() % PAINTED.size()].lerp(RUST, g.randf_range(0.15, 0.6))
	match q.kind:
		"muroquebrado":                  # alvenaria com o topo quebrado, nunca abaixo de quem está em pé
			for x in 5:
				var h := g.randf_range(2.0, 2.6)
				box.call(Vector3(0.5, h, 0.26), Vector3(-1.0 + x * 0.5, h * 0.5, 0), CONCRETE.lerp(Color("8c5a45"), 0.75 if g.randf() < 0.4 else 0.1).darkened(g.randf() * 0.12))
			hull.call(Vector3(2.5, 2.0, 0.26), Vector3(0, 1.0, 0))
		"monte":                         # entulho: um montinho firme, coberto de blocos e tijolos
			var v := func(x: float, y: float, z: float) -> Vector3: return o + bs * Vector3(x, y, z)
			var dirt := Color("7d7466")
			for s: float in [1.0, -1.0]:
				k.quad(v.call(1.3 * s, 0, -0.9 * s), v.call(0.95 * s, 1.12, -0.5 * s), v.call(-0.95 * s, 1.12, -0.5 * s), v.call(-1.3 * s, 0, -0.9 * s), dirt)
				k.quad(v.call(1.3 * s, 0, 0.9 * s), v.call(0.95 * s, 1.12, 0.5 * s), v.call(0.95 * s, 1.12, -0.5 * s), v.call(1.3 * s, 0, -0.9 * s), dirt.darkened(0.08))
			k.quad(v.call(0.95, 1.12, -0.5), v.call(0.95, 1.12, 0.5), v.call(-0.95, 1.12, 0.5), v.call(-0.95, 1.12, -0.5), dirt.lightened(0.05))
			for x in 24 if World.light else 64:      # blocos sobre as faces e o topo, meio enterrados
				var z := g.randf_range(0.18, 0.55)
				var t := g.randf_range(0.0, 1.0)
				var u := g.randf_range(-1.0, 1.0)
				var e := Vector2(lerpf(1.3, 0.95, t), lerpf(0.9, 0.5, t))
				var side := 1.0 if g.randf() < 0.5 else -1.0
				var at := Vector3(u * e.x, t * 1.1, e.y * side) if x % 8 < 4 else (Vector3(e.x * side, t * 1.1, u * e.y) if x % 8 < 6 else Vector3(u * 0.85, 1.13, side * g.randf() * 0.4))
				var c: Color = [CONCRETE, CONCRETE, Color("8c5a45"), Color("a39a8a")][g.randi() % 4]
				box.call(Vector3(z, z * 0.42, z * 0.75), at + Vector3.UP * 0.03, c.darkened(g.randf() * 0.3), Basis(Vector3(g.randf() - 0.5, 1, g.randf() - 0.5).normalized(), g.randf() * TAU))
			box.call(Vector3(1.5, 0.1, 0.1), Vector3(0.2, 1.15, 0.1), Color("6d5236"), Basis(Vector3(0, 1, 0.25).normalized(), g.randf() * TAU))
			hull.call(Vector3(1.95, 1.16, 1.05), Vector3(0, 0.58, 0))
			hull.call(Vector3(2.4, 0.5, 1.6), Vector3(0, 0.25, 0))
		"maquina":                       # prensa
			box.call(Vector3(3.0, 1.0, 1.4), Vector3(0, 0.5, 0), paint)
			box.call(Vector3(1.7, 1.15, 1.3), Vector3(-0.6, 1.55, 0), paint.darkened(0.12))
			box.call(Vector3(1.2, 0.9, 1.0), Vector3(0.85, 1.45, 0), paint.lightened(0.08))
			box.call(Vector3(0.7, 0.5, 0.06), Vector3(-0.6, 1.6, 0.67), Color("2b2f30"))
			box.call(Vector3(0.7, 0.5, 0.06), Vector3(-0.6, 1.6, -0.67), Color("2b2f30"))
			cyl.call(0.32, Vector3(0.9, 1.25, 0.5), Vector3(0.9, 1.25, 0.68), Color("3a3d3e"))
			cyl.call(0.12, Vector3(-1.1, 2.1, 0), Vector3(-1.1, 2.7, 0), RUST, 8)
			box.call(Vector3(3.04, 0.14, 1.44), Vector3(0, 0.95, 0), Color("b59a3a").darkened(0.25))
			hull.call(Vector3(3.0, 1.9, 1.3), Vector3(0, 0.95, 0))
		"esteira":
			box.call(Vector3(4.8, 0.14, 0.9), Vector3(0, 1.05, 0), Color("2a2c2d"))
			for z: float in [-0.47, 0.47]:
				box.call(Vector3(4.8, 0.2, 0.06), Vector3(0, 1.05, z), paint)
			box.call(Vector3(4.6, 1.0, 0.7), Vector3(0, 0.5, 0), paint.darkened(0.3))      # saia de chapa: sem fresta
			for x in 6:
				box.call(Vector3(0.1, 1.0, 0.86), Vector3(-2.2 + x * 0.88, 0.5, 0), paint.darkened(0.1))
			hull.call(Vector3(4.8, 1.15, 0.96), Vector3(0, 0.575, 0))
		"prateleira":
			for x: float in [-1.55, 0.0, 1.55]:
				for z: float in [-0.4, 0.4]:
					box.call(Vector3(0.09, 2.5, 0.09), Vector3(x, 1.25, z), Color("3f6078"))
			for y in 3:
				box.call(Vector3(3.1, 0.07, 0.85), Vector3(0, 0.1 + y * 0.85, 0), Color("b5762f"))
				for x in 4:
					var h := g.randf_range(0.55, 0.74)
					box.call(Vector3(0.7, h, 0.7), Vector3(-1.15 + x * 0.77, 0.14 + y * 0.85 + h * 0.5, 0), Color("9a7a52").darkened(g.randf() * 0.35))
			box.call(Vector3(3.05, 2.3, 0.05), Vector3(0, 1.2, 0), Color("6a5640"))
			hull.call(Vector3(3.2, 2.45, 0.8), Vector3(0, 1.22, 0))
		"paletes":
			for y in 8:
				var c := Color("9c8159").darkened(g.randf() * 0.3)
				box.call(Vector3(1.24, 0.035, 1.14), Vector3(0, 0.13 + y * 0.145, 0), c, Basis(Vector3.UP, g.randf_range(-0.04, 0.04)))
				box.call(Vector3(1.2, 0.11, 1.1), Vector3(0, 0.055 + y * 0.145, 0), c.darkened(0.45))
			hull.call(Vector3(1.24, 1.17, 1.14), Vector3(0, 0.585, 0))
		"bobina":                        # carretel de cabo deitado
			cyl.call(0.75, Vector3.ZERO, Vector3(0, 0.12, 0), Color("8a6a45"), seg)
			cyl.call(0.6, Vector3(0, 0.12, 0), Vector3(0, 1.03, 0), Color("2d2f30") if g.randf() < 0.5 else Color("7a5a3a"), seg)
			cyl.call(0.75, Vector3(0, 1.03, 0), Vector3(0, 1.15, 0), Color("8a6a45").lightened(0.05), seg)
			var sh := CylinderShape3D.new()
			sh.radius = 0.74
			sh.height = 1.15
			_hull(sh, Transform3D(Basis(), o + Vector3.UP * 0.575), "madeira", false)
		"empilhadeira":
			var c := Color("b5852f").lerp(RUST, 0.3)
			box.call(Vector3(1.7, 0.95, 1.1), Vector3(-0.35, 0.6, 0), c)
			box.call(Vector3(0.6, 0.35, 1.1), Vector3(-0.9, 1.0, 0), c.darkened(0.15))
			box.call(Vector3(0.25, 1.1, 1.0), Vector3(0.6, 0.58, 0), Color("3a3d3e"))
			for z: float in [-0.35, 0.35]:
				box.call(Vector3(0.1, 2.3, 0.1), Vector3(0.68, 1.15, z), Color("3a3d3e"))
				box.call(Vector3(0.6, 0.06, 0.14), Vector3(1.0, 0.1, z), Color("3a3d3e"))
				for x: float in [-0.85, 0.35]:
					box.call(Vector3(0.05, 1.1, 0.05), Vector3(x, 1.65, z * 1.4), Color("2b2d2e"))
				cyl.call(0.28, Vector3(-0.8, 0.28, z * 1.75 - 0.07), Vector3(-0.8, 0.28, z * 1.75 + 0.07), Color("1d1e1f"), 10)
				cyl.call(0.28, Vector3(0.3, 0.28, z * 1.75 - 0.07), Vector3(0.3, 0.28, z * 1.75 + 0.07), Color("1d1e1f"), 10)
			box.call(Vector3(1.3, 0.05, 1.05), Vector3(-0.25, 2.2, 0), c.darkened(0.2))
			box.call(Vector3(1.85, 0.7, 1.0), Vector3(-0.3, 0.35, 0), Color("3a3329"))
			hull.call(Vector3(1.95, 1.17, 1.1), Vector3(-0.25, 0.585, 0))
		"cacamba":
			box.call(Vector3(3.2, 1.0, 1.6), Vector3(0, 0.6, 0), paint)
			for x: float in [-1.55, -0.5, 0.5, 1.55]:
				box.call(Vector3(0.12, 1.0, 1.72), Vector3(x, 0.62, 0), paint.darkened(0.15))
			box.call(Vector3(3.4, 0.1, 1.74), Vector3(0, 1.12, 0), paint.darkened(0.2))
			box.call(Vector3(3.1, 0.1, 1.5), Vector3(0, 0.08, 0), Color("2b2622"))
			for x in 6 if World.light else 12:
				var z := g.randf_range(0.2, 0.5)
				box.call(Vector3(z, z * 0.5, z * 0.8), Vector3(g.randf_range(-1.2, 1.2), 1.18, g.randf_range(-0.5, 0.5)), CONCRETE.darkened(g.randf() * 0.35), Basis(Vector3(g.randf(), 1, g.randf()).normalized(), g.randf() * TAU))
			hull.call(Vector3(3.4, 1.18, 1.7), Vector3(0, 0.59, 0))
		"tubos":                         # manilhas empilhadas
			for t: Array in [[0.5, -0.5], [0.5, 0.5], [1.37, 0.0]]:
				cyl.call(0.5, Vector3(-1.5, t[0], t[1]), Vector3(1.5, t[0], t[1]), CONCRETE.darkened(g.randf() * 0.12), seg)
				for x: float in [-1.51, 1.51]:
					cyl.call(0.38, Vector3(x - 0.005, t[0], t[1]), Vector3(x + 0.005, t[0], t[1]), Color("26282a"), seg)
			box.call(Vector3(2.9, 0.9, 0.5), Vector3(0, 0.5, 0), CONCRETE.darkened(0.3))
			hull.call(Vector3(3.0, 1.0, 1.96), Vector3(0, 0.5, 0))
			hull.call(Vector3(3.0, 0.9, 0.9), Vector3(0, 1.42, 0))
		"escombro":                      # monte de entulho com um pedaço de parede ainda em pé
			for x in 6:
				var h := g.randf_range(2.0, 2.7)
				box.call(Vector3(0.5, h, 0.28), Vector3(-1.25 + x * 0.5, h * 0.5, 0), CONCRETE.darkened(g.randf() * 0.15))
			for x in 14 if World.light else 30:
				var z := g.randf_range(0.25, 0.75)
				var r := Vector3(g.randf_range(-1.35, 1.35), 0, g.randf_range(-0.6, 0.6))
				r.y = maxf(0.08, g.randf() * (1.0 - absf(r.z) * 1.1))
				box.call(Vector3(z, z * 0.45, z * 0.8), r, (CONCRETE if x % 3 else Color("8c5a45")).darkened(g.randf() * 0.3), Basis(Vector3(g.randf(), 1, g.randf()).normalized(), g.randf() * TAU))
			for x in 4:                    # vergalhões
				box.call(Vector3(0.025, 0.9, 0.025), Vector3(-1.1 + x * 0.7, 2.5, 0.05), RUST, Basis(Vector3.BACK, g.randf_range(-0.5, 0.5)))
			hull.call(Vector3(3.0, 2.05, 0.3), Vector3(0, 1.02, 0))
			hull.call(Vector3(3.1, 0.7, 1.5), Vector3(0, 0.35, 0))
		"vagao":
			for z: float in [-0.75, 0.75]:
				box.call(Vector3(12.0, 0.1, 0.08), Vector3(0, 0.12, z), Color("5a4335"))
			for x in 14:
				box.call(Vector3(0.22, 0.06, 2.3), Vector3(-5.6 + x * 0.86, 0.03, 0), Color("4d3d2e"))
			box.call(Vector3(8.0, 0.3, 2.4), Vector3(0, 0.95, 0), Color("2e3031"))
			box.call(Vector3(7.8, 2.2, 2.5), Vector3(0, 2.2, 0), paint)
			box.call(Vector3(8.0, 0.12, 2.6), Vector3(0, 3.36, 0), paint.darkened(0.25))
			for x in 9:
				box.call(Vector3(0.1, 2.2, 2.58), Vector3(-3.8 + x * 0.95, 2.2, 0), paint.darkened(0.15))
			box.call(Vector3(1.7, 2.0, 2.6), Vector3(0, 2.1, 0), paint.darkened(0.3))
			for x: float in [-3.0, -2.0, 2.0, 3.0]:
				for z: float in [-0.75, 0.75]:
					cyl.call(0.42, Vector3(x, 0.55, z - 0.07), Vector3(x, 0.55, z + 0.07), Color("3b302a"), 12)
			hull.call(Vector3(7.9, 2.95, 2.56), Vector3(0, 1.93, 0))
		"silo":
			var h := 8.0 + g.randf() * 2.0
			cyl.call(2.2, Vector3.ZERO, Vector3(0, h, 0), Color("9aa0a0").lerp(RUST, g.randf_range(0.1, 0.4)), seg)
			for y in int(h / 1.3):
				cyl.call(2.24, Vector3(0, 0.6 + y * 1.3, 0), Vector3(0, 0.7 + y * 1.3, 0), Color("6f6a62"), seg)
			k.cyl(2.3, 0.3, o + Vector3.UP * h, o + Vector3.UP * (h + 1.3), Color("7c8080"), seg)
			for x: float in [-0.25, 0.25]:
				box.call(Vector3(0.05, h, 0.05), Vector3(x, h * 0.5, 2.3), RUST)
			for y in int(h / 0.5):
				box.call(Vector3(0.5, 0.04, 0.04), Vector3(0, 0.4 + y * 0.5, 2.3), RUST)
			var sh := CylinderShape3D.new()
			sh.radius = 2.2
			sh.height = h
			_hull(sh, Transform3D(Basis(), o + Vector3.UP * h * 0.5), "metal", true)
		"tanque":
			cyl.call(1.05, Vector3(-2.9, 1.3, 0), Vector3(2.9, 1.3, 0), paint, seg)
			for x: float in [-1.8, 0.0, 1.8]:
				cyl.call(1.08, Vector3(x - 0.05, 1.3, 0), Vector3(x + 0.05, 1.3, 0), paint.darkened(0.3), seg)
			for x: float in [-1.8, 1.8]:
				box.call(Vector3(0.4, 0.8, 1.9), Vector3(x, 0.4, 0), CONCRETE)
			box.call(Vector3(5.2, 0.8, 0.3), Vector3(0, 0.4, 0), CONCRETE.darkened(0.2))      # mureta de base: fecha a fresta
			cyl.call(0.3, Vector3(0.6, 2.3, 0), Vector3(0.6, 2.6, 0), RUST, 10)
			hull.call(Vector3(5.8, 1.5, 2.0), Vector3(0, 1.35, 0))
			hull.call(Vector3(5.6, 0.8, 0.4), Vector3(0, 0.4, 0))
		"chamine":
			var n := 7
			for y in n:
				var c := Color("8a5240").darkened(g.randf() * 0.12)
				k.cyl(1.65 - y * 0.1, 1.55 - y * 0.1, o + Vector3.UP * y * 3.6, o + Vector3.UP * (y + 1) * 3.6, c, seg)
				k.cyl(1.68 - y * 0.1, 1.68 - y * 0.1, o + Vector3.UP * (y * 3.6 + 3.3), o + Vector3.UP * (y * 3.6 + 3.5), Color("5b5f60"), seg)
			var sh := CylinderShape3D.new()
			sh.radius = 1.6
			sh.height = n * 3.6
			_hull(sh, Transform3D(Basis(), o + Vector3.UP * n * 1.8), "parede", true)
		"tora":
			cyl.call(0.57, Vector3(-1.6, 0.55, 0), Vector3(1.6, 0.55, 0), Color("4d3d2e"), seg)
			for x: float in [-1.605, 1.605]:
				cyl.call(0.46, Vector3(x - 0.004, 0.55, 0), Vector3(x + 0.004, 0.55, 0), Color("8a6a45"), seg)
			var sh := CylinderShape3D.new()
			sh.radius = 0.57
			sh.height = 3.2
			_hull(sh, Transform3D(bs * Basis(Vector3.BACK, PI * 0.5), o + Vector3.UP * 0.55), "madeira", false)
