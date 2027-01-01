class_name Match
extends Node3D
## Regras da partida. Unidades são Player ou Bot; as duas expõem os mesmos campos
## (team, alive, p2, eye, stance, speed, yaw, velocity, hit, revive, suppress).

signal feed(text: String, team: int)
signal too_close(by: Node3D, med: float)
signal wind_changed
signal uav_called                       ## 20 s sem confronto: o mapa mostra todos por 1 s
signal ended(winner: int, why: String)
signal hit_called(who: Node3D, by: Node3D, dist: float, energy: float, weapon: String)
signal denied(who: Node3D, by: Node3D)  ## highlander levou o hit e não acusou
signal nade_thrown(n: Nade)
signal nade_burst(n: Nade, p: Vector3, seed_: int)
signal revived(who: Node3D, p: Vector2)
signal out_called(who: Node3D)          ## eliminado por ficar no spawn adversário
signal player_down(by: Node3D, dist: float, weapon: String)
signal class_picked(who: Node3D, cls: String)      ## eliminado escolheu a classe da volta
signal taken(who: Node3D, bot: Node3D, state: Dictionary)      ## Eliminação: eliminado passa a jogar no lugar de um bot
signal saved(who: Node3D, by: Node3D)   ## torniquete aplicado: volta a jogar onde está
signal bled(who: Node3D)                ## ninguém socorreu a tempo
signal player_out(by: Node3D, dist: float, weapon: String)
signal crate_called(who: Node3D, p: Vector3, t0: float)      ## caixa de suprimentos a caminho
signal fob_placed(who: Node3D, p: Vector3, t0: float)       ## base avançada montada
signal fob_known(t: int)                ## o adversário descobriu a FOB do time t
signal fob_broken(t: int, by: Node3D)   ## FOB do time t destruída
signal restocked(who: Node3D)           ## encheu a munição na caixa
signal case_moved(kind: String, who: Node3D, p: Vector3)      ## maleta: "pega", "solta", "cai" ou "volta"

const COLORS: Array[Color] = [Color("2f8fe0"), Color("f0b323")]
const TEAMS := ["Azul", "Amarelo"]

var cfg := {"cls": "assault", "allies": 5, "foes": 6, "skill": "Realista", "mode": "dominio", "ff": false, "minutes": 15, "watch": false}
var mode := "dominio"
var world: World
var bbs: BBManager
var sfx: Sfx
var air: Air
var nav := Nav.new()
var squads: Array[Squad] = []
var units: Array = []
var player: Player
var clock := 0.0
var left := 0.0
var points := [0.0, 0.0]
var flags: Array = []            ## {id, name, pos, owner, prog}; prog de -1 (amarelo) a +1 (azul)
var over := false
var maleta: Maleta               ## objeto do modo Posse; null nos outros
var hot: HotZones                ## Posse: a zona de cada time, onde a maleta rende pontos. Zona única: a zona
var inside := [0, 0]             ## Zona única: quantos de pé de cada time estão dentro dela
var floors := [0, 0]             ## piso de cada time: os pontos não caem abaixo dele
var bip_at := Vector2.INF        ## onde a maleta estava no último bip
var bip_t := -99.0
var held := {}                   ## unidade -> s com a maleta
var respawn := {}
var picks := {}                  ## eliminado -> {cls, fit} com que volta; quem não está aqui volta com a mesma
var zone := {}                   ## unidade -> s dentro do spawn adversário
var client := false              ## true: quem manda é a máquina que hospeda
var peers := {}                  ## id de rede -> unidade
var _winds: Array[Vector2] = []  ## vento de cada período: (de onde vem em graus, m/s)
var _wind_rng := RandomNumberGenerator.new()
var _wind_i := 0
var _heard := {}
var _hint := 0.0
var uav_until := -1.0            ## até quando o mapa mostra todos
var _quiet := 0.0                ## s desde o último tiro contra alguém ou hit
var _warned := {}
var nades := {}                  ## chave -> Nade no ar ou no chão
var smokes: Array[Smoke] = []
var crates: Array[Caixa] = []
var called := [-1e9, -1e9]       ## relógio da última caixa de cada time
var fobs: Array = [null, null]   ## Fob de cada time, uma por vez
var fob_at := [-1e9, -1e9]       ## relógio da última FOB de cada time
var at_fob := {}                 ## pessoa -> escolheu renascer na FOB; vale até ela mudar
var _caps := [[], []]            ## zonas que cada time tomou, da mais antiga à última
var _fob_t := 0.0
var downed := {}                 ## abatido -> {left, prog, by, dist, weapon, trail, say}
var _tough := {}                 ## highlander -> horas dos últimos hits que não acusou
var _deny_t := {}                ## highlander -> quando gritou pela última vez
var _denies := {}                ## highlander -> gritos já dados
var _cries := {}                 ## unidade -> gritos já dados
var replaced := {}               ## bot -> nome de quem jogou no lugar dele
var guns := {}
var tables := {}

const UAV_QUIET := 20.0
const UAV_SHOW := 1.0
const FLAG_R := 9.0
const GOAL := 300.0
const HOLD_RATE := 0.5           ## Posse: pontos por segundo do time que está com a maleta dentro da sua Hot Zone
const ZONE_RATE := 0.5           ## Zona única: pontos por segundo do time com mais gente dentro
const LOSS_RATE := 0.25          ## Posse: pontos por segundo que perde quem está sem ela, até o piso
const OUT_POINTS := 2.0          ## Posse: pontos por adversário eliminado
const STEP := 10                 ## Posse: a cada 10 pontos alcançados, um novo piso
const BIP := 3.0                 ## s entre os bips da maleta
const GRAB_R := 1.5              ## m: quem passa a essa distância pega a maleta do chão
const CASE_BACK := 45.0          ## s esquecida no chão até voltar ao centro
const RATE := 0.5                ## pontos por segundo, por bandeira
const CHAIN_TIME := 14.0         ## Dominação em sequência: s para uma pessoa levar a primeira zona do time de neutra a sua; com três ou mais, um terço
const CHAIN_MORE := 8.0          ## s a mais por zona adiante na ordem do time
const CHAIN_BACK := 40.0         ## s para se desfazer sozinha uma captura incompleta
const ZONE_TIME := 3.0          ## tempo para sair do spawn adversário, s
const WIND_TIME := 300.0         ## o vento muda a cada 5 min
const WIND_TURN := 10.0          ## s para passar de um vento ao outro
const WIND_GUST := 0.10          ## rajada máxima na partida: entre as mudanças o vento fica estável
const BLEED: Array[float] = [30.0, 20.0, 10.0, 5.0]      ## s até o abatido ser eliminado: 1a queda, 2a, 3a, da 4a em diante
const FALLS_RESET := true        ## a conta das quedas zera a cada volta à base; false: vale pela partida inteira
const CRAWL := 0.4               ## m/s do abatido se arrastando
const CRAWL_WAIT := 0.6          ## s depois da queda até poder se arrastar
const HARD_HITS := 3             ## Realista: hits que derrubam um highlander...
const HARD_TIME := 2.0           ## ...se caírem todos dentro deste intervalo, s
const DENY_GAP := 1.3            ## s entre dois "não pegou, hein!" da mesma pessoa: um termina antes do outro
const CRY_EVERY := 11.0          ## s entre dois gritos do mesmo abatido, mais até 4: uns três em 30 s
const TQ := 3                    ## torniquetes por jogador, por vida
const TQ_TIME := 5.0             ## s para aplicar; enquanto isso a contagem para
const CARE_R := 2.2              ## m: alcance de quem socorre
const DRAG_GAP := 1.0            ## m entre quem puxa e o abatido
const DRAG_PACE := 0.45          ## fração da velocidade normal de quem puxa
const SEE_BLEED := 20.0          ## m: distância em que o time vê a contagem
const BLED_BACK := 5.0           ## s entre a eliminação por falta de socorro e a volta (o tempo no chão já foi a espera)
const BACK_MIN := 10.0           ## volta: s na própria base
const BACK_MAX := 25.0           ## volta: s na base adversária ou além

## Lista de unidades da partida. humans: [{peer, nick, cls, team, squad}]; o resto são bots.
static func make_plan(cfg: Dictionary, humans: Array) -> Array:
	var o := []
	var names := Roster.NAMES.duplicate()
	names.shuffle()
	for t in 2:
		var taken := []
		for h in humans:
			if int(h.team) == t:
				taken.append(h.cls)
				o.append({"team": t, "cls": h.cls, "nick": h.nick, "peer": h.peer, "fit": h.get("fit", ""), "pecas": h.get("pecas", {}), "squad": int(h.get("squad", 0))})
		var bots := mini(int(cfg.allies if t == 0 else cfg.foes), 12 - taken.size())
		var skill := str(cfg.get("skill", ""))
		var hard := range(bots)
		hard.shuffle()
		hard = hard.slice(0, Roster.draw_hard(skill, bots))
		var list := Roster.squad(bots, taken)
		for i in list.size():
			o.append({"team": t, "cls": list[i], "nick": names[o.size() % names.size()], "peer": "", "fit": Wear.random(list[i]), "level": Roster.draw_level(skill), "hard": i in hard})
	return o

func setup(w: World, b: BBManager, s: Sfx, a: Air, p: Player, c: Dictionary) -> void:
	world = w; bbs = b; sfx = s; air = a; player = p
	cfg.merge(c, true)
	mode = cfg.mode
	client = cfg.get("client", false)
	left = cfg.minutes * 60.0
	bbs.launched.connect(_aimed)
	_wind_rng.seed = world.map_seed
	air.zones_on = false
	air.gust = minf(air.gust, WIND_GUST)
	_wind()
	if flagged():
		for f in world.flags:
			flags.append({"id": f.id, "name": f.name, "pos": f.pos, "owner": -1, "prog": 0.0})
	var shut := []
	for q: Build in world.builds:
		shut.append_array(q.solid)
	nav.build(world.obstacles, world.posts, shut, [] if world.city else world.builds.map(func(q: Build) -> Rect2i: return Rect2i(Vector2i(q.c.round()) - Vector2i.ONE * 13, Vector2i.ONE * 27)))
	if world.city:
		nav.only_from(base(0))
	for q: Build in world.builds:
		nav.add_corners(q.corners())
	if mode == "posse":
		var c0 := nav.free_near(Vector2.ZERO)
		maleta = Maleta.new()
		add_child(maleta)
		maleta.home = Vector3(c0.x, world.floor_y(c0, world.height(c0.x, c0.y)), c0.y)
		maleta.global_position = maleta.home
		hot = HotZones.new()
		add_child(hot)
		hot.setup(self)
	if mode == "zona":
		hot = HotZones.new()
		add_child(hot)
		hot.setup(self)
	for i in 2:
		var q := Squad.new()
		q.id = i
		q.game = self
		squads.append(q)
	for k in Roster.WEAPONS:
		guns[k] = Roster.make(k, air)
		if not Roster.EXTRA.has(k):      # só os bots usam, e eles levam as de fábrica
			tables[k] = _table(guns[k])
	var me: String = cfg.get("me", "eu")
	var plan: Array = cfg.get("plan", [])
	if plan.is_empty():
		plan = make_plan(cfg, [{"peer": me, "nick": "Você", "cls": cfg.cls, "team": 0, "fit": Wear.chosen(cfg.cls)}] if player else [])
	var order := []                          # esquadrão de cada um; no spawn, os do mesmo ficam lado a lado
	for t in 2:
		var side := plan.filter(func(d: Dictionary) -> bool: return int(d.team) == t)
		var which := Squad.assign(side)
		for i: int in Squad.used(side):
			var q := Squad.Cell.new()
			q.name = Squad.NAMES[i]
			q.dir = -base(t).normalized()
			squads[t].cells.append(q)
		order.append(which)
	var n := [0, 0]
	for i in plan.size():
		var d: Dictionary = plan[i]
		var t := int(d.team)
		var mate: int = order[t][n[t]]
		var sp := spawn(t, _place(order[t], n[t]))
		n[t] += 1
		var u: Node3D
		if player and d.peer == me:
			u = player
			player.team = t
			player.squad = squads[t]
			player.nick = d.nick
			player.fit = Wear.valid(d.cls, str(d.get("fit", "")))
			player.equip(d.cls, guns)
			player.place(sp)
			player.yaw = facing(t)
		else:
			var k := Bot.new()
			k.game = self; k.world = world; k.nav = nav; k.bbs = bbs; k.sfx = sfx
			k.team = t
			k.cls = d.cls
			k.squad = squads[t]
			k.foe = squads[1 - t]
			k.gun = guns[d.cls]
			k.table = tables[d.cls]
			k.guns = guns
			k.tables = tables
			k.level = float(d.get("level", Roster.LEVELS.get(cfg.skill, 0.0)))
			k.hard = d.get("hard", false) == true
			k.nick = d.nick
			k.fit = str(d.get("fit", ""))
			if d.has("pecas"):
				k.looks = Parts.clean_looks(d.pecas)
			k.puppet = client or d.peer != ""
			k.process_mode = Node.PROCESS_MODE_PAUSABLE
			add_child(k)
			k.global_position = Vector3(sp.x, world.height(sp.x, sp.y), sp.y)
			u = k
		u.id = i
		if d.peer != "":
			peers[d.peer] = u
		units.append(u)
		squads[t].units.append(u)
		squads[t].cells[mate].men.append(u)
		if u is Bot:
			u.cell = squads[t].cells[mate]

## Tiro na direção de um adversário (mesmo que erre, ou pare no mato) conta como confronto; tiro para o nada, não.
func _aimed(s: BBManager.Shot, _origin: String) -> void:
	if not s.near_to.is_empty():
		_quiet = 0.0

## Mapa com todos, para os dois times. Quem hospeda decide a hora (net.gd avisa os outros).
func uav() -> void:
	uav_until = clock + UAV_SHOW
	uav_called.emit()

## Na Eliminação quem sai não volta; nos outros modos, sim.
func comes_back() -> bool:
	return mode != "eliminacao"

## Só o eliminado que ainda vai voltar troca de classe. Abatido à espera de socorro, não.
func can_pick(u: Node3D) -> bool:
	return not over and comes_back() and not u.alive and not u.down and not u.gone and respawn.has(u)

## Classe com que a pessoa volta, ou a atual se ela não escolheu outra.
func next_class(u: Node3D) -> String:
	return picks[u].cls if picks.has(u) else u.cls

## Limite por time (um Support), contado entre pessoas como no saguão: bot cede o lugar.
func class_free(u: Node3D, c: String) -> bool:
	var n := 0
	for v in peers.values():
		if v != u and is_instance_valid(v) and v.team == u.team and next_class(v) == c:
			n += 1
	return n < Roster.CLASSES[c].limit

func pick_class(u: Node3D, c: String, fit: String) -> bool:
	if not Roster.CLASSES.has(c) or not can_pick(u) or not class_free(u, c):
		return false
	picks[u] = {"cls": c, "fit": Wear.valid(c, fit)}
	class_picked.emit(u, c)
	return true

## Hora da volta, em quem hospeda: aplica a escolha. Se a classe tem limite, o bot que a ocupa fica com a que sobrou, na próxima volta dele.
func _change(u: Node3D) -> void:
	if not picks.has(u):
		return
	var q: Dictionary = picks[u]
	var old: String = u.cls
	recast(u, q.cls, q.fit)
	if old == q.cls or not peers.values().has(u):
		return
	var same := units.filter(func(v: Node3D) -> bool: return v != u and v.team == u.team and not v.gone and next_class(v) == q.cls)
	if same.size() >= Roster.CLASSES[q.cls].limit:
		for v in same:
			if not peers.values().has(v):
				picks[v] = {"cls": old, "fit": Wear.random(old)}
				return

## Roda igual em todas as máquinas, logo antes da volta.
func recast(u: Node3D, c: String, fit: String) -> void:
	picks.erase(u)
	if c != u.cls and Roster.CLASSES.has(c):
		u.become(c, fit)

## Eliminação: bots de pé do time que o eliminado `u` pode assumir, na ordem do time.
func takeable(u: Node3D) -> Array:
	if over or comes_back() or u == null or u.alive or u.down or u.gone:
		return []
	return squads[u.team].units.filter(func(v: Node3D) -> bool: return v is Bot and v.alive and not v.gone and not peers.values().has(v))

## Só quem hospeda. O corpo do bot, com posição, classe e munição, passa a ser o da pessoa; o bot sai da rodada.
## O time não ganha ninguém: a conta de quem está de pé fica igual.
func take_bot(u: Node3D, b: Node3D) -> bool:
	if client or not b in takeable(u):
		return false
	var s: Dictionary = b.state()
	taken.emit(u, b, s)
	apply_take(u, b, s)
	return true

## Roda igual em todas as máquinas.
func apply_take(u: Node3D, b: Node3D, s: Dictionary) -> void:
	replaced[b] = u.nick
	replaced.erase(u)
	squads[u.team].trade(u, b)
	b.vanish()
	u.take_over(s)
	# para o adversário é a mesma pessoa em campo: quem a via, marcava ou mirava continua
	var q := squads[1 - u.team]
	for d: Dictionary in [q.contacts, q.tags, zone]:
		if d.has(b):
			d[u] = d[b]
			d.erase(b)
	for v in q.units:
		if v is Bot:
			if v.aware.has(b):
				v.aware[u] = v.aware[b]
				v.aware.erase(b)
			if v.target == b:
				v.target = u
	_tough.erase(b)
	feed.emit("%s assumiu %s" % [u.nick, b.nick], u.team)

func holds(u: Node3D) -> bool:
	return maleta != null and maleta.holder == u

## Time que está com a maleta; -1 se ela está no chão.
func case_team() -> int:
	return maleta.holder.team if maleta and is_instance_valid(maleta.holder) else -1

## A maleta está rendendo pontos: quem a leva está na Hot Zone do próprio time.
func scoring() -> bool:
	var t := case_team()
	return t >= 0 and hot.has(t, maleta.p2())

## Zona única: time com mais gente dentro, que é quem pontua; -1 se há empate ou ninguém.
func zone_team() -> int:
	return -1 if mode != "zona" or inside[0] == inside[1] else (0 if inside[0] > inside[1] else 1)

## Conta na Zona única: de pé, dentro dela e fora das áreas de spawn, onde ninguém pode ser atacado.
func in_zone(u: Node3D) -> bool:
	return u.alive and not u.gone and hot.has(0, u.p2()) and u.p2().distance_to(base(0)) >= World.ZONE_R and u.p2().distance_to(base(1)) >= World.ZONE_R

## Regras da Zona única. Só quem hospeda; a contagem vai aos outros pela rede.
func _zone(dt: float) -> void:
	inside = [0, 0]
	for u in units:
		if in_zone(u):
			inside[u.team] += 1
	hot.move(dt)
	if zone_team() >= 0:
		points[zone_team()] += ZONE_RATE * dt

## Pontos do modo Posse: cada dezena alcançada vira o novo piso.
func score(t: int, n: float) -> void:
	points[t] += n
	floors[t] = maxi(floors[t], int(points[t] + 1e-6) / STEP * STEP)

## O que cada máquina faz sozinha: a maleta acompanha quem a leva e dá o bip, no mesmo instante em toda a sala.
func _case_tick(dt: float) -> void:
	maleta.follow()
	if is_instance_valid(maleta.holder):
		held[maleta.holder] = held.get(maleta.holder, 0.0) + dt
	if int(clock / BIP) != int(bip_t / BIP) or bip_t < 0.0:
		bip_t = clock
		bip_at = maleta.p2()
		sfx.play("bip", maleta.global_position + Vector3.UP * 0.3)
		if not client and is_instance_valid(maleta.holder):      # o bip entrega quem a carrega
			squads[1 - maleta.holder.team].report(maleta.holder, bip_at, 2.0)
	maleta.glow(clock - bip_t)

## Regras da maleta. Só quem hospeda.
func _possess(dt: float) -> void:
	var h: Variant = maleta.holder
	if h != null and (not is_instance_valid(h) or not h.alive):
		if is_instance_valid(h):
			move_case("cai", h, _case_floor(h.global_position))
		else:
			move_case("volta", null, maleta.home)
	if maleta.holder == null:
		if maleta.global_position.distance_to(maleta.home) > 0.5:
			maleta.loose += dt
		if is_instance_valid(maleta.from) and maleta.from.p2().distance_to(maleta.p2()) > GRAB_R + 1.0:
			maleta.from = null
		var best := GRAB_R
		var pick: Node3D = null
		for u in units:
			if u.alive and u != maleta.from and absf(u.global_position.y - maleta.global_position.y) < 1.2 and u.p2().distance_to(maleta.p2()) < best \
					and _free_line(u.global_position + Vector3.UP * 0.7, maleta.global_position + Vector3.UP * 0.3):
				best = u.p2().distance_to(maleta.p2())
				pick = u
		if pick:
			move_case("pega", pick, maleta.global_position)
	# nos spawns ninguém pode ser atacado: a maleta não entra neles
	if range(2).any(func(t: int) -> bool: return maleta.p2().distance_to(base(t)) < World.ZONE_R) or maleta.loose > CASE_BACK:
		move_case("volta", maleta.holder, maleta.home)
	hot.move(dt)
	var own := case_team()
	for t in 2:
		if t == own:                     # fora da zona, o time não ganha nem perde
			if scoring():
				score(t, HOLD_RATE * dt)
		else:
			points[t] = maxf(floors[t], points[t] - LOSS_RATE * dt)

func _free_line(a: Vector3, b: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()

func _case_floor(p: Vector3) -> Vector3:
	return Vector3(p.x, world.floor_y(Vector2(p.x, p.z), p.y), p.z)

func move_case(kind: String, who: Node3D, p: Vector3) -> void:
	case_moved.emit(kind, who, p)
	apply_case(kind, who, p)

## Roda igual em todas as máquinas.
func apply_case(kind: String, who: Node3D, p: Vector3) -> void:
	maleta.holder = who if kind == "pega" else null
	maleta.from = who if kind == "solta" else null
	maleta.loose = 0.0
	if kind != "pega":
		maleta.global_position = p
	maleta.follow()
	sfx.play("pino", maleta.global_position)
	feed.emit("A maleta voltou ao centro" if kind == "volta" else "%s %s a maleta" % [who.nick, {"pega": "pegou", "solta": "soltou", "cai": "perdeu"}[kind]], who.team if who else 0)

## Tecla B: deixa a maleta no chão, um passo à frente se houver espaço.
func drop_case(u: Node3D) -> void:
	if client or over or not holds(u) or not u.alive:
		return
	var a: Vector3 = u.global_position
	var b: Vector3 = a - Basis(Vector3.UP, u.yaw).z * 0.9
	if not _free_line(a + Vector3.UP * 0.7, b + Vector3.UP * 0.7) or nav.is_shut(Vector2(b.x, b.z)):
		b = a
	var f := _case_floor(b)
	move_case("solta", u, f if absf(f.y - a.y) < 0.8 else _case_floor(a))

## Time de quem está jogando nesta máquina.
func my_team() -> int:
	return player.team if player else 0

## Alguém caiu: a unidade sai da partida.
func drop(peer: String) -> void:
	var u: Variant = peers.get(peer)
	if u == null or not is_instance_valid(u):
		return
	peers.erase(peer)
	respawn.erase(u)
	picks.erase(u)
	downed.erase(u)
	u.gone = true
	u.alive = false
	u.down = false
	u.visible = false
	u.collision_layer = 0
	feed.emit("%s saiu da partida" % u.nick, u.team)

func _table(l: Loadout) -> Array:
	var o := []
	var calm := air.calm()
	var side := calm.copy()             # deriva para cada 1 m/s de vento lateral
	side.shelter = 1.0
	side.wind_from = 270.0
	side.wind_speed = 1.0
	side.refresh()
	for d in [10, 20, 30, 40, 50, 60, 70, 80]:
		var e := Solver.elevation_for(l, calm, d, -l.sight_height)
		var tr := Solver.run(l, calm, e, d + 1.0, 60.0)
		if d >= tr.t.size():
			break
		var dr := Solver.run(l, side, e, d + 1.0, 60.0)
		o.append([float(d), e, tr.t[d], dr.x[d] if d < dr.x.size() else 0.0])
	return o

func base(t: int) -> Vector2:
	return world.bases[t]

## Direção de quem nasce olhando para o centro do mapa.
func facing(t: int) -> float:
	var b := base(t)
	return atan2(b.x, b.y)

func spawn(t: int, i: int) -> Vector2:
	var b := base(t)
	var a := b.normalized()
	return nav.free_near(b + a.orthogonal() * (((i + 1) / 2) * (world.spread / 6.0 if i % 2 else -world.spread / 6.0)) + a * (i % 3) * 2.0)

## Número do lugar no spawn: da esquerda para a direita, um esquadrão depois do outro.
func _place(which: Array, i: int) -> int:
	var k := 0
	for j in which.size():
		if which[j] < which[i] or which[j] == which[i] and j < i:
			k += 1
	k -= which.size() / 2
	return k * 2 - 1 if k > 0 else -k * 2

## Volta longe dos adversários: escolhe o ponto mais seguro da área do spawn.
func safe_spawn(t: int) -> Vector2:
	var best := -1.0
	var b := base(t)
	var o := b
	for x: float in [0.0, -11.0 / 21.0 * world.spread, 11.0 / 21.0 * world.spread, -world.spread, world.spread]:
		var p := b + b.normalized().orthogonal() * (x + randf_range(-3, 3))
		if maxf(absf(p.x), absf(p.y)) > Nav.LIM - 5:
			continue
		var d := 60.0 - absf(x) * 0.12
		for u in squads[1 - t].units:
			if u.alive:
				d = minf(d, u.p2().distance_to(p))
		if d > best:
			best = d
			o = p
	return nav.free_near(o)

## Quem está na área do spawn adversário tem 3 s para sair.
func _zones(dt: float) -> void:
	for u in units:
		if u.alive and u.p2().distance_to(base(1 - u.team)) < World.ZONE_R:
			zone[u] = zone.get(u, 0.0) + dt
			if zone[u] >= ZONE_TIME and not client:
				out_called.emit(u)
				apply_out(u)
		else:
			zone.erase(u)

func apply_out(who: Node3D) -> void:
	zone.erase(who)
	_tough.erase(who)
	who.hit(null)
	for q in squads:
		q.forget(who)
	feed.emit("%s ficou no spawn adversário" % who.nick, who.team)
	if who == player:
		player_out.emit(null, 0.0, "")
	if comes_back() and not client:
		respawn[who] = back_time(who.team, who.p2())

## Tempo de volta: cresce com a distância entre o ponto do hit e a própria base.
func back_time(t: int, p: Vector2) -> float:
	return lerpf(BACK_MIN, BACK_MAX, clampf(p.distance_to(base(t)) / base(0).distance_to(base(1)), 0.0, 1.0))

func enemies_of(t: int) -> Array:
	return squads[1 - t].units

## Som do disparo: denuncia a posição aproximada para o outro time.
func shot_fired(u: Node3D, at: Vector3) -> void:
	if client:
		return
	if clock - _heard.get(u, -9.0) < 0.8:
		return
	_heard[u] = clock
	var r: float = {"assault": 60.0, "dmr": 55.0, "support": 75.0, "sniper": 34.0}[u.cls] * (0.75 if u is Bot and u.pist or u is Player and u.slot == 1 else 1.0)
	var p := Vector2(at.x, at.z)
	for v in squads[1 - u.team].units:
		if is_instance_valid(v) and v.alive:
			var d: float = v.p2().distance_to(p)
			if d < r:
				squads[1 - u.team].report(u, p, 2.0 + d * 0.16)
				return

## med: distância mínima da arma. Hit de mais perto que isso não vale, como no campo.
func body_hit(who: Node3D, by: Node3D, dist: float, energy: float, med := 0.0, weapon := "") -> void:
	if client or over or not who.alive or not is_instance_valid(by):
		return
	if by.team == who.team and not cfg.ff and by != who or by == who and weapon != "granada":      # a própria granada elimina
		return
	_quiet = 0.0
	if dist < med and by.team != who.team:
		if clock - _warned.get(by, -9.0) > 2.0:
			_warned[by] = clock
			too_close.emit(by, med)
		return
	if who is Bot and who.hard and _deny(who, by, weapon):
		return
	# hit de lado ou por trás: medida de que o flanco funcionou
	var to: Vector2 = by.p2() - who.p2()
	if by.team != who.team and absf(angle_difference(who.yaw, atan2(-to.x, -to.y))) > 1.0:
		squads[by.team].stats.laterais += 1
	if by.team != who.team:
		by.kills += 1
	hit_called.emit(who, by, dist, energy, weapon)
	apply_hit(who, by, dist, energy, weapon)

## Highlander: true se ainda não acusa o hit. O terceiro dentro de HARD_TIME conta como o de qualquer um.
func _deny(who: Bot, by: Node3D, weapon: String) -> bool:
	var h: Array = _tough.get(who, []).filter(func(t: float) -> bool: return clock - t <= HARD_TIME)
	h.append(clock)
	_tough[who] = h
	if h.size() >= HARD_HITS:
		return false
	who.suppress(1.0, by if by != who else null, Vector3.ZERO, weapon)      # sentiu: assusta como um raspão colado no corpo
	if clock - _deny_t.get(who, -99.0) >= DENY_GAP:
		_deny_t[who] = clock
		denied.emit(who, by)
		apply_deny(who, by)
	return true

## Voz do highlander: sorteada pela semente do mapa, sem repetir na partida e igual em toda a sala.
func _voice_of(who: Node3D) -> int:
	return world.map_seed + units.filter(func(u: Node3D) -> bool: return u is Bot and u.hard).find(who)

## "Não pegou, hein!". Roda igual em todas as máquinas.
func apply_deny(who: Node3D, by: Node3D) -> void:
	var n: int = _denies.get(who, 0)
	_denies[who] = n + 1
	sfx.deny(_voice_of(who), n, who.global_position + Vector3.UP * who.eye)
	if by == player:                     # de longe não dá para ouvir: quem acertou também lê
		feed.emit("%s: \"Não pegou, hein!\"" % who.nick, who.team)

## Socorro. Quem hospeda decide: cada unidade diz o que faz (act: 1 torniquete, 2 puxar) e em quem (act_on).
func can_care(u: Node3D, d: Node3D, reach: float) -> bool:
	return u != d and u.alive and not u.gone and d.down and u.team == d.team and absf(u.global_position.y - d.global_position.y) < 1.4 and u.p2().distance_to(d.p2()) < reach

## O abatido pode se arrastar: ninguém o puxa nem aplica o torniquete nele.
func can_crawl(d: Node3D) -> bool:
	var k: Dictionary = downed.get(d, {})
	return not k.is_empty() and k.prog <= 0.0 and k.puller == null and not k.hauled and clock - k.at >= CRAWL_WAIT

func helper(d: Node3D, what: int) -> Node3D:
	for u in squads[d.team].units:
		if u.act == what and u.act_on == d and can_care(u, d, CARE_R + (0.6 if what == 1 else 1.2)) and (what == 2 or u.tqs > 0):
			return u
	return null

func _care(dt: float) -> void:
	for d in downed.keys():
		var k: Dictionary = downed[d]
		var h: Node3D = null
		if client:                       # na sala, quem hospeda diz se alguém está socorrendo
			if k.prog <= 0.0:
				k.left = maxf(0.0, k.left - dt)
			_cry(d, k, dt, k.prog > 0.0)
			continue
		h = helper(d, 1)
		if h == null:
			k.left = maxf(0.0, k.left - dt)
			k.prog = 0.0
		else:
			k.prog = minf(1.0, k.prog + dt / TQ_TIME)
		_cry(d, k, dt, h != null)
		if h and k.prog >= 1.0:
			h.tqs -= 1
			apply_save(d, h)
			saved.emit(d, h)
		elif k.left <= 0.0:
			apply_bleed(d)
			bled.emit(d)
		elif h == null:
			_drag(d, k)

## O abatido segue exatamente por onde passou quem o puxa: não corta caminho por paredes nem quinas.
func _drag(d: Node3D, k: Dictionary) -> void:
	var h := helper(d, 2)
	if h == null:
		k.trail = []
		k.puller = null
		return
	if k.puller != h:
		k.trail = []
		k.puller = h
		var up := Vector3.UP * 0.6
		if not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(d.global_position + up, h.global_position + up, 1)).is_empty():
			k.puller = null              # parede entre os dois
			return
	var t: Array = k.trail
	if t.is_empty() or t[-1].distance_to(h.global_position) > 0.15:
		t.append(h.global_position)
	var len: float = h.global_position.distance_to(t[-1])
	var a: Vector3 = d.global_position
	for q: Vector3 in t:
		len += a.distance_to(q)
		a = q
	var go := minf(len - DRAG_GAP, 0.12)
	while go > 0.0 and not t.is_empty():
		var s: float = d.global_position.distance_to(t[0])
		if s <= go:
			d.global_position = t.pop_front()
			go -= s
		else:
			d.global_position = d.global_position.move_toward(t[0], go)
			go = 0.0

## Gritos de quem espera socorro. O sorteio sai do número da pessoa e da contagem, então é o mesmo em toda a sala.
func _cry(d: Node3D, k: Dictionary, dt: float, helped: bool) -> void:
	k.say -= dt
	if k.say > 0.0 or helped:
		return
	var n: int = _cries.get(d, 0)
	_cries[d] = n + 1
	var r := hash([d.id, n])
	k.say = CRY_EVERY + (r >> 8) % 40 * 0.1
	sfx.cry(d.id, r, d.global_position + Vector3.UP * 0.95)

## Torniquete posto: o abatido volta a jogar ali mesmo, com o que tinha.
func apply_save(who: Node3D, by: Node3D) -> void:
	downed.erase(who)
	who.stand()
	sfx.play("torniquete", who.global_position + Vector3.UP * 0.7)
	feed.emit("%s socorreu %s" % [by.nick, who.nick], who.team)

func apply_bleed(who: Node3D) -> void:
	var k: Dictionary = downed.get(who, {})
	downed.erase(who)
	who.hit(null)
	var by: Variant = k.get("by")
	var worth: bool = mode == "posse" and is_instance_valid(by) and by.team != who.team
	if worth and not client:
		score(by.team, OUT_POINTS)
	feed.emit("%s ficou sem socorro%s" % [who.nick, "  (%s +%d)" % [TEAMS[1 - who.team], OUT_POINTS] if worth else ""], who.team)
	if who == player:
		player_out.emit(k.get("by"), k.get("dist", 0.0), k.get("weapon", ""))
	if comes_back() and not client:
		respawn[who] = BLED_BACK

## Vento da partida: um sorteado no começo e outro a cada 5 min, sem mudar no intervalo.
## Depende só da semente e do relógio, então é igual em todas as máquinas da sala.
func _wind() -> void:
	var i := maxi(0, int(clock / WIND_TIME))
	while _winds.size() <= i:
		var from := _wind_rng.randf() * 360.0
		if not _winds.is_empty():          # sempre dá para notar a troca
			from = fposmod(_winds[-1].x + _wind_rng.randf_range(45.0, 315.0), 360.0)
		_winds.append(Vector2(from, _wind_rng.randf_range(1.5, 6.0)))
	var w := _winds[i]
	if i > 0:
		var f := smoothstep(0.0, WIND_TURN, clock - i * WIND_TIME)
		var a := _winds[i - 1]
		w = Vector2(fposmod(rad_to_deg(lerp_angle(deg_to_rad(a.x), deg_to_rad(w.x), f)), 360.0), lerpf(a.y, w.y, f))
	if not is_equal_approx(air.wind_from, w.x) or not is_equal_approx(air.wind_speed, w.y):
		air.wind_from = w.x
		air.wind_speed = w.y
		air.refresh()
	if i > _wind_i:
		wind_changed.emit()
	_wind_i = i

## Efeito do hit; roda igual em todas as máquinas.
func apply_hit(who: Node3D, by: Node3D, dist: float, _energy: float, weapon := "") -> void:
	_tough.erase(who)
	who.fall(by)
	var wait := BLEED[clampi(who.falls - 1, 0, BLEED.size() - 1)]
	downed[who] = {"left": wait, "total": wait, "hauled": false, "prog": 0.0, "by": by, "dist": dist, "weapon": weapon, "from": by.p2(), "from_y": by.global_position.y, "at": clock, "trail": [], "puller": null, "say": 0.7}
	squads[1 - who.team].forget(who)
	if by.team != who.team:
		squads[who.team].lost(who.p2(), by.p2())
	feed.emit("%s caiu na própria granada" % who.nick if who == by else "%s  >  %s%s" % [by.nick, who.nick, "  (granada)" if weapon == "granada" else ""], by.team)
	if by == player and who.team != by.team:
		sfx.kill()
	if who == player:
		player_down.emit(by, dist, weapon)

## Alguém arremessou. age: há quanto tempo, s (rede). k: chave dada por quem arremessou.
func throw_nade(u: Node3D, p: Vector3, v: Vector3, age := 0.0, k := -1) -> Nade:
	if u.nades <= 0:
		return null
	u.nades -= 1
	u.thrown = (u.thrown + 1) % 1000
	var n := Nade.new()
	n.key = k if k >= 0 else u.id * 1000 + u.thrown
	n.from = u
	n.smoke = Nade.is_smoke(u.cls)
	n.sfx = sfx
	add_child(n)
	age = clampf(age, 0.0, 0.5)
	n.place(p.snapped(Vector3.ONE * 0.001), v.snapped(Vector3.ONE * 0.001), clock - age)      # arredondado como vai pela rede
	if nades.has(n.key):
		nades[n.key].queue_free()
	nades[n.key] = n
	sfx.play("pino", p)
	n.advance(age)
	nade_thrown.emit(n)
	return n

func _nades(dt: float) -> void:
	for k in nades.keys():
		var n: Nade = nades[k]
		n.advance(dt)
		if n.time < n.due() - 1e-4:
			continue
		if not client:
			var s := randi() & 0x7fffffff
			var p := Nade.burst_point(get_world_3d().direct_space_state, n.at()).snapped(Vector3.ONE * 0.001)      # o mesmo ponto que vai pela rede
			nade_burst.emit(n, p, s)
			burst(k, n.from, p, s, 0.0, n.smoke)
		elif n.time > n.due() + 1.5:       # quem hospeda não confirmou
			nades.erase(k)
			n.queue_free()

## Explosão: 50 BBs, iguais em todas as máquinas. Só quem hospeda conta os hits (body_hit). A de fumaça só abre a nuvem.
func burst(k: int, who: Node3D, p: Vector3, s: int, age := 0.0, smoke := false) -> void:
	if nades.has(k):
		nades[k].queue_free()
		nades.erase(k)
	if smoke:
		sfx.play("fumaca", p)
		var c := Smoke.new()
		add_child(c)
		c.place(get_world_3d().direct_space_state, p, s, age)
		smokes.append(c)
		return
	sfx.play("granada", p)
	Nade.puff(self, p)
	if not is_instance_valid(who):
		return
	for r in Nade.rays(get_world_3d().direct_space_state, p, s):
		bbs.spawn(Nade.bb(), "granada", p, r[0] * r[1], Vector3.ZERO, who, p.y, age, r[2], "granada")
	if not client:
		shot_fired(who, p)

## O que a fumaça deixa ver entre dois pontos: 1 sem fumaça no caminho, Smoke.FLOOR no mínimo, mesmo com duas.
func veil(a: Vector3, b: Vector3) -> float:
	var o := 1.0
	for c in smokes:
		o = minf(o, c.veil(a, b))
	return o

func _smokes(dt: float) -> void:
	for i in range(smokes.size() - 1, -1, -1):
		smokes[i].advance(dt)
		if smokes[i].done():
			smokes[i].queue_free()
			smokes.remove_at(i)

## s até o time poder chamar outra caixa.
func crate_wait(t: int) -> float:
	return maxf(0.0, called[t] + Caixa.EVERY - clock)

## Onde a caixa pousa para quem apontou p: {p} no chão, a céu aberto e com passagem em volta, a até 14 m; ou {why}.
func crate_spot(t: int, p: Vector2, fits := Callable()) -> Dictionary:
	if not p.is_finite() or maxf(absf(p.x), absf(p.y)) > world.half:
		return {"why": "Fora do mapa."}
	if p.distance_to(base(1 - t)) < World.ZONE_R:
		return {"why": "No spawn adversário não dá."}
	var space := get_world_3d().direct_space_state
	for r in 8:
		for i in (1 if r == 0 else r * 6):
			var q := (p + Vector2.from_angle(i * TAU / maxf(1.0, r * 6.0)) * r * 2.0).round()
			if maxf(absf(q.x), absf(q.y)) > Nav.LIM - 4 or q.distance_to(base(1 - t)) < World.ZONE_R + 1.0:
				continue
			if range(9).any(func(n: int) -> bool: return nav.is_shut(q + Vector2(n % 3 - 1, n / 3 - 1))):
				continue
			if world.builds.any(func(b: Build) -> bool: return b.near(q) and b.depth(q) > 0.05):      # na trincheira ela taparia a passagem
				continue
			if fits.is_valid() and not fits.call(q):
				continue
			var y := world.floor_y(q, world.height(q.x, q.y))
			var free := true
			for d: Vector2 in [Vector2.ZERO, Vector2(0.6, 0), Vector2(-0.6, 0), Vector2(0, 0.6), Vector2(0, -0.6)]:
				var o := Vector3(q.x + d.x, y + 0.6, q.y + d.y)
				free = free and space.intersect_ray(PhysicsRayQueryParameters3D.create(o + Vector3.UP * Caixa.HIGH, o, 1)).is_empty()
			if free:
				return {"p": Vector3(q.x, y, q.y).snapped(Vector3.ONE * 0.001)}      # arredondado como vai pela rede
	return {"why": "Sem céu aberto aqui perto. Escolha um lugar descoberto."}

## Só quem hospeda. Devolve o motivo da recusa, ou "" se a caixa está a caminho.
func call_crate(u: Node3D, p: Vector2) -> String:
	if client or over or not u.alive:
		return "Agora não dá para chamar."
	if crate_wait(u.team) > 0.0:
		return "Seu time já chamou uma. Espere %s." % MapPanel.clock_text(crate_wait(u.team))
	var q := crate_spot(u.team, p)
	if q.has("why"):
		return q.why
	var t := snappedf(clock, 0.001)
	crate_called.emit(u, q.p, t)
	apply_crate(u, q.p, t)
	return ""

## Roda igual em todas as máquinas. Só o próprio time é avisado; o adversário vê o paraquedas.
func apply_crate(u: Node3D, p: Vector3, t: float) -> void:
	called[u.team] = t
	var c := Caixa.new()
	c.setup(u.team, p, t)
	add_child(c)
	c.advance(clock)
	crates.append(c)
	if u.team == my_team():
		feed.emit("%s chamou uma caixa de suprimentos" % u.nick, u.team)
		var cam := get_viewport().get_camera_3d()
		if cam:
			sfx.play("radio", cam.global_position)

## A munição é de cada máquina: a pessoa enche a sua; quem hospeda, a dos bots.
func _crates(dt: float) -> void:
	for i in range(crates.size() - 1, -1, -1):
		var c := crates[i]
		var was := c.landed
		c.advance(clock)
		if not c.landed:
			continue
		if not was:
			sfx.play("baque", c.spot + Vector3.UP * 0.3)
			var g := Vector2i(c.p2().round())      # os bots a contornam
			if not nav.is_shut(g):
				nav.grid.set_point_solid(g)
				c.shut.append(g)
		if c.left(clock) <= 0.0:
			for g in c.shut:
				nav.grid.set_point_solid(g, false)
			crates.remove_at(i)
			c.queue_free()
			continue
		if not c.solid and (player == null or player.p2().distance_to(c.p2()) > 1.1 or player.global_position.y > c.spot.y + Caixa.SIZE.y):
			c.harden()
		for u in units:
			if u != player and not (u is Bot and not u.puppet):
				continue
			if over or u.team != c.team or not u.alive or u.reload_t > 0.0 or u.act != 0 or not u.short() or bbs.clock - u.shot_at < 0.6 \
					or u.p2().distance_to(c.p2()) > Caixa.REACH or absf(u.global_position.y - c.spot.y) > 1.6:
				c.prog.erase(u)
				continue
			c.prog[u] = c.prog.get(u, 0.0) + dt
			if c.prog[u] >= Caixa.LOAD:
				c.prog.erase(u)
				u.restock()
				sfx.reload(Recarga.SOUND[u.cls][-1][1], u.global_position + Vector3.UP * 1.2)
				restocked.emit(u)

# ---------- FOB ----------
## s até o time poder montar outra FOB.
func fob_wait(t: int) -> float:
	return maxf(0.0, fob_at[t] + Fob.EVERY - clock)

## De onde se contam os 100 m: a última zona que o time tomou e ainda é dele; sem nenhuma, o próprio spawn.
func fob_anchor(t: int) -> Dictionary:
	for k in range(_caps[t].size() - 1, -1, -1):
		var f: Dictionary = flags[_caps[t][k]]
		if f.owner == t:
			return {"pos": f.pos, "name": f.id, "flag": true}
	return {"pos": base(t), "name": "seu spawn", "flag": false}

## Onde a FOB fica para quem apontou p: {p}, no chão, a céu aberto e com espaço em volta, a até 14 m; ou {why}.
## Em rua estreita, tem de sobrar passagem de um lado dela.
func fob_spot(t: int, p: Vector2) -> Dictionary:
	var a := fob_anchor(t)
	if p.is_finite() and p.distance_to(a.pos) > Fob.RANGE:
		return {"why": "Longe demais: %d m de %s. O máximo é %d m." % [ceili(p.distance_to(a.pos)), a.name, roundi(Fob.RANGE)]}
	return crate_spot(t, p, func(q: Vector2) -> bool:
		return q.distance_to(a.pos) <= Fob.RANGE \
			and [-2, 2].any(func(x: int) -> bool: return range(-1, 2).all(func(y: int) -> bool: return not nav.is_shut(q + Vector2(x, y)))) \
			and not flags.any(func(f: Dictionary) -> bool: return q.distance_to(f.pos) < 4.0) \
			and (maleta == null or q.distance_to(maleta.p2()) > 4.0 and q.distance_to(Vector2(maleta.home.x, maleta.home.z)) > 4.0) \
			and not crates.any(func(c: Caixa) -> bool: return q.distance_to(c.p2()) < 3.5) \
			and not units.any(func(u: Node3D) -> bool: return not u.gone and (u.alive or u.down) and q.distance_to(u.p2()) < 2.0))

## Só quem hospeda. Devolve o motivo da recusa, ou "" se a FOB foi montada.
func call_fob(u: Node3D, p: Vector2) -> String:
	if client or over or not comes_back() or not u.alive:
		return "Agora não dá para montar."
	if fob_wait(u.team) > 0.0:
		return "Seu time já montou uma. Espere %s." % MapPanel.clock_text(fob_wait(u.team))
	var q := fob_spot(u.team, p)
	if q.has("why"):
		return q.why
	var t := snappedf(clock, 0.001)
	fob_placed.emit(u, q.p, t)
	apply_fob(u, q.p, t)
	return ""

## Roda igual em todas as máquinas. A nova substitui a anterior. Só o próprio time é avisado.
func apply_fob(u: Node3D, p: Vector3, t: float) -> void:
	_drop_fob(u.team)
	fob_at[u.team] = t
	var f := Fob.new()
	f.setup(u.team, p)
	add_child(f)
	fobs[u.team] = f
	for x in range(-1, 2):               # os bots a contornam
		var g := Vector2i(f.p2().round()) + Vector2i(x, 0)
		if not nav.is_shut(g):
			nav.grid.set_point_solid(g)
			f.shut.append(g)
	sfx.play("baque", p + Vector3.UP * 0.3)
	if u.team == my_team():
		feed.emit("%s montou uma FOB" % u.nick, u.team)

func _drop_fob(t: int) -> void:
	var f: Fob = fobs[t]
	if f == null:
		return
	for g in f.shut:
		nav.grid.set_point_solid(g, false)
	fobs[t] = null
	f.body.collision_layer = 0
	f.queue_free()

## Uma BB acertou a FOB. Só quem hospeda conta, e só tiro do adversário: ricochete e granada não valem.
func fob_shot(f: Fob, by: Node3D, weapon: String) -> void:
	if client or over or not is_instance_valid(by) or by.team == f.team or weapon == "granada" or fobs[f.team] != f:
		return
	f.hp -= 1
	if clock - f.hit_t > 1.0:            # quem atira nela se denuncia
		squads[f.team].report(by, by.p2(), 5.0)
	f.hit_t = clock
	if f.hp <= 0:
		fob_broken.emit(f.team, by)
		break_fob(f.team, by)

## Roda igual em todas as máquinas.
func break_fob(t: int, by: Node3D) -> void:
	var f: Fob = fobs[t]
	if f == null:
		return
	Nade.puff(self, f.heart())
	sfx.play("granada", f.heart())
	feed.emit("%s destruiu a FOB do %s" % [by.nick, TEAMS[t]], by.team)
	_drop_fob(t)

## Onde a pessoa ou o bot vai renascer. Bot sempre prefere a FOB (pedido do Lucas); pessoa, só se escolheu.
func to_fob(u: Node3D) -> bool:
	return fobs[u.team] != null and (at_fob.get(u, false) or not peers.values().has(u))

## Em volta da FOB, do lado mais longe dos adversários e sem parede no meio.
func fob_spawn(t: int) -> Vector2:
	var f: Fob = fobs[t]
	var space := get_world_3d().direct_space_state
	var best := -INF
	var o := Vector2.INF
	for i in 36:
		var q: Vector2 = (f.p2() + Vector2.from_angle(i * TAU / 12.0 + randf() * 0.4) * [3.0, 4.2, 5.4][i / 12]).round()
		if nav.is_shut(q) or q.distance_to(base(1 - t)) < World.ZONE_R + 1.0:
			continue
		var y := world.height(q.x, q.y)
		if absf(y - f.spot.y) > 2.0 or not space.intersect_ray(PhysicsRayQueryParameters3D.create(f.spot + Vector3.UP * 1.6, Vector3(q.x, y + 1.0, q.y), 1)).is_empty():
			continue
		var v := randf() * 4.0
		var near := 60.0
		for u in units:
			if u.gone or not (u.alive or u.down):
				continue
			var d: float = u.p2().distance_to(q)
			if u.team != t:
				near = minf(near, d)
			if d < 1.3:
				v -= 100.0
		if v + near > best:
			best = v + near
			o = q
	return o if o != Vector2.INF else nav.free_near(f.p2() + Vector2(0, 3))

func _fobs(dt: float) -> void:
	var f: Fob = fobs[my_team()]
	if f and f.hp < f.said and clock - f.said_t > Fob.WARN:
		f.said_t = clock
		feed.emit("Sua FOB está sob ataque: %d de %d" % [f.hp, Fob.HITS], 1 - f.team)
	if f:
		f.said = f.hp
	_fob_t -= dt
	if client or over or not comes_back() or _fob_t > 0.0:
		return
	_fob_t = 1.0
	for t in 2:
		if fobs[t] and not fobs[t].known and (fobs[t].born.size() >= Fob.TELL or squads[1 - t].alive().any(func(u: Node3D) -> bool: return _sees_fob(u, fobs[t]))):
			fob_known.emit(t)
			tell_fob(t)
	for t in 2:                          # com uma pessoa no time, é ela quem escolhe; só de bots, o time monta sozinho
		if fob_wait(t) <= 0.0 and not peers.values().any(func(u: Variant) -> bool: return is_instance_valid(u) and u.team == t):
			_fob_auto(t)

func _sees_fob(u: Node3D, f: Fob) -> bool:
	var to: Vector2 = f.p2() - u.p2()
	if to.length() > Fob.SIGHT or absf(angle_difference(u.yaw, atan2(-to.x, -to.y))) > 1.0:
		return false
	var a: Vector3 = u.global_position + Vector3.UP * u.eye + u.side(u.eye)
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, f.heart(), 1))
	return not h.is_empty() and h.collider == f.body and bbs.view(a, f.heart()) * world.clima.clear(to.length()) * veil(a, f.heart()) > 0.15

## O adversário do time t descobriu a FOB dele. Roda igual em todas as máquinas.
func tell_fob(t: int) -> void:
	if fobs[t] == null or fobs[t].known:
		return
	fobs[t].known = true
	if t != my_team():
		feed.emit("FOB adversária localizada", my_team())

## Time só de bots: 30 m atrás da última zona tomada; sem zona, a caminho do centro. Mantém a que ainda está no alcance.
func _fob_auto(t: int) -> void:
	var a := fob_anchor(t)
	if fobs[t] != null and fobs[t].p2().distance_to(a.pos) <= Fob.RANGE or flagged() and not a.flag and clock < 90.0:
		return
	var up := squads[t].alive()
	if up.is_empty():
		return
	var p: Vector2 = a.pos.move_toward(base(t), 30.0) if a.flag else base(t).move_toward(Vector2.ZERO, minf(80.0, base(t).length() * 0.7))
	if squads[1 - t].alive().any(func(u: Node3D) -> bool: return u.p2().distance_to(p) < 35.0):
		return
	call_fob(up[0], p)

func _physics_process(dt: float) -> void:
	clock += dt
	_fobs(dt)
	_nades(dt)
	_smokes(dt)
	_crates(dt)
	if over:
		return
	left -= dt
	_wind()
	_zones(dt)
	_care(dt)
	if maleta:
		_case_tick(dt)
	if client:
		for u in respawn.keys():
			respawn[u] = maxf(0.1, respawn[u] - dt)      # a ordem de voltar vem de quem hospeda
		return
	_quiet += dt
	if _quiet >= UAV_QUIET:
		_quiet = 0.0
		uav()
	for q in squads:
		q.tick(dt)
	if mode == "sequencia":
		_chain(dt)
	elif mode == "dominio":
		for i in flags.size():
			_flag(i, dt)
		for t in 2:
			if points[t] >= GOAL and not over:
				_end(t, "%d pontos" % GOAL)
	if maleta:
		_possess(dt)
	if mode == "zona":
		_zone(dt)
	if comes_back():
		for u in respawn.keys():
			respawn[u] -= dt
			if respawn[u] <= 0.0:
				respawn.erase(u)
				var p := fob_spawn(u.team) if to_fob(u) else safe_spawn(u.team)
				if to_fob(u):
					fobs[u.team].born.append(clock)
				_change(u)
				u.revive(p)
				revived.emit(u, p)
	else:
		var n := [squads[0].alive().size(), squads[1].alive().size()]
		# ninguém se achando: o rádio dá uma pista vaga para os dois lados
		if clock > 35.0 and clock - _hint > 18.0:
			_hint = clock
			for q in squads:
				var e := squads[1 - q.id].alive()
				if q.contacts.is_empty() and not e.is_empty():
					var u: Node3D = e.pick_random()
					q.report(u, u.p2(), 16.0)
		if n[0] == 0 or n[1] == 0:
			_end(0 if n[1] == 0 and n[0] > 0 else (1 if n[0] == 0 and n[1] > 0 else -1), "Time adversário eliminado")
	if left <= 0.0 and not over:
		var a: float = points[0] if comes_back() else float(squads[0].alive().size())
		var b: float = points[1] if comes_back() else float(squads[1].alive().size())
		if mode in ["posse", "zona"]:      # vale o que o placar mostra
			a = floorf(a)
			b = floorf(b)
		_end(-1 if is_equal_approx(a, b) else (0 if a > b else 1), "Tempo esgotado")

func _flag(i: int, dt: float) -> void:
	var f: Dictionary = flags[i]
	var n := [0, 0]
	for u in units:
		if u.alive and u.p2().distance_to(f.pos) < FLAG_R:
			n[u.team] += 1
	if n[0] > 0 and n[1] == 0:
		f.prog = minf(1.0, f.prog + dt * minf(n[0], 3) / 14.0)
	elif n[1] > 0 and n[0] == 0:
		f.prog = maxf(-1.0, f.prog - dt * minf(n[1], 3) / 14.0)
	var o: int = f.owner
	if f.prog >= 1.0:
		f.owner = 0
	elif f.prog <= -1.0:
		f.owner = 1
	elif f.owner == 0 and f.prog < 0.0 or f.owner == 1 and f.prog > 0.0:
		f.owner = -1
	if o != f.owner:
		flag_changed(i)
	if f.owner >= 0:
		points[f.owner] += dt * RATE

## Modos com bandeiras.
func flagged() -> bool:
	return mode in ["dominio", "sequencia"]

## Dominação em sequência: a zona mais perto da base do time; perdê-la é perder a partida.
func home(t: int) -> int:
	return 0 if t == 0 else flags.size() - 1

## A única zona que o time pode tomar agora: a primeira, na ordem dele, que não é sua. O Azul vai de A a E; o Amarelo, de E a A.
## -1: todas são dele.
func front(t: int) -> int:
	for k in flags.size():
		var i := k if t == 0 else flags.size() - 1 - k
		if flags[i].owner != t:
			return i
	return -1

## s para uma pessoa do time levar a zona de neutra a sua: quanto mais adiante na ordem dele, mais demora.
func chain_time(i: int, t: int) -> float:
	return CHAIN_TIME + CHAIN_MORE * (i if t == 0 else flags.size() - 1 - i)

## s até n pessoas do time terminarem de tomar a zona, sem ninguém atrapalhando.
func chain_left(i: int, t: int, n: int) -> float:
	return (1.0 - flags[i].prog * (1.0 if t == 0 else -1.0)) * chain_time(i, t) / clampi(n, 1, 3)

## Gente de pé de cada time no círculo de uma zona.
func at_flag(p: Vector2) -> Array:
	var n := [0, 0]
	for u in units:
		if u.alive and u.p2().distance_to(p) < world.flag_r:
			n[u.team] += 1
	return n

## Uma zona por vez para cada time. Tomar a do adversário passa por neutralizá-la; enquanto está neutra, ele também precisa dela
## para voltar a avançar. Com gente dos dois times dentro, nada muda. Sem ninguém disputando, o que foi feito pela metade se desfaz aos poucos.
func _chain(dt: float) -> void:
	for i in flags.size():
		var f: Dictionary = flags[i]
		var n := at_flag(f.pos)
		if n[0] > 0 and n[1] > 0:        # um defensor dentro segura a zona, como no Domínio
			continue
		var o: int = f.owner
		var t := 0 if n[0] > 0 else 1
		if n[t] > 0 and (o == t or front(t) == i):
			f.prog = clampf(f.prog + dt * mini(n[t], 3) / chain_time(i, t) * (1.0 if t == 0 else -1.0), -1.0, 1.0)
		else:
			f.prog = move_toward(f.prog, [0.0, 1.0, -1.0][o + 1], dt / CHAIN_BACK)
		if f.prog >= 1.0:
			f.owner = 0
		elif f.prog <= -1.0:
			f.owner = 1
		elif o == 0 and f.prog < 0.0 or o == 1 and f.prog > 0.0:
			f.owner = -1
		if o != f.owner:
			flag_changed(i)
	for t in 2:
		points[t] = float(flags.filter(func(f: Dictionary) -> bool: return f.owner == t).size())
		if flags[home(1 - t)].owner == t and not over:
			_end(t, "%s tomou a última zona" % TEAMS[t])

func flag_changed(i: int) -> void:
	var f: Dictionary = flags[i]
	if f.owner >= 0:
		_caps[f.owner].erase(i)
		_caps[f.owner].append(i)
	feed.emit("%s tomou %s, %s" % [TEAMS[f.owner], f.id, f.name] if f.owner >= 0 else "%s neutralizada" % f.id, maxi(f.owner, 0))
	world.set_flag(i, COLORS[f.owner] if f.owner >= 0 else Color.WHITE)

func _end(w: int, why: String) -> void:
	over = true
	ended.emit(w, why)
