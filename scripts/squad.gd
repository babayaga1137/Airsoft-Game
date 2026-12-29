class_name Squad
extends RefCounted
## Cérebro do time: junta o que todos viram e ouviram, divide o time em esquadrões de 4 e distribui papéis.
## O esquadrão é fixo: anda junto, cada um cuida de um lado, e quem cai é socorrido primeiro pelos seus.
## Quem suprime prende o alvo; quem flanqueia contorna; quem segura cobre os ângulos.

var id := 0
var units: Array = []
var game: Match
var contacts := {}                ## inimigo -> {pos, t, err}
var cells: Array = []             ## esquadrões, cada um com seu objetivo
var tags := {}                   ## inimigo marcado -> até quando aparece no minimapa
var ping := Vector2.INF
var ping_t := -99.0
var stats := {"flancos": 0, "supressao": 0, "angulos": 0, "laterais": 0}
var hold_at := Vector2.INF        ## Posse: para onde o esquadrão com a maleta a leva
var _held_by: Node3D
var _next := 0.0

const SIZE := 4
const NAMES := ["Alfa", "Bravo", "Charlie"]
const LEASH := 13.0              ## m: até onde cada um se afasta do esquadrão em combate
const LOST := 30.0               ## m: além disso está separado (voltou do spawn, por exemplo) e corre para se juntar

## Esquadrão: até 4 jogadores, pessoas ou bots. Se há uma pessoa de pé, é ela quem conduz.
class Cell:
	var name := ""
	var men: Array = []           ## todos os membros, na ordem de entrada
	var bots: Array = []          ## bots de pé
	var lead: Node3D              ## quem conduz
	var anchor := Vector2.ZERO    ## onde o esquadrão está ou deve estar agora
	var dir := Vector2.UP         ## para onde vai
	var trail: Array = []         ## por onde passou quem conduz: numa rua estreita, os outros seguem em fila
	var still := 0.0              ## s com quem conduz parado
	var lag := 0.0                ## m até o último dos que estão junto
	var wait := false             ## espera os que se separaram
	var fallen: Node3D            ## membro abatido em volta de quem o esquadrão se fecha
	var spot := Vector2.INF       ## onde fica essa bandeira, ou o lugar que lhe cabe na Posse
	var flag := -1                ## bandeira que cuida; -1 = nenhuma
	var focus := Vector2.INF      ## onde está o inimigo que o esquadrão combate
	var focus_t := -99.0
	var focus_y := 0.0            ## altura do piso em que ele foi visto
	var side := 1.0
	var side_t := -99.0
	var last_supp := -99.0        ## último instante em que alguém suprimiu o foco
	var hunt := Vector2.INF

	func standing() -> Array:
		return men.filter(func(u: Variant) -> bool: return is_instance_valid(u) and u.alive)

	func led_by_human() -> bool:
		return is_instance_valid(lead) and lead.alive and (lead is Player or lead.puppet)

	## Quem segue: 0 e 1 aos lados, 2 na retaguarda.
	func slot(b: Node3D) -> int:
		var n := 0
		for u in men:
			if u == b:
				return n
			if u != lead and is_instance_valid(u) and u.alive:
				n += 1
		return n

	## Ângulo que cada seguidor vigia, em relação ao rumo do esquadrão.
	static func arc(k: int) -> float:
		return [-1.25, 1.25, PI][k % 3]

	## Lugar de quem segue: em cunha se há espaço; senão, em fila por onde passou quem conduz.
	func place(b: Node3D, nav: Nav) -> Vector2:
		var k := slot(b)
		var at: Vector2 = lead.p2()
		var p: Vector2 = at + (dir * -2.5 + dir.rotated(signf(arc(k)) * PI / 2) * 4.0 if k % 3 != 2 else dir * -6.0)
		if not nav.is_shut(p) and nav.clear(at, p):
			return p
		var left := 2.5 * (k + 1)
		var a := at
		for i in range(trail.size() - 1, -1, -1):
			var l := a.distance_to(trail[i])
			if l >= left:
				return a.move_toward(trail[i], left)
			left -= l
			a = trail[i]
		return a

## Tamanho dos esquadrões de um time de n: 4 cada; o último fica com o resto, e ninguém fica sozinho (5 = 3 + 2).
static func sizes(n: int) -> Array:
	var o := []
	while n > 0:
		o.append(mini(n, SIZE))
		n -= SIZE
	if o.size() > 1 and o[-1] == 1:
		o[-2] -= 1
		o[-1] = 2
	return o

## Esquadrão de cada membro do time, na ordem do plano: [{cls, peer}] -> [índice]. Pessoas juntas; classes misturadas.
## Depende só do plano, então é igual em todas as máquinas da sala.
static func assign(plan: Array) -> Array:
	var room := sizes(plan.size())
	var has := room.map(func(_n: int) -> Dictionary: return {})
	var o := []
	for d: Dictionary in plan:
		var pick := -1
		for i in room.size():
			if room[i] <= 0:
				continue
			if d.peer != "":
				pick = i
				break
			if pick < 0 or has[i].get(d.cls, 0) < has[pick].get(d.cls, 0):
				pick = i
		room[pick] -= 1
		has[pick][d.cls] = has[pick].get(d.cls, 0) + 1
		o.append(pick)
	return o

func cell_of(u: Node3D) -> Cell:
	for q: Cell in cells:
		if u in q.men:
			return q
	return null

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
	for q: Cell in cells:
		_track(q, dt)
	_next -= dt
	if _next > 0.0:
		return
	_next = 1.0
	for w in contacts.keys():
		if not is_instance_valid(w) or not w.alive or now() - contacts[w].t > 25.0:
			contacts.erase(w)
	_medics()
	if game.maleta:
		_runner()
	_plan()

## Quem conduz, por onde passou e se está parado.
func _track(q: Cell, dt: float) -> void:
	var up := q.standing()
	if up.is_empty():
		q.lead = null
		q.trail.clear()
		return
	var bearer: Variant = game.maleta.holder if game.maleta else null
	if bearer in up and not up.any(func(u: Node3D) -> bool: return _human(u)):      # escolta: quem leva a maleta conduz
		if q.lead != bearer:
			q.lead = bearer
			q.trail.clear()
	elif not is_instance_valid(q.lead) or not q.lead.alive or not q.led_by_human() and up.any(func(u: Node3D) -> bool: return _human(u)):
		var best := INF
		var old := q.lead
		for u in up:                       # uma pessoa; senão, o bot com mais companheiros por perto
			var v := -1e6 if _human(u) else 0.0
			for o in up:
				v += minf(u.p2().distance_to(o.p2()), LOST * 2.0)
			if u.cls in ["sniper", "support"]:
				v += 8.0
			if v < best:
				best = v
				q.lead = u
		if old != q.lead:
			q.trail.clear()
	var at: Vector2 = q.lead.p2()
	q.still = q.still + dt if q.lead.speed < 0.4 else 0.0
	if q.lead.global_position.y > game.world.height(at.x, at.y) + 0.6:
		return                            # num andar de cima: os outros ficam por onde ele entrou
	if q.trail.is_empty() or q.trail[-1].distance_to(at) > 1.0:
		if not q.trail.is_empty():
			q.dir = q.dir.lerp((at - q.trail[-1]).normalized(), 0.35).normalized()
			if q.dir == Vector2.ZERO:
				q.dir = Vector2.UP
			if q.trail[-1].distance_to(at) > 6.0:
				q.trail.clear()
		q.trail.append(at)
		if q.trail.size() > 24:
			q.trail.pop_front()

func _human(u: Node3D) -> bool:
	return u is Player or u.puppet

## Socorro: um bot por abatido, e só se vale o risco (Bot.aid_cost). Primeiro do próprio esquadrão; de outro, só se
## o dele não pode e está a até 25 m (40 m se o dele caiu inteiro). Sem ninguém em condições, o time segue lutando e
## a conta é refeita a cada segundo: quando o adversário cai, se cala ou é suprimido, alguém vai.
func _medics() -> void:
	var free := alive().filter(func(u: Node) -> bool: return u is Bot and not u.puppet and not game.holds(u) and u.tqs > 0 and (u.rescue == null or not is_instance_valid(u.rescue) or not u.rescue.down))
	for d in units:
		if not is_instance_valid(d) or not d.down or free.is_empty():
			continue
		if units.any(func(u: Node3D) -> bool: return is_instance_valid(u) and u.alive and (u is Bot and u.rescue == d or u.act == 1 and u.act_on == d)):
			continue
		var home := cell_of(d)
		var far := 40.0 if home == null or home.standing().is_empty() else 25.0
		var pick := _best_medic(d, free.filter(func(b: Bot) -> bool: return b.cell == home), 50.0)
		if pick == null:
			pick = _best_medic(d, free.filter(func(b: Bot) -> bool: return b.cell != home), far)
		if pick:
			pick.rescue = d
			free.erase(pick)

## Dos três mais próximos, o que chega com menos risco; null se nenhum deve ir.
func _best_medic(d: Node3D, from: Array, far: float) -> Bot:
	from = from.filter(func(b: Bot) -> bool: return b.p2().distance_to(d.p2()) < far)
	from.sort_custom(func(a: Bot, b: Bot) -> bool: return a.p2().distance_squared_to(d.p2()) < b.p2().distance_squared_to(d.p2()))
	var best := INF
	var pick: Bot = null
	for b: Bot in from.slice(0, 3):
		var c := b.aid_cost(d)
		if c < best:
			best = c
			pick = b
	return pick

func _center(a: Array) -> Vector2:
	var c := Vector2.ZERO
	for u in a:
		c += u.p2() / a.size()
	return c

func _plan() -> void:
	var live: Array = []
	for q: Cell in cells:
		q.bots = q.standing().filter(func(u: Node) -> bool: return u is Bot and not u.puppet)
		if not is_instance_valid(q.lead) or not q.lead.alive or q.bots.is_empty():
			continue
		live.append(q)
		var near := q.standing().filter(func(u: Node3D) -> bool: return u.p2().distance_to(q.lead.p2()) < LOST)
		q.anchor = q.lead.p2() if q.led_by_human() else _center(near)
		q.lag = 0.0
		for u in near:
			q.lag = maxf(q.lag, u.p2().distance_to(q.lead.p2()))
		var apart: int = q.standing().size() - near.size()
		q.wait = apart > near.size()          # a maioria está voltando: espera por ela
		q.fallen = null
		for u in q.men:
			if is_instance_valid(u) and u.down and u.p2().distance_to(q.anchor) < 45.0 and (q.fallen == null or game.downed[u].left < game.downed[q.fallen].left) \
					and q.bots.any(func(b: Bot) -> bool: return b.rescue == u):
				q.fallen = u
	if live.is_empty():
		return
	if game.mode == "dominio":
		_split(live)
	elif game.maleta:
		_split_case(live)
	else:
		_split_hunt(live)
	var pinged: Cell = null
	if now() - ping_t < 20.0:
		var best := INF
		for q: Cell in live:
			var d := q.anchor.distance_to(ping)
			if d < best:
				best = d
				pinged = q
	var all := recent(18.0)
	for q: Cell in live:
		var c := q.anchor
		var cs := all.filter(func(k: Dictionary) -> bool:
			return k.pos.distance_to(c) < 68.0 or q.flag >= 0 and k.pos.distance_to(q.spot) < 30.0 and c.distance_to(k.pos) < 85.0)
		if q == pinged:
			cs.append({"pos": ping, "t": ping_t, "err": 3.0, "y": game.world.height(ping.x, ping.y)})
		# separado do esquadrão: corre para se juntar
		var here: Array = []
		for b: Bot in q.bots:
			if b != q.lead and b.p2().distance_to(c) > LOST:
				b.order("seguir", q.lead.p2(), q.lead.p2())
			else:
				here.append(b)
		if cs.is_empty():
			q.focus = Vector2.INF
			_advance(q, here)
		else:
			_engage(q, here, c, cs)

## Domínio: que bandeira cada esquadrão disputa. Dois só vão à mesma quando não sobra outra que valha.
func _split(live: Array) -> void:
	var worth := []
	for f: Dictionary in game.flags:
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
		worth.append(s)
	var taken := {}
	var pairs := []
	for q: Cell in live:
		if q.led_by_human():              # quem conduz escolhe: cuida da bandeira em que ele está
			q.flag = -1
			for i in game.flags.size():
				if game.flags[i].pos.distance_to(q.anchor) < 25.0:
					q.flag = i
					taken[i] = 1
			continue
		for i in game.flags.size():
			pairs.append([worth[i] - q.anchor.distance_to(game.flags[i].pos) / (game.world.half * 2.0) + (0.35 if q.flag == i else 0.0), q, i])
	for q: Cell in live:
		if q.flag >= 0:
			q.spot = game.flags[q.flag].pos
	var done := {}
	while done.size() < live.size() and not pairs.is_empty():
		var best: Array = []
		var top := -INF
		for p: Array in pairs:
			var v: float = p[0] - 0.7 * taken.get(p[2], 0)
			if v > top:
				top = v
				best = p
		best[1].flag = best[2]
		best[1].spot = game.flags[best[2]].pos
		taken[best[2]] = taken.get(best[2], 0) + 1
		done[best[1]] = true
		pairs = pairs.filter(func(p: Array) -> bool: return p[1] != best[1])

## Dono do que o esquadrão disputa: bandeira ou maleta.
func _owner(q: Cell) -> int:
	return game.case_team() if game.maleta else game.flags[q.flag].owner

## Maleta no chão: o bot mais próximo do time vai buscá-la, se não há uma pessoa do time mais perto.
func _runner() -> void:
	for u in units:
		if is_instance_valid(u) and u is Bot:
			u.fetch = false
	if game.maleta.holder != null:
		return
	var at := game.maleta.p2()
	var best := 40.0
	var pick: Node3D = null
	for u in alive():
		if u is Bot and is_instance_valid(u.rescue) or u == game.maleta.from:
			continue
		var d: float = u.p2().distance_to(at)
		if _human(u):
			d *= 1.0 if d < 8.0 else 99.0
		if d < best:
			best = d
			pick = u
	if pick is Bot and not pick.puppet:
		pick.fetch = true

## Posse: quem está com a maleta a leva para o seu lado do mapa; os outros esquadrões ficam entre ela e o adversário.
## Sem ela, todos vão aonde ela está; se um adversário a carrega, só se sabe onde foi o último bip.
func _split_case(live: Array) -> void:
	var c := game.maleta
	if c.holder != _held_by:
		_held_by = c.holder
		var b := game.base(id)
		hold_at = game.nav.free_near(legal((b.normalized() * minf(b.length() * 0.15, b.length() - World.ZONE_R - 14.0)).rotated(randf_range(-0.5, 0.5))))
	var own := game.case_team() == id
	for q: Cell in live:
		q.flag = 0
		if own:
			q.spot = hold_at if c.holder in q.men else legal(c.p2() + (game.base(1 - id) - c.p2()).normalized() * 16.0)
		else:
			q.spot = c.p2() if c.holder == null or game.bip_at == Vector2.INF else game.bip_at
		if q.led_by_human() and q.spot.distance_to(q.anchor) > 25.0:
			q.flag = -1

## Eliminação: cada esquadrão varre um lado.
func _split_hunt(live: Array) -> void:
	for i in live.size():
		var q: Cell = live[i]
		if q.hunt == Vector2.INF:
			q.hunt = game.base(1 - id) * 0.15 + Vector2((i * 2 - live.size() + 1) * 0.4 * game.world.half, 0)
		elif q.anchor.distance_to(q.hunt) < 15.0:
			q.hunt = legal(Vector2(randf_range(-0.75, 0.75), randf_range(-0.75, 0.75)) * Nav.LIM)

## Círculo de vigia: cada um perto do centro, olhando para um lado diferente.
func _ring(bots: Array, at: Vector2, front: Vector2, r: float, taken := 0) -> void:
	var n := bots.size() + taken
	for i in bots.size():
		var a := front.rotated(((i + taken + 1) / 2) * TAU / maxi(n, 2) * (1.0 if (i + taken) % 2 else -1.0))
		var b: Bot = bots[i]
		b.room = 5.0
		b.order("segurar", at + a * r, at + a * 45.0)

## Sem contato: o esquadrão anda junto atrás de quem conduz e, parado, fecha um círculo de vigia.
func _advance(q: Cell, bots: Array) -> void:
	var dom := q.flag >= 0
	if q.fallen:                         # um dos nossos caiu: todos em volta dele
		var guard := bots.filter(func(b: Bot) -> bool: return b.rescue != q.fallen)
		_ring(guard, q.fallen.p2(), q.dir, 4.0)
		return
	if q.led_by_human():
		if q.still > 1.5:
			_ring(bots, q.lead.p2(), q.dir, 4.5, 1)      # quem conduz cuida da frente
		else:
			for b: Bot in bots:
				b.order("seguir", q.lead.p2(), q.lead.p2())
		return
	var obj: Vector2 = q.spot if dom else q.hunt
	if q.wait and (not dom or q.anchor.distance_to(obj) > Match.FLAG_R):
		_ring(bots, q.anchor, (obj - q.anchor).normalized(), 3.5)
		return
	if dom and q.lead.p2().distance_to(obj) < 12.0:
		var here := bots.filter(func(b: Bot) -> bool: return b.p2().distance_to(obj) < 22.0)
		_ring(here, obj, (game.base(1 - id) - obj).normalized(), 5.0)
		bots = bots.filter(func(b: Bot) -> bool: return not b in here)
	for b: Bot in bots:
		if b == q.lead:
			b.order("avançar", obj, obj + q.dir * 30.0)
		else:
			b.order("seguir", q.lead.p2(), q.lead.p2())

## Em contato: o esquadrão se desloca em bloco (o centro anda para o foco ou para a bandeira) e cada um luta a até LEASH dele.
func _engage(q: Cell, bots: Array, c: Vector2, cs: Array) -> void:
	var flag: Vector2 = q.spot if q.flag >= 0 else Vector2.INF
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
	var mid := c
	if q.fallen:
		mid = q.fallen.p2()
	elif not q.led_by_human() and not q.wait:
		if flag != Vector2.INF and (_owner(q) != id or game.holds(q.lead)) and c.distance_to(flag) > 6.0:
			mid = c + (flag - c).limit_length(11.0)
		elif flag == Vector2.INF or c.distance_to(focus) < 30.0 or c.distance_to(flag) < 20.0:
			mid = c + d * clampf(c.distance_to(focus) - 27.0, -9.0, 11.0)
	var by_mid := func(p: Vector2) -> Vector2: return legal(mid + (p - mid).limit_length(LEASH))
	for b: Bot in bots:
		b.room = 8.0
	if q.fallen:
		bots = bots.filter(func(b: Bot) -> bool: return b.rescue != q.fallen)
		n = bots.size()
	for b: Bot in bots:
		if game.holds(b):                # com a maleta: atrás dos outros, longe do foco
			b.order("segurar", legal(mid - d * 7.0), focus)
			bots = bots.filter(func(o: Bot) -> bool: return o != b)
			n = bots.size()
			break
	if n == 0:
		return
	bots.sort_custom(func(a: Bot, b: Bot) -> bool: return a.p2().distance_to(focus) < b.p2().distance_to(focus))
	var supp: Array = []
	var flank: Array = []
	var hold: Array = []
	# perto da bandeira, parte do esquadrão entra nela mesmo sob contato
	if flag != Vector2.INF and n > 1 and not q.fallen and mid.distance_to(flag) < LEASH + 4.0:
		var need := maxi(1, roundi(n * (0.25 if _owner(q) == id else 0.5)))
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
	# flanco em dupla, só com o esquadrão inteiro e ninguém no chão; com uma pessoa conduzindo, os bots ficam com ela
	var want_f := 2 if n >= 4 and not q.fallen and not q.led_by_human() and not q.wait else 0
	if want_f == 0:
		flank.clear()
	var want_s := maxi(1, ceili(n * 0.3))
	for b: Bot in bots:
		if b in supp or b in flank:
			continue
		if b.cls == "sniper":
			hold.append(b)
		elif supp.size() < want_s and b.sees_focus():
			supp.append(b)
		elif flank.size() < want_f and b.cls != "support" and b.supp < 0.4:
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
		supp[i].order("suprimir", by_mid.call(focus - d * supp[i].ideal() + d.orthogonal() * (i * 7.0 - supp.size() * 3.0) * -q.side), focus)
	for i in flank.size():
		flank[i].flank(focus, d, q.side, i)
	for i in hold.size():
		var b: Bot = hold[i]
		# o primeiro cobre o foco; os outros, os lados e as costas do esquadrão
		var a: float = [0.0, 1.3, -1.3, PI][(i + (0 if supp.is_empty() else 1)) % 4] * q.side
		b.order("segurar", by_mid.call(focus - d * b.ideal() + d.orthogonal() * (i * 8.0 - hold.size() * 4.0)), b.p2() + d.rotated(a) * 40.0)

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
