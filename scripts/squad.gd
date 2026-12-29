class_name Squad
extends RefCounted
## Cérebro do time: junta o que todos viram e ouviram e distribui papéis.
## Quem suprime prende o alvo; quem flanqueia contorna; quem segura cobre os ângulos.

var id := 0
var units: Array = []
var game: Match
var contacts := {}                ## inimigo -> {pos, t, err}
var cells: Array = []             ## grupos de bots, cada um com seu objetivo
var phase := 0
var tags := {}                   ## inimigo marcado -> até quando aparece no minimapa
var ping := Vector2.INF
var ping_t := -99.0
var stats := {"flancos": 0, "supressao": 0, "angulos": 0, "laterais": 0}
var _next := 0.0

## Grupo de combate: 2 a 4 bots que cooperam entre si.
class Cell:
	var flag := -1                ## bandeira que cuida; -1 = nenhuma
	var focus := Vector2.INF      ## onde está o inimigo que o grupo combate
	var focus_t := -99.0
	var focus_y := 0.0            ## altura do piso em que ele foi visto
	var side := 1.0
	var side_t := -99.0
	var last_supp := -99.0        ## último instante em que alguém suprimiu o foco
	var hunt := Vector2.INF
	var bots: Array = []

func now() -> float:
	return game.clock

func alive() -> Array:
	return units.filter(func(u: Node) -> bool: return is_instance_valid(u) and u.alive)

## Informação nova sobre um inimigo. err = incerteza da posição em metros.
func report(who: Node3D, pos: Vector2, err: float) -> void:
	var c: Variant = contacts.get(who)
	if c != null and err > 1.0 and now() - c.t < 2.5 and c.err < err:
		return                       # já temos coisa melhor e recente
	contacts[who] = {"pos": pos + Vector2(randfn(0, 1), randfn(0, 1)) * err * 0.5, "t": now(), "err": err, "y": who.global_position.y}

func forget(who: Node3D) -> void:
	contacts.erase(who)
	tags.erase(who)

const TAG_TIME := 5.0

## Alguém do time viu e marcou: aparece no minimapa por 5 s, acompanhando o movimento.
func tag(who: Node3D) -> void:
	tags[who] = now() + TAG_TIME
	report(who, who.p2(), 0.0)

func tagged() -> Array:
	return tags.keys().filter(func(w: Variant) -> bool: return is_instance_valid(w) and w.alive and tags[w] > now())

func recent(age: float) -> Array:
	var o := []
	for w in contacts:
		if is_instance_valid(w) and w.alive and now() - contacts[w].t < age:
			o.append(contacts[w])
	return o

func tick(dt: float) -> void:
	_next -= dt
	if _next > 0.0:
		return
	_next = 1.0
	for w in contacts.keys():
		if not is_instance_valid(w) or not w.alive or now() - contacts[w].t > 25.0:
			contacts.erase(w)
	_medics()
	_plan()

## Um bot por abatido: o mais próximo que chega a tempo. Até metade dos bots vivos socorre ao mesmo tempo.
func _medics() -> void:
	var free := alive().filter(func(u: Node) -> bool: return u is Bot and not u.puppet and u.tqs > 0 and (u.rescue == null or not is_instance_valid(u.rescue) or not u.rescue.down))
	var busy := 0
	for u in units:
		if is_instance_valid(u) and u is Bot and u.alive and u.rescue != null and is_instance_valid(u.rescue) and u.rescue.down:
			busy += 1
	var most := maxi(1, alive().size() / 2)
	for d in units:
		if not is_instance_valid(d) or not d.down or busy >= most or free.is_empty():
			continue
		if units.any(func(u: Node3D) -> bool: return is_instance_valid(u) and u.alive and (u is Bot and u.rescue == d or u.act == 1 and u.act_on == d)):
			continue
		var best := INF
		var pick: Bot = null
		for b: Bot in free:
			var l := b.p2().distance_to(d.p2())
			if l < 45.0 and l / 3.2 + Match.TQ_TIME < game.downed[d].left and l + b.supp * 20.0 < best:
				best = l + b.supp * 20.0
				pick = b
		if pick:
			pick.rescue = d
			free.erase(pick)
			busy += 1

func _center(a: Array) -> Vector2:
	var c := Vector2.ZERO
	for u in a:
		c += u.p2() / a.size()
	return c

func _plan() -> void:
	var bots := alive().filter(func(u: Node) -> bool: return u is Bot and not u.puppet)
	if bots.is_empty():
		return
	phase = int(now() / 5.0) % 2
	if game.mode == "dominio":
		_split(bots)
	else:
		_split_hunt(bots)
	var pinged: Cell = null
	if now() - ping_t < 20.0:
		var best := INF
		for q: Cell in cells:
			var d := _center(q.bots).distance_to(ping)
			if d < best:
				best = d
				pinged = q
	var all := recent(18.0)
	for q: Cell in cells:
		var c := _center(q.bots)
		var cs := all.filter(func(k: Dictionary) -> bool:
			return k.pos.distance_to(c) < 68.0 or q.flag >= 0 and k.pos.distance_to(game.flags[q.flag].pos) < 30.0 and c.distance_to(k.pos) < 85.0)
		if q == pinged:
			cs.append({"pos": ping, "t": ping_t, "err": 3.0})
		if cs.is_empty():
			q.focus = Vector2.INF
			_advance(q, c)
		else:
			_engage(q, c, cs)

## Domínio: escolhe quais bandeiras disputar e quem vai para cada uma.
func _split(bots: Array) -> void:
	var n := bots.size()
	var c := _center(bots)
	var count := clampi(ceili(n / 3.0), 1, game.flags.size())
	var rank := []
	for i in game.flags.size():
		var f: Dictionary = game.flags[i]
		var near := 0
		for k in recent(12.0):
			if k.pos.distance_to(f.pos) < 38.0:
				near += 1
		var mine: float = f.prog * (1.0 if id == 0 else -1.0)
		var s := 0.0
		if f.owner == id:
			s = 0.35 + 0.35 * mini(near, 3) + (0.5 if mine < 0.95 else 0.0)      # defender só se ameaçada
		else:
			s = 1.25 + (0.25 if f.owner == -1 else 0.0) + 0.3 * maxf(0.0, mine) - 0.08 * near
			s -= f.pos.distance_to(game.base(id)) / (game.world.half * 4.4)
		var by := INF
		for b: Bot in bots:
			by = minf(by, b.p2().distance_to(f.pos))
		s -= by / (game.world.half * 2.7)
		for q: Cell in cells:
			if q.flag == i:
				s += 0.35                # não abandonar o que já começou
		rank.append([s, i])
	rank.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var pick := rank.slice(0, count).map(func(r: Array) -> int: return r[1])
	var keep := {}
	for q: Cell in cells:
		if q.flag in pick:
			keep[q.flag] = q
	cells = []
	for i: int in pick:
		var q: Cell = keep.get(i, Cell.new())
		q.flag = i
		q.bots = []
		cells.append(q)
	# cada bot vai para a mais próxima com vaga; trocar de grupo custa
	var pairs := []
	for b: Bot in bots:
		for q: Cell in cells:
			var f: Dictionary = game.flags[q.flag]
			var d: float = b.p2().distance_to(f.pos)
			pairs.append([d * (0.55 if b.cell == q else 1.0) + (18.0 if f.owner == id else 0.0), b, q])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var cap := ceili(float(n) / cells.size())
	var done := {}
	for p in pairs:
		if not done.has(p[1]) and p[2].bots.size() < cap:
			done[p[1]] = true
			p[2].bots.append(p[1])
			p[1].cell = p[2]
	cells = cells.filter(func(q: Cell) -> bool: return not q.bots.is_empty())

## Eliminação: um grupo, ou dois varrendo lados diferentes.
func _split_hunt(bots: Array) -> void:
	var count := 1 if bots.size() < 5 else 2
	while cells.size() < count:
		cells.append(Cell.new())
	cells.resize(count)
	bots.sort_custom(func(a: Bot, b: Bot) -> bool: return a.id < b.id)
	for i in count:
		cells[i].bots = []
	for i in bots.size():
		var q: Cell = cells[i % count]
		q.bots.append(bots[i])
		bots[i].cell = q
	for i in count:
		var q: Cell = cells[i]
		var c := _center(q.bots)
		if q.hunt == Vector2.INF:
			q.hunt = game.base(1 - id) * 0.15 + Vector2((i * 2 - count + 1) * 0.4 * game.world.half, 0)
		elif c.distance_to(q.hunt) < 15.0:
			q.hunt = legal(Vector2(randf_range(-0.75, 0.75), randf_range(-0.75, 0.75)) * Nav.LIM)

## Sem contato: avançar por lances. Metade anda, metade cobre.
func _advance(q: Cell, c: Vector2) -> void:
	var bots := q.bots
	var dom := q.flag >= 0
	var obj: Vector2 = game.flags[q.flag].pos if dom else q.hunt
	var own: bool = dom and game.flags[q.flag].owner == id
	var enemy := (game.base(1 - id) - obj).normalized()
	var d := (obj - c).normalized() if obj.distance_to(c) > 6.0 else enemy
	var n := bots.size()
	for i in n:
		var b: Bot = bots[i]
		var lane := (i - (n - 1) * 0.5)
		if dom and (own or b.p2().distance_to(obj) < 14.0) and b.p2().distance_to(obj) < 45.0:
			if not own and i < 2:
				b.order("segurar", obj + enemy.rotated(lane * 1.2) * 3.5, obj + enemy.rotated(lane * 1.2) * 45.0)   # quem captura fica no círculo
				continue
			# defender em leque: cada um segura um ângulo diferente
			var a := enemy.rotated(lane * 2.4 / maxi(n, 2))
			var back := 15.0 if b.cls == "dmr" else (3.0 if i % 3 == 0 else 9.0)
			b.order("segurar", obj + (a * back if b.cls != "sniper" else -enemy * 14.0 + a.orthogonal() * lane * 3.0), obj + a * 45.0)
			continue
		var depth := {"sniper": -16.0, "dmr": -9.0, "support": -5.0}.get(b.cls, 0.0) as float
		if dom and n < 3:
			depth *= 0.4
		var to := obj + d.orthogonal() * lane * 7.0 + d * depth
		if not dom:
			to = c + d * minf(30.0, c.distance_to(obj)) + d.orthogonal() * lane * 8.0 + d * depth
		if i % 2 == phase or b.p2().distance_to(to) > 38.0 or n < 2 or game.clock < 9.0:
			b.order("avançar", to, to + d * 30.0)
		else:
			b.order("cobrir", b.p2(), b.p2() + d.rotated(clampf(lane * 0.3, -0.8, 0.8)) * 40.0)

func _engage(q: Cell, c: Vector2, cs: Array) -> void:
	var bots := q.bots.duplicate()
	var flag: Vector2 = game.flags[q.flag].pos if q.flag >= 0 else Vector2.INF
	# foco: contato fresco, perto de nós e acompanhado
	var best := -INF
	var old := q.focus
	for k in cs:
		var s: float = -(now() - k.t) * 0.12 - c.distance_to(k.pos) * 0.025 - k.err * 0.05
		for o in cs:
			if o != k and o.pos.distance_to(k.pos) < 15.0:
				s += 0.35
		if old != Vector2.INF and old.distance_to(k.pos) < 10.0:
			s += 0.4                   # não trocar de alvo à toa
		if flag != Vector2.INF:
			s -= k.pos.distance_to(flag) * 0.02     # quem ameaça a bandeira importa mais
		if s > best:
			best = s
			q.focus = k.pos
			q.focus_t = k.t
			q.focus_y = k.y
	var focus := q.focus
	var d := (focus - c).normalized()
	var n := bots.size()
	bots.sort_custom(func(a: Bot, b: Bot) -> bool: return a.p2().distance_to(focus) < b.p2().distance_to(focus))
	var supp: Array = []
	var flank: Array = []
	var hold: Array = []
	# parte do grupo vai para a bandeira mesmo sob contato
	if flag != Vector2.INF and n > 1:
		var need := maxi(1, roundi(n * (0.25 if game.flags[q.flag].owner == id else 0.4)))
		var by_flag := bots.filter(func(b: Bot) -> bool: return b.cls != "sniper" and b.task != "flanquear")
		by_flag.sort_custom(func(a: Bot, b: Bot) -> bool: return a.p2().distance_to(flag) < b.p2().distance_to(flag))
		for b: Bot in by_flag.slice(0, need):
			bots.erase(b)
			var off := b.p2() - flag
			if off.length() > Match.FLAG_R - 1.0:
				b.order("avançar", flag - (focus - flag).normalized().rotated((bots.size() % 3 - 1) * 0.6) * 4.0, focus)
			else:
				b.order("segurar", flag + off.limit_length(6.0), focus)
		n = bots.size()
		if n == 0:
			return
	for b: Bot in bots:
		if b.cls == "support":
			supp.append(b)
	for b: Bot in bots:                 # quem já flanqueia continua, para não hesitar no meio do caminho
		if b.task == "flanquear" and b.supp < 0.6:
			flank.append(b)
	var want_f := 0 if n < 2 else (1 if n < 5 else ceili(n * 0.34))
	var want_s := maxi(1, ceili(n * 0.3))
	for b: Bot in bots:
		if b in supp or b in flank:
			continue
		if b.cls == "sniper":
			hold.append(b)
		elif supp.size() < want_s and b.sees_focus():
			supp.append(b)
		elif flank.size() < want_f and b.cls == "assault" and b.supp < 0.4:
			flank.append(b)
		elif supp.size() < want_s and b.cls != "dmr":
			supp.append(b)
		else:
			hold.append(b)
	# lado do flanco: menos inimigos e espaço no mapa
	if now() - q.side_t > 14.0:
		var score := {}
		for s: float in [-1.0, 1.0]:
			var p := focus + d.orthogonal() * s * 26.0
			var v := 0.0 if maxf(absf(p.x), absf(p.y)) < Nav.LIM - 8 else 3.0
			for k in cs:
				if (k.pos - focus).dot(d.orthogonal()) * s > 4.0:
					v += 1.0
			for b: Bot in flank:
				if (b.p2() - c).dot(d.orthogonal()) * s > 0.0:
					v -= 0.3
			score[s] = v + randf() * 0.4
		q.side = -1.0 if score[-1.0] < score[1.0] else 1.0
		q.side_t = now()
	for i in supp.size():
		supp[i].order("suprimir", legal(focus - d * supp[i].ideal()) + d.orthogonal() * (i * 9.0 - supp.size() * 4.0) * -q.side, focus)
	for i in flank.size():
		var s := q.side if i < 2 or flank.size() < 4 else -q.side      # com gente sobrando, pinça
		flank[i].flank(focus, d, s, i)
	for i in hold.size():
		var b: Bot = hold[i]
		# cobre o foco e também o lado por onde o inimigo pode contornar
		var a := (i % 3 - 1) * 0.45
		var face := b.p2() + (focus - b.p2()).rotated(a)
		b.order("segurar", legal(focus - d * b.ideal()) + d.orthogonal() * (i * 11.0 - hold.size() * 5.0), face if i > 0 else focus)

## Ponto permitido: dentro do mapa e fora do spawn adversário.
func legal(p: Vector2) -> Vector2:
	p = p.clamp(Vector2.ONE * (6 - Nav.LIM), Vector2.ONE * (Nav.LIM - 6))
	var b := game.base(1 - id)
	var d := p - b
	if d.length() < World.ZONE_R + 4.0:
		if d.dot(b) > -4.0:          # atrás do spawn não há saída: volta para o lado do centro
			d = d.slide(b.normalized()) - b.normalized() * 8.0
		p = (b + d.normalized() * (World.ZONE_R + 4.0)).clamp(Vector2.ONE * (6 - Nav.LIM), Vector2.ONE * (Nav.LIM - 6))
	return p
