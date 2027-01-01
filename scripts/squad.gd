class_name Squad
extends RefCounted
## Cérebro do time: junta o que todos viram e ouviram, divide o time em esquadrões de 4 e distribui papéis.
## O esquadrão é fixo: anda junto, cada um cuida de um lado, e quem cai é socorrido primeiro pelos seus.
## Perto do adversário, avança por lances: uma dupla corre até o próximo abrigo enquanto a outra cobre, já abrigada.
## O flanco é igual: quem suprime prende o alvo; a dupla contorna, de abrigo em abrigo.

var id := 0
var units: Array = []
var game: Match
var contacts := {}                ## inimigo -> {pos, t, err}
var cells: Array = []             ## esquadrões, cada um com seu objetivo
var tags := {}                   ## inimigo marcado -> até quando aparece no minimapa
var pings := {}                  ## quem indicou (botão do meio) -> {pos, t}; só o esquadrão dele vê
var stats := {"flancos": 0, "supressao": 0, "angulos": 0, "laterais": 0, "contornos": 0, "lances": 0, "abrigados": 0, "desvios": 0, "desvios_fim": 0, "avancando": 0, "segurando": 0, "recuando": 0, "na_fob": 0, "pela_fob": 0, "manobras": 0, "manobras_fim": 0}
var losses: Array = []            ## onde os nossos caíram por fogo adversário: {pos, from (de onde veio o disparo), t}
var chief: Sequencia              ## comando do time na Dominação em sequência
var _next := 0.0
var _beat := 0.0

const SIZE := 4
const PING_TIME := 12.0           ## s que o local indicado fica na visão do esquadrão
const NAMES := ["Alfa", "Bravo", "Charlie"]
const LEASH := 13.0              ## m: até onde cada um se afasta do esquadrão em combate
const STRIDE := [13.0, 8.0]      ## m que a dupla de trás passa da outra em cada lance: adversário longe e perto
const RUSH := 8.0                ## s: passou disso, o lance acabou, chegando ou não
const OPEN_RUN := 4.0            ## m de corrida à vista do adversário que se aceitam sem fogo de cobertura; com ele, o dobro
const GRIEF := 90.0              ## s que o time lembra de uma queda
const KILLZONE := 13.0           ## m: quedas a até essa distância umas das outras são do mesmo trajeto
const PUSH := 1.2                ## força relativa para avançar; abaixo de GIVE, recua; no meio, segura
const GIVE := 0.6
const STRONG := 1.5              ## com esta força, avança por lances até PRESS m do adversário, em vez de lutar de longe
const PRESS := 20.0
const SNEAK := 20.0              ## m à vista do adversário que se aceitam no caminho até o lado dele
const OPEN := 3.5               ## m: cada um da dupla corre para um lado do rumo
const SPLIT := 6.0              ## m entre os abrigos de uma dupla no lance
const GAP := 11.0               ## m entre abrigos de companheiros, se há outro que sirva
const FLANK := 60.0              ## s que um esquadrão tem para chegar ao lado do adversário enquanto outro o fixa
const REGROUP := 25.0            ## s que um esquadrão desfalcado espera pelos seus depois de um contato ruim
const BREATH := 0.3              ## fôlego com que uma dupla sai para um lance; abaixo, espera até 5 s
const PATIENCE := 9.0            ## s esperando uma chance melhor de correr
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
	var role := 0                 ## Dominação em sequência: o que lhe cabe agora (Sequencia)
	var was := 0                  ## ...e da última vez que isso foi decidido
	var camp := -1                ## FOB que lhe cabe em vez da bandeira: o time dono dela; -1 = nenhuma
	var want := Vector2.INF       ## o objetivo que teria sem as FOBs, para medir o desvio até elas
	var raid_t := -99.0          ## desde quando vai à FOB deles
	var raid_off := -99.0        ## até quando não volta a tentar
	var flag := -1                ## bandeira que cuida; -1 = nenhuma
	var focus := Vector2.INF      ## onde está o inimigo que o esquadrão combate
	var focus_t := -99.0
	var focus_y := 0.0            ## altura do piso em que ele foi visto
	var side := 1.0
	var side_t := -99.0
	var last_supp := -99.0        ## último instante em que alguém suprimiu o foco
	var hunt := Vector2.INF
	var hopping := false          ## avança por lances
	var goal := Vector2.INF       ## até onde
	var threat := Vector2.INF     ## contra quem se abriga; INF = ainda sem contato
	var close := false            ## adversário perto: lances mais curtos e com fogo de cobertura
	var crew: Array = []          ## quem participa dos lances
	var movers: Array = []        ## a dupla que corre agora
	var hop_t := -99.0
	var sight_t := -99.0          ## última vez que alguém via o foco
	var mood := ""                ## em contato, o esquadrão inteiro avança, segura ou recua (Squad._judge)
	var mood_t := -99.0           ## desde quando
	var odds := 1.0               ## força nossa dividida pela do adversário, ali
	var stand := Vector2.INF      ## em volta de onde segura
	var back := Vector2.INF       ## até onde recua
	var back_t := -99.0           ## último recuo
	var shy_t := -99.0            ## última vez em contato sem condições de avançar
	var near := 0                 ## membros juntos
	var job := {}                 ## lance em estudo: abrigos ainda a comparar (Squad._study)
	var look_t := -99.0           ## última vez que procurou uma chance de correr e não achou
	var route := {}               ## rota alternativa em curso: {via, hot, goal, t}
	var route_t := -99.0          ## última vez que procurou, ou terminou, uma rota alternativa
	var flankers: Array = []      ## a dupla do flanco
	var flank_to := Vector2.INF
	var flank_f := Vector2.INF    ## onde estava o foco quando o flanco começou
	var flank_t := -99.0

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

## Esquadrão (em NAMES) que cabe a cada pessoa do plano, na ordem dele; -1 para bots. Vale o que ela escolheu (squad);
## sem escolha, ou com ele cheio, o primeiro com vaga.
static func wishes(plan: Array) -> Array:
	var n := [0, 0, 0]
	var o := []
	for d: Dictionary in plan:
		var w := -1
		if d.peer != "":
			w = clampi(int(d.get("squad", 0)), 0, NAMES.size() - 1)
			if n[w] >= SIZE:
				w = n.find(n.min()) if n[0] >= SIZE and n[1] >= SIZE else (0 if n[0] < SIZE else 1)
			n[w] += 1
		o.append(w)
	return o

## Esquadrões que o time usa (em NAMES): os das pessoas e quantos mais os bots precisarem.
static func used(plan: Array) -> Array:
	var w := wishes(plan)
	var o := range(NAMES.size()).filter(func(i: int) -> bool: return i in w)
	for i in NAMES.size():
		if o.size() < ceili(plan.size() / float(SIZE)) and not i in o:
			o.append(i)
	o.sort()
	return o

## Esquadrão de cada membro do time, na ordem do plano: [{cls, peer, squad}] -> [posição em used()].
## Pessoas onde escolheram; bots completam, com as classes misturadas. Depende só do plano, então é igual em todas as máquinas da sala.
static func assign(plan: Array) -> Array:
	var on := used(plan)
	var w := wishes(plan)
	var own := on.map(func(i: int) -> int: return w.count(i))
	var room := sizes(plan.size())
	if on.size() > room.size():           # mais esquadrões que o necessário: bots divididos por igual
		room = range(on.size()).map(func(i: int) -> int: return (plan.size() + on.size() - 1 - i) / on.size())
	for i in on.size():                   # as pessoas cabem onde escolheram; a vaga sai de onde mais sobra
		while room[i] < own[i]:
			var most := 0
			for j in on.size():
				if room[j] - own[j] > room[most] - own[most]:
					most = j
			room[most] -= 1
			room[i] += 1
	var has := room.map(func(_n: int) -> Dictionary: return {})
	for k in plan.size():
		if w[k] >= 0:
			var i := on.find(w[k])
			room[i] -= 1
			has[i][plan[k].cls] = has[i].get(plan[k].cls, 0) + 1
	var o := []
	for k in plan.size():
		if w[k] >= 0:
			o.append(on.find(w[k]))
			continue
		var c: String = plan[k].cls
		var pick := -1
		for i in room.size():
			if room[i] > 0 and (pick < 0 or has[i].get(c, 0) < has[pick].get(c, 0)):
				pick = i
		room[pick] -= 1
		has[pick][c] = has[pick].get(c, 0) + 1
		o.append(pick)
	return o

func cell_of(u: Node3D) -> Cell:
	for q: Cell in cells:
		if u in q.men:
			return q
	return null

func ping(u: Node3D, p: Vector3) -> void:
	pings[u] = {"pos": p, "t": now()}

## Locais indicados há menos de `dur` s por alguém de `men`, do mais antigo ao mais novo: [{by, pos, t}].
func pinged(men: Array, dur := PING_TIME) -> Array:
	var o := []
	for u in pings:
		if is_instance_valid(u) and u in men and now() - pings[u].t < dur:
			o.append({"by": u, "pos": pings[u].pos, "t": pings[u].t})
	o.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.t < b.t)
	return o

## Eliminação: `u`, já fora, toma o lugar do bot `b` no esquadrão dele, e `b` fica com o de `u`.
func trade(u: Node3D, b: Node3D) -> void:
	var qu := cell_of(u)
	var qb := cell_of(b)
	if qu == null or qb == null:
		return
	var iu := qu.men.find(u)
	var ib := qb.men.find(b)
	qu.men[iu] = b
	qb.men[ib] = u
	for q: Cell in [qu, qb]:
		for a: Array in [q.bots, q.crew, q.movers, q.flankers]:
			a.erase(b)
		q.job = {}
	b.cell = qu
	if u is Bot:
		u.cell = qb

func now() -> float:
	return game.clock

func alive() -> Array:
	return units.filter(func(u: Node) -> bool: return is_instance_valid(u) and u.alive)

## Informação nova sobre um inimigo. err = incerteza da posição em metros.
func report(who: Node3D, pos: Vector2, err: float) -> void:
	var c: Variant = contacts.get(who)
	if c != null and err > 1.0 and now() - c.t < 2.5 and c.err < err:
		return                       # já temos coisa melhor e recente
	contacts[who] = {"pos": pos + Vector2(randfn(0, 1), randfn(0, 1)) * err * 0.5, "t": now(), "err": err, "y": who.global_position.y,
		"v": Vector2(who.velocity.x, who.velocity.z) if err == 0.0 else Vector2.ZERO}      # quem o viu sabe para onde ia

## Um dos nossos caiu. O próprio abatido avisa de onde veio o disparo (Match.downed).
func lost(at: Vector2, from: Vector2) -> void:
	losses.append({"pos": at, "from": from, "t": now()})

## Quedas demais para insistir no mesmo trajeto: 2 num time de até 4, 3 num de 8, 4 num de 12.
func too_many() -> int:
	return maxi(2, ceili(units.size() / 3.0))

## Onde esse caminho já custou gente demais: {pos, from}, os centros das quedas e de quem atirou; ou {}.
## Pontas do caminho a menos de 10 m das quedas não contam: ali não há como contornar.
func killzone(way: PackedVector2Array) -> Dictionary:
	if losses.size() < too_many() or way.size() < 2:
		return {}
	var best := {}
	var most := too_many() - 1
	for l: Dictionary in losses:
		if _far(way, l.pos) > KILLZONE:
			continue
		var same := losses.filter(func(o: Dictionary) -> bool: return o.pos.distance_to(l.pos) < KILLZONE)
		if same.size() <= most:
			continue
		var c := Vector2.ZERO
		var f := Vector2.ZERO
		for o: Dictionary in same:
			c += o.pos / same.size()
			f += o.from / same.size()
		if c.distance_to(way[0]) < 10.0 or c.distance_to(way[-1]) < 10.0:
			continue
		most = same.size()
		best = {"pos": c, "from": f}
	return best

## Distância de p ao caminho.
static func _far(way: PackedVector2Array, p: Vector2) -> float:
	var d := INF
	for i in range(1, way.size()):
		d = minf(d, Geometry2D.get_closest_point_to_segment(p, way[i - 1], way[i]).distance_to(p))
	return d

## O trajeto até `goal` já derrubou gente demais? Então o esquadrão inteiro contorna e chega pelo lado de quem atirava.
## Devolve o ponto para onde ir agora: o da rota alternativa, enquanto não chegar lá, ou o próprio `goal`.
func _detour(q: Cell, goal: Vector2) -> Vector2:
	if q.route.has("pal"):                # manobra: vale enquanto o outro esquadrão fixa o adversário ali
		var o: Cell = q.route.pal
		var l := q.anchor.distance_to(q.route.hot)
		if q.anchor.distance_to(q.route.via) < 11.0 or l < 42.0 and absf((q.anchor - q.route.hot).angle_to(o.anchor - q.route.hot)) > 1.1:      # já o pega de lado
			stats.manobras_fim += 1
			q.route = {}
			q.route_t = now() + 25.0
		elif now() - q.route.t > FLANK or game.holds(q.lead) or o.standing().is_empty() or q.fallen \
				or o.focus != Vector2.INF and o.focus.distance_to(q.route.hot) > 40.0:
			q.route = {}
			q.route_t = now() + 5.0
		else:
			if o.focus != Vector2.INF and o.focus.distance_to(q.route.hot) > 10.0:      # ele mudou de lugar: acompanha
				var via := _side_of(q, o, o.focus)
				if via != Vector2.INF:
					q.route.via = via
				q.route.hot = o.focus
				q.route.goal = o.focus
			return q.route.via
	if not q.route.is_empty():
		if q.anchor.distance_to(q.route.via) < 11.0:
			stats.desvios_fim += 1
			q.route = {}
			q.route_t = now() + 25.0      # já do lado: agora ataca
		elif now() - q.route.t > 70.0 or goal.distance_to(q.route.goal) > 35.0 or game.holds(q.lead):      # com a maleta, vai direto para a zona
			q.route = {}
			q.route_t = now()
		else:
			return q.route.via
	if now() - q.route_t < 6.0 or q.led_by_human() or q.fallen or q.wait or game.holds(q.lead):
		return goal
	# contorna quem está inteiro: com um ou dois, o desvio só espalha o esquadrão
	if q.men.size() > 2 and q.standing().filter(func(u: Node3D) -> bool: return u.p2().distance_to(q.anchor) < LOST).size() < 3:
		return goal
	if cells.any(func(o: Cell) -> bool: return o != q and not o.route.is_empty() and not o.standing().is_empty()):
		return goal                       # um esquadrão contorna; os outros seguram a frente
	if losses.size() < too_many():
		return goal
	var way := game.nav.path(q.anchor, goal)
	var hot := killzone(way)
	if hot.is_empty():
		if q.anchor.distance_to(goal) > 150.0:      # caminho longo custa a calcular: volta a conferir em 3 s
			q.route_t = now() - 3.0
		return goal
	q.route_t = now()
	var axis: Vector2 = (hot.pos - hot.from).normalized()
	if axis == Vector2.ZERO:
		axis = (q.anchor - goal).normalized()
	var best := _toll(way, hot)
	var via := Vector2.INF
	for i in 6:                          # de lado para quem atira, dos dois lados
		var raw: Vector2 = hot.from + axis.rotated([1.2, -1.2, 1.6, -1.6, 1.4, -1.4][i]) * (32.0 if i < 4 else 44.0)
		var p := game.nav.free_near(legal(raw))
		if p.distance_to(raw) > 8.0 or p.distance_to(hot.pos) < KILLZONE + 4.0 or q.anchor.distance_to(p) < 14.0:
			continue
		var a := game.nav.path(q.anchor, p, hot.pos, KILLZONE)
		var b := game.nav.path(p, goal, hot.pos, KILLZONE)
		if a.size() < 2 or b.size() < 2 or a[-1].distance_to(p) > 2.0:
			continue
		var c := _toll(a, hot) + _toll(b, hot)
		if c < best:
			best = c
			via = p
	if via == Vector2.INF:
		return goal
	q.route = {"via": via, "hot": hot.pos, "goal": goal, "t": now()}
	stats.desvios += 1
	return via

## Dois esquadrões atrás do mesmo adversário, ou a caminho do mesmo lugar: um segue e o fixa, o outro vai pelo lado e o
## surpreende. Vale também quando quem fixa é o esquadrão de uma pessoa. Um de cada vez, e sempre inteiro.
func _maneuver(live: Array) -> void:
	if game.maleta and game.case_team() != 1 - id:      # na Posse, só contra quem está com a maleta: no resto, o lugar da luta muda depressa
		return
	if live.size() < 2 or live.any(func(q: Cell) -> bool: return not q.route.is_empty()):
		return
	for q: Cell in live:
		if q.led_by_human() or q.fallen or q.wait or q.near < mini(3, q.men.size()) or now() - q.route_t < 6.0 or game.holds(q.lead) or q.mood == "recuar":
			continue
		if q.focus != Vector2.INF and q.anchor.distance_to(q.focus) < 45.0 and now() - q.sight_t < 4.0 and q.odds < PUSH:
			continue                          # já atira dali, e sem ele a força não sobra
		var goal: Vector2 = q.spot if q.flag >= 0 else q.hunt
		if game.flagged() and q.flag >= 0 and _owner(q) == id and q.anchor.distance_to(q.spot) < 25.0 \
				or game.mode == "zona" and _owner(q) == id and game.hot.has(0, q.anchor):
			continue                          # está guardando uma bandeira nossa, ou a zona
		for o: Cell in live:
			if o == q or o.standing().is_empty():
				continue
			var at := Vector2.INF
			if o.focus != Vector2.INF and now() - o.focus_t < 12.0 and o.mood != "recuar" and o.near >= mini(3, o.men.size()) and (o.led_by_human() or o.odds > 0.8) \
					and o.anchor.distance_to(o.focus) < 62.0:
				if q.anchor.distance_to(o.focus) < 95.0 and (goal == Vector2.INF or q.flag < 0 and q.focus == Vector2.INF or goal.distance_to(o.focus) < 50.0 or q.focus != Vector2.INF and q.focus.distance_to(o.focus) < 25.0):
					at = o.focus
			elif not game.maleta and q.focus == Vector2.INF and not o.led_by_human() and q.anchor.distance_to(o.anchor) < 30.0:      # antes do contato: não chegam pelo mesmo caminho
				var g: Vector2 = o.spot if o.flag >= 0 else o.hunt
				if g != Vector2.INF and goal != Vector2.INF and g.distance_to(goal) < 25.0 and q.anchor.distance_to(g) > maxf(45.0, o.anchor.distance_to(g)):
					at = g
			if at == Vector2.INF or q.anchor.distance_to(at) < 18.0 or absf((q.anchor - at).angle_to(o.anchor - at)) > 0.9:
				continue
			q.route_t = now()
			var via := _side_of(q, o, at)
			if via != Vector2.INF:
				q.route = {"via": via, "hot": at, "goal": at, "t": now(), "pal": o}
				q.flankers = []
				stats.manobras += 1
				return

## De onde q pega de lado quem está em `at`, com o esquadrão o à frente dele. INF: nenhum caminho curto e escondido que valha.
func _side_of(q: Cell, o: Cell, at: Vector2) -> Vector2:
	var axis := (o.anchor - at).normalized()
	var top := q.anchor.distance_to(at) * 1.3 + 30.0
	var list := []
	var foes := recent(20.0)
	for i in 6:
		var raw := at + axis.rotated([1.3, -1.3, 1.7, -1.7, 1.1, -1.1][i]) * (30.0 if i < 4 else 38.0)
		var p := game.nav.free_near(legal(raw))
		if p.distance_to(raw) > 8.0 or q.anchor.distance_to(p) < 14.0 or foes.any(func(k: Dictionary) -> bool: return k.pos.distance_to(p) < 18.0):
			continue
		var a := game.nav.path(q.anchor, p, at, 20.0)
		if a.size() < 2 or a[-1].distance_to(p) > 2.0 or _far(a, at) < 14.0:
			continue
		var l := 0.0
		for j in range(1, a.size()):
			l += a[j - 1].distance_to(a[j])
		if l > (45.0 if game.maleta else 90.0):      # quem fixa não aguenta muito tempo sozinho
			continue
		var c := _toll(a, {"pos": at})
		if c < top:
			list.append([c, p, a, l])
	list.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var them := eyes(at)
	for e: Array in list.slice(0, 2):
		if them.is_empty():
			return e[1]
		var seen := 0.0                       # m do caminho à vista de quem se conhece
		var step := maxf(4.0, e[3] / 12.0)
		var n := int(e[3] / step)
		for i in range(1, n + 1):
			if q.lead.aid_seen(q.lead._w3(_along(e[2], i * step), 1.1), them) > 0:
				seen += step
		if seen <= SNEAK:
			return e[1]
	return Vector2.INF

## Outro esquadrão está contornando agora para o mesmo objetivo?
func _covering(q: Cell, goal: Vector2) -> bool:
	return cells.any(func(o: Cell) -> bool: return o != q and not o.route.is_empty() and (o.route.goal.distance_to(goal) < 25.0 or o.route.get("pal") == q) and now() - o.route.t < 45.0 and not o.standing().is_empty())

## Contorno em marcha: longe de quem atira, juntos e correndo, porque a demora deixa os outros sozinhos.
func _march(q: Cell, bots: Array) -> void:
	for b: Bot in bots:
		if b == q.lead:
			b.order("avançar", q.route.via, q.route.via)
		else:
			b.order("seguir", q.lead.p2(), q.lead.p2())

## Custo de um caminho: metros, mais o que passa por onde os nossos caíram e por perto de adversário conhecido.
func _toll(way: PackedVector2Array, hot: Dictionary) -> float:
	var foes := recent(15.0)
	var c := 0.0
	for i in range(1, way.size()):
		var l := way[i - 1].distance_to(way[i])
		var m := way[i - 1].lerp(way[i], 0.5)
		c += l
		if Geometry2D.get_closest_point_to_segment(hot.pos, way[i - 1], way[i]).distance_to(hot.pos) < KILLZONE:
			c += minf(l, KILLZONE * 2.0) * 6.0
		for k: Dictionary in foes:
			c += l * clampf(2.0 - k.pos.distance_to(m) / 20.0, 0.0, 1.0)
	return c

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
	for q: Cell in cells:                # um abrigo por quadro, para não travar a imagem
		if not q.job.is_empty():
			_study(q)
			break
	_beat -= dt
	if _beat <= 0.0:
		_beat = 0.25
		for q: Cell in cells:
			if q.hopping:
				_hop(q)
	_next -= dt
	if _next > 0.0:
		return
	_next = 1.0
	for w in contacts.keys():
		if not is_instance_valid(w) or not w.alive or now() - contacts[w].t > 25.0:
			contacts.erase(w)
	losses = losses.filter(func(l: Dictionary) -> bool: return now() - l.t < GRIEF)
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
			pick.go_aid(d)
			free.erase(pick)

## De onde está a ameaça ao socorro em curso a até 35 m de `b`, para o fogo de cobertura; INF se não há.
func aid_fire(b: Bot) -> Vector2:
	for u in units:
		if u is Bot and is_instance_valid(u) and u != b and u.alive and is_instance_valid(u.rescue) and u.rescue.down and u.p2().distance_to(b.p2()) < 35.0:
			var k: Dictionary = game.downed.get(u.rescue, {})
			if not k.is_empty() and now() - k.at < 20.0 and is_instance_valid(k.by) and k.by.alive:
				return contacts[k.by].pos if contacts.has(k.by) else k.from
	return Vector2.INF

## Dos quatro mais próximos, o que chega com menos risco; null se nenhum deve ir.
func _best_medic(d: Node3D, from: Array, far: float) -> Bot:
	from = from.filter(func(b: Bot) -> bool: return b.p2().distance_to(d.p2()) < far)
	from.sort_custom(func(a: Bot, b: Bot) -> bool: return a.p2().distance_squared_to(d.p2()) < b.p2().distance_squared_to(d.p2()))
	var best := INF
	var pick: Bot = null
	for b: Bot in from.slice(0, 4):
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
		q.hopping = false
		q.job = {}
		q.bots = q.standing().filter(func(u: Node) -> bool: return u is Bot and not u.puppet)
		if not is_instance_valid(q.lead) or not q.lead.alive or q.bots.is_empty():
			continue
		live.append(q)
		var near := q.standing().filter(func(u: Node3D) -> bool: return u.p2().distance_to(q.lead.p2()) < LOST)
		q.anchor = q.lead.p2() if q.led_by_human() else _center(near)
		q.near = near.size()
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
	if game.mode != "dominio":           # no Domínio, as FOBs concorrem com as bandeiras em _split
		live = _camps(live)
	if live.is_empty():
		pass
	elif game.mode == "sequencia":
		if chief == null:
			chief = Sequencia.new(self)
		chief.split(live)
	elif game.mode == "dominio":
		_split(live)
	elif game.maleta:
		_split_case(live)
	elif game.mode == "zona":
		_split_zone(live)
	else:
		_split_hunt(live)
	live = cells.filter(func(q: Cell) -> bool: return not q.bots.is_empty() and is_instance_valid(q.lead) and q.lead.alive)
	for q: Cell in live:
		if q.camp >= 0:
			q.spot = game.nav.free_near(legal(game.fobs[q.camp].p2()))
			stats["na_fob" if q.camp != id else "pela_fob"] += 1
		elif q.flag >= 0:
			q.want = q.spot
	_maneuver(live)
	var all := recent(18.0)
	for q: Cell in live:
		var c := q.anchor
		var cs := all.filter(func(k: Dictionary) -> bool:
			return k.pos.distance_to(c) < 68.0 or q.flag >= 0 and k.pos.distance_to(q.spot) < 30.0 and c.distance_to(k.pos) < 85.0)
		var told := pinged(q.men, 20.0)
		if not told.is_empty():
			var k: Dictionary = told.back()
			cs.append({"pos": Vector2(k.pos.x, k.pos.z), "t": k.t, "err": 3.0, "y": game.world.height(k.pos.x, k.pos.z)})
		# separado do esquadrão: corre para se juntar
		var here: Array = []
		for b: Bot in q.bots:
			b.keep = Vector2.INF
			if b != q.lead and b.p2().distance_to(c) > LOST:
				if _pals_due(q, b):
					b.order("segurar", b.p2(), q.lead.p2())
				else:
					b.order("seguir", q.lead.p2(), q.lead.p2())
			else:
				here.append(b)
		if cs.is_empty():
			q.focus = Vector2.INF
			q.mood = ""
			_advance(q, here)
		else:
			_engage(q, here, c, cs)

## Quem voltou espera no spawn o companheiro de esquadrão que volta em até 7 s, para não atravessar o mapa sozinho.
func _pals_due(q: Cell, b: Bot) -> bool:
	var camp: Fob = game.fobs[id]
	return (b.p2().distance_to(game.base(id)) < World.ZONE_R or camp != null and b.p2().distance_to(camp.p2()) < 7.0) and b.supp < 0.1 \
		and q.men.any(func(u: Variant) -> bool: return is_instance_valid(u) and u != b and game.respawn.get(u, INF) < 7.0)

# ---------- FOB como objetivo ----------
## Quanto vale ir destruir a FOB adversária, na mesma conta das bandeiras do Domínio (uma neutra ao lado vale 1,5).
## Pesa quanto ela rende a eles, o que já foi destruído, quem a protege, a força do time e a distância. -INF: não se sabe onde está.
const RAID := 0.5                ## base; com 0,7 os bots largavam demais o objetivo e perdiam mais (medido)
const RAID_NEAR := 0.5           ## a FOB os deixa muito mais perto do objetivo do que o spawn deles
const RAID_WAY := 1.5            ## peso do desvio do esquadrão, em meias larguras do mapa
const RAID_THIN := 0.15          ## com dois esquadrões ou menos, mandar um é metade do time
const RAID_USE := 0.6            ## cheia com 4 voltas nela em 90 s
const RAID_DONE := 0.6           ## quase caindo: vale terminar
const RAID_TIME := 75.0          ## s tentando sem acertar nada; depois, o mesmo tempo sem tentar
const RAID_STAY := 0.45          ## quem já foi à FOB deles termina: meia destruição não serve para nada
const STAY := 0.35               ## quem já defende a nossa não troca à toa
func raid_worth(q: Cell) -> float:
	var f: Fob = game.fobs[1 - id]
	if f == null or not f.known or q.led_by_human() or game.holds(q.lead) or q.near < mini(2, q.men.size()) or game.left < 45.0:
		return -INF
	if q.camp != 1 - id:
		q.raid_t = now()
	elif now() - q.raid_t > RAID_TIME and now() - f.hit_t > 15.0:      # não passa: volta ao objetivo
		q.raid_off = now() + RAID_TIME
	if now() < q.raid_off:
		return -INF
	if not q.bots.any(func(b: Bot) -> bool: return b.can_raze()):
		return -INF
	var near := recent(15.0).filter(func(k: Dictionary) -> bool: return k.pos.distance_to(f.p2()) < 40.0).size()
	var w := q.want if q.want != Vector2.INF else q.anchor
	var half := game.world.half * 2.0
	var near_by := clampf((game.base(1 - id).distance_to(w) - f.p2().distance_to(w)) / game.world.half, 0.0, 1.0)
	var way := maxf(0.0, q.anchor.distance_to(f.p2()) + f.p2().distance_to(w) - q.anchor.distance_to(w)) / half
	return RAID + RAID_NEAR * near_by - RAID_WAY * way - (RAID_THIN if cells.size() < 3 else 0.0) + RAID_USE * minf(f.use(now()) / 4.0, 1.0) + RAID_DONE * (1.0 - float(f.hp) / Fob.HITS) + 0.25 * clampf((alive().size() + 1.0) / (foe_up() + 1.0) - 1.0, -1.0, 1.0) \
		- 0.1 * mini(near, 5) + (RAID_STAY if q.camp == 1 - id else 0.0)

## Quanto vale ir defender a nossa: só enquanto atiram nela. Ficar de guarda por precaução custava partidas (medido).
func guard_worth(q: Cell) -> float:
	var f: Fob = game.fobs[id]
	if f == null or q.led_by_human() or game.holds(q.lead):
		return -INF
	var near := recent(15.0).filter(func(k: Dictionary) -> bool: return k.pos.distance_to(f.p2()) < 45.0).size()
	if now() - f.hit_t > 15.0:
		return -INF
	return 0.8 + 0.15 * mini(near, 3) + 0.4 * (1.0 - float(f.hp) / Fob.HITS) + 0.3 * minf(f.use(now()) / 4.0, 1.0) - q.anchor.distance_to(f.p2()) / (game.world.half * 2.0) + (STAY if q.camp == id else 0.0)

## Fora do Domínio: no máximo um esquadrão em cada FOB, se vale mais do que o que ele faria, e sempre sobra um para o objetivo.
## Devolve os que ficam com o objetivo do modo.
func _camps(live: Array) -> Array:
	var bar := 1.0                       # o que vale o objetivo do modo
	if game.mode == "sequencia":
		bar += 0.2                         # a frente se decide por número: um esquadrão a menos nela pesa mais (medido)
		var dfd := game.front(1 - id)
		if dfd == game.home(id) and game.flags[dfd].owner == id:      # a última zona: perdê-la é perder a partida
			bar += 0.4
		if game.front(id) == game.home(1 - id):
			bar += 0.2
	var was := {}
	for q: Cell in live:
		was[q] = [guard_worth(q), raid_worth(q)]
		q.camp = -1
	var rest := live.duplicate()
	for k in 2:
		if rest.size() < 2:
			break
		var top := bar
		var pick: Cell = null
		for q: Cell in rest:
			if was[q][k] > top:
				top = was[q][k]
				pick = q
		if pick:
			pick.camp = id if k == 0 else 1 - id
			pick.role = Sequencia.GUARDA if k == 0 else Sequencia.INVADE
			pick.flag = 0
			rest.erase(pick)
	return rest

## Domínio: que bandeira cada esquadrão disputa, ou se vai a uma FOB. Dois só vão à mesma quando não sobra outra que valha.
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
	const RAID_I := 100
	const GUARD_I := 101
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
			pairs.append([worth[i] - q.anchor.distance_to(game.flags[i].pos) / (game.world.half * 2.0) + (0.35 if q.flag == i and q.camp < 0 else 0.0), q, i])
		pairs.append([raid_worth(q), q, RAID_I])
		pairs.append([guard_worth(q), q, GUARD_I])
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
		best[1].camp = -1 if best[2] < RAID_I else (1 - id if best[2] == RAID_I else id)
		if best[1].camp >= 0:
			best[1].flag = maxi(best[1].flag, 0)
		else:
			best[1].flag = best[2]
			best[1].spot = game.flags[best[2]].pos
		taken[best[2]] = taken.get(best[2], 0) + 1
		done[best[1]] = true
		pairs = pairs.filter(func(p: Array) -> bool: return p[1] != best[1])

## Dono do que o esquadrão disputa: FOB, bandeira, zona ou maleta.
func _owner(q: Cell) -> int:
	if q.camp >= 0:
		return q.camp
	if game.mode == "zona":
		return game.zone_team()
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

## Posse: quem está com a maleta a leva para a Hot Zone do time e a acompanha; os outros esquadrões ficam entre a zona e o adversário.
## Sem ela, vão aonde foi o último bip; o esquadrão mais perto da zona adversária espera lá, se a maleta ainda não chegou.
func _split_case(live: Array) -> void:
	var c := game.maleta
	var own := game.case_team() == id
	var mine := game.hot.at[id]
	var theirs := game.hot.at[1 - id]
	var held := c.p2() if game.scoring() else mine      # já na zona: em volta de quem a carrega
	var guard: Cell = null                # quem espera na zona adversária
	if not own and c.holder != null and live.size() > 1 and game.bip_at.distance_to(theirs) > game.hot.radius + 13.0:
		for q: Cell in live:
			if not q.led_by_human() and (guard == null or q.anchor.distance_to(theirs) < guard.anchor.distance_to(theirs)):
				guard = q
	for q: Cell in live:
		q.flag = 0
		if own:
			q.spot = mine if c.holder in q.men else legal(held + _toward(held) * 14.0)
		elif q == guard:
			q.spot = theirs
		else:
			q.spot = c.p2() if c.holder == null or game.bip_at == Vector2.INF else game.bip_at
		if q.led_by_human() and q.spot.distance_to(q.anchor) > 25.0:
			q.flag = -1

## Zona única: conta quem está dentro, então todos os esquadrões entram. Em maioria, abrem-se em arco do lado do adversário e
## acompanham a zona; sem ela, entram pelo lado de onde vêm e, já dentro, vão para o meio, para tirar quem está lá.
func _split_zone(live: Array) -> void:
	var z := game.hot.at[0]
	var r := game.hot.radius
	var own := game.zone_team() == id
	var front := _toward(z)
	var order := live.duplicate()            # da esquerda para a direita de quem olha para o adversário: não se cruzam
	order.sort_custom(func(a: Cell, b: Cell) -> bool: return (a.anchor - z).dot(front.orthogonal()) < (b.anchor - z).dot(front.orthogonal()))
	for i in order.size():
		var q: Cell = order[i]
		q.flag = 0
		if own:
			q.spot = z + front.rotated((i - (order.size() - 1) * 0.5) * 1.1) * r * 0.5
		else:
			q.spot = z + (q.anchor - z).limit_length(r * (0.6 if q.anchor.distance_to(z) > r else 0.25))
		q.spot = game.nav.free_near(legal(q.spot))
		if q.led_by_human() and q.spot.distance_to(q.anchor) > 25.0:
			q.flag = -1

## Zona única: o esquadrão que já está nela luta sem sair.
func _keep_in(q: Cell, p: Vector2) -> Vector2:
	if game.mode != "zona" or q.camp >= 0 or q.led_by_human() or not game.hot.has(0, q.anchor):
		return p
	return game.hot.at[0] + (p - game.hot.at[0]).limit_length(game.hot.radius - 6.0)

## Rumo de p até o adversário mais próximo que se conhece; sem nenhum, até a base dele.
func _toward(p: Vector2) -> Vector2:
	var o := game.base(1 - id)
	var best := 70.0
	for k in recent(15.0):
		if k.pos.distance_to(p) < best:
			best = k.pos.distance_to(p)
			o = k.pos
	return (o - p).normalized()

## Eliminação: cada esquadrão varre um lado.
func _split_hunt(live: Array) -> void:
	for i in live.size():
		var q: Cell = live[i]
		var help: Array = live.filter(func(o: Cell) -> bool: return o != q and _needs_help(o))
		if q.focus == Vector2.INF and not help.is_empty() and not _needs_help(q):      # reforça quem está preso num combate
			q.hunt = help[0].focus
		elif q.hunt == Vector2.INF:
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
			var hot := recent(25.0).any(func(k: Dictionary) -> bool: return k.pos.distance_to(q.anchor) < 90.0)
			for b: Bot in bots:
				if hot:                  # acompanha quem conduz de abrigo em abrigo
					_escort(q, b)
				else:
					b.order("seguir", q.lead.p2(), q.lead.p2())
		return
	var obj: Vector2 = q.spot if dom else q.hunt
	if q.wait and (not dom or q.anchor.distance_to(obj) > game.world.flag_r):
		_ring(bots, q.anchor, (obj - q.anchor).normalized(), 3.5)
		return
	if dom and q.lead.p2().distance_to(obj) < 12.0:
		var here := bots.filter(func(b: Bot) -> bool: return b.p2().distance_to(obj) < game.world.flag_r + 13.0)
		if game.flagged() and q.camp < 0 and _owner(q) != id:
			for b: Bot in here:
				b.keep = obj
		_ring(here, obj, (game.base(1 - id) - obj).normalized(), maxf(5.0, game.world.flag_r * 0.6))
		bots = bots.filter(func(b: Bot) -> bool: return not b in here)
	if bots.size() > 0 and q.anchor.distance_to(obj) > game.world.flag_r and _regroup(q):
		_ring(bots, q.anchor, (obj - q.anchor).normalized(), 3.5)
		return
	if bots.size() > 0:
		obj = _detour(q, obj)
	if not q.route.is_empty():
		_march(q, bots)
		return
	if bots.size() > 0 and _hot(q, obj) and not game.holds(q.lead):
		if _covering(q, obj) and q.anchor.distance_to(obj) > 25.0:
			for b: Bot in bots:
				b.room = 8.0
				b.order("segurar", b.p2(), obj)
			return
		_bounds(q, bots, obj, Vector2.INF)
		return
	for b: Bot in bots:
		if b == q.lead:
			b.order("avançar", obj, obj + q.dir * 30.0)
		else:
			b.order("seguir", q.lead.p2(), q.lead.p2())

## Em contato e sem força para avançar sozinho?
func _needs_help(o: Cell) -> bool:
	return o.mood in ["segurar", "recuar"] and o.focus != Vector2.INF and not o.standing().is_empty()

## Força nossa dividida pela do adversário em volta do foco, só com o que o time viu ou ouviu. Conta gente, e quanto vale a
## posição de cada um: abrigado, em lugar mais alto, sob supressão, atacado por dois lados.
func _odds(q: Cell, focus: Vector2, cs: Array) -> float:
	var c := q.anchor
	var us := 0.0
	var mine: Array = alive().filter(func(u: Node3D) -> bool: return u.p2().distance_to(c) < 35.0)
	var y := 0.0
	for u: Node3D in mine:
		var v := 1.0
		if u is Bot and not u.puppet:
			v += 0.25 if u._in_cover() else (-0.15 if u.speed > 1.0 else 0.0)
		if u.supp > 0.5:
			v -= 0.35
		us += v
		y += u.global_position.y / mine.size()
	var them := 0.0
	var dirs: Array = []
	for k: Dictionary in cs:
		if k.pos.distance_to(focus) > 32.0 and k.pos.distance_to(c) > 40.0:
			continue
		var v := clampf(1.25 - (now() - k.t) / 25.0, 0.4, 1.0)
		var best := 9
		for a in game.nav.near(k.pos, 3.0):
			if a.tier < best and not Nav.spot(a, c).is_empty():
				best = a.tier
		v *= 1.25 if best < 3 else (1.1 if best == 3 else 1.0)
		if k.y > y + 1.8:
			v *= 1.25
		them += v
		dirs.append((k.pos - c).normalized())
	# quem ainda não apareceu: eles também andam em esquadrão, então onde há um deve haver três; e parte dos outros está por perto
	var up := foe_up()
	var guess := maxi(0, mini(3, up) - dirs.size())
	them += guess * 0.9 + 0.1 * maxf(0.0, up - guess - recent(20.0).size())
	if dirs.size() > 1 and _spread(dirs) > 1.7:      # atacado por dois lados
		us *= 0.8
	var ours: Array = mine.map(func(u: Node3D) -> Vector2: return (u.p2() - focus).normalized())
	if ours.size() > 1 and _spread(ours) > 1.2:      # nós é que o pegamos por dois lados
		us *= 1.2
	return us / maxf(them, 0.5)

func foe_up() -> int:
	return game.squads[1 - id].alive().size()

## Maior ângulo entre dois desses rumos.
static func _spread(dirs: Array) -> float:
	var o := 0.0
	for a: Vector2 in dirs:
		for b: Vector2 in dirs:
			o = maxf(o, absf(a.angle_to(b)))
	return o

## O esquadrão inteiro avança, segura ou recua. Com vantagem de gente e posição, avança; sem ela, segura num lugar só; em clara
## desvantagem, recua junto. Quem precisa tomar o objetivo aceita menos vantagem depois de esperar, para a partida não travar.
func _judge(q: Cell, focus: Vector2, cs: Array) -> void:
	var c := q.anchor
	var r := _odds(q, focus, cs)
	q.odds = r if q.mood == "" else lerpf(q.odds, r, 0.5)
	var mine := q.flag >= 0 and _owner(q) == id
	var push := PUSH
	var give := GIVE
	if mine:
		if c.distance_to(q.spot) < 30.0:      # defende o que é seu: cede menos
			give *= 0.7
	else:
		push -= clampf((now() - q.mood_t - 15.0) / 35.0, 0.0, 1.0) * 0.45 if q.mood == "segurar" else 0.0
		if game.maleta or game.mode == "zona":
			push -= 0.3      # ponto se faz com a maleta, ou na zona: ceder terreno custa mais
			give *= 0.75
	if game.flagged() and not mine:      # quem está atrás nas bandeiras precisa arriscar mais
		var lead := 0
		for f: Dictionary in game.flags:
			lead += 1 if f.owner == id else (-1 if f.owner >= 0 else 0)
		if lead < 0:
			push -= 0.3
			give *= 0.8
	var was := q.mood
	match q.mood:
		"avançar":
			if q.odds < give:
				q.mood = "recuar"
			elif q.odds < push - 0.2:
				q.mood = "segurar"
		"recuar":
			if q.odds > push:
				q.mood = "avançar"
			elif q.odds > give + 0.3 or c.distance_to(q.back) < 7.0 or now() - q.mood_t > 25.0:
				q.mood = "segurar"
		"segurar":
			if q.odds > push:
				q.mood = "avançar"
			elif q.odds < give and now() - q.back_t > 12.0:
				q.mood = "recuar"
		_:
			q.mood = "avançar" if q.odds > push else ("recuar" if q.odds < give else "segurar")
	if q.mood == "recuar" and was != "recuar":
		q.back = _fallback(q, focus)
		if q.back == Vector2.INF or c.distance_to(focus) < 13.0:      # colado, dar as costas é pior
			q.mood = "segurar"
	if q.mood != was:
		q.mood_t = now()
		q.stand = c
		if was == "recuar":
			q.back_t = now()
	if q.mood != "avançar":
		q.shy_t = now()
	stats[{"avançar": "avancando", "segurar": "segurando", "recuar": "recuando"}[q.mood]] += 1

## Para onde recuar: outro esquadrão nosso, bandeira nossa ou a base, o que estiver mais perto sem ser na direção do adversário.
func _fallback(q: Cell, focus: Vector2) -> Vector2:
	var c := q.anchor
	var d := (focus - c).normalized()
	var to: Array = [game.base(id)]
	for o: Cell in cells:
		if o != q and o.standing().size() > 1:
			to.append(o.anchor)
	if game.flagged():
		for f: Dictionary in game.flags:
			if f.owner == id:
				to.append(f.pos)
	var best := INF
	var p := Vector2.INF
	for a: Vector2 in to:
		var l := a.distance_to(c)
		if l > 14.0 and l < best and (a - c).normalized().dot(d) < 0.2:
			best = l
			p = a
	if p == Vector2.INF:
		p = c - d * 25.0
	p = legal(_along(game.nav.path(c, legal(p)), 24.0))
	return p if p.distance_to(focus) > c.distance_to(focus) + 4.0 else Vector2.INF

## Segura: todos em volta do mesmo ponto, cada um no seu abrigo. Quem vê ou pode suprimir o foco atira; os outros cuidam dos lados.
func _hold(q: Cell, bots: Array, focus: Vector2) -> void:
	var d := (focus - q.stand).normalized()
	bots.sort_custom(func(a: Bot, b: Bot) -> bool: return int(a.cls == "support") * 9 + int(a.sees_focus()) > int(b.cls == "support") * 9 + int(b.sees_focus()))
	for i in bots.size():
		var b: Bot = bots[i]
		b.room = 7.0
		var off := d.orthogonal() * (i - (bots.size() - 1) * 0.5) * 5.0
		var at := legal(_keep_in(q, q.stand + off))
		if i < maxi(1, ceili(bots.size() * 0.5)):
			b.order("suprimir", at, focus)
		else:
			b.order("segurar", at, q.stand + d.rotated([1.2, -1.2, PI][i % 3]) * 40.0)

## Depois de um contato ruim, com o esquadrão desfalcado, espera pelos seus em vez de voltar sozinho para cima do adversário.
func _regroup(q: Cell) -> bool:
	if game.holds(q.lead) or game.mode in ["dominio", "zona"] or q.role == Sequencia.DEFENDE:      # no Domínio, esperar custava bandeiras (medido)
		return false
	if not game.comes_back():            # na Eliminação ninguém volta: em minoria, deixa o adversário vir
		return alive().size() * 4 < foe_up() * 3 and now() - q.shy_t < 60.0
	return q.near < mini(q.men.size(), 3) and now() - q.shy_t < REGROUP

## Contato provável: perto do objetivo, se ele é do adversário, ou com adversário visto ou ouvido há pouco.
func _hot(q: Cell, obj: Vector2) -> bool:
	var c := q.anchor
	var r := 30.0 if game.maleta and _owner(q) < 0 else 60.0      # maleta no chão: chegar primeiro vale mais
	return recent(18.0).any(func(k: Dictionary) -> bool: return k.pos.distance_to(c) < r) \
		or c.distance_to(obj) < 40.0 and (q.flag < 0 or _owner(q) == 1 - id)

## Manda o esquadrão avançar por lances até `goal`. O ritmo é de _hop, 4 vezes por segundo.
func _bounds(q: Cell, crew: Array, goal: Vector2, threat: Vector2) -> void:
	q.hopping = true
	q.goal = goal
	q.threat = threat
	q.close = threat != Vector2.INF and q.anchor.distance_to(threat) < 42.0
	q.crew = crew
	var guards := 0
	for b: Bot in crew:
		if b in q.movers and b.task == "lance":
			b.face = threat if threat != Vector2.INF else goal
			continue
		if threat != Vector2.INF and b.cls != "support" and not b.sees_focus() and crew.any(func(o: Bot) -> bool: return o != b and not o in q.movers and o.sees_focus()):
			guards += 1                       # outro já cobre o foco daqui: este vigia um lado
			b.room = 7.0
			b.order("segurar", b.p2(), b.p2() + (threat - q.anchor).normalized().rotated([1.2, -1.2, PI][(guards - 1) % 3] * q.side) * 40.0)
			continue
		_overwatch(q, b)

## Quem não corre cobre: fica no abrigo e atira no foco, ou vigia o rumo do avanço.
func _overwatch(q: Cell, b: Bot) -> void:
	b.room = 7.0
	if q.threat != Vector2.INF:
		b.order("suprimir", b.p2(), q.threat)
	else:
		b.order("cobrir", b.p2(), q.goal)

## Lance por duplas: só parte a dupla de trás, só depois que a da frente está abrigada, e com o destino já escolhido.
func _hop(q: Cell) -> void:
	if not q.job.is_empty():
		return
	var crew := q.crew.filter(func(b: Variant) -> bool: return is_instance_valid(b) and b.alive and not is_instance_valid(b.rescue) and not b.fetch)
	if crew.is_empty():
		return
	q.movers = q.movers.filter(func(b: Variant) -> bool: return b in crew)
	var t := now() - q.hop_t
	if t < RUSH and q.movers.any(func(b: Bot) -> bool: return not b.settled() and (q.close or b.p2().distance_to(b.post) > 5.0)):
		return
	if t < (1.0 if q.close else 0.4) or now() - q.look_t < 1.0:       # tempo de quem chegou firmar a mira
		return
	for b: Bot in q.movers:
		if b.settled():
			b._reached()
			_overwatch(q, b)
	q.movers = []
	var way := game.nav.path(_center(crew), q.goal, q.route.get("hot", Vector2.INF), KILLZONE)
	if way.size() < 2:
		return
	# posição de cada um ao longo do rumo; a dupla de trás é a próxima
	var ahead := _along(way, 12.0)
	var dir := (ahead - way[0]).normalized()
	crew.sort_custom(func(a: Bot, b: Bot) -> bool: return a.p2().dot(dir) < b.p2().dot(dir))
	var pair := crew.slice(0, clampi(crew.size() / 2, 1, 2))
	var base := crew.slice(pair.size())
	if q.close and q.mood != "recuar" and t < 5.0 and (pair.any(func(b: Bot) -> bool: return b.supp > 0.5 or b.reload_t > 0.5 or b.stam.left < BREATH) \
			or not base.is_empty() and base.all(func(b: Bot) -> bool: return b.supp > 0.5 or b.reload_t > 0.0)):
		return                            # sob fogo, sem fôlego, ou sem ninguém para cobrir: espera
	var front := 0.0
	for b: Bot in crew:
		front = maxf(front, (b.p2() - way[0]).dot(dir))
	_rush(q, pair, _along(way, front + STRIDE[int(q.close and q.mood != "recuar")]), q.threat if q.threat != Vector2.INF else _along(way, front + 45.0))

## Prepara a corrida de `pair` até abrigos perto de p. Com o adversário perto, compara o caminho direto com um desvio
## para cada lado. A escolha sai em até 6 quadros (_study).
func _rush(q: Cell, pair: Array, p: Vector2, threat: Vector2) -> void:
	var off := (p - _center(pair)).normalized().orthogonal() * 9.0
	var hand := 1.0 if pair.size() < 2 or (pair[0].p2() - pair[1].p2()).dot(off) >= 0.0 else -1.0
	q.job = {"pair": pair, "p": p, "threat": threat, "close": q.close, "contact": q.close or q.threat != Vector2.INF,
		"ways": [p, p + off, p - off] if q.close else [p], "i": 0, "list": [], "plan": [], "best": INF, "seen": 0.0, "hand": hand}

## Compara mais um abrigo do lance em estudo. No fim, manda correr; se em todos os caminhos a corrida fica à vista do
## adversário sem ninguém o suprimindo, espera.
func _study(q: Cell) -> void:
	var j := q.job
	var pair: Array = j.pair
	if pair.any(func(b: Variant) -> bool: return not is_instance_valid(b) or not b.alive or is_instance_valid(b.rescue)):
		q.job = {}
		return
	var n := pair.size()
	# cada um da dupla para um lado do rumo
	var apart: Vector2 = Vector2.ZERO if n < 2 else (j.ways[j.i] - _center(pair)).normalized().orthogonal() * (OPEN if j.list.is_empty() else -OPEN) * j.hand
	j.list.append(_cover(pair[j.list.size()], j.ways[j.i] + apart, j.threat, 8.0 if j.close else 9.0, j.contact))
	if j.list.size() < n:
		return
	var c := 0.0 if j.i == 0 else 3.0
	var m := 0.0
	for e: Dictionary in j.list:
		c += e.cost / n
		m = maxf(m, e.seen)
	if c < j.best:
		j.best = c
		j.plan = j.list
		j.seen = m
	j.list = []
	j.i += 1
	if j.i < j.ways.size():
		return
	q.job = {}
	if j.close and j.seen > (OPEN_RUN if now() - q.last_supp > 1.5 and q.mood != "recuar" else OPEN_RUN * 2.0) and now() - q.hop_t < PATIENCE:
		q.look_t = now()
		return
	q.movers = pair
	q.hop_t = now()
	stats.lances += n
	for i in n:
		var e: Dictionary = j.plan[i]
		if i > 0 and e.k != null and j.plan[0].k != null and e.k.id == j.plan[0].k.id:      # os dois escolheram o mesmo
			e = _cover(pair[i], j.p, j.threat, 9.0, j.close)
		pair[i].bound(e.k, e.s, e.p, j.threat)

## Ponto a l metros do começo do caminho.
static func _along(way: PackedVector2Array, l: float) -> Vector2:
	for i in range(1, way.size()):
		var d := way[i - 1].distance_to(way[i])
		if l <= d:
			return way[i - 1].move_toward(way[i], maxf(l, 0.0))
		l -= d
	return way[-1]

## Escolhe o próximo abrigo de b em volta de p: pela qualidade (Nav.TIERS), pela distância e, em contato, por quantos
## metros da corrida ficam à vista do adversário (seen). Sem abrigo ali, para onde o terreno ou o mato o escondem e se agacha.
func _cover(b: Bot, p: Vector2, threat: Vector2, radius: float, contact: bool) -> Dictionary:
	var nav := game.nav
	var list := []
	for k in nav.near(p, radius):
		if is_instance_valid(nav.claims.get(k.id)) and nav.claims[k.id] != b:
			continue
		var s := Nav.spot(k, threat)
		if s.is_empty() or s.has("post") and not s.way.is_empty() or legal(s.hide) != s.hide:
			continue
		var h: Vector2 = s.hide
		var c: float = h.distance_to(p) * 0.7 + b.p2().distance_to(h) * 0.25 + Nav.TIERS[k.tier] * 0.8 - minf(k.r, 0.4) * 6.0
		for u in units:                  # juntos, mas não no mesmo abrigo
			if u != b and is_instance_valid(u) and u.alive:
				var l: float = (u.cov.hide if u is Bot and u.cov.has("hide") else u.p2()).distance_to(h)
				c += 6.0 if l < 2.5 else maxf(0.0, SPLIT - l)
		list.append([c, k, s])
	list.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var all := eyes(p) if contact else []
	var others := eyes(p, threat) if contact else []
	var best := INF
	var seen := 0.0
	var pick: Array = []
	for e in list.slice(0, 5):
		if e[0] >= best:
			break
		if not b.shields(e[2], threat):
			continue
		var m := _seen_run(b, e[2].hide, all)
		var c: float = e[0] + m * 1.2 + 6.0 * b.hide_seen(e[2], others) + b.detour(e[2]) * 0.6
		if c < best:
			best = c
			seen = m
			pick = e
	if pick.is_empty():
		var h := _hidden(b, p, all)
		seen = _seen_run(b, h, all)
		return {"k": null, "s": {}, "p": h, "seen": seen, "cost": 18.0 + seen * 1.2}
	return {"k": pick[1], "s": pick[2], "p": pick[2].hide, "seen": seen, "cost": best}

## Dos pontos em volta de p, o mais próximo que esses olhos não veem.
func _hidden(b: Bot, p: Vector2, eyes: Array) -> Vector2:
	var at := game.nav.free_near(p)
	if eyes.is_empty():
		return at
	for i in 9:
		var q := p if i == 0 else game.nav.free_near(p + Vector2.from_angle(i * TAU / 8.0) * (3.0 if i % 2 else 6.0))
		if b.aid_seen(b._w3(q, 0.7), eyes) == 0:
			return q
	return at

## Olhos dos adversários conhecidos mais próximos de p, no máximo 3; `but`: menos o que está ali.
func eyes(p: Vector2, but := Vector2.INF) -> Array:
	var o := recent(10.0).filter(func(c: Dictionary) -> bool: return c.pos.distance_to(p) < 75.0 and (but == Vector2.INF or c.pos.distance_to(but) > 3.0))
	o.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.distance_squared_to(p) < b.pos.distance_squared_to(p))
	return o.slice(0, 3).map(func(c: Dictionary) -> Vector3: return Vector3(c.pos.x, c.y + 1.4, c.pos.y))

## Metros do caminho até h à vista desses olhos.
func _seen_run(b: Bot, h: Vector2, eyes: Array) -> float:
	if eyes.is_empty():
		return 0.0
	var way := game.nav.path(b.p2(), h)
	var m := 0.0
	for i in range(1, way.size()):
		var l := way[i - 1].distance_to(way[i])
		var n := ceili(l / 3.0)
		for j in n:
			if b.aid_seen(b._w3(way[i - 1].lerp(way[i], (j + 0.5) / n), 1.1), eyes) > 0:
				m += l / n
	return m

## Com uma pessoa andando e adversário por perto: cada bot corre de abrigo em abrigo, junto do lugar que lhe cabe.
func _escort(q: Cell, b: Bot) -> void:
	var p := q.place(b, game.nav) + q.dir * 3.0
	if b.task == "lance" and (b.post.distance_to(p) < 8.0 or not b.settled() and now() - b.sent < 2.0):
		return
	b.sent = now()
	var near := b.threat()
	var t := near if near != Vector2.INF else p + q.dir * 40.0
	var e := _cover(b, p, t, 7.0, near != Vector2.INF)
	b.bound(e.k, e.s, e.p, t)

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
	if bots.any(func(b: Bot) -> bool: return b.sees_focus()) or old != Vector2.INF and old.distance_to(focus) > 25.0:
		q.sight_t = now()
	if not q.led_by_human() and not q.fallen and not game.holds(q.lead) and n > 0:
		_judge(q, focus, cs)
		if q.wait and q.mood == "avançar":      # a maioria ainda está voltando
			q.mood = "segurar"
		if q.mood == "segurar" and not q.route.is_empty():      # sem força para ir de frente, continua contornando
			q.mood = "avançar"
		if q.mood == "recuar":
			q.route = {}
			q.flankers = []
			_bounds(q, bots, q.back, focus)
			return
		if q.mood == "segurar" and not (flag != Vector2.INF and c.distance_to(flag) < 15.0):      # dentro do objetivo, segura do jeito de sempre
			q.flankers = []
			_hold(q, bots, focus)
			return
		if q.mood == "segurar":      # no objetivo: fica em volta dele, sem ir ao encontro do adversário nem separar uma dupla
			mid = flag + (q.stand - flag).limit_length(8.0)
			q.flankers = []
	else:
		q.mood = ""
	# o flanco em curso só para se alguém da dupla cai ou se cala, se demora, ou se não há mais ninguém onde ele ia
	if not q.flankers.is_empty() and (q.fallen or now() - q.flank_t > 45.0 or bots.size() < 3 or q.flankers.any(func(b: Variant) -> bool: return not b in bots or b.supp > 0.9) \
			or not cs.any(func(k: Dictionary) -> bool: return k.pos.distance_to(q.flank_f) < 20.0)):
		q.flankers = []
	if q.flankers.is_empty() and not q.led_by_human() and not q.wait and not q.fallen and not game.holds(q.lead):
		var to := Vector2.INF
		if flag != Vector2.INF and _owner(q) != id and c.distance_to(flag) > 15.0:
			to = flag
		elif c.distance_to(focus) > (PRESS if q.mood == "avançar" and q.odds > STRONG else 36.0) and (flag == Vector2.INF or c.distance_to(flag) > 20.0):
			to = flag if flag != Vector2.INF else focus
		elif now() - q.sight_t > 6.0 and c.distance_to(focus) > 18.0 and (flag == Vector2.INF or _owner(q) != id):      # daqui ninguém o vê: chega mais perto, junto
			to = focus
		if to != Vector2.INF or not q.route.is_empty():
			var end: Vector2 = to if to != Vector2.INF else q.route.goal
			var by := _detour(q, end)
			if by != end:
				to = by
			elif _covering(q, end) and c.distance_to(end) > 25.0:
				to = Vector2.INF             # segura o adversário aqui até o outro esquadrão chegar pelo lado
		if not q.route.is_empty() and c.distance_to(focus) > 28.0:
			_march(q, bots)
			return
		if q.mood == "segurar":
			to = Vector2.INF
		if to != Vector2.INF and not (game.maleta and _owner(q) < 0 and c.distance_to(focus) > 25.0):
			_bounds(q, bots, to, focus)
			return
	var by_mid := func(p: Vector2) -> Vector2: return legal(_keep_in(q, mid + (p - mid).limit_length(LEASH)))
	for b: Bot in bots:
		b.room = 8.0
	if q.fallen:
		bots = bots.filter(func(b: Bot) -> bool: return b.rescue != q.fallen)
		n = bots.size()
	for b: Bot in bots:
		if game.holds(b):                # com a maleta: atrás dos outros, longe do foco
			var z := game.hot.at[id]
			if b.p2().distance_to(z) < game.hot.radius + 6.0:      # já na zona: luta sem sair dela
				b.order("segurar", z + (mid - d * 7.0 - z).limit_length(game.hot.radius - 5.0), focus)
			else:                        # a caminho: segue de abrigo em abrigo, mesmo sob contato
				b.order("avançar", legal(_along(game.nav.path(b.p2(), z), 16.0)), focus)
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
	if flag != Vector2.INF and q.camp < 0 and n > 1 and not q.fallen and mid.distance_to(flag) < LEASH + 4.0:
		var need := maxi(1, roundi(n * (0.25 if _owner(q) == id else 0.5)))
		var by_flag := bots.filter(func(b: Bot) -> bool: return b.cls != "sniper" and not b in q.flankers)
		by_flag.sort_custom(func(a: Bot, b: Bot) -> bool: return a.p2().distance_to(flag) < b.p2().distance_to(flag))
		for b: Bot in by_flag.slice(0, need):
			bots.erase(b)
			if game.flagged() and q.camp < 0 and _owner(q) != id:
				b.keep = flag
			var off := b.p2() - flag
			if off.length() > game.world.flag_r - 1.0:
				b.order("avançar", flag - (focus - flag).normalized().rotated((bots.size() % 3 - 1) * 0.6) * 4.0, focus)
			else:
				b.order("segurar", flag + off.limit_length(game.world.flag_r - 3.0), focus)
		n = bots.size()
		if n == 0:
			return
	for b: Bot in bots:
		if b.cls == "support":
			supp.append(b)
	# flanco em dupla, com alguém na base de fogo e ninguém no chão; com uma pessoa conduzindo, os bots ficam com ela
	var may := bots.size() >= 3 and not q.fallen and not q.led_by_human() and not q.wait and q.mood != "segurar" \
			and (flag == Vector2.INF or not game.maleta and _owner(q) != id)      # quem defende, ou disputa a maleta, não se separa para flanquear
	flank = q.flankers.duplicate()
	var want_f := 2 if may and flank.is_empty() and now() - q.flank_t > 15.0 else flank.size()
	var want_s := maxi(1, ceili(n * 0.3))
	for b: Bot in bots:
		if b in supp or b in flank:
			continue
		if b.cls == "sniper":
			hold.append(b)
		elif supp.size() < want_s and b.sees_focus():
			supp.append(b)
		elif flank.size() < want_f and b.cls != "support" and b.supp < 0.4 and not b.seen:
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
	if flank.size() < 2:
		hold.append_array(flank)
		q.flankers = []
	else:
		_flank(q, flank, supp + hold, q.flank_f if not q.flankers.is_empty() else focus, d)
	for i in hold.size():
		var b: Bot = hold[i]
		# o primeiro cobre o foco; os outros, os lados e as costas do esquadrão
		var a: float = [0.0, 1.3, -1.3, PI][(i + (0 if supp.is_empty() else 1)) % 4] * q.side
		b.order("segurar", by_mid.call(focus - d * b.ideal() + d.orthogonal() * (i * 8.0 - hold.size() * 4.0)), b.p2() + d.rotated(a) * 40.0)

## Flanco: a dupla contorna o foco por lances, cada um só depois de fogo recente da base; ao chegar, ataca do lado.
func _flank(q: Cell, pair: Array, base: Array, focus: Vector2, d: Vector2) -> void:
	if q.flankers.is_empty():
		q.flank_f = focus
		stats.contornos += 1
		q.flank_t = now()
		q.flank_to = game.nav.free_near(legal(focus + d.orthogonal() * q.side * 20.0 - d * 6.0))
		q.movers = []
	q.flankers = pair
	var at := _center(pair)
	if not q.job.is_empty() or pair.any(func(b: Bot) -> bool: return b in q.movers and not b.settled()) and now() - q.hop_t < RUSH:
		return
	if at.distance_to(q.flank_to) < 9.0:
		stats.flancos += 1
		q.flankers = []
		for b: Bot in pair:
			b.order("segurar", b.p2(), focus)
		return
	if now() - q.last_supp > 2.5 and now() - q.hop_t < 5.0 and not base.is_empty():
		return
	var way := game.nav.path(at, q.flank_to, focus, 13.0)
	_rush(q, pair, _along(way, 12.0), focus)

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
