class_name World
extends Node3D
## Modos: "estande" (plano, alvos medidos) e "mata" (partida). A partida tem três cenários (place):
## "mata" (relevo, araucárias, sub-bosque), montado aqui, "cidade" (city.gd) e "fabrica" (factory.gd).

## Parâmetros do gerador. Cada partida sorteia um mapa a partir da semente; tudo é
## espelhado em relação ao centro, então os dois times jogam no mesmo terreno.
const SIZES := {"pequeno": [260.0, 284.0], "medio": [330.0, 364.0], "grande": [420.0, 460.0], "enorme": [560.0, 592.0]}   ## meia largura, m
const DRAWN := ["pequeno", "medio", "grande"]      ## entram no sorteio; "enorme" só se escolhido
const WOODS := {"aberta": 0.6, "media": 1.0, "fechada": 1.4}      ## densidade relativa da mata
const TREES := 0.0125           ## árvores por m²
const BUSHES := 0.0385          ## moitas por m²
const BASE_IN := 24.0           ## do spawn até o limite do mapa, m
const BASE_TURN := 0.45         ## quanto a linha entre os spawns pode girar, rad
const SITE_SIDE := [0.54, 0.70] ## afastamento lateral de A e C, fração da meia largura
const SITE_SHIFT := 52.0        ## A e C podem ficar até isto mais perto de um dos times, m
const SITE_GAP := 96.0          ## distância mínima entre dois lugares montados, m
const RELIEF := [5.0, 11.0]      ## amplitude do relevo, m
const SITES := {"cabana": "Casarão", "serraria": "Serraria", "clareira": "Torres", "trincheira": "Trincheira", "ruina": "Ruína"}
const COVER := 1.10              ## altura mínima de um cover, m: quem se agacha atrás (Player.LOW) some
const OVER := 1.42               ## de pé, ainda se atira por cima, m
const PLACES := {"mata": "Mata", "cidade": "Cidade do Oriente Médio", "fabrica": "Fábrica abandonada"}
## Raio das zonas da Dominação em sequência, m. Na cidade e na fábrica elas ficam mais perto umas das outras, e maiores se encostariam.
const CHAIN_R := {"mata": 18.0, "cidade": 13.0, "fabrica": 13.0}
var flag_r: float = Match.FLAG_R       ## raio de captura desta partida, m
static var ZONE_R := 30.0       ## área do spawn onde o adversário não pode ficar, m

## Pisos com som próprio (Sfx). Os quatro primeiros também são chão da mata; os outros, só construídos.
const SURFACES := ["folhas", "grama", "terra", "brita", "madeira", "metal", "concreto"]
const GROUND := {"folhas": Color(0.31, 0.24, 0.13), "grama": Color(0.20, 0.31, 0.12), "terra": Color(0.27, 0.22, 0.17), "brita": Color(0.36, 0.34, 0.30)}
## Pisos de cada tipo de ponto: [dx, dz, meia largura, meio comprimento, piso].
const FLOORS := {"cabana": [[0.0, 0.0, 4.9, 3.9, "madeira"]], "serraria": [[0.0, 0.0, 5.8, 3.8, "concreto"], [0.0, 0.0, 1.2, 2.6, "metal"]],
	"clareira": [], "trincheira": [], "ruina": [[0.0, 0.0, 5.9, 4.9, "concreto"]]}
## Construções fora dos pontos, sempre aos pares: tipo e quantos pares por tamanho de mapa (até 300, até 400 e mais de 400 m de meia largura).
const EXTRAS := {"torre": [3, 4, 7], "vala": [3, 4, 7], "casebre": [4, 7, 8]}
## Lugares iguais aos dos pontos, sem bandeira, também aos pares e por tamanho: preenchem a mata entre um ponto e outro.
const LONE := [2, 3, 4]
const SITE_GROUND := {"cabana": "terra", "serraria": "terra", "clareira": "grama", "trincheira": "terra", "ruina": "brita"}

static var light := false       ## celular e tablet: menos geometria e sem sombras; o mapa é o mesmo
var half := 85.0
var map_seed := 0
var bases: Array = [Vector2(0, 70), Vector2(0, -70)]
var flags: Array = []           ## [{id, name, pos}]
var sites: Array = []           ## lugares montados: os dos pontos e as cópias sem bandeira, que mantêm o terreno espelhado
var axis := Vector2(0, 1)       ## do centro para o spawn azul
var relief := 6.5
var wood := 1.0
const CHUNK := 45.0             ## a mata é desenhada em blocos, para descartar o que está fora da tela
var mode := "estande"
var place := "mata"
var city: City
var clima: Clima
var _crowns := {}               ## bloco de 24 m -> [centro, raio, meia altura] das copas: só tapam o sol
var spread := 21.0               ## o time nasce até isto para cada lado do centro do spawn, m
var paper: StaticBody3D
var paper_dist := 50.0
var flag: Node3D
var obstacles: Array = []       ## para a navegação e os abrigos dos bots
var builds: Array = []          ## [Build]
var _zone := {}                 ## célula de 24 m -> construções que mexem no terreno ou no piso dali
var posts: Array = []           ## postos de tiro nas construções, para os bots
var _forts := {}                ## barricadas, por célula de 8 m e vizinhas
var _cloth: Array = []
var _floors: Array = []           ## [{c, half, yaw, kind}]
var _cover := FastNoiseLite.new() ## onde o chão é grama, folha seca ou terra
var _hills := FastNoiseLite.new()
var _mats := {}

## Terreno, sem as trincheiras.
func land(x: float, z: float) -> float:
	if mode == "estande" or city:
		return 0.0
	# plano junto aos pontos e aos spawns
	var k := 1.0
	var p := Vector2(x, z)
	for f in sites:
		var d: float = p.distance_squared_to(f.pos)
		if d < pow(flag_r + 21.0, 2):
			k *= smoothstep(flag_r + 5.0, flag_r + 21.0, sqrt(d))
	for b: Vector2 in bases:
		var d := p.distance_squared_to(b)
		if d < 1225.0:
			k *= smoothstep(16.0, 35.0, sqrt(d))
	var h := (_n(x, z) * relief + _n(x * 4.0, z * 4.0) * 0.4) * k if k > 0.0 else 0.0
	for b: Build in _zone.get(Vector2i(floori(p.x / 24.0), floori(p.y / 24.0)), []):
		var r: float = Build.PAD[b.kind]
		var d := p.distance_squared_to(b.c)
		if d < (r + 10.0) * (r + 10.0):
			h = lerpf(b.y0, h, smoothstep(r, r + 10.0, sqrt(d)))
	return h

## Chão do mapa, já com as trincheiras.
func height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var h := land(x, z)
	for b: Build in _zone.get(Vector2i(floori(p.x / 24.0), floori(p.y / 24.0)), []):
		if not b.path.is_empty():
			h -= b.depth(p)
	return h

## Piso em que fica quem está em p, na altura y: chão, andar, escada ou plataforma.
func floor_y(p: Vector2, y: float) -> float:
	var h := height(p.x, p.y)
	for b: Build in _zone.get(Vector2i(floori(p.x / 24.0), floori(p.y / 24.0)), []):
		if not b.decks.is_empty() and b.near(p):
			h = maxf(h, b.deck(p, y)[0])
	return h

## Em que se pisa no ponto p, com os pés na altura y.
func surface(p: Vector2, y := -1000.0) -> String:
	for b: Build in _zone.get(Vector2i(floori(p.x / 24.0), floori(p.y / 24.0)), []):
		if not b.near(p):
			continue
		if b is Casa and b.open() and b.holds(p, -0.2) and y < 1.0 and b.type != "patio":
			return "concreto"
		var d := b.deck(p, y)
		if d[0] > y - 0.5:
			return d[1]
		if not b.path.is_empty():
			var h := b.depth(p)
			if h > 0.05:
				return "madeira" if h > Build.DEPTH - 0.02 else "terra"
	for f in _floors:
		var d: Vector2 = (p - f.c).rotated(f.yaw)
		if absf(d.x) <= f.half.x and absf(d.y) <= f.half.y:
			return f.kind
	return ground_kind(p)

func ground_kind(p: Vector2) -> String:
	if mode == "estande":
		return "grama"
	if city:
		return city.kind_at(p)
	for f in sites:
		if p.distance_squared_to(f.pos) < 144.0:
			return SITE_GROUND[f.kind]
	var n := _cover.get_noise_2d(p.x, p.y) + _cover.get_noise_2d(-p.x, -p.y)
	return "grama" if n > 0.16 else ("terra" if n < -0.24 else "folhas")

## Piso construído, rente ao chão: só aparência e som, não muda a colisão nem os caminhos.
func _floor(c: Vector2, half: Vector2, yaw: float, kind: String) -> void:
	for s: float in ([1.0, -1.0] if mode == "mata" and c.length_squared() > 0.01 else [1.0]):
		var f := {"c": c * s, "half": half, "yaw": yaw, "kind": kind}
		_floors.append(f)
		var k := Kit.new()
		var rng := RandomNumberGenerator.new()      # não mexe no sorteio do mapa
		rng.seed = hash([map_seed, roundi(c.x * 10.0), roundi(c.y * 10.0)])
		match kind:
			"madeira":
				var n := ceili(half.x * 2.0 / 0.24)
				var w := half.x * 2.0 / n
				for i in n:
					k.box(Vector3(w - 0.02, 0.05, half.y * 2.0 - rng.randf() * 0.12), Vector3(-half.x + (i + 0.5) * w, 0.015, 0), Color("8a6a45").darkened(rng.randf() * 0.25))
			"metal":
				k.box(Vector3(half.x * 2.0, 0.04, half.y * 2.0), Vector3(0, 0.01, 0), Color("7d868c"))
				for i in int(half.x / 0.2):
					k.box(Vector3(0.05, 0.05, half.y * 2.0 - 0.1), Vector3(-half.x + 0.2 + i * 0.4, 0.012, 0), Color("98a2a8"))
			"concreto":
				var n := Vector2i(ceili(half.x / 1.2), ceili(half.y / 1.2))
				var w := half * 2.0 / Vector2(n)
				for i in n.x:
					for j in n.y:
						k.box(Vector3(w.x - 0.03, 0.05, w.y - 0.03), Vector3(-half.x + (i + 0.5) * w.x, 0.01 + rng.randf() * 0.012, -half.y + (j + 0.5) * w.y), Color("8d8d86").darkened(rng.randf() * 0.2))
			_:
				k.box(Vector3(half.x * 2.0, 0.03, half.y * 2.0), Vector3(0, 0.0, 0), Color("6f6c66"))
				for i in int(half.x * half.y * (6.0 if light else 16.0)):
					var z := rng.randf_range(0.05, 0.13)
					k.box(Vector3(z, 0.05, z * rng.randf_range(0.6, 1.0)), Vector3(rng.randf_range(-half.x, half.x), 0.01, rng.randf_range(-half.y, half.y)), Color("8b877e").lightened(rng.randf() * 0.25).darkened(rng.randf() * 0.35))
		var mi := k.node(self, "", false)
		mi.position = Vector3(f.c.x, height(f.c.x, f.c.y), f.c.y)
		mi.rotation.y = yaw
		mi.visibility_range_end = 90.0 if light else SIGHT[place]

## Ruído igual em p e -p.
func _n(x: float, z: float) -> float:
	return (_hills.get_noise_2d(x, z) + _hills.get_noise_2d(-x, -z)) * 0.7

func mat(c: Color, rough := 0.95) -> StandardMaterial3D:
	if not _mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		_mats[c] = m
	return _mats[c]

func build(which: String, bbs: BBManager, rng_seed: int, opt := {}) -> void:
	mode = which
	map_seed = rng_seed
	seed(rng_seed)
	_hills.seed = rng_seed
	_hills.frequency = 0.012
	_cover.seed = rng_seed + 1
	_cover.frequency = 0.022
	ZONE_R = 30.0
	if opt.get("mode", "") == "sequencia":
		flag_r = CHAIN_R.get(opt.get("place", ""), CHAIN_R.mata)
	if mode == "mata":
		if opt.get("place", "") in ["cidade", "fabrica"]:
			place = opt.place
			_plan_city(opt, bbs)
		else:
			_plan(opt)
		Nav.LIM = int(half) - 1
	clima = Clima.new()
	add_child(clima)
	clima.bbs = bbs
	clima.light(self, "sol" if mode == "estande" else Clima.pick(opt, rng_seed))
	if city:
		city.raise()
		clima.dress()
		randomize()
		return
	_ground()
	if mode == "estande":
		_range(bbs)
	else:
		_forest(bbs)
	clima.dress()
	randomize()

## Cidade ou fábrica. Num mapa pequeno, nem todo traçado dá um caminho de cinco zonas: sorteia outro; em último caso, um maior.
func _plan_city(opt: Dictionary, bbs: BBManager) -> void:
	for i in 24:
		builds.clear()
		_zone.clear()
		city = Factory.new(self, bbs) if place == "fabrica" else City.new(self)
		city.plan(opt if i < 16 else opt.merged({"map": "medio"}, true))
		if opt.get("mode", "") != "sequencia" or flags.size() == 5:
			return

## Sorteia as medidas do mapa: tamanho, direção dos spawns, pontos e vegetação.
func _plan(opt: Dictionary) -> void:
	var pick := func(d: Dictionary, k: String) -> String: return k if d.has(k) else d.keys().pick_random()
	var size: String = opt.get("map", "")
	var sz: Array = SIZES[size if SIZES.has(size) else DRAWN.pick_random()]
	half = randf_range(sz[0], sz[1])
	wood = WOODS[pick.call(WOODS, opt.get("wood", ""))]
	relief = randf_range(RELIEF[0], RELIEF[1])
	axis = Vector2(0, 1).rotated(randf_range(-BASE_TURN, BASE_TURN))
	var b := axis * (half - BASE_IN) / maxf(absf(axis.y), absf(axis.x))
	bases = [b, -b]
	var a := axis.orthogonal() * half * randf_range(SITE_SIDE[0], SITE_SIDE[1]) * (1.0 if randf() < 0.5 else -1.0) + axis * randf_range(-SITE_SHIFT, SITE_SHIFT)
	a = a.round()                    # as construções pousam na malha de 1 m dos caminhos
	var kinds := SITES.keys()
	kinds.shuffle()
	var at := [a, Vector2.ZERO, -a]
	var turn := 0
	if opt.get("mode", "") == "sequencia":
		at = chain(_anywhere(), SITE_GAP)
		if at.is_empty():                # não acontece nas medidas atuais; fica o traçado antigo, com uma zona entre cada par
			at = [a * 0.5 + b * 0.5, a * 0.5]
		set_chain(at[0], at[1], kinds.slice(0, 3).map(func(k: String) -> String: return SITES[k]), kinds)
		_raise(flags[2].kind, flags[2].pos, randi() % 4, flags[2])
		for i in 2:
			turn = randi() % 4
			_raise(flags[i].kind, flags[i].pos, turn, flags[i])
			_raise(flags[i].kind, flags[4 - i].pos, turn + 2, flags[4 - i])
	else:
		_three(at, kinds, opt.get("mode", "") == "dominio")
	# pares fora dos pontos
	var step := 0 if half < 300.0 else (1 if half < 400.0 else 2)
	for n in LONE[step]:
		for i in 60:
			var p := (Vector2(randf_range(-1, 1), randf_range(-1, 1)) * (half - 30.0)).round()
			if p.length() < 60.0 or bases.any(func(q: Vector2) -> bool: return p.distance_to(q) < ZONE_R + 24.0) or sites.any(func(f: Dictionary) -> bool: return p.distance_to(f.pos) < 75.0):
				continue
			var kind: String = kinds[(n + 3) % kinds.size()]
			turn = randi() % 4
			for m: int in [0, 1]:
				var f := {"name": SITES[kind], "kind": kind, "pos": p * (1 - 2 * m), "turn": 0.0, "pole": p * (1 - 2 * m), "lone": m == 0}
				sites.append(f)
				_raise(kind, f.pos, turn + 2 * m, f)
			break
	var list := []
	for k: String in EXTRAS:
		for i in EXTRAS[k][step]:
			list.append(k)
	for k: String in list:
		for i in 60:
			var p := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * (half - 24.0)
			p = p.round()
			var ok := p.length() > 24.0
			for q: Vector2 in bases:
				ok = ok and p.distance_to(q) > ZONE_R + 14.0
			for f in sites:
				ok = ok and p.distance_to(f.pos) > (44.0 if f.has("id") else 36.0)
			for q: Build in builds:
				ok = ok and p.distance_to(q.c) > 34.0
			if ok:
				turn = randi() % 4
				_raise(k, p, turn, {})
				_raise(k, -p, turn + 2, {})
				break

## Os três lugares dos outros modos, montados; no Domínio, em triângulo.
func _three(at: Array, kinds: Array, tri: bool) -> void:
	if tri:
		at = _triangle(at)
	set_flags(at, [SITES[kinds[0]], SITES[kinds[1]]], kinds)
	var turn := randi() % 4
	_raise(flags[1].kind, flags[1].pos, turn, flags[1])
	if flags[1].pos != Vector2.ZERO:
		_raise(flags[1].kind, -flags[1].pos, turn + 2, twin(flags[1]))
	turn = randi() % 4
	_raise(flags[0].kind, flags[0].pos, turn, flags[0])
	_raise(flags[0].kind, flags[2].pos, turn + 2, flags[2])      # cada time vê o seu ponto do mesmo jeito
	if flags[2].pos != -flags[0].pos:
		_raise(flags[0].kind, -flags[0].pos, turn + 2, twin(flags[0]))
		_raise(flags[0].kind, -flags[2].pos, turn, twin(flags[2]))

## Dominação em sequência: cinco zonas, de A (perto do Azul) a E (perto do Amarelo). C fica no centro e D e E são B e A
## giradas 180 graus, como o terreno: o caminho é igual para os dois times. names e kinds: de A, de B e de C.
func set_chain(a: Vector2, b: Vector2, names: Array, kinds: Array) -> void:
	flags = []
	var at := [a, b, Vector2.ZERO, -b, -a]
	for i in 5:
		var k := mini(i, 4 - i)
		flags.append({"id": "ABCDE"[i], "name": names[k], "kind": kinds[k], "pos": at[i], "turn": 0.0, "pole": at[i], "flip": i > 2})
	sites = flags.duplicate()

## Lugares soltos na mata para as zonas A e B.
func _anywhere() -> Array:
	var o := []
	for i in 260:
		var p := (Vector2(randf_range(-1, 1), randf_range(-1, 1)) * (half - 28.0)).round()
		if p.distance_to(bases[0]) <= p.distance_to(bases[1]):
			o.append(p)
	return o

## Sorteia A e B entre os lugares dados, de modo que as cinco zonas formem um caminho: a seguinte é sempre a mais próxima
## das que faltam, os trechos têm tamanhos parecidos, sem curva fechada, e cada zona fica mais longe da base que a anterior.
## gap: distância mínima entre duas zonas, m. Devolve [A, B], ou [] se nada serve.
func chain(from: Array, gap: float) -> Array:
	var base: Vector2 = bases[0]
	var near: float = ZONE_R + flag_r + 1.0
	for ease: float in [0.0, 0.5, 1.0]:      # mapas pequenos: as zonas ficam mais juntas e o caminho pode ser menos regular
		var g := gap * (1.0 - 0.18 * ease)
		var long := half * (0.72 + 0.2 * ease)
		var o := []
		for b: Vector2 in from:
			var lb := b.length()
			var db := b.distance_to(base)
			if lb < g or lb > long or db > b.distance_to(-base) + 0.5 or db < near:
				continue
			for a: Vector2 in from:
				var la := a.distance_to(b)
				var da := a.distance_to(base)
				if la < g or la > long or maxf(la, lb) > minf(la, lb) * (1.7 + 0.7 * ease) or da < near or da > half * 0.85:
					continue
				if a.length() < maxf(la * (1.15 - 0.15 * ease), lb) or a.distance_to(-b) < maxf(la, lb) or da > db - 6.0 + 5.0 * ease:
					continue
				if absf((b - a).angle_to(-b)) > 1.75 + 0.3 * ease or a.distance_to(-base) < da * (1.2 - 0.1 * ease):
					continue
				o.append([a, b])
		if not o.is_empty():
			return o.pick_random()
	return []

## Bandeiras A, B e C nos lugares dados. O terreno é igual a si mesmo girado 180 graus, então o que não cai sobre
## outra bandeira ganha uma cópia sem bandeira do outro lado.
func set_flags(at: Array, names: Array, kinds: Array) -> void:
	flags = []
	for i in 3:
		flags.append({"id": "ABC"[i], "name": names[i % 2], "kind": kinds[i % 2], "pos": at[i], "turn": 0.0, "pole": at[i], "flip": i == 2})
	sites = flags.duplicate()
	for f in flags:
		if not flags.any(func(q: Dictionary) -> bool: return q.pos == -f.pos):
			sites.append({"name": f.name, "kind": f.kind, "pos": -f.pos, "turn": 0.0, "pole": -f.pos})

func twin(f: Dictionary) -> Dictionary:
	return sites.filter(func(q: Dictionary) -> bool: return q.pos == -f.pos)[0]

## O que precisa ser montado uma vez só: a cópia girada sai sozinha.
func prime() -> Array:
	var lone := sites.filter(func(f: Dictionary) -> bool: return f.get("lone", false))
	if flags.size() == 5:
		return [flags[2], flags[0], flags[1]] + lone
	var o := [flags[1], flags[0]]
	if flags[2].pos != -flags[0].pos:
		o.append(flags[2])
	return o + lone

## Domínio: pontos sorteados em triângulo. A fica do lado do Azul e C é o reflexo dele do lado do Amarelo; B, o do meio,
## fica à mesma distância das duas bases. Assim, em linha reta, cada time tem as mesmas três distâncias.
func _triangle(old: Array) -> Array:
	var side := axis.orthogonal()
	var deep: float = bases[0].length()
	for i in 400:
		var t := randf_range(-0.24, 0.24) * half
		var u := randf_range(-0.65, 0.65) * half
		var v := randf_range(0.28, 0.6) * deep
		t = 0.0 if absf(t) < SITE_GAP * 0.5 else t
		u = 0.0 if absf(u) < SITE_GAP * 0.5 else u
		var a := (side * u + axis * v).round()
		var b := (side * t).round()
		var c := -a if u == 0.0 else (side * u - axis * v).round()
		var own := a.distance_to(bases[0])
		if absf(u - t) < half * 0.15 or maxf(absf(a.x), absf(a.y)) > half - 28.0 or maxf(absf(c.x), absf(c.y)) > half - 28.0 \
				or own < ZONE_R + 22.0 or own > a.distance_to(bases[1]) * 0.75 or own > b.distance_to(bases[0]) - 6.0:
			continue
		var all := [a, -a, b, -b, c, -c]
		var ok := true
		for j in 6:
			for k in j:
				ok = ok and (all[j] == all[k] or all[j].distance_to(all[k]) >= SITE_GAP)
		if ok:
			return [a, b, c]
	return old

## Reserva o lugar de uma construção. Tem de vir antes do relevo: o terreno em volta fica plano.
func _raise(kind: String, at: Vector2, turn: int, f: Dictionary) -> void:
	if not f.is_empty():
		f.turn = turn * PI * 0.5
		f.pole = f.pos + (Vector2.ZERO if kind == "clareira" else Vector2(0, -6.5)).rotated(-f.turn)
	if kind == "clareira":              # duas torres, uma de cada lado do círculo
		for s: int in [0, 2]:
			_raise("torre", at + Vector2(-13, 0).rotated(-(turn + s) * PI * 0.5).round(), turn + s + 1, {})
		return
	var b := Build.new(self, kind, at, posmod(turn, 4))
	b.y0 = land(at.x, at.y)
	register(b)

func register(b: Build) -> void:
	builds.append(b)
	var at := b.c
	var r: float = Build.PAD[b.kind] + 10.0
	for i in range(floori((at.x - r) / 24.0), floori((at.x + r) / 24.0) + 1):
		for j in range(floori((at.y - r) / 24.0), floori((at.y + r) / 24.0) + 1):
			_zone[Vector2i(i, j)] = _zone.get(Vector2i(i, j), []) + [b]

## No computador, construções e abrigos só são desenhados até aqui, m. Na cidade e na fábrica as ruas não deixam ver mais que uns 35 m.
const SIGHT := {"mata": 245.0, "cidade": 160.0, "fabrica": 160.0}
const PATCH := 40                ## o chão é dividido em blocos de tantas células de lado, para não desenhar o que está fora da tela

func _ground() -> void:
	var n := 2 if mode == "estande" else int(half * 0.85)
	var step := half * 2.0 / (n - 1)
	var base := Color(0.17, 0.23, 0.10) if mode == "estande" else Color.BLACK
	var v := PackedVector3Array()
	var c := PackedColorArray()
	v.resize(n * n)
	c.resize(n * n)
	for j in n:
		for i in n:
			var x := -half + i * step
			var z := -half + j * step
			if mode == "mata":
				base = GROUND[ground_kind(Vector2(x, z))]
			c[j * n + i] = base.lightened(randf() * 0.10).lerp(Color(0.22, 0.31, 0.15), randf() * 0.2 if mode == "mata" else 0.0)
			v[j * n + i] = Vector3(x, land(x, z), z)
	# a malha do chão é recortada no contorno das trincheiras e continua pelas paredes e pelo fundo
	var near := {}                       # célula -> contorno da trincheira que pode passar por ela
	var cut: Array = []
	var dug: Array = []
	for b: Build in builds:
		if b.path.is_empty():
			continue
		var e: PackedVector2Array = b.outline()
		dug.append_array(b.dig(e))
		for i in range(maxi(0, floori((b.c.x - 18.0 + half) / step)), mini(n - 2, ceili((b.c.x + 18.0 + half) / step)) + 1):
			for j in range(maxi(0, floori((b.c.y - 18.0 + half) / step)), mini(n - 2, ceili((b.c.y + 18.0 + half) / step)) + 1):
				near[j * n + i] = e
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	var body := StaticBody3D.new()
	body.set_meta("kind", "chao")
	for pj in range(0, n - 1, PATCH):
		for pi in range(0, n - 1, PATCH):
			var wi := mini(PATCH, n - 1 - pi) + 1
			var wj := mini(PATCH, n - 1 - pj) + 1
			var pv := PackedVector3Array()
			var pn := PackedVector3Array()
			var pc := PackedColorArray()
			var ix := PackedInt32Array()
			for j in range(pj, pj + wj):
				var a := j * n + pi
				pv.append_array(v.slice(a, a + wi))
				pc.append_array(c.slice(a, a + wi))
				var up := maxi(j - 1, 0)
				var down := mini(j + 1, n - 1)
				for i in range(pi, pi + wi):
					var l := maxi(i - 1, 0)
					var r := mini(i + 1, n - 1)
					pn.append(Vector3((v[j * n + l].y - v[j * n + r].y) / ((r - l) * step), 1.0, (v[up * n + i].y - v[down * n + i].y) / ((down - up) * step)).normalized())
			for j in wj - 1:
				for i in wi - 1:
					var a := j * wi + i
					var cell := (pj + j) * n + pi + i
					if near.has(cell):
						var o := Vector2(v[cell].x, v[cell].z)
						for t: Array in [[0, 1, 2], [1, 3, 2]]:
							var tri := PackedVector2Array()
							for k: int in t:
								tri.append(o + Vector2(k & 1, k >> 1) * step)
							if Geometry2D.intersect_polygons(tri, near[cell]).is_empty():
								for k: int in t:
									ix.append(a + (k & 1) + (k >> 1) * wi)
								continue
							for q: PackedVector2Array in Geometry2D.clip_polygons(tri, near[cell]):
								var it := Geometry2D.triangulate_polygon(q)
								for k in range(0, it.size(), 3):
									cut.append(Build._up([_at(q[it[k]]), _at(q[it[k + 1]]), _at(q[it[k + 2]])], Vector3.UP))
						continue
					ix.append_array([a, a + 1, a + wi, a + 1, a + wi + 1, a + wi])
			if not ix.is_empty():
				_patch(pv, pn, pc, ix, m, body)
	# bordas e interior das trincheiras, à parte
	if not cut.is_empty() or not dug.is_empty():
		var grass := cut.size()
		cut.append_array(dug)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in cut.size():
			for q: Vector3 in cut[i]:
				st.set_color(GROUND[ground_kind(Vector2(q.x, q.z))].lightened(0.05).lerp(Color(0.22, 0.31, 0.15), 0.1) if i < grass else GROUND["terra"].darkened(0.15))
				st.add_vertex(q)
		st.generate_normals()
		var a := st.commit_to_arrays()
		var ix := PackedInt32Array(range(cut.size() * 3))
		_patch(a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_COLOR], ix, m, body)
	add_child(body)

func _patch(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, ix: PackedInt32Array, m: Material, body: StaticBody3D) -> MeshInstance3D:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = ix
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	add_child(mi)
	if body:
		var cs := CollisionShape3D.new()
		cs.shape = mesh.create_trimesh_shape()
		body.add_child(cs)
	return mi

func _at(p: Vector2) -> Vector3:
	return Vector3(p.x, land(p.x, p.y), p.y)

func box(size: Vector3, pos: Vector3, color: Color, kind := "", parent: Node3D = self) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat(color)
	mi.mesh = bm
	if kind == "":
		mi.position = pos
		parent.add_child(mi)
		return mi
	var b := StaticBody3D.new()
	b.set_meta("kind", kind)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	b.add_child(mi)
	b.position = pos
	parent.add_child(b)
	return b

func label(text: String, pos: Vector3, size := 0.012) -> void:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = size
	l.font_size = 64
	l.outline_size = 14
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = pos
	add_child(l)

# ---------- ESTANDE ----------
func _range(bbs: BBManager) -> void:
	# O jogador fica em z = +75 e atira para -Z.
	box(Vector3(6, 0.9, 0.1), Vector3(0, 0.45, 74.2), Color(0.45, 0.33, 0.2), "madeira")
	for d in range(20, 121, 10):
		var x := -d * (0.42 - (d - 20) * 0.0036)   # separadas em ângulo, para não se cobrirem
		_plate(Vector3(x, 1.3, 75.0 - d), 0.15, d)
		_plate(Vector3(x + 1.2, 1.1, 75.0 - d), 0.075, d)
		label("%d m" % d, Vector3(x + 0.5, 1.95, 75.0 - d), 0.004 + d * 0.00006)
		box(Vector3(24, 0.02, 0.08), Vector3(0, 0.01, 75.0 - d), Color(0.75, 0.75, 0.7))
	box(Vector3(60, 7, 2), Vector3(0, 3.5, -62), Color(0.36, 0.29, 0.19), "chao")
	# silhuetas
	for d in [35, 55, 75]:
		box(Vector3(0.45, 1.0, 0.04), Vector3(6, 0.95, 75.0 - d), Color(0.3, 0.33, 0.2), "madeira")
		box(Vector3(0.2, 0.24, 0.04), Vector3(6, 1.6, 75.0 - d), Color(0.3, 0.33, 0.2), "madeira")
		label("silhueta %d m" % d, Vector3(6, 2.1, 75.0 - d), 0.005)
	_flag(Vector3(3.5, 0, 45))
	# para experimentar: um trecho de cada piso à direita e uma moita com silhueta atrás
	_floor(Vector2(0, 76), Vector2(2.0, 1.4), 0.0, "concreto")
	for i in 3:
		_floor(Vector2(4.2 + i * 3.2, 76), Vector2(1.5, 1.4), 0.0, ["brita", "madeira", "metal"][i])
		label(["brita", "madeira", "metal"][i], Vector3(4.2 + i * 3.2, 0.35, 77.6), 0.003)
	var bush: Array[Transform3D] = []
	for q: Vector3 in [Vector3(14.6, 0.8, 75.5), Vector3(15.9, 0.6, 76.3), Vector3(9.0, 1.1, 63.0), Vector3(10.6, 0.8, 62.4)]:
		var r := q.y / 0.75
		bush.append(Transform3D(Basis(Vector3.UP, q.x).scaled(Vector3.ONE * r), q))
		bbs.add_leaf(q, r)
	_multi(_leaf_cluster(), Color(0.20, 0.32, 0.12), bush, 0.2, true)
	box(Vector3(0.45, 1.0, 0.04), Vector3(13.5, 0.95, 57.0), Color(0.3, 0.33, 0.2), "madeira")
	label("silhueta atrás da moita, %d m" % roundi(Vector2(13.5, 18.0).length()), Vector3(13.5, 2.6, 57.0), 0.005)
	set_paper(paper_dist)

func _plate(p: Vector3, radius: float, d: int) -> void:
	var b := StaticBody3D.new()
	b.set_meta("kind", "aco")
	b.set_meta("nome", "placa %d cm a %d m" % [roundi(radius * 200), d])
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = 0.01
	c.radial_segments = 24
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.92, 0.55, 0.12) if radius > 0.1 else Color(0.9, 0.9, 0.9)
	c.material = m
	mi.mesh = c
	mi.rotation_degrees.x = 90
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = 0.01
	cs.shape = sh
	cs.rotation_degrees.x = 90
	b.add_child(mi)
	b.add_child(cs)
	b.position = p
	add_child(b)
	box(Vector3(0.04, p.y - radius, 0.04), Vector3(p.x, (p.y - radius) * 0.5, p.z - 0.04), Color(0.3, 0.3, 0.3))

func swing(plate: Node3D, energy: float) -> void:
	var tw := create_tween()
	var a := clampf(energy * 0.9, 0.08, 0.7)
	tw.tween_property(plate, "rotation:x", -a, 0.05)
	tw.tween_property(plate, "rotation:x", a * 0.5, 0.16)
	tw.tween_property(plate, "rotation:x", 0.0, 0.2)

func set_paper(d: float) -> void:
	paper_dist = d
	if is_instance_valid(paper):
		paper.free()
	paper = box(Vector3(1.4, 1.4, 0.01), Vector3(0, 1.5, 75.0 - d), Color(0.93, 0.92, 0.86), "papel") as StaticBody3D
	for r in [0.6, 0.45, 0.3, 0.15, 0.05]:
		var mi := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = r - 0.006
		t.outer_radius = r + 0.006
		t.rings = 40
		t.ring_segments = 4
		t.material = mat(Color(0.12, 0.12, 0.12) if r > 0.05 else Color(0.8, 0.1, 0.1))
		mi.mesh = t
		mi.rotation_degrees.x = 90
		mi.scale.y = 0.2
		mi.position.z = 0.006
		paper.add_child(mi)

func hole(p: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.009
	s.height = 0.018
	s.radial_segments = 8
	s.rings = 4
	s.material = mat(Color(0.85, 0.05, 0.05))
	mi.mesh = s
	mi.position = paper.to_local(p) * Vector3(1, 1, 0) + Vector3(0, 0, 0.008)
	mi.set_meta("furo", true)
	paper.add_child(mi)

func _flag(p: Vector3) -> void:
	box(Vector3(0.04, 2.2, 0.04), p + Vector3(0, 1.1, 0), Color(0.8, 0.8, 0.8))
	flag = Node3D.new()
	flag.position = p + Vector3(0, 2.15, 0)
	add_child(flag)
	box(Vector3(0.02, 0.12, 0.9), Vector3(0, 0, -0.45), Color(0.95, 0.25, 0.1), "", flag)

## Fita de vento: aponta para onde o vento vai e levanta conforme a velocidade.
func update_flag(w: Vector3) -> void:
	if not is_instance_valid(flag):
		return
	var s := w.length()
	if s > 0.05:
		flag.rotation.y = lerp_angle(flag.rotation.y, atan2(-w.x, -w.z), 0.05)
	flag.rotation.x = lerpf(flag.rotation.x, -deg_to_rad(85.0 * exp(-s * 0.35)), 0.05)

# ---------- MATA ----------
func _multi(mesh: Mesh, color: Color, xf: Array[Transform3D], vary := 0.12, two_sided := false, far := 0.0) -> void:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	if two_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cells := {}
	for t in xf:
		var k := Vector2i(floori(t.origin.x / CHUNK), floori(t.origin.z / CHUNK))
		if not cells.has(k):
			cells[k] = []
		cells[k].append(t)
	for k: Vector2i in cells:
		var o := Vector3((k.x + 0.5) * CHUNK, 0, (k.y + 0.5) * CHUNK)
		var list: Array = cells[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			var t: Transform3D = list[i]
			mm.set_instance_transform(i, Transform3D(t.basis, t.origin - o))
			mm.set_instance_color(i, color.lightened(randf() * vary).darkened(randf() * vary))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.position = o
		if far > 0.0 and light:
			far = minf(far, 85.0) if not two_sided else 50.0
		if far > 0.0:
			mi.visibility_range_end = far + CHUNK      # além disso a neblina já esconde
		add_child(mi)

func _forest(bbs: BBManager) -> void:
	_fort()
	var leaf := _leaf_cluster()
	var t: Array[Transform3D] = []
	var c: Array[Transform3D] = []
	var bush: Array[Transform3D] = []
	var small: Array[Transform3D] = []
	var bodies := {}
	var lim := half - 4.0
	var area := pow(lim * 2.0, 2)
	for i in int(area * TREES * wood * 0.5):
		var x := randf_range(-lim, lim)
		var z := randf_range(-lim, lim)
		if _reserved(x, z, 0.8):
			continue
		var big := randf() < 0.45
		var rad := randf_range(0.2, 0.42) if big else randf_range(0.06, 0.16)
		var h := randf_range(13, 20) if big else randf_range(5, 9)
		var y := height(x, z) - 0.3
		for m: float in [1.0, -1.0]:
			var p := Vector3(x * m, y, z * m)
			t.append(Transform3D(Basis.from_scale(Vector3(rad, h, rad)), p + Vector3.UP * h * 0.5))
			if big:
				for k in 3:
					var w := randf_range(2.6, 3.8) * (1.0 - 0.18 * k)
					c.append(Transform3D(Basis.from_scale(Vector3(w, 0.9, w)), p + Vector3.UP * (h - k * 1.4)))
			else:
				small.append(Transform3D(Basis.from_scale(Vector3(1.5, 1.7, 1.5)), p + Vector3.UP * h))
			var cs := CollisionShape3D.new()
			var sh := CylinderShape3D.new()
			sh.radius = rad * 0.95
			sh.height = h
			cs.shape = sh
			cs.position = p + Vector3.UP * h * 0.5
			var key := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
			if not bodies.has(key):
				var sb := StaticBody3D.new()
				sb.set_meta("kind", "madeira")
				add_child(sb)
				bodies[key] = sb
			bodies[key].add_child(cs)
			obstacles.append({"c": Vector2(p.x, p.z), "r": rad})
	for i in int(area * BUSHES * wood * 0.5):
		var x := randf_range(-lim, lim)
		var z := randf_range(-lim, lim)
		if _reserved(x, z, -1.0):
			continue
		var tall := randf() < 0.38            # moitas altas quebram as linhas de visão longas
		var r := randf_range(1.0, 1.7) if tall else randf_range(0.45, 1.1)
		var y := height(x, z) + r * (0.75 if tall else 0.5)
		for m: float in [1.0, -1.0]:
			var p := Vector3(x * m, y, z * m)
			bush.append(Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * r), p))
			bbs.add_leaf(p, r)
	draw_trees(t, c, small, bush, leaf)
	# limites
	for s in [-1.0, 1.0]:
		for ax in 2:
			var w := StaticBody3D.new()
			w.set_meta("kind", "chao")
			w.set_meta("borda", true)          # invisível: não ergue a arma (Reach)
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = Vector3(1, 60, half * 2.0) if ax == 0 else Vector3(half * 2.0, 60, 1)
			cs.shape = sh
			w.add_child(cs)
			w.position = Vector3(s * (lim + 2.0), 0, 0) if ax == 0 else Vector3(0, 0, s * (lim + 2.0))
			add_child(w)

	_tape()

## Troncos, copas em taça das araucárias, copas das árvores finas e arbustos.
func draw_trees(t: Array[Transform3D], c: Array[Transform3D], small: Array[Transform3D], bush: Array[Transform3D], leaf: ArrayMesh) -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.75; trunk.bottom_radius = 1.0; trunk.height = 1.0
	trunk.radial_segments = 9; trunk.rings = 1
	var crown := CylinderMesh.new()          # copa em taça da araucária
	crown.top_radius = 1.0; crown.bottom_radius = 0.35; crown.height = 1.0
	crown.radial_segments = 10; crown.rings = 1
	var tuft := SphereMesh.new()
	tuft.radius = 1.0; tuft.height = 2.0; tuft.radial_segments = 7; tuft.rings = 4
	_multi(trunk, Color(0.30, 0.24, 0.19), t, 0.12, false, 200.0)
	_multi(crown, Color(0.13, 0.24, 0.13), c, 0.12, false, 200.0)
	_multi(tuft, Color(0.20, 0.33, 0.14), small, 0.12, false, 200.0)
	_multi(leaf, Color(0.20, 0.32, 0.12), bush, 0.2, true, 105.0)

	for q in c + small:
		var s := q.basis.get_scale()
		var k := Vector2i(floori(q.origin.x / 24.0), floori(q.origin.z / 24.0))
		if not _crowns.has(k):
			_crowns[k] = []
		_crowns[k].append([q.origin, s.x, maxf(s.y, 0.9)])

## A linha que sai de p na direção d (para cima) passa por uma copa?
func crown_hit(p: Vector3, d: Vector3) -> bool:
	if _crowns.is_empty():
		return false
	var done := {}
	var reach := 24.0 / maxf(d.y, 0.2)       # as copas acabam uns 22 m acima do chão
	var t := 0.0
	while t < reach:
		var c := p + d * t
		t += 8.0
		for i in 2:
			for j in 2:
				var k := Vector2i(floori((c.x + i * 8.0 - 4.0) / 24.0), floori((c.z + j * 8.0 - 4.0) / 24.0))
				if done.has(k):
					continue
				done[k] = true
				for q: Array in _crowns.get(k, []):
					var e := Vector3(q[1], q[2], q[1]) * 0.9
					var o: Vector3 = (p - q[0]) / e
					var n := (d / e).normalized()
					var s := -o.dot(n)
					if s > 0.0 and o.length_squared() - s * s < 1.0:
						return true
	return false

## Áreas livres: spawns, pontos e volta das barricadas.
func _reserved(x: float, z: float, m: float) -> bool:
	var p := Vector2(x, z)
	for b: Vector2 in bases:
		if p.distance_to(b) < 17.0:
			return true
	for f in sites:
		if p.distance_to(f.pos) < 7.0 + m:
			return true
	for b: Build in _zone.get(Vector2i(floori(x / 24.0), floori(z / 24.0)), []):      # PAD + 10 m cobre o que near() alcança
		if b.near(p) and b.holds(p, 1.2 + m):
			return true
	for o in _forts.get(Vector2i(floori(x / 8.0), floori(z / 8.0)), []):
		var d: float = o.half.x + 0.9 + m
		if p.distance_squared_to(o.c) < d * d:
			return true
	return false

## Fita vermelha e branca no limite da área de cada spawn.
func _tape() -> void:
	for t in 2:
		var k := Kit.new()
		var n := 56
		var last := Vector3.INF
		for i in n + 1:
			var p: Vector2 = bases[t] + Vector2.from_angle(i * TAU / n) * ZONE_R
			if maxf(absf(p.x), absf(p.y)) > half - 3.0:
				last = Vector3.INF
				continue
			var q := Vector3(p.x, height(p.x, p.y), p.y)
			k.box(Vector3(0.05, 1.25, 0.05), q + Vector3.UP * 0.62, Color("7a5a3a"))
			if last != Vector3.INF:
				for u in 6:
					var a := last.lerp(q, u / 6.0) + Vector3.UP * (1.08 - 0.10 * sin(PI * u / 6.0))
					var b := last.lerp(q, (u + 1) / 6.0) + Vector3.UP * (1.08 - 0.10 * sin(PI * (u + 1) / 6.0))
					var c := Color("e0241c") if u % 2 == 0 else Color("f2f2ee")
					var h := Vector3.UP * 0.09
					k.quad(a, a + h, b + h, b, c)
					k.quad(b, b + h, a + h, a, c)
			last = q
		k.node(self, "", false)

## Chão dos dois lados de um cover baixo, onde alguém se agacha.
func _tilt(c: Vector2, yaw: float, kind: int) -> Vector2:
	var d := Vector2(sin(yaw), cos(yaw)) * (1.03 if kind == 1 else 0.67)
	return Vector2(height(c.x + d.x, c.y + d.y), height(c.x - d.x, c.y - d.y))

## Barricadas e abrigos, espelhados para nenhum lado levar vantagem.
## kind: 0 tábuas, 1 tora, 2 sacos de areia, 3 parede de cabana.
func _place(x: float, z: float, half: float, tall: float, yaw: float, kind: int) -> void:
	for s in ([1.0, -1.0] if absf(z) + absf(x) > 0.1 else [1.0]):
		var c: Vector2 = Vector2(x, z) * s
		var y := height(c.x, c.y)
		var b: Node3D
		var h := tall
		var low := h < 1.5
		if low:                           # em ladeira, tapa também quem se agacha do lado mais alto
			var g := _tilt(c, yaw, kind)
			if s > 0.0 and absf(g.x - g.y) > OVER - COVER:      # a cópia espelhada usa o mesmo giro
				# ladeira forte: gira até os dois lados ficarem quase no mesmo nível
				var turn := yaw
				for a: float in [0.2, -0.2, 0.4, -0.4, 0.6, -0.6, 0.8, -0.8, 1.0, -1.0]:
					var q := _tilt(c, turn + a, kind)
					if absf(q.x - q.y) < absf(g.x - g.y):
						g = q
						yaw = turn + a
					if absf(g.x - g.y) <= OVER - COVER:
						break
			var y1 := maxf(g.x, g.y) - y
			var y2 := minf(g.x, g.y) - y
			h = maxf(COVER, minf(COVER + y1, OVER + y2))
		if kind == 1:
			h += 0.12                     # a tora fica um pouco enterrada
		var thick: float = [0.16, h, 0.5, 0.22][kind]
		if kind == 1:
			b = _log(half, h * 0.5, Vector3(c.x, y + h * 0.5 - 0.12, c.y))
		else:
			b = StaticBody3D.new()
			b.set_meta("kind", "madeira")
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = Vector3(half * 2.0, h + 0.8, thick)
			cs.shape = sh
			b.add_child(cs)
			var k := Kit.new()              # uma malha por barricada
			var w := Color("9a7a52") if kind == 0 else (Color("b0a47c") if kind == 2 else Color("8a7a66"))
			k.box(sh.size, Vector3.ZERO, w)
			var top := h * 0.5 + 0.4
			if kind == 0:
				for e in [-0.42, 0.42]:
					k.box(Vector3(0.12, h + 0.3, 0.3), Vector3(e * half * 2.0, 0.25, 0.0), w.darkened(0.25))
			elif kind == 2:
				for q in int(h / 0.24):
					k.box(Vector3(half * 2.0 + 0.06, 0.05, 0.56), Vector3(0, top - 0.24 - q * 0.24, 0), w.darkened(0.22))
			else:
				for q in 4:
					k.box(Vector3(half * 2.0 + 0.04, 0.05, thick + 0.05), Vector3(0, top - 0.3 - q * 0.55, 0), w.darkened(0.3))
			var mi := k.node(b)
			mi.visibility_range_end = 110.0 if light else SIGHT[place]
			b.position = Vector3(c.x, y + h * 0.5 - 0.4, c.y)
			add_child(b)
		b.rotation.y = yaw
		b.set_meta("tapa", true)          # segura o som (Sfx)
		var o := {"c": c, "half": Vector2(half, (h * 0.5 if kind == 1 else thick * 0.5)), "n": Vector2(sin(yaw), cos(yaw)), "low": low, "tier": 2 if kind >= 2 else 3}
		obstacles.append(o)
		var cell := Vector2i(floori(c.x / 8.0), floori(c.y / 8.0))
		for i in range(-1, 2):
			for j in range(-1, 2):
				_forts.get_or_add(cell + Vector2i(i, j), []).append(o)

## Barricadas soltas em volta de cada ponto: [dx, dz, meia largura, altura, giro, tipo]. As construções estão em build.gd.
const PIECES := {
	"cabana": [[-8.5, 3.0, 1.6, 1.1, 1.5, 2], [8.5, -3.0, 1.6, 1.1, 1.5, 2], [6.5, 8.5, 1.6, 0.95, 0.3, 1], [-6.5, -8.5, 1.6, 0.95, 0.3, 1]],
	"serraria": [[-9.0, 5.5, 2.4, 0.95, 0.3, 1], [9.0, -5.5, 2.4, 0.95, 0.3, 1], [4.0, 8.0, 1.8, 2.1, 0.1, 0], [-4.0, -8.0, 1.8, 2.1, 0.1, 0],
		[-10.5, -2.0, 1.6, 1.1, 1.5, 2], [10.5, 2.0, 1.6, 1.1, 1.5, 2]],
	"clareira": [[5.0, 5.0, 1.6, 1.1, 0.78, 2], [-5.0, 5.0, 1.6, 1.1, -0.78, 2], [-5.0, -5.0, 1.6, 1.1, 0.78, 2], [5.0, -5.0, 1.6, 1.1, -0.78, 2],
		[3.0, 12.0, 1.6, 2.1, 0.2, 0], [-3.0, -12.0, 1.6, 2.1, 0.2, 0]],
	"trincheira": [[-7.0, 4.0, 1.9, 1.1, 0.12, 2], [7.0, -4.0, 1.9, 1.1, 0.12, 2], [0.0, 6.5, 1.8, 2.1, 0.1, 0], [0.0, -6.5, 1.8, 2.1, 0.1, 0]],
	"ruina": [[-9.0, -1.0, 1.6, 0.9, 1.2, 1], [9.0, 1.0, 1.6, 0.9, 1.2, 1], [0.0, 8.5, 1.6, 1.0, 0.1, 2], [0.0, -8.5, 1.6, 1.0, 0.1, 2]]}

func _site(f: Dictionary) -> void:
	var at: Vector2 = f.pos
	for q in FLOORS[f.kind]:
		_floor(at + Vector2(q[0], q[1]).rotated(-f.turn), Vector2(q[2], q[3]), f.turn, q[4])
	for q in PIECES[f.kind]:
		# no centro, cada peça já ganha a sua cópia espelhada
		if at == Vector2.ZERO and not (q[1] > 0.01 or absf(q[1]) <= 0.01 and q[0] > 0.0):
			continue
		var p := at + Vector2(q[0], q[1]).rotated(-f.turn)
		_place(p.x, p.y, q[2], q[3], q[4] + f.turn, q[5])

func _fort() -> void:
	for b: Build in builds:
		b.raise()
		if b.kind == "casebre":
			_floors.append({"c": b.c, "half": Vector2(2.9, 2.9), "yaw": b.yaw, "kind": "madeira"})
	for f in prime():
		_site(f)
	# proteção na saída do spawn
	var side := axis.orthogonal()
	var face := atan2(axis.x, axis.y)
	_floor(bases[0], Vector2(5.5, 4.0), face, "brita")
	_floor(bases[0] - axis * 8.5, Vector2(1.9, 1.4), face, "metal")
	_floor(bases[0] - axis * 8.5 + side * 6.0, Vector2(1.2, 2.6), face, "madeira")
	for u: float in [-21.0, -9.0, 3.0, 14.0, 25.0]:
		var p: Vector2 = bases[0] - axis * (15.0 - absf(u) * 0.25) + side * u
		if maxf(absf(p.x), absf(p.y)) < half - 6.0:
			_place(p.x, p.y, 1.6, 2.1, face, 0)
	# resto do mapa: malha com variação
	var m := ceili(half * 1.4 / 15.0)
	for i in range(-m, m + 1):
		for j in m + 1:
			var p := side * (i * 15.5 + randf_range(-5, 5)) + axis * (8.0 + j * 14.5 + randf_range(-4, 4))
			var free := randf() < 0.75 and maxf(absf(p.x), absf(p.y)) < half - 7.0 and p.distance_to(bases[0]) > 25.0
			for q in sites:
				if p.distance_to(q.pos) < 15.0:
					free = false
			for m2: float in [1.0, -1.0]:
				for b: Build in _zone.get(Vector2i(floori(p.x * m2 / 24.0), floori(p.y * m2 / 24.0)), []):
					if b.near(p * m2) and b.holds(p * m2, 3.0):
						free = false
			if free:
				var k := randi() % 3
				_place(p.x, p.y, randf_range(1.1, 1.9), [2.1, 0.9, 1.1][k], face + randf_range(-0.6, 0.6), k)

func _log(half: float, r: float, p: Vector3) -> Node3D:
	var b := StaticBody3D.new()
	b.set_meta("kind", "madeira")
	var n := Node3D.new()
	n.rotation.z = PI * 0.5
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r * 0.98
	c.bottom_radius = r
	c.height = half * 2.0
	c.radial_segments = 16
	c.material = mat(Color("4d3d2e"))
	mi.mesh = c
	n.add_child(mi)
	b.add_child(n)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = half * 2.0
	cs.shape = sh
	cs.rotation.z = PI * 0.5
	b.add_child(cs)
	b.position = p
	add_child(b)
	return b

## Mastros e círculos de captura (Domínio e Dominação em sequência).
func add_flags() -> void:
	for f in flags:
		var p: Vector2 = f.pole
		var y := height(p.x, p.y)
		box(Vector3(0.07, 6.5, 0.07), Vector3(p.x, y + 3.25, p.y), Color("c9ccd0"))
		var c := box(Vector3(0.03, 1.1, 1.8), Vector3(p.x, y + 5.9, p.y + 0.95), Color.WHITE) as MeshInstance3D
		c.material_override = StandardMaterial3D.new()
		_cloth.append(c)
		var ring := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = flag_r - 0.06
		t.outer_radius = flag_r + 0.06
		t.rings = 60
		t.ring_segments = 4
		t.material = mat(Color("e8e4d0"))
		ring.mesh = t
		ring.position = Vector3(f.pos.x, y + 0.1, f.pos.y)
		add_child(ring)

func set_flag(i: int, c: Color) -> void:
	if i < _cloth.size():
		(_cloth[i].material_override as StandardMaterial3D).albedo_color = c

## Arbusto: folhas soltas dentro de uma esfera unitária (dá para ver através dele).
func _leaf_cluster() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 64:
		var d := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()
		var p := d * pow(randf(), 0.45)
		var a := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()
		var b := a.cross(d).normalized()
		var s := randf_range(0.18, 0.34)
		var q := [p + a * s, p + b * s * 0.45, p - a * s, p - b * s * 0.45]
		var shade := Color.WHITE * randf_range(0.75, 1.15)
		if light and i >= 36:              # mesmos sorteios, menos folhas desenhadas
			continue
		for tri in [[0, 1, 2], [0, 2, 3]]:
			for k in tri:
				st.set_color(Color(shade.r, shade.g, shade.b))
				st.set_normal((d + Vector3.UP).normalized())
				st.add_vertex(q[k])
	return st.commit()
