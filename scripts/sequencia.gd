class_name Sequencia
extends RefCounted
## Dominação em sequência, a parte do comando: a cada segundo, diz quais esquadrões atacam a próxima zona e quais defendem a zona
## que o adversário pode tomar. As regras ficam em Match (front, _chain_flag); como cada esquadrão luta, em Squad.
## Só usa o que o time viu ou ouviu, mais a situação das zonas e quantos há de pé, que todos veem no placar.

enum { NADA, ATACA, DEFENDE, REUNE, INVADE, GUARDA }
const ROLES := ["", "ataca", "defende", "reúne para atacar", "vai à FOB deles", "defende a FOB"]
const BASE := 0.8               ## parte do time no ataque sem nada que pese para um lado: dividir à toa perde partidas (medido)
const AHEAD := 0.6               ## quanto a superioridade de gente puxa para o ataque
const FOE := 0.15                ## por adversário conhecido perto da zona a defender
const PUSHED := 0.3              ## a zona a defender está sendo tomada
const HOME := 0.15               ## é a última que nos resta: perdê-la é perder a partida
const KILL := 0.2                ## a zona a atacar é a última deles
const RACE := 0.4                ## chegamos antes à zona deles do que eles à nossa: neutralizá-la já impede que tomem a nossa (Match._chain)
const RUN := 2.5                 ## m/s: passo suposto para essa conta
const HASTE := 0.45              ## nos últimos CLOCK s: quem está à frente defende, quem está atrás ataca
const CLOCK := 150.0
const SWAP := 0.55               ## só troca um esquadrão de função se a conta passa disto, em esquadrões: evita vaivém
const NEAR := 45.0               ## m: adversário perto de uma zona
const READY := 0.6               ## o ataque sai com esta parte da sua gente de pé e junta...
const WAIT := 20.0               ## ...ou depois de esperar isto, s
const SPENT := 0.35              ## com menos que isto, para e se reúne
const PACE := 55.0               ## m: um esquadrão espera pelo outro antes de atacar se está mais longe que isto

var squad: Squad
var game: Match
var share := BASE                ## parte do time que deve atacar, de 0 a 1
var count := -1                  ## esquadrões no ataque
var go := true                   ## o ataque já saiu
var go_t := 0.0
var _atk := -1
var _t := 0.0

func _init(s: Squad) -> void:
	squad = s
	game = s.game

func _foes(at: Vector2) -> int:
	return squad.recent(15.0).filter(func(k: Dictionary) -> bool: return k.pos.distance_to(at) < NEAR).size()

## Parte do time que vale a pena mandar ao ataque agora.
func weigh(atk: int, dfd: int) -> float:
	var us := squad.alive().size()
	var them := squad.foe_up()
	var sg := 1.0 if squad.id == 0 else -1.0
	var d: Dictionary = game.flags[dfd]
	var v := BASE + AHEAD * clampf((us + 1.0) / (them + 1.0) - 1.0, -0.7, 1.0)
	v -= FOE * mini(_foes(d.pos), 5)
	if d.prog * sg < 0.97:
		v -= PUSHED
	if dfd == game.home(squad.id):
		v -= HOME
	if atk == game.home(1 - squad.id):
		v += KILL
	if _first(atk, dfd):
		v += RACE
	if game.left < CLOCK and game.points[0] != game.points[1]:
		v += HASTE * (-1.0 if game.points[squad.id] > game.points[1 - squad.id] else 1.0)
	return clampf(v, 0.0, 1.0)

## Neutralizamos a zona deles antes de eles neutralizarem a nossa? Distância de quem está mais perto e o que já foi feito em cada uma.
func _first(atk: int, dfd: int) -> bool:
	var sg := 1.0 if squad.id == 0 else -1.0
	var a: Dictionary = game.flags[atk]
	var d: Dictionary = game.flags[dfd]
	var us := INF
	for q: Squad.Cell in squad.cells:
		if is_instance_valid(q.lead) and q.lead.alive and q.near > 1:
			us = minf(us, maxf(0.0, q.anchor.distance_to(a.pos) - game.world.flag_r) / RUN)
	var them := INF
	for k: Dictionary in squad.recent(15.0):
		them = minf(them, maxf(0.0, k.pos.distance_to(d.pos) - game.world.flag_r) / RUN)
	if them == INF or us == INF:
		return false
	return us + maxf(0.0, -a.prog * sg) * game.chain_time(atk, squad.id) / 3.0 < them + maxf(0.0, d.prog * sg) * game.chain_time(dfd, 1 - squad.id) / 3.0

func split(live: Array) -> void:
	var id := squad.id
	var atk := game.front(id)
	var dfd := game.front(1 - id)
	if atk < 0 or dfd < 0:
		return
	if atk != _atk:                      # zona nova: o ataque segue para ela se ainda tem gente
		_atk = atk
		go_t = game.clock
	for q: Squad.Cell in live:
		q.role = ATACA
		q.flag = -1
	if game.flags[dfd].owner != id:      # nada nosso pode ser tomado agora: todos à frente
		count = -1
		_open(live, atk)
		return
	var v := weigh(atk, dfd)
	share = lerpf(share, v, 0.5) if count >= 0 else v
	var n := live.size()
	if count < 0 or absf(share * n - count) > SWAP:
		count = roundi(share * n)
	count = clampi(count, 0, n)
	var a: Vector2 = game.flags[atk].pos
	var d: Vector2 = game.flags[dfd].pos
	# o esquadrão de uma pessoa vai aonde ela quer: conta para o lado de que está mais perto, e os outros completam
	var left := count
	var bots := []
	for q: Squad.Cell in live:
		if q.led_by_human():
			q.role = ATACA if q.anchor.distance_to(a) < q.anchor.distance_to(d) else DEFENDE
			left -= int(q.role == ATACA)
		else:
			bots.append(q)
	var cost := func(q: Squad.Cell) -> float: return q.anchor.distance_to(a) - q.anchor.distance_to(d) - (25.0 if q.was == ATACA else 0.0)
	bots.sort_custom(func(x: Squad.Cell, y: Squad.Cell) -> bool: return cost.call(x) < cost.call(y))
	for i in bots.size():
		bots[i].role = ATACA if i < left else DEFENDE
		bots[i].was = bots[i].role
	_pace(live.filter(func(q: Squad.Cell) -> bool: return q.role == ATACA and not q.led_by_human()), a)
	for q: Squad.Cell in live:
		_send(q, atk if q.role == ATACA else dfd)

## Sem nada a defender: o esquadrão mais perto toma a próxima zona, e os outros já vão para a seguinte do nosso lado.
func _open(live: Array, atk: int) -> void:
	go = true
	var step := 1 if squad.id == 0 else -1
	var far: int = game.flags.size() / 2
	var rest := live.duplicate()
	rest.sort_custom(func(x: Squad.Cell, y: Squad.Cell) -> bool: return x.anchor.distance_to(game.flags[atk].pos) < y.anchor.distance_to(game.flags[atk].pos))
	for i in rest.size():
		var k: int = atk + step * i
		if (far - k) * step < 0 or game.flags[k].owner >= 0:
			k = atk
		_send(rest[i], k)

## Quando o ataque sai: com gente bastante e junta. Se já custou gente demais, para e se reúne na zona que o time defende.
func _pace(men: Array, at: Vector2) -> void:
	var up := 0
	var all := 0
	var lag := 0.0
	var first := INF
	for q: Squad.Cell in men:
		up += q.near
		all += q.men.size()
		first = minf(first, q.anchor.distance_to(at))
		lag = maxf(lag, q.anchor.distance_to(at))
	if all == 0:
		go = true
		return
	var f := float(up) / all
	var strong := squad.alive().size() >= squad.foe_up() * 1.5
	if go and f < SPENT and not strong and first > game.world.flag_r * 2.0:
		go = false
		go_t = game.clock
	elif not go and (strong or f >= READY and lag - first < PACE or game.clock - go_t > WAIT):
		go = true
		go_t = game.clock
	if not go:
		for q: Squad.Cell in men:
			q.role = REUNE

func _send(q: Squad.Cell, i: int) -> void:
	if q.role == REUNE:
		i = game.front(1 - squad.id)
	if q.led_by_human():                 # quem conduz escolhe: cuida da zona em que ele está
		if game.flags[i].pos.distance_to(q.anchor) < 25.0:
			q.flag = i
	else:
		q.flag = i
	if q.flag >= 0:
		q.spot = game.flags[q.flag].pos
