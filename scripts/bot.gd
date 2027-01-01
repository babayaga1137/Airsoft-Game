class_name Bot
extends CharacterBody3D
var _climb_t := -99.0
## Jogador controlado pela IA. Recebe um papel do Squad e resolve sozinho o resto:
## perceber, achar abrigo, espiar, atirar, recarregar, reagir à supressão.

const EYE := {"em pé": 1.60, "agachado": Player.EYE["agachado"], "deitado": 0.34}
const PACE := {"em pé": 1.0, "agachado": 0.5, "deitado": 0.18}
## Dificuldade: erro de mira (mrad), reação (s), visão, recuperação da supressão
const SKILL := {"Recruta": [15.0, 0.85, 0.5, 0.15], "Veterano": [10.0, 0.5, 0.75, 0.22], "Elite": [5.5, 0.28, 1.15, 0.32]}

const TAG_EVERY := 12.0         ## s entre dois tags do mesmo bot
const WINDAGE := [0.3, 0.75, 0.95]      ## parte do vento que compensa: Recruta, Veterano, Elite

var game: Match
var squad: Squad
var foe: Squad
var world: World
var nav: Nav
var bbs: BBManager
var sfx: Sfx
var gun: Loadout
var table: Array = []
var team := 0
var cls := "assault"
var nick := ""
var level := 0.0                ## habilidade: -1 Recruta, 0 Veterano, 1 Elite; na Realista, cada um tem a sua
var hard := false               ## highlander: não acusa o hit (Match.body_hit)
var fit := ""                   ## roupa
var looks := {}                 ## peças das armas de quem joga de outra máquina (Parts); bots usam as de fábrica

# estado comum a Player e Bot
var alive := true
var falls := 0                  ## quedas desde a última volta: cada uma dá menos tempo para o socorro
var crawl_to := Vector3.INF     ## abatido: até onde se arrasta (bot) ou onde a pessoa disse que está (sala)
var down := false               ## abatido: agachado, à espera de um torniquete
var tqs := Match.TQ             ## torniquetes
var act := 0                    ## 1 aplicando torniquete, 2 puxando
var act_on: Node3D
var fetch := false               ## o time mandou buscar a maleta (Squad._runner)
var rescue: Node3D              ## abatido que o time mandou socorrer (Squad._medics)
var aid_why := {}               ## abatido -> por que não foi socorrê-lo na última avaliação
var aid_fear := ""             ## por que largou o último socorro
var _aid_cd := 0.0              ## s até aceitar outro socorro depois de desistir de um
var _crawl_t := 0.0
var den := Vector2.INF          ## abatido: lugar atrás da cobertura para onde vai
var _den_way := PackedVector2Array()
var _haul := []                 ## pontos por onde puxa o abatido antes de socorrer: o lugar dele e o de quem socorre
var _slot := Vector2.INF        ## lugar de quem socorre, ao lado do último refuge()
var _kneel := Vector2.INF       ## lado escondido de onde aplica o torniquete
var _kneel_t := 0.0
var _haul_t := 0.0
var _aid_via := Vector2.INF     ## desvio para chegar ao abatido por trás
var aid_plan := {}
var _haul_for: Node3D
var stance := "em pé"
var eye := 1.6
var speed := 0.0
var heat := 0.0            ## tiro contínuo, 0 a 1: abre a dispersão da M249 (Roster.heat_spread)
var shot_at := -99.0       ## relógio das BBs no último tiro
var unrest := 0.0               ## velocidade recente, m/s: abre a dispersão (Roster.move_spread)
var nades := 0
var thrown := 0
var _nade_cd := 0.0
var lean := 0.0
var supp := 0.0                 ## supressão 0..1
var stam := Stamina.new()
var _rest := false              ## em marcha: anda até o fôlego voltar
var _dash := false              ## correndo de fato, e não só com vontade (run)
var _fear := 0.0                ## s fugindo de uma granada
var kills := 0
var deaths := 0
var ammo := 0
var spare := 0
var reload_t := 0.0
var _reload_d := 1.0            ## quanto dura esta recarga, s
var reloading := false          ## marionete: quem hospeda ou a pessoa disse que está recarregando
var _re_t := 0.0
var _re := Recarga.new()
var _bent := false

var pist := false               ## pistola na mão
var guns := {}
var tables := {}
var _ammo2 := 0
var gone := false               ## saiu da partida
var id := 0
# marionete: pessoa em outra máquina, ou qualquer unidade no lado do cliente
var puppet := false
var buf: Array = []             ## [t, p, yaw, pitch, stance, vel]
const DELAY := 0.1

# ordem do time
var cell := Squad.Cell.new()     ## esquadrão
var _leap := false                ## lance ainda sem chegar a um abrigo
var sent := -99.0               ## último lance mandado por Squad._escort
var keep := Vector2.INF          ## bandeira a tomar: só servem abrigos dentro do círculo dela
var room := 14.0                ## m em volta do posto onde procura abrigo
var task := ""
var post := Vector2.ZERO
var face := Vector2.ZERO

# percepção
var aware := {}
var aimed := false              ## boneco de outra máquina: está na luneta
var _scope_t := 0.0             ## s até tirar o olho da luneta
var _veil := {}                 ## adversário -> quanto a fumaça deixava ver dele na última olhada
var target: Node3D
var seen := false
var seen_h := 1.0
var _seen_t := 0.0              ## tempo contínuo vendo o alvo
var _seen_at := -99.0

# movimento e abrigo
var path := PackedVector2Array()
var _pi := 0
var dest := Vector2.INF
var _goal := Vector2.INF        ## destino final; dest pode ser só o trecho atual
var run := false
var cov := {}
var cov_k: Variant = null
var _perch: Array = []           ## subida em uso (escada até o posto), do chão para cima
var _way_out := PackedVector2Array()
var out := false
var peek_t := 0.0
var pside := 0
var _cov_cd := 0.0
var _arrived := false
var _hop := 0.0                  ## lance: até quando fica neste abrigo antes do próximo

# mira e tiro
var yaw := 0.0
var pitch := 0.0
var _err := Vector2.ZERO
var _err_to := Vector2.ZERO
var _err_t := 0.0
var _cool := 0.0
var _burst := 0
var _settle := 0.0
var _lane := false              ## linha de tiro livre (avaliada 5x por segundo)
var _supp_ok := false
var guess := Vector3.INF        ## onde acha que o adversário está ou vai aparecer: mira ali, e atira para segurá-lo
var raze := Vector3.INF         ## ponto da FOB adversária em que está atirando
var _guess_c := {}              ## o contato que gerou o palpite
var _guess_t := 0.0             ## s até escolher outro
var _shots := 0

var _think := 0.0
var _body: Dictionary
var _cap := CapsuleShape3D.new()
var _col := CollisionShape3D.new()
var _step := 0.0
var _steps := Steps.new()
var _crouch := 0.0
var _tuck := 0.0                ## arma baixada, 0 a 1
var _tucked := false
var _tuck_t := 0.0
var raised := false             ## sem espaço à frente: a arma está erguida e não atira (Reach)
var _raise := 0.0
var _prone := 0.0
var _out_t := 0.0
var _snd := 0.0
var _tag_at := -99.0
var _off := 0.0

func _ready() -> void:
	set_meta("kind", "corpo")
	collision_layer = 2
	collision_mask = 0
	_cap.radius = 0.24
	_cap.height = 1.76
	_col.shape = _cap
	_col.position.y = 0.88
	add_child(_col)
	_body = Kit.soldier(self, cls, Match.COLORS[team], Wear.valid(cls, fit), looks)
	add_child(Glint.new(self))
	_think = randf() * 0.2
	ammo = gun.mag
	nades = Nade.count(cls)
	spare = Roster.CLASSES[cls].spare
	_ammo2 = guns.pistol.mag
	yaw = game.facing(team)

## Inclinação: lean de -1 (esquerda) a +1 (direita). Deslocamento lateral da cabeça, em m.
const LEAN := {"em pé": 0.38, "agachado": 0.30, "deitado": 0.16}

## Deslocamento lateral do corpo na altura h.
func side(h: float) -> Vector3:
	return Basis(Vector3.UP, yaw).x * lean * LEAN[stance] * clampf(h / maxf(eye, 0.1), 0.0, 1.1)

func p2() -> Vector2:
	return Vector2(global_position.x, global_position.z)

func ideal() -> float:
	return {"assault": 24.0, "dmr": 38.0, "support": 28.0, "sniper": 52.0}[cls]

func sees_focus() -> bool:
	return seen or _supp_ok and squad.now() - _guess_c.t < 7.0

func _s(i: int) -> float:
	return trait_of(level, i)

## Entre os níveis fixos, e um pouco além deles, muda em proporção constante.
static func trait_of(l: float, i: int) -> float:
	var a: float = SKILL["Veterano"][i]
	return a * pow(SKILL["Elite" if l > 0.0 else "Recruta"][i] / a, absf(l))

static func windage(l: float) -> float:
	return clampf(WINDAGE[1] + l * (WINDAGE[2] - WINDAGE[1] if l > 0.0 else WINDAGE[1] - WINDAGE[0]), 0.0, 1.0)

func _wr() -> Array:
	return Roster.PISTOL.range if pist else Roster.CLASSES[cls].range

func hold_pistol(on: bool) -> void:
	if on == pist or _body.pistol == null:
		return
	_unbend()
	pist = on
	(_body.gun as Node3D).visible = not on
	(_body.pistol as Node3D).visible = on
	gun = guns.pistol if on else guns[cls]
	table = tables.pistol if on else tables[cls]
	var a := ammo
	ammo = _ammo2
	_ammo2 = a
	reload_t = 0.0
	_cool = 0.6
	_burst = 0

# ---------- ordens ----------
func order(kind: String, pos: Vector2, look: Vector2) -> void:
	if not alive:
		return
	if kind != task:
		if kind == "segurar":
			squad.stats.angulos += 1
		if kind == "avançar":
			if climbing():
				_hop = randf_range(1.2, 3.6)      # chega à janela e olha um pouco antes de seguir
			else:
				_leave_cover()
		_arrived = false
	elif post.distance_to(pos) < 9.0 and kind != "cobrir":
		face = look
		return
	task = kind
	post = squad.legal(pos)
	face = look
	if cov_k == null:
		dest = Vector2.INF
	_arrived = false

## Lance: corre até um abrigo já escolhido (Squad._cover). Sem abrigo por perto, até o ponto p, e se agacha.
func bound(k: Variant, c: Dictionary, p: Vector2, look: Vector2) -> void:
	if not alive:
		return
	if climbing():                       # fica fora deste lance; o esquadrão não espera por ele
		task = "segurar"
		post = squad.legal(cov.hide)
		face = look
		_leap = false
		_arrived = true
		return
	_leave_cover()
	task = "lance"
	_leap = true
	post = squad.legal(p)
	face = look
	dest = Vector2.INF
	_arrived = false
	if k != null:
		_take(k, c)
	else:
		_go(post, true)

const RAZE_AT := 38.0            ## m de onde atira na FOB [arbitrado]
const RAZE_SEE := 70.0           ## m de onde a nota e vai até ela
const RAZE_MEN := 3              ## bots por vez; o resto segue com o esquadrão

## O Sniper não entra: com ferrolho, 100 tiros não valem a exposição.
func can_raze() -> bool:
	return cls != "sniper" and spare >= 2

## FOB adversária à vista: chega mais e atira nela até acabar. Quem está só de passagem deixa qualquer contato vir antes.
func _siege(t: Vector2) -> bool:
	raze = Vector3.INF
	var f: Fob = game.fobs[1 - team]
	var sent := cell.camp == 1 - team    # é a tarefa do esquadrão: atira mesmo com contato, se não vê ninguém
	if f == null or seen or t != Vector2.INF and p2().distance_to(t) < (18.0 if sent else 50.0) or supp > (0.5 if sent else 0.3) or pist or not can_raze() or game.holds(self):
		return false
	var d := p2().distance_to(f.p2())
	if d > RAZE_SEE:
		return false
	var a := global_position + Vector3.UP * eye + side(eye)
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, f.heart(), 1))
	if h.is_empty() or h.collider != f.body or bbs.view(a, f.heart()) * world.clima.clear(d) * game.veil(a, f.heart()) < 0.2:
		return false
	if not sent and squad.units.filter(func(u: Node3D) -> bool: return u is Bot and u != self and u.alive and u.raze != Vector3.INF).size() >= RAZE_MEN:
		return false
	_leave_cover()
	raze = f.heart()
	if d > RAZE_AT:
		_go(f.p2(), false)
		return true
	if d < gun.med + 2.0:                # dentro da distância mínima: recua
		_go(f.p2() + (p2() - f.p2()).normalized() * (gun.med + 6.0), false)
		return true
	dest = Vector2.INF
	_set_stance("agachado" if a.y - eye + EYE["agachado"] > f.spot.y + 0.4 else "em pé")
	return true

## Conta, uma vez por lance, quem chegou ao abrigo.
func _reached() -> void:
	if _leap and _in_cover():
		_leap = false
		squad.stats.abrigados += 1

## Terminou o lance?
func settled() -> bool:
	return task != "lance" or _in_cover() or cov_k == null and p2().distance_to(post) < 2.0

# ---------- sentidos ----------
## k: força do raspão (0 a 1); w: arma de quem atirou.
func suppress(k: float, from: Node3D, _at := Vector3.ZERO, w := "") -> void:
	if not alive:
		return
	supp = minf(1.0, supp + Roster.supp_gain(k, w))
	if is_instance_valid(from) and from.team != team:
		squad.report(from, from.p2(), 5.0)
	if puppet:
		return
	stam.scare()
	# o susto também tira a mira do bot do lugar, na mesma medida que a do jogador
	_err += Vector2(randfn(0, 1), randfn(0, 0.8)) * Roster.flinch(k, w) * 0.7
	if target == null and is_instance_valid(from) and randf() < 0.3:
		face = from.p2()
	if cov_k != null and out and supp > (0.5 if seen else 0.3):
		out = false
		peek_t = randf_range(0.5, 1.1) * (1.0 + supp * 1.8)

## Quanto se enxerga de `u` (0..1), considerando troncos e folhagem.
## Olhando pela luneta do Sniper, que brilha para quem está longe (Glint). Quem joga de outra máquina manda o seu.
func scope_aim() -> bool:
	if not alive or cls != "sniper" or pist:
		return false
	return aimed if puppet else _scope_t > 0.0

## O bot leva a luneta ao olho quando vê alguém ou vigia onde ele deve aparecer; fica nela mais um instante.
func _scope_tick(dt: float) -> void:
	_scope_t -= dt
	if act != 0 or reload_t > 0.0 or raised or _raise > 0.3 or speed > 2.6 or cov_k != null and _in_cover() and not out:
		_scope_t = 0.0
	elif seen or guess != Vector3.INF:
		_scope_t = 0.6

func look_at_unit(u: Node3D) -> float:
	var a := global_position + Vector3.UP * eye + side(eye)
	var best := 0.0
	var space := get_world_3d().direct_space_state
	for h: float in [u.eye - 0.02, u.eye * 0.62]:
		var b: Vector3 = u.global_position + Vector3.UP * h + u.side(h)
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty():
			continue
		var v := bbs.view(a, b)
		if v > best:
			best = v
			seen_h = h
	return best

func _perceive(dt: float) -> void:
	var list := []
	for u in foe.units:
		if is_instance_valid(u) and u.alive:
			var d := p2().distance_to(u.p2())
			if d < 85.0 and world.clima.clear(d) > 0.0:
				var to: Vector2 = u.p2() - p2()
				var ang := absf(angle_difference(yaw, atan2(-to.x, -to.y)))
				if ang < 1.35 or d < 6.0:
					list.append([d * (1.0 + ang) * (0.6 if u == target else 1.0), u, d, ang])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for u in aware.keys():
		aware[u] = aware[u] - 0.10 * dt
		if aware[u] <= 0.0 or not is_instance_valid(u) or not u.alive:
			aware.erase(u)
			_veil.erase(u)
	var got: Node3D = null
	for e in list.slice(0, 4):
		var u: Node3D = e[1]
		var v := look_at_unit(u)
		if v < 0.12:
			continue
		v *= world.clima.clear(e[2])      # chuva, neve e neblina
		var veil := game.veil(global_position + Vector3.UP * eye + side(eye), u.global_position + Vector3.UP * seen_h + u.side(seen_h))
		v *= veil
		if veil < _veil.get(u, 1.0):      # a fumaça fechou: o que já tinha percebido cai na mesma medida, e ele precisa achar de novo
			aware[u] = aware.get(u, 0.0) * veil / _veil.get(u, 1.0)
		_veil[u] = veil
		var st: float = {"em pé": 1.0, "agachado": 0.55, "deitado": 0.25}[u.stance]
		var rate: float = 3.2 * v * st * (0.45 + minf(u.speed, 4.0) * 0.45) * pow(20.0 / maxf(e[2], 5.0), 1.4) * (1.0 if e[3] < 0.55 else 0.35) * _s(2)
		rate *= 1.0 + Glint.LEAK * Glint.reach(u, global_position + Vector3.UP * eye)      # a lente dele brilha para cá
		if squad.contacts.has(u) and squad.now() - squad.contacts[u].t < 6.0:
			rate *= 2.5            # já avisaram: sabe onde procurar
		if cls in ["sniper", "dmr"] and e[3] < 0.3:
			rate *= 1.8            # luneta
		aware[u] = minf(1.3, aware.get(u, 0.0) + rate * dt)
		if aware[u] >= 1.0:
			squad.report(u, u.p2(), 0.0)
			if got == null:
				got = u
	if got:
		if got != target:
			_seen_t = 0.0
			_settle = _s(1) * randf_range(0.8, 1.4) * {"sniper": 1.6, "support": 1.5}.get(cls, 1.0)
		look_at_unit(got)              # atualiza a altura visível
		target = got
		seen = true
		# avisa o time: marca quem está vendo com clareza, sem repetir a toda hora
		if _seen_t > 1.0 and squad.now() - _tag_at > TAG_EVERY:
			_tag_at = squad.now()
			squad.tag(got)
		_seen_at = squad.now()
	else:
		seen = false
		if target and (not is_instance_valid(target) or not target.alive or squad.now() - _seen_at > 2.5):
			target = null

func threat() -> Vector2:
	if is_instance_valid(target):
		return target.p2()
	var best := INF
	var o := Vector2.INF
	for c in squad.recent(9.0):
		var d := p2().distance_to(c.pos)
		if d < best:
			best = d
			o = c.pos
	return o

# ---------- decisão (5x por segundo) ----------
func _decide(dt: float) -> void:
	var t := threat()
	_cov_cd -= dt
	_aid_cd -= dt
	if game.zone.has(self):              # entrou no spawn adversário: sai já
		_leave_cover()
		_go(squad.legal(p2()), true)
		return
	if game.holds(self) and p2().distance_to(game.base(team)) < World.ZONE_R + 5.0:      # a maleta não entra no spawn
		_leave_cover()
		_go(game.hot.at[team], false)
		return
	if _flee_nade():
		return
	if _help(t):
		return
	if _get_case(t):
		return
	if _to_zone(t):
		return
	if _rejoin(t):
		return
	if Nade.is_smoke(cls):
		_try_smoke(dt, t)
	else:
		_try_nade(dt, t)
	if climbing() and (t == Vector2.INF or t.distance_to(cov_k.c) > 8.0):
		return
	if cov_k != null:
		var ref := t if t != Vector2.INF else face
		var s := Nav.spot(cov_k, ref)
		if s.is_empty() or (t != Vector2.INF and t.distance_to(cov_k.c) < 3.0):
			_leave_cover()
		else:
			cov = s
	if guns[cls].med <= 0.0:
		_quick_draw(t)
	if reload_t <= 0.0 and spare > 0 and (ammo == 0 or (not seen and supp < 0.3 and ammo < minf(gun.mag * 0.3, gun.mag if pist else Roster.next_mag(cls, spare)))):
		reload_t = Roster.info("pistol" if pist else cls).reload * randf_range(1.0, 1.25)
		_reload_d = reload_t
		out = false
		peek_t = reload_t
	# distância mínima: de perto, só com a pistola
	if _body.pistol != null and guns[cls].med > 0.0 and reload_t <= 0.0:
		var near := p2().distance_to(t) if t != Vector2.INF else 99.0
		var med: float = guns[cls].med
		if near < med + 1.5:
			hold_pistol(true)
		elif near > med + 7.0 or t == Vector2.INF:
			hold_pistol(false)
	_guess(dt)
	_friend_line(t)
	if _siege(t):
		return
	if cov_k != null and _in_cover():
		_reached()
		if seen or supp > 0.3 or task in ["segurar", "cobrir", "suprimir", "lance"]:
			_adjust_post()
			return
		if task == "avançar" and _hop > 0.0:
			_hop -= dt
			_adjust_post()
			return
		_leave_cover()               # perigo passou: retoma o avanço
	if supp > 0.55 and t != Vector2.INF and cov_k == null and _seek(p2(), t, 12.0, true):
		return
	if seen and task == "lance" and cov_k != null and not _in_cover() and p2().distance_to(cov.hide) > 6.0 and p2().distance_to(t) < 32.0 and absf(angle_difference(target.yaw, atan2(t.x - p2().x, t.y - p2().y))) < 0.4:
		_leave_cover()               # descoberto no meio da corrida e longe do abrigo: o mais próximo serve, ou responde dali
		post = p2()
		_cov_cd = 0.0
	if seen and not (task == "lance" and cov_k == null and p2().distance_to(post) > 2.0 and p2().distance_to(t) > 14.0):
		if cov_k == null and _cov_cd <= 0.0:
			_seek(p2(), t, 10.0, false)
		if cov_k == null:
			dest = Vector2.INF
			_set_stance("agachado" if p2().distance_to(t) > 12.0 else "em pé")
		return
	match task:
		"lance":
			if cov_k != null:
				if dest == Vector2.INF and not _in_cover():      # não deu para chegar ao abrigo
					_leave_cover()
					post = p2()
			elif p2().distance_to(post) > 1.5 and dest != Vector2.INF:
				_go(post, true)
			elif _cov_cd > 0.0 or not _seek(p2(), t if t != Vector2.INF else face, 7.0, false):
				_set_stance("agachado")
		"seguir":
			if cov_k != null:
				_leave_cover()
			_follow_lead()
		"avançar":
			if cov_k != null:            # a caminho do próximo abrigo
				return
			var left := p2().distance_to(post)
			var near := t if t != Vector2.INF else cell.focus
			if left > 5.0 and near != Vector2.INF and p2().distance_to(near) < (62.0 if cell.route.is_empty() else 28.0):
				# sob contato: avança por lances, de abrigo em abrigo
				var to := (post - p2()).normalized()
				if _seek(p2() + to * minf(left, 13.0), near, 8.5, false) and cov.hide.distance_to(post) < left - 2.0:
					_hop = randf_range(1.2, 3.6)
					return
				_leave_cover()
				_go(p2() + to * minf(left, 11.0), true)
			elif left > 3.0:
				if cell.lead == self and cell.lag > 13.0:      # quem conduz espera os seus
					dest = Vector2.INF
					_set_stance("agachado")
				else:
					_go(post, left > 16.0 and (cell.lead != self or cell.lag < 8.0), cell.route.get("hot", Vector2.INF))
			else:
				_set_stance("agachado")
		_:
			if cov_k != null:
				return
			if not _arrived:
				if p2().distance_to(post) > 14.0:
					_go(post, true)
				else:
					_arrived = true
					if not _seek(post, t if t != Vector2.INF else face, room, false):
						_go(post, false)
			elif t != Vector2.INF and _cov_cd <= 0.0 and _seek(p2(), t, room + 4.0, false):      # exposto: continua procurando
				return
			elif p2().distance_to(post) < 2.0 or dest == Vector2.INF:
				_set_stance("deitado" if cls == "sniper" and t != Vector2.INF and p2().distance_to(t) > 30.0 else "agachado")

## O esquadrão se afastou: sai do abrigo e vai atrás dele, a não ser com um adversário em cima.
func _rejoin(t: Vector2) -> bool:
	if not is_instance_valid(cell.lead) or cell.lead == self or squad._pals_due(cell, self):
		return false
	var far := p2().distance_to(cell.lead.p2())
	if climbing() and far < 45.0:
		return false
	if far < (28.0 if task == "lance" or cell.hopping else (22.0 if cov_k != null or task != "seguir" else 9.0)) or supp > 0.6 or seen and (far < 22.0 or p2().distance_to(t) < 30.0):
		return false
	_leave_cover()
	_go(cell.place(self, nav), true)
	return true

## Anda no lugar que lhe cabe na formação.
func _follow_lead() -> void:
	if not is_instance_valid(cell.lead) or cell.lead == self:
		return
	var p: Vector2 = cell.place(self, nav)
	var l := p2().distance_to(p)
	if l > 1.6:
		_go(p, l > 4.5 or cell.lead.speed > 2.8)
	elif cell.still > 0.8:
		dest = Vector2.INF
		_set_stance("agachado")

## Com a maleta: entra na Hot Zone do time e a acompanha. De longe, vai com o esquadrão; só para se o fogo aperta.
func _to_zone(t: Vector2) -> bool:
	if not game.holds(self) or reload_t > 0.0 and seen:
		return false
	var z := game.hot.at[team]
	var l := p2().distance_to(z)
	if l < game.hot.radius - 2.5 or l > game.hot.radius + 14.0 or supp > 0.6 or seen and p2().distance_to(t) < 25.0:
		return false
	_leave_cover()
	_go(nav.free_near(z + (p2() - z).limit_length(game.hot.radius * 0.35)), false)
	return true

## Maleta no chão: corre até ela, a não ser com um adversário em cima.
func _get_case(t: Vector2) -> bool:
	if not fetch or game.maleta == null or game.maleta.holder != null:
		fetch = false
		return false
	if reload_t > 0.0 or supp > 0.6 or seen and p2().distance_to(t) < 22.0:
		return false
	_leave_cover()
	_climb(game.maleta)
	return true

## Corre até d; se está num andar de cima, sobe pela escada do posto mais próximo.
func _climb(d: Node3D) -> void:
	var to: Vector2 = d.p2()
	var way := world_way(d)
	if not way.is_empty():
		cov_k = {"id": -1, "c": to}
		cov = {"hide": to, "way": way}
	_go(to, true)
	cov_k = null
	cov = {}

## Granada perto: larga tudo e corre para longe dela.
func _flee_nade() -> bool:
	for n: Nade in game.nades.values():
		var away := p2() - Vector2(n.at().x, n.at().z)
		if not n.smoke and n.time > 0.3 + _s(1) and away.length() < 6.0 and absf(n.at().y - global_position.y) < 3.0:
			_leave_cover()
			_fear = 1.0
			_go(p2() + (away.normalized() if away.length() > 0.1 else Vector2.RIGHT.rotated(yaw)) * 8.0, true)
			return true
	return false

## Adversário atrás de abrigo a distância de arremesso: às vezes, uma granada.
func _try_nade(dt: float, t: Vector2) -> void:
	_nade_cd -= dt
	if nades <= 0 or _nade_cd > 0.0 or reload_t > 0.0 or seen or t == Vector2.INF:
		return
	var d := p2().distance_to(t)
	if d < 7.0 or d > Nade.REACH:
		return
	_nade_cd = randf_range(3.0, 6.0)
	if randf() > 0.45:
		return
	var o := global_position + Vector3.UP * (eye + 0.15)
	var f := (t - p2()) / d
	var vel := _lob(f, d)
	var e := Nade.landing(get_world_3d().direct_space_state, o, vel)
	var at := Vector2(e.x, e.z)
	var ty := world.height(t.x, t.y)
	for c in squad.recent(9.0):
		if c.pos == t:
			ty = c.y
	if at.distance_to(t) > 4.0 or absf(e.y - ty) > 1.5:      # tronco ou parede no caminho, ou outro andar
		return
	for u in squad.units:
		if is_instance_valid(u) and u.alive and u.p2().distance_to(at) < 7.0:
			return
	game.throw_nade(self, o, vel)
	_cool = maxf(_cool, 0.8)

## Arremesso a d metros na direção f: arco de 45 graus; o resto do caminho é quique.
func _lob(f: Vector2, d: float) -> Vector3:
	var v := sqrt(9.81 * d * 0.85) * 0.7071
	return Vector3(f.x * v, v, f.y * v).limit_length(Nade.THROW)

## Sem distância mínima (Assault): saca a pistola quando a principal esvazia com o adversário perto, e volta a ela depois.
func _quick_draw(t: Vector2) -> void:
	if _body.pistol == null:
		return
	var near := p2().distance_to(t) if t != Vector2.INF else 99.0
	if not pist:
		if ammo == 0 and reload_t <= 0.0 and seen and near < DRAW_AT and _ammo2 > 0:
			hold_pistol(true)
	elif near > DRAW_AT + 6.0 or not seen and squad.now() - _seen_at > 2.5:
		hold_pistol(false)

const DRAW_AT := 16.0           ## m

## Fumaça do Support: cega o adversário que vê um abatido, um companheiro que atravessa ou quem está sob fogo sem abrigo.
## Cai perto do adversário e nunca em cima do próprio time.
func _try_smoke(dt: float, t: Vector2) -> void:
	_nade_cd -= dt
	if nades <= 0 or _nade_cd > 0.0 or reload_t > 0.0:
		return
	_nade_cd = randf_range(0.6, 1.2)
	var at := Vector2.INF
	for u in squad.units:
		if is_instance_valid(u) and u.down and p2().distance_to(u.p2()) < Nade.REACH + 6.0:
			var eyes := aid_threats(u.p2(), game.downed.get(u, {"at": -99.0, "by": null}))
			if not eyes.is_empty() and aid_seen(u.global_position + Vector3.UP * 0.8, eyes) > 0:
				at = _screen(u.p2(), Vector2(eyes[0].x, eyes[0].z))
				break
	if at == Vector2.INF:
		# todo adversário visto ou ouvido há pouco, do mais próximo ao mais distante
		var foes: Array = squad.recent(6.0).map(func(c: Dictionary) -> Vector2: return c.pos)
		if t != Vector2.INF and not t in foes:
			foes.append(t)
		foes = foes.filter(func(q: Vector2) -> bool: return p2().distance_to(q) < 60.0)
		foes.sort_custom(func(a: Vector2, b: Vector2) -> bool: return p2().distance_squared_to(a) < p2().distance_squared_to(b))
		for q: Vector2 in foes.slice(0, 4):
			at = _blind(q)
			if at != Vector2.INF:
				break
	if at == Vector2.INF:
		return
	var d := p2().distance_to(at)
	var o := global_position + Vector3.UP * (eye + 0.15)
	var vel := Vector3.ZERO
	var e := Vector3.INF
	for k: float in [1.0, 0.9, 1.12]:        # o quique varia com o chão: fica com a força que cai mais perto do ponto
		var v := _lob((at - p2()) / d, d * k)
		var q := Nade.landing(get_world_3d().direct_space_state, o, v, true)
		if e == Vector3.INF or at.distance_to(Vector2(q.x, q.z)) < at.distance_to(Vector2(e.x, e.z)):
			e = q
			vel = v
	if at.distance_to(Vector2(e.x, e.z)) > 3.0 or game.smokes.any(func(c: Smoke) -> bool: return c.from.distance_to(e) < 6.0 and c.time < Smoke.LIFE - Smoke.FADE) or _smokes_us(Vector2(e.x, e.z)):
		return
	game.throw_nade(self, o, vel)
	_nade_cd = 6.0                       # dá tempo de a cortina abrir
	_cool = maxf(_cool, 0.8)

## Onde cegar o adversário em `t`, se ele vê alguém nosso exposto; INF se não é o caso.
func _blind(t: Vector2) -> Vector2:
	for u in squad.units:
		if not is_instance_valid(u) or not u.alive or p2().distance_to(u.p2()) > Nade.REACH + 4.0 or u.p2().distance_to(t) < SMOKE_NEAR + SMOKE_OFF or u.p2().distance_to(t) > 60.0:
			continue
		var open: bool = u.supp > 0.3 and (not u is Bot or u.cov_k == null or not u._in_cover())
		var crossing: bool = u != self and u is Bot and not u.puppet and u.speed > 1.5
		if not open and not crossing:
			continue
		var at := _screen(u.p2(), t)
		if at == Vector2.INF:
			continue
		# à vista agora ou, correndo, daqui a 1 ou 2 s: a fumaça leva tempo para abrir
		var ways: Array = [0.0, 1.0, 2.0] if crossing else [0.0]
		if ways.any(func(k: float) -> bool: return aid_seen(_w3(t, 1.4), [_w3(u.p2() + Vector2(u.velocity.x, u.velocity.z) * k, 1.2)]) > 0):
			return at
	return Vector2.INF

const SMOKE_NEAR := 4.0         ## m à frente do adversário: a nuvem, de uns 4,5 m de raio, o deixa na beirada
const SMOKE_FAR := 16.0         ## m: mais longe do adversário que isso, tapa pouco da vista dele e não vale a granada
const SMOKE_THROW := 19.0       ## m
const SMOKE_OFF := 8.0          ## m do centro da nuvem ao companheiro mais próximo

## Onde a fumaça cega o adversário em `t` para quem está em `p`: na linha entre os dois, o mais perto dele que o arremesso alcança.
## INF se não alcança, ou se só dá para jogar em cima do próprio time.
func _screen(p: Vector2, t: Vector2) -> Vector2:
	var l := p.distance_to(t)
	var k := SMOKE_NEAR
	while k <= minf(l - SMOKE_OFF, SMOKE_FAR):
		var c := t.move_toward(p, k)
		if p2().distance_to(c) <= SMOKE_THROW:
			return Vector2.INF if _smokes_us(c) else c
		k += 1.0
	return Vector2.INF

## A nuvem em `c` pega alguém do time, abatido ou de pé, agora ou nos 2 s que leva para abrir?
func _smokes_us(c: Vector2) -> bool:
	for u in squad.units:
		if is_instance_valid(u) and (u.alive or u.down):
			var v := Vector2(u.velocity.x, u.velocity.z) * 2.0
			if Geometry2D.get_closest_point_to_segment(c, u.p2(), u.p2() + v).distance_to(c) < SMOKE_OFF:
				return true
	return false

## Socorro: vai até o abatido pelo caminho menos exposto, puxa os dois para trás de uma cobertura se ele está à vista,
## e aplica o torniquete do lado escondido.
func _help(t: Vector2) -> bool:
	act = 0
	act_on = null
	var d := rescue
	if d == null or not is_instance_valid(d) or not d.down or tqs <= 0:
		rescue = null
		_haul_for = null
		return false
	var k: Dictionary = game.downed.get(d, {})
	if k.is_empty():
		return false
	var there: bool = game.can_care(self, d, 1.7 if _haul_for != d else Match.CARE_R)
	if k.prog < 0.7 and _aid_danger(d, there):      # ficou perigoso: se dá, sai dali com ele; senão, larga e se protege
		if there and supp <= 0.5 and _haul.is_empty() and way_flat(d) and k.left > 3.0:
			_haul = _haul_to(d, k, 2.5)
			_haul_t = 4.0
			_haul_for = d
		if not there or _haul.is_empty() or supp > 0.5:
			rescue = null
			_haul_for = null
			_haul = []
			_aid_cd = randf_range(2.5, 4.0)
			dest = Vector2.INF
			if cov_k == null and t != Vector2.INF:
				_seek(p2(), t, 12.0, true)
			return false
	if reload_t > 0.0:
		return false
	var to: Vector2 = d.p2()
	if not there:
		_leave_cover()
		if _aid_via != Vector2.INF and p2().distance_to(_aid_via) > 2.0 and p2().distance_to(to) > 3.0:
			_go(_aid_via, true)
			return true
		_aid_via = Vector2.INF
		var m := aid_meet(d, p2().distance_to(to) / 4.0)
		if m.distance_to(to) > 0.5:          # ele se arrasta: encontra-o adiante
			_go(m, true)
		else:
			_climb(d)
		return true
	if _haul_for != d:
		_haul_for = d
		_haul = []
		_haul_t = 8.0
		_kneel = Vector2.INF
		if way_flat(d):
			_haul = _haul_to(d, k, 5.5)
			if _haul.is_empty():
				_kneel = _side_spot(d, k)
				_kneel_t = 1.5
	face = to
	_haul_t -= 0.2
	if not _haul.is_empty() and k.left > 1.5 and _haul_t > 0.0:
		if p2().distance_to(_haul[0]) < (0.35 if _haul.size() > 1 else 0.2):
			_haul.pop_front()
		if not _haul.is_empty():
			_leave_cover()
			dest = Vector2.INF if _goal.distance_to(_haul[0]) > 0.05 else dest
			_go(_haul[0], false)
			_set_stance("em pé")
			act = 2
			act_on = d
			return true
	_haul = []
	if _kneel != Vector2.INF and _kneel_t > 0.0 and p2().distance_to(_kneel) > 0.35:      # dá a volta para o lado escondido
		_kneel_t -= 0.2
		_leave_cover()
		dest = Vector2.INF if _goal.distance_to(_kneel) > 0.05 else dest
		_go(_kneel, false)
		return true
	_kneel = Vector2.INF
	_leave_cover()
	dest = Vector2.INF
	path = PackedVector2Array()
	_set_stance("agachado")
	act = 1
	act_on = d
	return true

## Onde o abatido estará daqui a `secs`: o bot segue para o abrigo dele.
func aid_meet(d: Node3D, secs: float) -> Vector2:
	var p: Vector2 = d.p2()
	if not d is Bot or d.puppet or d.den == Vector2.INF:
		return p
	var go := Match.CRAWL * secs
	for q: Vector2 in d._den_way:
		var l := p.distance_to(q)
		if l >= go:
			return p.move_toward(q, go)
		go -= l
		p = q
	return p

## Metros de `way` à vista desses olhos, contados uma vez por adversário; para de contar em `most`.
func open_len(way: PackedVector2Array, eyes: Array, most: float) -> float:
	var o := 0.0
	if eyes.is_empty():
		return o
	for i in range(1, way.size()):
		var l := way[i - 1].distance_to(way[i])
		var n := ceili(l / 3.0)
		for j in n:
			o += l / n * aid_seen(_w3(way[i - 1].lerp(way[i], (j + 0.5) / n), 1.1), eyes)
			if o > most:
				return o
	return o

static func way_len(way: PackedVector2Array) -> float:
	var o := 0.0
	for i in range(1, way.size()):
		o += way[i - 1].distance_to(way[i])
	return o

const HAUL_PACE := 1.1          ## m/s de quem puxa, para as contas

## Para onde puxar o abatido, se ele está à vista: [onde ele fica, onde fica quem socorre], ou vazio.
## Só vale se os dois ficam menos tempo expostos do que aplicando ali mesmo.
func _haul_to(d: Node3D, k: Dictionary, secs: float) -> Array:
	var eyes := aid_threats(d.p2(), k, 20.0).slice(0, 4)
	if eyes.is_empty() or veiled(d.p2(), eyes):
		return []
	secs = minf(secs, k.left - 2.0)
	var way := refuge(d, eyes, secs, HAUL_PACE)
	if way.is_empty() or way_len(way) > HAUL_PACE * secs:
		return []
	var stay := Match.TQ_TIME * maxi(1, aid_seen(d.global_position + Vector3.UP * 0.8, eyes))
	if open_len(way, eyes, 99.0) / HAUL_PACE > stay * 0.7:
		return []
	return [way[-1], _tow(way, eyes)]

const LEASH := 1.0             ## m entre quem puxa e o abatido, que vem atrás

## Até onde quem puxa segue além de `way`, para o abatido também parar escondido, e não 1 m antes da cobertura.
func _tow(way: PackedVector2Array, eyes: Array) -> Vector2:
	var p := way[-1]
	var dir := (p - way[-2]).normalized() if way.size() > 1 else Vector2.ZERO
	for r: float in [1.0, 1.5, 2.0]:
		for a: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.0, -2.0]:
			var o := p + dir.rotated(a) * r
			var q := o - (o - (p - dir * LEASH)).normalized() * LEASH
			if not nav.is_shut(o) and nav.clear(p, o) and tucked(o, eyes) and tucked(q, eyes) and tucked(q - (o - q) * 0.35, eyes):      # com folga: ele para um pouco antes
				return o
	return _slot

## Lugar escondido ao alcance do abatido, para quem socorre não ficar do lado do tiro; INF se já está bem ou não há.
func _side_spot(d: Node3D, k: Dictionary) -> Vector2:
	var eyes := aid_threats(d.p2(), k, 20.0).slice(0, 4)
	if eyes.is_empty() or veiled(p2(), eyes):
		return Vector2.INF
	var best := INF
	var o := Vector2.INF
	for i in 8:
		var p: Vector2 = d.p2() + Vector2.from_angle(i * TAU / 8) * 1.1
		if p2().distance_to(p) < best and not nav.is_shut(p) and nav.clear(d.p2(), p) and tucked(p, eyes):
			best = p2().distance_to(p)
			o = p
	return o

## De onde veio o disparo que derrubou o abatido: ele mesmo avisa. Vale por AID_WARY s, ou INF.
func _shooter(k: Dictionary, wary := AID_WARY) -> Vector2:
	return k.from if game.clock - k.at < wary and is_instance_valid(k.by) and k.by.alive and k.by.team != team else Vector2.INF

const AID_WARY := 10.0          ## s de silêncio para um adversário deixar de contar como ameaça ao socorro

## Olhos dos adversários conhecidos perto de `p`: os vistos ou ouvidos há pouco e quem derrubou o abatido.
func aid_threats(p: Vector2, k: Dictionary, wary := AID_WARY) -> Array:
	var o := []
	for w in squad.contacts:
		var c: Dictionary = squad.contacts[w]
		if is_instance_valid(w) and w.alive and squad.now() - c.t < wary and c.pos.distance_to(p) < 70.0:
			o.append(Vector3(c.pos.x, c.y + 1.4, c.pos.y))
	var s := _shooter(k, wary)
	if s != Vector2.INF and not (squad.contacts.has(k.by) and squad.now() - squad.contacts[k.by].t < wary):
		o.push_front(Vector3(s.x, k.from_y + 1.4, s.y))      # quem derrubou é a ameaça principal
	return o

## Quantos desses olhos alcançam o ponto `p`, sem parede, tronco ou mato fechado no caminho.
func aid_seen(p: Vector3, eyes: Array) -> int:
	var n := 0
	var space := get_world_3d().direct_space_state
	for e: Vector3 in eyes:
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(e, p, 1)).is_empty() and bbs.view(e, p) > 0.15 and game.veil(e, p) > 0.5:
			n += 1
	return n

## Companheiros de pé perto do abatido que veem ou seguram o adversário: o fogo de cobertura.
func aid_cover(d: Node3D) -> int:
	var n := 0
	for u in squad.units:
		if u != self and is_instance_valid(u) and u.alive and u.p2().distance_to(d.p2()) < 35.0:
			if u is Bot and not u.puppet:
				n += int(u.supp < 0.5 and u.rescue == null and u.sees_focus())      # atirar às cegas ajuda, mas não conta: não garante que ele esteja abaixado
			elif squad.now() - game._heard.get(u, -99.0) < 3.0:      # uma pessoa atirando também cobre
				n += 1
	return n

## Custo do socorro em m equivalentes; INF se não vale o risco agora. Conta o trecho à vista do adversário no melhor
## de três caminhos, o lugar onde o abatido estará, quem dá cobertura e quanto tempo ainda há: com folga, espera uma
## chance melhor; perto do fim, aceita mais risco. Guarda o caminho em aid_plan.
func aid_cost(d: Node3D) -> float:
	var k: Dictionary = game.downed.get(d, {})
	if k.is_empty() or tqs <= 0:
		return _wont(d, "sem torniquete")
	if _aid_cd > 0.0:
		return _wont(d, "desistiu há pouco")
	if supp > 0.35:
		return _wont(d, "sob fogo")
	if reload_t > 0.0:
		return _wont(d, "recarregando")
	if seen and is_instance_valid(target) and p2().distance_to(target.p2()) < 45.0:
		return _wont(d, "em combate")
	var far := p2().distance_to(d.p2())
	if eta(far) > k.left - 1.0:             # basta chegar: a contagem para durante a aplicação
		return _wont(d, "não dá tempo")
	var eyes := aid_threats(d.p2(), k).slice(0, 4)
	var meet := aid_meet(d, far / 3.5)
	var limit: float = [3.0, 8.0, 13.0][mini(aid_cover(d), 2)]
	# escondido, ou a caminho de um abrigo, esperar melhora a chance; em campo aberto, só gasta o tempo dele
	var waits: bool = d is Bot and d.den != Vector2.INF or tucked(d.p2(), eyes)
	limit *= lerpf(1.0, 0.5 if waits else 0.8, clampf((k.left - eta(far) - 2.0) / 14.0, 0.0, 1.0))
	var pals := squad.units.filter(func(u: Node3D) -> bool: return is_instance_valid(u) and u.alive and u.p2().distance_to(meet) < 35.0).size()
	if eyes.size() > pals:               # em menor número, primeiro equilibra a luta
		limit *= 0.5
	var open := 0.0
	var spot := aid_seen(_w3(meet, 0.8) if way_flat(d) else d.global_position + Vector3.UP * 0.8, eyes)
	if spot > 0:                             # à vista: puxar para um abrigo reduz o risco, não elimina
		open = spot * 5.0
		if open <= limit and _shelter(d, Vector2(eyes[0].x, eyes[0].z)) == Vector2.INF:
			open = spot * 14.0
	if open > limit:
		return _wont(d, "abatido à vista")
	var way := nav.path(p2(), meet)
	var len := way_len(way)
	var run := open_len(way, eyes, 40.0)
	var via := Vector2.INF
	if run > 3.0 and far > 8.0:              # caminho exposto: tenta chegar por trás, pelos dois lados
		var away := (meet - Vector2(eyes[0].x, eyes[0].z)).normalized()
		for a: float in [-0.9, 0.9]:
			var p := nav.free_near(meet + away.rotated(a) * minf(12.0, far * 0.6))
			var w := nav.path(p2(), p)
			w.append_array(nav.path(p, meet))
			var l := way_len(w)
			if l > len + 18.0 or eta(l) > k.left - 2.0:
				continue
			var r := open_len(w, eyes, run)
			if r + l * 0.15 < run + len * 0.15 - 1.0:
				run = r
				len = l
				via = p
	if eta(len) > k.left - 1.0:
		return _wont(d, "não dá tempo")
	open += run
	if open > limit:
		return _wont(d, "caminho à vista")
	aid_plan = {"d": d, "via": via}
	return len + open * 2.0

## Aceita o socorro que aid_cost avaliou.
func go_aid(d: Node3D) -> void:
	rescue = d
	_haul_for = null
	_haul = []
	_aid_via = aid_plan.via if aid_plan.get("d") == d else Vector2.INF

func _wont(d: Node3D, why: String) -> float:
	aid_why[d] = why
	return INF

## Perigo surgido depois da decisão: sob fogo, ou diante de um adversário que olha para cá. Quem já está escondido com o
## abatido, ou quase, e sem tiros passando perto, termina: recuar exporia mais. `there`: já ao alcance dele.
func _aid_danger(d: Node3D, there: bool) -> bool:
	var close := is_instance_valid(target) and seen and p2().distance_to(target.p2()) < 10.0
	if close:
		aid_fear = "adversário a menos de 10 m"
		return true
	if supp <= 0.5 and not seen:
		return false
	if there and supp <= 0.5 and way_flat(d):
		var eyes := aid_threats(d.p2(), game.downed[d]).slice(0, 4)
		if veiled(d.p2(), eyes) and veiled(p2(), eyes):
			return false
	if there and supp <= 0.5 and not _haul.is_empty() and p2().distance_to(_haul[0]) < 1.5:      # puxando, quase na cobertura
		return false
	if supp > 0.5:
		aid_fear = "sob fogo"
		return true
	if not is_instance_valid(target):
		return false
	aid_fear = "adversário encarando"
	var me: Vector2 = p2() - target.p2()
	var l := me.length()
	return l < 18.0 or l < 50.0 and absf(angle_difference(target.yaw, atan2(-me.x, -me.y))) < 0.6 and aid_cover(d) == 0

func way_flat(d: Node3D) -> bool:
	return absf(d.global_position.y - world.height(d.global_position.x, d.global_position.z)) < 0.3

## Subida do posto mais próximo no mesmo andar; vazia se `d` está no chão.
func world_way(d: Node3D) -> Array:
	var p := d.global_position
	if p.y < world.height(p.x, p.z) + 0.6:
		return []
	var best := 5.0
	var o := []
	for q in world.posts:
		if not q.way.is_empty() and absf(q.y - p.y) < 0.6 and q.c.distance_to(d.p2()) < best:
			best = q.c.distance_to(d.p2())
			o = q.way
	return o.slice(0, -1) + [p] if not o.is_empty() else []

## Abrigo a até 8 m do abatido, se de onde está a ameaça dá para vê-lo; INF se não precisa ou não há.
func _shelter(d: Node3D, t: Vector2) -> Vector2:
	if t == Vector2.INF or t.distance_to(d.p2()) > 60.0:
		return Vector2.INF
	var eyes := Vector3(t.x, world.height(t.x, t.y) + 1.4, t.y)
	var space := get_world_3d().direct_space_state
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(eyes, d.global_position + Vector3.UP * 0.8, 1)).is_empty():
		return Vector2.INF
	var best := 8.0
	var o := Vector2.INF
	for q in nav.near(d.p2(), 8.0):
		if q.has("post") or is_instance_valid(nav.claims.get(q.id)):
			continue
		var s := Nav.spot(q, t)
		if s.is_empty() or not q.has("half") and not q.has("corner") and q.r < 0.25:
			continue
		var h: Vector2 = s.hide + (s.hide - t).normalized() * 0.8
		var l: float = h.distance_to(d.p2()) + Nav.TIERS[q.tier] * 0.3
		if l < best and nav.clear(d.p2(), h):
			best = l
			o = h
	return o

func _adjust_post() -> void:
	# abrigo ficou longe do posto: procurar outro. Quem não vê nada dele não sai sozinho: o esquadrão avança (Squad._engage)
	if supp > 0.35 or _cov_cd > 0.0 or cell.hopping:
		return
	if p2().distance_to(post) > 15.0 and not seen:
		_leave_cover()
		_arrived = false

func _go(p: Vector2, r: bool, avoid := Vector2.INF) -> void:
	run = r
	_set_stance("em pé" if r or supp < 0.2 else "agachado")
	p = squad.legal(p)
	if dest != Vector2.INF and _goal.distance_to(p) < 2.0 and _pi < path.size():
		return
	_goal = p
	var way: Array = cov.get("way", []) if cov_k != null and p.distance_to(cov.hide) < 0.1 else []
	if not way.is_empty() and not _perch.is_empty() and _perch[0].distance_to(way[0]) < 0.5 and global_position.y > way[0].y + 1.5:
		_perch = way                       # outra janela do mesmo andar
		dest = p
		path = PackedVector2Array([p2()])
		for q: Vector3 in way.slice(1):
			path.append(Vector2(q.x, q.z))
		_pi = 1
		return
	var head := _descend()
	var from := head[-1] if not head.is_empty() else p2()
	if not way.is_empty():
		p = Vector2(way[0].x, way[0].z)
	# longe: calcula o caminho por trechos, para não travar o quadro num mapa grande
	dest = p if from.distance_to(p) < 85.0 else nav.free_near(from + (p - from).normalized() * 60.0)
	path = nav.path(from, dest, avoid, 15.0 if avoid != Vector2.INF else 0.0, game.base(1 - team))
	_pi = 1 if path.size() > 1 else 0
	if not head.is_empty():
		path = PackedVector2Array([p2()]) + head + path.slice(1)
		_pi = 1
	if not way.is_empty():
		for q: Vector3 in way.slice(1):
			path.append(Vector2(q.x, q.z))
		_perch = way
		dest = _goal

## Caminho de quem está num andar ou escada até o chão; vazio para quem já está nele.
func _descend() -> PackedVector2Array:
	var o := PackedVector2Array()
	if _perch.is_empty() or global_position.y < world.height(global_position.x, global_position.z) + 0.1:
		_perch = []
		return o
	var best := INF
	var at := 0
	for i in _perch.size() - 1:
		var d := Geometry3D.get_closest_point_to_segment(global_position, _perch[i], _perch[i + 1]).distance_to(global_position)
		if d < best:
			best = d
			at = i
	for i in range(at, -1, -1):
		o.append(Vector2(_perch[i].x, _perch[i].z))
	return o

func _set_stance(s: String) -> void:
	stance = s

# ---------- abrigo ----------
## Procura um abrigo contra t em volta de `around`. Construção primeiro, depois o que segura bem, depois paletes e
## natureza (Nav.TIERS); sob fogo (`urgent`), a distância pesa mais. Só serve o que de fato tapa a linha até t.
func _seek(around: Vector2, t: Vector2, radius: float, urgent: bool) -> bool:
	_cov_cd = 1.5
	var list := []
	var rg: Array = Roster.CLASSES[cls].range
	var tk := 0.5 if urgent else 1.0
	# com o esquadrão segurando, ninguém pega abrigo à frente dos outros nem longe deles
	var hold := not urgent and cell.mood == "segurar" and cell.stand != Vector2.INF and cell.focus != Vector2.INF
	var fwd := (cell.focus - cell.stand).normalized() if hold else Vector2.ZERO
	var pals: Array = []
	if not urgent:
		for u: Variant in cell.men:
			if is_instance_valid(u) and u != self and u.alive and u.p2().distance_to(p2()) < Squad.LOST:
				pals.append(u.cov.hide if u is Bot and u.cov_k != null else u.p2())
	for k in nav.near(around, radius + (3.0 if urgent else minf(6.0, radius * 0.6))):
		if k.tier > 1 and k.c.distance_to(around) > radius:      # por uma construção, anda-se um pouco mais
			continue
		if is_instance_valid(nav.claims.get(k.id)) and nav.claims[k.id] != self:
			continue
		var s := Nav.spot(k, t)
		if s.is_empty():
			continue
		var h: Vector2 = s.hide
		if h.distance_to(game.base(1 - team)) < World.ZONE_R + 4.1:      # o mesmo limite de Squad.legal
			continue
		if keep != Vector2.INF and h.distance_to(keep) > world.flag_r - 0.7:
			continue
		if hold and ((h - cell.stand).length() > 14.0 or (h - cell.stand).dot(fwd) > 6.0):
			continue
		var d := h.distance_to(t)
		var c: float = p2().distance_to(h) * (1.4 if urgent else 0.6) + around.distance_to(h) * 0.5 + Nav.TIERS[k.tier] * tk
		if s.has("post") and not s.way.is_empty() and s.y > global_position.y + 1.0:
			if urgent or d < 14.0:
				continue
			c += {"sniper": -10.0, "dmr": -10.0, "support": -4.0}.get(cls, 3.0) as float
		if s.get("blind", false):            # escondido, mas sem ver a ameaça
			c += 2.0 if urgent else 8.0
		c += maxf(0.0, rg[0] - d) * 0.5 + maxf(0.0, d - rg[1]) * 0.35
		c -= minf(k.r, 0.4) * 6.0 + (1.0 if k.low else 0.0)
		if not urgent and d < 8.0:
			c += 15.0
		for u in squad.units:
			if u != self and is_instance_valid(u) and u.alive and u.p2().distance_to(h) < 3.5:
				c += 6.0
		if is_instance_valid(cell.lead):      # abrigo longe do esquadrão vale menos
			c += maxf(0.0, h.distance_to(cell.anchor) - 16.0) * 1.2
		if not pals.is_empty():              # com abrigo, espalha-se: longe o bastante para ver a ameaça de outro ângulo, perto o bastante para ser coberto
			var near := INF
			var angle := 0.7
			for p: Vector2 in pals:
				near = minf(near, p.distance_to(h))
				angle = minf(angle, absf((p - t).angle_to(h - t)))
			c += 12.0 if near > 16.0 else maxf(0.0, Squad.GAP - near) * 0.6
			if not urgent:
				c -= angle * 3.0
		list.append([c, k, s])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var eyes := squad.eyes(around, t)
	var best := INF
	var pick: Array = []
	for e in list.slice(0, 6):
		if e[0] >= best:
			break
		if shields(e[2], t):
			# uma janela pode estar a 3 m em linha reta e a 15 m pela porta
			var c: float = e[0] + 6.0 * hide_seen(e[2], eyes) + detour(e[2]) * (1.4 if urgent else 0.8)
			if c < best:
				best = c
				pick = e
	if pick.is_empty():
		return false
	_leave_cover()
	_take(pick[1], pick[2])
	return true

## Metros que o caminho até o abrigo tem a mais do que a linha reta.
func detour(s: Dictionary) -> float:
	var to: Vector2 = s.hide
	var l := 0.0
	var way: Array = s.get("way", [])
	if not way.is_empty() and global_position.y < way[0].y + 1.5:
		to = Vector2(way[0].x, way[0].z)
		for i in range(1, way.size()):
			l += way[i - 1].distance_to(way[i])
	var p := nav.path(p2(), to)
	for i in range(1, p.size()):
		l += p[i - 1].distance_to(p[i])
	return maxf(0.0, l - p2().distance_to(s.hide))

func _hide3(s: Dictionary) -> Vector3:
	var h: Vector2 = s.hide
	return Vector3(h.x, (s.y if s.has("y") else world.height(h.x, h.y)) + Player.LOW - 0.05, h.y)

## Quantos dos outros adversários conhecidos ainda veem quem se agacha nesse abrigo.
func hide_seen(s: Dictionary, eyes: Array) -> int:
	return aid_seen(_hide3(s), eyes) if not eyes.is_empty() else 0

## O abrigo tapa mesmo a linha entre os olhos de quem está em t e quem se agacha nele?
func shields(s: Dictionary, t: Vector2) -> bool:
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(_w3(t, 1.4), _hide3(s), 1)).is_empty()

func _take(k: Dictionary, s: Dictionary) -> void:
	cov_k = k
	cov = s
	nav.claims[k.id] = self
	_climb_t = squad.now()
	dest = Vector2.INF
	_go(cov.hide, true)
	out = false
	peek_t = randf_range(0.2, 0.8)
	pside = randi() % 2

func _leave_cover() -> void:
	if cov_k != null and nav.claims.get(cov_k.id) == self:
		nav.claims.erase(cov_k.id)
	cov_k = null
	cov = {}
	out = false

## A caminho de um posto no andar de cima, sem perigo imediato: termina a subida antes de mudar de ideia.
func climbing() -> bool:
	return cov_k != null and cov.has("post") and not cov.way.is_empty() and cov.y > world.height(cov.hide.x, cov.hide.y) + 1.0 \
			and dest != Vector2.INF and supp <= 0.55 and not seen and cell.mood != "recuar" and squad.now() - _climb_t < 20.0 and not _in_cover()

func _in_cover() -> bool:
	if cov_k == null:
		return false
	if cov.has("post"):                  # há parede em volta: só vale chegando ao lugar certo, no andar certo
		return p2().distance_to(cov.hide) < 0.5 and absf(global_position.y - cov.y) < 0.6
	if cov.has("corner"):                # do outro lado da quina, ou da parede, não vale
		return Geometry2D.get_closest_point_to_segment(p2(), cov.hide, cov.peeks[0]).distance_to(p2()) < 0.5
	return p2().distance_to(cov.hide) < 2.2

func _cover_tick(dt: float) -> void:
	peek_t -= dt
	if reload_t > 0.0:
		out = false
	elif peek_t <= 0.0:
		out = not out
		if out:
			var long := 2.4 if (cls in ["sniper", "support"] or task == "segurar" and not seen) else 1.0
			peek_t = (randf_range(1.0, 2.2) if task == "suprimir" and not seen else randf_range(1.6, 3.2)) * long * (1.0 - supp * 0.7)
			if cls == "support" and not seen and guess != Vector3.INF:      # suprimindo, fica para fora a rajada inteira
				peek_t = randf_range(4.0, 7.0) * (1.0 - supp * 0.7)
			if not seen and randf() < 0.35:
				pside = 1 - pside
		else:
			peek_t = randf_range(0.5, 1.4) * (1.0 + supp * 3.0) * (0.6 if not seen and supp < 0.1 else 1.0) * (0.5 if cls == "support" and not seen else 1.0)
	var goal: Vector2 = cov.peeks[pside % cov.peeks.size()] if out else cov.hide
	dest = Vector2.INF
	path = PackedVector2Array([p2(), goal])
	_pi = 1
	run = false
	if cov.low:
		stance = "em pé" if out else "agachado"
	else:
		stance = "agachado" if supp > 0.25 or cls == "sniper" or not out else "em pé"

# ---------- tiro ----------
const BLIND := {"assault": [14.0, 8.0], "support": [25.0, 20.0], "dmr": [6.0, 5.0], "sniper": [4.0, 4.0]}      ## s depois do último contato em que ainda atira sem ver: suprimindo e nas outras tarefas

## Sem ver ninguém, escolhe onde o adversário pode estar, só com o que o time viu ou ouviu: o último lugar conhecido e as
## bordas dos abrigos que ele alcançaria desde então. Reparte os pontos com os companheiros e troca a cada 1,5 a 3 s.
func _guess(dt: float) -> void:
	_guess_t -= dt
	if seen:
		guess = Vector3.INF
		_guess_t = 0.0
		return
	if _guess_t > 0.0 and (guess == Vector3.INF or squad.now() - _guess_c.t < (25.0 if cls == "support" else 20.0)):
		return
	guess = Vector3.INF
	_guess_t = 0.8
	if cls == "support":                  # atira também andando e em marcha, só não correndo
		if run and speed > 2.6:
			return
	elif not task in ["suprimir", "segurar", "cobrir", "lance"] or speed > 1.0:
		return
	var aid := squad.aid_fire(self)          # cobre quem socorre: atira primeiro em quem derrubou o abatido
	var cs := squad.recent(25.0 if cls == "support" else 18.0).filter(func(c: Dictionary) -> bool: 
		if c.err > (18.0 if cls == "support" else 14.0) or p2().distance_to(c.pos) > 78.0:
			return false
		# quem vigia um lado só larga dele por um contato fresco
		return task == "suprimir" or squad.now() - c.t < 4.0 or absf((face - p2()).angle_to(c.pos - p2())) < 1.0)
	var rank := func(c: Dictionary) -> float: return squad.now() - c.t + c.err * 0.4 + p2().distance_to(c.pos) * 0.06 - (4.0 if c.pos.distance_to(cell.focus) < 15.0 else 0.0) - (9.0 if aid != Vector2.INF and c.pos.distance_to(aid) < 8.0 else 0.0)
	cs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rank.call(a) < rank.call(b))
	var mates: Array = cell.bots.filter(func(u: Variant) -> bool: return is_instance_valid(u) and u != self and u.guess != Vector3.INF).map(func(u: Bot) -> Vector3: return u.guess)
	var from := global_position + Vector3.UP * Bot.EYE["em pé"]
	var space := get_world_3d().direct_space_state
	var best := INF
	for c: Dictionary in cs.slice(0, 3):
		var age: float = squad.now() - c.t
		var at: Vector2 = c.pos + c.get("v", Vector2.ZERO) * minf(age, 1.5)      # ia para lá quando sumiu
		var list := [[at, 0.95, 0.0]]
		for k in nav.near(at, minf(3.0 + c.err * 0.5 + age, 8.0)):
			var h := Nav.spot(k, p2())
			if h.is_empty() or h.has("post") and h.y > c.y + 2.0:
				continue
			for q: Vector2 in h.peeks:
				list.append([q, h.y - world.height(q.x, q.y) + 1.25 if h.has("post") else 1.25, 1.0 + q.distance_to(at) * 0.5])
		for e in list:
			var v: float = rank.call(c) + e[2] + randf() * 1.5
			if v >= best:
				continue
			var g := Vector3(e[0].x, (c.y if e[2] == 0.0 else world.height(e[0].x, e[0].y)) + e[1], e[0].y)
			if mates.any(func(m: Vector3) -> bool: return m.distance_to(g) < 2.0):
				v += 3.0
			if v >= best:
				continue
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, g, 1))
			if e[2] == 0.0:              # à vista e vazio: já não está ali; tapado por algo longe dele: não adianta
				if hit.is_empty() and age > (10.0 if cls == "support" else 3.0) and bbs.view(from, g) > 0.4 or not hit.is_empty() and g.distance_to(hit.position) > _slack(g):
					continue
			elif not hit.is_empty() and g.distance_to(hit.position) > 0.6:
				continue
			best = v
			guess = g
			_guess_c = c
	if guess == Vector3.INF and not cs.is_empty():      # tudo tapado: o ponto visível mais perto dele, por onde ele teria de sair
		var c: Dictionary = cs[0]
		for i in 12:
			var q: Vector2 = c.pos + Vector2.from_angle(i * PI / 4.0 if i < 8 else (i - 8) * PI / 2.0) * (3.0 if i < 8 else 6.0)
			var v := q.distance_to(c.pos) + p2().distance_to(q) * 0.15 + randf()
			if v >= best or nav.is_shut(q):
				continue
			var g := _w3(q, 1.2)
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(from, g, 1)).is_empty():
				best = v
				guess = g
				_guess_c = c
	if guess != Vector3.INF:
		_guess_t = randf_range(1.5, 3.0)

## A que distância do palpite a BB pode parar num obstáculo e ainda valer o tiro. O Support bate até no abrigo em frente dele.
func _slack(g: Vector3) -> float:
	return maxf(4.0, global_position.distance_to(g) * 0.3) if cls == "support" else 4.0

## Atira sem ver? Só com contato recente, e guardando um carregador para quando vir alguém.
func _blind_fire() -> bool:
	var n: Array = BLIND[cls]
	return _supp_ok and guess != Vector3.INF and not pist and (spare > 0 or ammo > gun.mag * 0.5) and squad.now() - _guess_c.t < (n[0] if task == "suprimir" or squad.aid_fire(self) != Vector2.INF else n[1])

## 5x por segundo: a linha de tiro está livre de companheiros e chega perto do alvo?
func _friend_line(t: Vector2) -> void:
	_lane = false
	_supp_ok = false
	if not seen and guess == Vector3.INF:
		return
	var g := t if seen else Vector2(guess.x, guess.z)
	var a := p2()
	var d := g - a
	var len := d.length()
	d /= maxf(len, 0.01)
	for u in squad.units:
		if u != self and is_instance_valid(u) and u.alive:
			var r: Vector2 = u.p2() - a
			var x := r.dot(d)
			if x > 0.3 and x < len + (0.0 if seen else 10.0) and absf(r.dot(d.orthogonal())) < 0.45 + x * (0.025 if seen else 0.05):
				return
	_lane = true
	if not seen:                         # do lugar e da postura de agora, a BB chega lá?
		var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * eye + side(eye), guess, 1))
		_supp_ok = h.is_empty() or guess.distance_to(h.position) < _slack(guess)

func _w3(p: Vector2, h: float) -> Vector3:
	return Vector3(p.x, world.height(p.x, p.y) + h, p.y)

func _solution(d: float) -> Vector3:
	for i in range(1, table.size()):
		if d <= table[i][0]:
			var f: float = (d - table[i - 1][0]) / (table[i][0] - table[i - 1][0])
			return Vector3(lerpf(table[i - 1][1], table[i][1], f), lerpf(table[i - 1][2], table[i][2], f), lerpf(table[i - 1][3], table[i][3], f))
	return Vector3(table[-1][1], table[-1][2], table[-1][3])

func _aim(dt: float) -> void:
	_cool = maxf(-0.05, _cool - dt)
	_settle = maxf(0.0, _settle - dt)
	_scope_tick(dt)
	var mz := global_position + Vector3.UP * (eye - 0.08) + side(eye)
	var pt := Vector3.INF
	var shoot := false
	var supf := false
	if seen and is_instance_valid(target):
		pt = target.global_position + Vector3.UP * seen_h + target.side(seen_h)
		_seen_t += dt
		shoot = _lane and _settle <= 0.0
	elif raze != Vector3.INF and game.fobs[1 - team] != null:
		pt = raze
		shoot = speed < 1.0 and not squad.units.any(func(u: Node3D) -> bool: return u != self and is_instance_valid(u) and u.alive and Geometry2D.get_closest_point_to_segment(u.p2(), p2(), Vector2(raze.x, raze.z)).distance_to(u.p2()) < 0.7)
	elif guess != Vector3.INF and (speed < 1.0 or cls == "support"):      # mira onde ele deve aparecer
		pt = guess
		supf = true
		shoot = _lane and _blind_fire()
	else:
		var f := face
		if dest != Vector2.INF and task in ["avançar", "lance"] and _pi < path.size() and cell.focus == Vector2.INF:
			f = path[_pi] + (path[_pi] - p2()) * 4.0
		elif task == "seguir" and cell.focus == Vector2.INF:      # em marcha, cada um olha para um lado
			f = p2() + cell.dir.rotated(Squad.Cell.arc(cell.slot(self))) * 30.0
		var a := (f - p2()).rotated(sin(squad.now() * 0.7 + get_instance_id() % 9) * 0.22) if speed < 0.3 else f - p2()
		if a.length() > 0.5:
			pt = _w3(p2() + a.normalized() * 30.0, 1.2)
	if pt == Vector3.INF:
		return
	var d := mz.distance_to(pt)
	var sol := _solution(clampf(d, 10.0, 78.0))
	if seen:
		pt += Vector3(target.velocity.x, 0, target.velocity.z) * sol.y * 0.85
	# vento: compensa a deriva lateral, melhor quanto mais experiente
	var across := Vector3(pt.z - mz.z, 0, mz.x - pt.x).normalized() * -1.0
	pt -= across * (bbs.air.mean(mz, 2.0).dot(across) * sol.z * windage(level))
	# erro de mira: vagueia, diminui com o tempo no alvo, cresce com movimento e supressão
	_err_t -= dt
	if _err_t <= 0.0:
		_err_t = randf_range(0.18, 0.4)
		var s: float = _s(0) * (1.0 + 2.2 * exp(-_seen_t / 0.9)) * (1.0 + speed * 0.6) * (1.0 + supp * 2.0) * (1.6 if stam.winded else 1.0)
		if supf and cls == "support":
			s = 9.0 * (1.0 + supp)               # a arma já espalha: a mira fica no palpite
		elif raze != Vector3.INF and not seen:      # alvo parado e grande
			s = _s(0) * 0.6
		elif supf:
			s = maxf(s, 9.0 if cls in ["dmr", "sniper"] else 14.0)
		elif cls == "sniper":
			s *= 0.55
		elif cls == "dmr":
			s *= 0.75
		elif cls == "support":
			s *= 2.6 if stance == "em pé" else 2.1      # varre em volta do alvo: prende mais do que acerta
		_err_to = Vector2(randfn(0, 1), randfn(0, 0.8)) * s * 1e-3
	_err = _err.lerp(_err_to, minf(1.0, dt * 6.0))
	var v := pt - mz
	var ty := atan2(-v.x, -v.z)
	var tp := atan2(v.y, Vector2(v.x, v.z).length())
	var turn := dt * (5.5 + 2.0 * maxf(0.0, level))
	yaw = rotate_toward(yaw, ty, turn * clampf(absf(angle_difference(yaw, ty)) * 2.0 + 0.25, 0.25, 1.0))
	pitch = move_toward(pitch, tp, turn * 0.5)
	if not shoot or act != 0 or reload_t > 0.0 or ammo <= 0 or _cool > 0.0:
		return
	if cov_k != null and _in_cover() and not out:
		return
	if stance == "em pé" and _dash and speed > 2.6:
		return
	if raised or _raise > 0.3:           # sem espaço para apontar
		return
	if absf(angle_difference(yaw, ty)) > 0.03 or d > 80.0:
		return
	if not supf and d < gun.med + 0.5:
		return
	var rg: Array = _wr()
	if not supf and d > rg[1] + 14.0:
		return
	var b := Basis(Vector3.UP, yaw + _err.x) * Basis(Vector3.RIGHT, tp + sol.x * 1e-3 + _err.y)
	var at := mz - b.z * 0.55
	if supf and d < gun.med:
		return
	bbs.fire(gun, at, b, self, false, global_position.y)
	game.shot_fired(self, at)
	ammo -= 1
	_cool += gun.cycle
	if supf and cell.focus.distance_to(_guess_c.pos) < 15.0 or cls == "support" and seen:
		cell.last_supp = squad.now()
	if supf:
		squad.stats.supressao += 1
	if _snd <= 0.0:
		_snd = 0.04
		sfx.shot("pistol" if pist else cls, at)
	if pist:
		_cool = randf_range(0.2, 0.45)
		return
	match cls:
		"assault":
			if _burst <= 0:
				_burst = randi_range(3, 6) if d < 32.0 or supf else randi_range(2, 3)
			_burst -= 1
			_cool = randf_range(gun.cycle, 0.22)      # dedo de gente no semiautomático
			if _burst <= 0:
				_cool = randf_range(0.3, 0.8) * (1.5 if supf else 1.0)
		"support":
			if _burst <= 0:
				_burst = randi_range(45, 100) if supf else randi_range(15, 35)      # suprimindo, 3 a 7 s de gatilho; vendo o alvo, 1 a 2,3 s [arbitrado]
			_burst -= 1
			if _burst <= 0:
				_cool = randf_range(0.25, 0.6)
		"dmr": _cool = gun.cycle + randf_range(0.0, 0.45)
		"sniper":
			_cool = gun.cycle + randf_range(0.0, 1.0)
			_shots += 1
			if _shots >= 3 and cov_k != null:       # muda de posição depois de alguns tiros
				_shots = 0
				_cov_cd = 0.0
				_leave_cover()
				_seek(post + Vector2(randf_range(-12, 12), randf_range(-6, 6)), threat() if threat() != Vector2.INF else face, 14.0, false)

# ---------- quadro a quadro ----------
func _physics_process(dt: float) -> void:
	_snd -= dt
	if not alive:
		stam.tick(dt, false)
		if down:
			velocity = Vector3.ZERO
			speed = 0.0
			if game.client:
				_follow(dt)
			else:
				_crawl(dt)
		else:
			_walk_out(dt)
		_animate(dt)
		return
	if puppet:
		_follow(dt)
		_animate(dt)
		return
	supp = maxf(0.0, supp - _s(3) * dt)
	if reload_t > 0.0:
		reload_t -= dt
		if reload_t <= 0.0:
			ammo = gun.mag if pist else Roster.next_mag(cls, spare)
			if not pist:
				spare -= 1
	_think -= dt
	if _think <= 0.0:
		_think += 0.2
		_perceive(0.2)
		_decide(0.2)
	if _in_cover() and reload_t <= 0.0 or _in_cover():
		_cover_tick(dt)
	_move(dt)
	unrest = maxf(speed, unrest - Roster.SETTLE * dt)
	_aim(dt)
	_animate(dt)

## Abatido: arrasta-se bem devagar. O bot sai da vista de quem o derrubou, se há abrigo perto, e para quando o socorro chega.
func _crawl(dt: float) -> void:
	if not game.can_crawl(self):
		crawl_to = Vector3.INF
		den = Vector2.INF                    # puxado para outro lugar: escolhe de novo dali
		return
	if not puppet:
		_crawl_t -= dt
		if _crawl_t <= 0.0:
			_crawl_t = randf_range(0.9, 1.1)
			_pick_den()
		# quem vem socorrer já chegou: fica quieto, e ele aplica ali ou puxa, que é mais rápido
		if squad.units.any(func(u: Node3D) -> bool: return is_instance_valid(u) and u is Bot and u.alive and u.rescue == self and u.p2().distance_to(p2()) < 2.5):
			return
		while not _den_way.is_empty() and p2().distance_to(_den_way[0]) < 0.05:
			_den_way.remove_at(0)
		crawl_to = _w3(_den_way[0], 0.0) if not _den_way.is_empty() else Vector3.INF
	if crawl_to == Vector3.INF:
		return
	var to := Vector2(crawl_to.x, crawl_to.z) - p2()
	if to.length() < 0.02 and absf(crawl_to.y - global_position.y) < 0.02:
		return
	# na sala, quem hospeda aceita a posição da pessoa, mas só nesse ritmo, com folga para o atraso
	var n := p2() + to.limit_length(Match.CRAWL * (1.6 if puppet else 1.0) * dt)
	velocity = Vector3(n.x - p2().x, 0.0, n.y - p2().y) / dt
	speed = Vector2(velocity.x, velocity.z).length()
	global_position = Vector3(n.x, move_toward(global_position.y, crawl_to.y, 6.0 * dt) if puppet else world.floor_y(n, global_position.y), n.y)

## Escolhe atrás do que se esconder. Mantém a escolha enquanto ela esconde; se já está escondido, não sai do lugar.
func _pick_den() -> void:
	var k: Dictionary = game.downed[self]
	if not way_flat(self):                   # em andar de cima, agachado no lugar
		return
	var eyes := aid_threats(p2(), k, 40.0).slice(0, 4)
	if eyes.is_empty() or den != Vector2.INF and tucked(den, eyes):
		return
	_den_way.clear()
	den = Vector2.INF
	if tucked(p2(), eyes):
		return
	var r := refuge(self, eyes, k.left - 1.0, Match.CRAWL)
	if not r.is_empty():
		den = r[-1]
		_den_way = r

## Agachado em `p`, nada do corpo aparece para esses olhos.
func tucked(p: Vector2, eyes: Array) -> bool:
	var space := get_world_3d().direct_space_state
	var c := _w3(p, 0.0)
	for e: Vector3 in eyes:
		var side := Vector3(e.z - c.z, 0.0, c.x - e.x).normalized() * 0.28
		for o: Vector3 in [Vector3.UP * 0.9, side + Vector3.UP * 0.6, -side + Vector3.UP * 0.6]:
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(e, c + o, 1)).is_empty():
				return false
	return true

## Escondido desses olhos por algo sólido ou pela fumaça.
func veiled(p: Vector2, eyes: Array) -> bool:
	return eyes.all(func(e: Vector3) -> bool: return game.veil(e, _w3(p, 0.8)) <= 0.5 or tucked(p, [e]))

## Caminho até o melhor lugar escondido a até 9 m do abatido `d`, onde também cabe, escondido, quem vem socorrer.
## Prefere o mais perto, a cobertura melhor (Nav.TIERS) e o lado dos companheiros. secs, pace: tempo e m/s que há para chegar;
## sem lugar que dê tempo, devolve o mais próximo: quem socorre encontra o abatido no meio do caminho.
func refuge(d: Node3D, eyes: Array, secs: float, pace: float) -> PackedVector2Array:
	var from: Vector2 = d.p2()
	var t := Vector2(eyes[0].x, eyes[0].z)
	var mate := Vector2.INF
	for u in squad.units:
		if is_instance_valid(u) and u != d and u.alive and u.p2().distance_to(from) < minf(50.0, mate.distance_to(from)):
			mate = u.p2()
	var list := []
	var add := func(p: Vector2, extra: float) -> void:
		var l := p.distance_to(from)
		if l < 9.0 and not nav.is_shut(p):
			list.append([l + extra + (0.25 * (p.distance_to(mate) - from.distance_to(mate)) if mate != Vector2.INF else 0.0), p])
	for q in nav.near(from, 11.0):
		if q.has("post") or not q.has("half") and not q.has("corner") and q.r < 0.25:
			continue
		var s := Nav.spot(q, t)
		if not s.is_empty():
			add.call(s.hide + (s.hide - t).normalized() * 0.3, Nav.TIERS[q.tier] * 0.2)
	for l: float in [1.5, 3.0, 4.5, 6.5, 8.5]:      # atrás de paredes e desníveis, que não estão na lista de abrigos
		for i in 12:
			add.call(from + Vector2.from_angle((i + 0.5 * fmod(l, 1.0)) * TAU / 12) * l, 1.0)
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var near := PackedVector2Array()
	var paths := 0
	for c in list:
		var p: Vector2 = c[1]
		if not tucked(p, eyes):
			continue
		var back := (p - t).normalized()
		var side := [back, back.orthogonal(), -back.orthogonal()].filter(func(v: Vector2) -> bool: return not nav.is_shut(p + v) and nav.clear(p, p + v) and tucked(p + v, eyes))
		if side.is_empty():
			continue
		var way := nav.path(from, p)
		var len := 0.0
		if way.is_empty() or way[-1].distance_to(p) > 1.0:
			continue
		way[0] = from
		for i in range(1, way.size()):
			len += way[i - 1].distance_to(way[i])
		if len < pace * secs:
			_slot = p + side[0]
			return way
		if near.is_empty() and len < 12.0:
			near = way
		paths += 1
		if paths >= 4:
			break
	return near

## Marionete: interpola entre as poses recebidas, 0,1 s atrás do relógio da partida.
func push(t: float, p: Vector2, y: float, pt: float, st: String, v: Vector2, ln: float, h: float) -> void:
	if not buf.is_empty() and t <= buf[-1][0]:
		return
	buf.append([t, p, y, pt, st, v, ln, h])
	if buf.size() > 30:
		buf.pop_front()

func _follow(_dt: float) -> void:
	if buf.is_empty():
		return
	var t := game.clock - DELAY
	while buf.size() > 2 and buf[1][0] <= t:
		buf.pop_front()
	var a: Array = buf[0]
	var b: Array = buf[mini(1, buf.size() - 1)]
	var p: Vector2 = a[1]
	var v: Vector2 = a[5]
	var h: float = a[7]
	yaw = a[2]
	pitch = a[3]
	stance = a[4]
	lean = a[6]
	if b[0] > a[0]:
		var f := clampf((t - a[0]) / (b[0] - a[0]), 0.0, 1.3)      # extrapola pouco se faltar pacote
		p = a[1].lerp(b[1], f) if a[1].distance_to(b[1]) < 6.0 else b[1]
		yaw = lerp_angle(a[2], b[2], minf(f, 1.0))
		pitch = lerpf(a[3], b[3], minf(f, 1.0))
		v = a[5].lerp(b[5], minf(f, 1.0))
		lean = lerpf(a[6], b[6], minf(f, 1.0))
		h = lerpf(a[7], b[7], minf(f, 1.0))
	global_position = Vector3(p.x, h, p.y)
	velocity = Vector3(v.x, 0, v.y)
	speed = v.length()

## Guarda para o contato: longe dele, corre até RESERVE do fôlego e anda até recuperar tudo.
const RESERVE := 0.4
const RUN_V := 4.4
const WALK_V := 2.3
const BRISK_V := 3.2             ## com pressa e sem fôlego: o passo de uma pessoa andando

func _urgent() -> bool:
	return seen or supp > 0.1 or _fear > 0.0 or fetch or cell.close or task == "lance" or is_instance_valid(rescue) or game.zone.has(self)

func _can_dash() -> bool:
	if stam.left <= RESERVE:
		_rest = true
	elif stam.left >= 1.0:
		_rest = false
	return run and stance == "em pé" and act == 0 and stam.can() and not game.holds(self) and (not _rest or _urgent())

## Tempo para percorrer l metros correndo o que o fôlego deixa. Ritmos com folga para curvas e paradas.
func eta(l: float) -> float:
	var r := minf(l, 0.0 if stam.tired else stam.left * Stamina.RUN * RUN_V * Roster.CLASSES[cls].speed)
	return r / 3.2 + (l - r) / 2.4

func _move(dt: float) -> void:
	_fear -= dt
	_dash = false
	var ln := 0.0
	if out and _in_cover() and not cov.low and cov.peeks.size() > 1 and p2().distance_to(cov.peeks[pside % 2]) < 0.5:
		ln = 1.0 if pside % 2 == 0 else -1.0      # espia só com o corpo inclinado
	lean = move_toward(lean, ln, dt * 4.0)
	var v := Vector2.ZERO
	if _pi < path.size() and (dest != Vector2.INF or _in_cover()):
		var to := path[_pi] - p2()
		if to.length() < (0.12 if _pi == path.size() - 1 else (0.6 if _perch.is_empty() and world.city == null else (0.25 if world.city == null else 0.12))):
			_pi += 1
			if _pi >= path.size() and not _in_cover():
				dest = Vector2.INF
		else:
			_dash = _can_dash()
			var sp: float = (RUN_V if _dash else (BRISK_V if run and not game.holds(self) else WALK_V)) * PACE[stance] * Roster.CLASSES[cls].speed * (Match.DRAG_PACE if act == 2 else 1.0)
			v = to.normalized() * minf(sp, to.length() / dt)
	var push := Vector2.ZERO
	for u in squad.units:                      # não andar um por cima do outro
		if _perch.is_empty() and u != self and is_instance_valid(u) and u.alive:
			var r: Vector2 = p2() - u.p2()
			if r.length_squared() < 0.6 and r.length_squared() > 1e-4 and v != Vector2.ZERO:
				push += r.normalized() * 0.9
	if push != Vector2.ZERO and not nav.is_shut(p2() + (v + push) * 0.2):
		v += push
	var n := p2() + v * dt
	stam.tick(dt, _dash)
	if v != Vector2.ZERO and nav.grid.is_in_boundsv(Vector2i(n.round())):
		global_position = Vector3(n.x, world.floor_y(n, global_position.y), n.y)
	velocity = Vector3(v.x, 0, v.y)
	speed = v.length()

## Levou o disparo: agacha, levanta a mão e espera.
func fall(_by: Node3D) -> void:
	deaths += 1
	falls += 1
	_drop_all()
	down = true
	crawl_to = Vector3.INF
	den = Vector2.INF
	_crawl_t = Match.CRAWL_WAIT
	buf.clear()
	stance = "agachado"
	_show_arm(true, false)
	sfx.play("hit", global_position + Vector3.UP * 1.6)

func _drop_all() -> void:
	if puppet and alive and airborne():      # pessoa atingida no meio do pulo
		global_position = Vault.settle(get_world_3d().direct_space_state, world, global_position)
	alive = false
	act = 0
	act_on = null
	rescue = null
	_haul_for = null
	lean = 0.0
	reload_t = 0.0
	reloading = false
	_leave_cover()
	target = null
	seen = false
	dest = Vector2.INF
	path = PackedVector2Array()
	collision_layer = 0

## Torniquete posto: segue de onde está, com o que tinha.
func stand() -> void:
	alive = true
	down = false
	supp = 0.0
	unrest = 0.0
	_cool = 0.6
	_think = 0.3
	buf.clear()
	aware.clear()
	_veil.clear()
	task = ""
	collision_layer = 2
	_show_arm(false, false)
	_perch = world_way(self)                 # num andar de cima, sabe por onde descer

## Só as pessoas pulam; os bots andam sempre no chão.
func airborne() -> bool:
	return puppet and alive and global_position.y > world.floor_y(p2(), global_position.y) + 0.3

## Mão esquerda levantada; com o pano vermelho, já eliminado.
func _show_arm(up: bool, rag: bool) -> void:
	_unbend()
	(_body.arm as Node3D).visible = not up
	(_body.up as Node3D).visible = up
	(_body.rag as Node3D).visible = rag

func hit(_by: Node3D) -> void:
	if alive:
		deaths += 1
	var fresh := alive
	if down:
		_perch = world_way(self)
	down = false
	_drop_all()
	stance = "em pé"
	_out_t = 0.0
	var home := game.base(team) - p2()
	var down := _descend()                 # sai andando, pela escada e pela porta
	var from := down[-1] if not down.is_empty() else p2()
	_way_out = down + nav.path(from, nav.free_near(from + home.limit_length(24.0))).slice(1)
	_perch = []
	_show_arm(true, true)
	if fresh:
		sfx.play("hit", global_position + Vector3.UP * 1.6)
	sfx.shout(global_position + Vector3.UP * 1.6)

## Primária na mão: a de fábrica da classe nos bots, a escolhida em quem joga de outra máquina.
func main_gun() -> String:
	return Parts.main_gun(cls, looks)

## Quem joga de outra máquina mexeu nas armas no meio da partida: aparecem na próxima vida, como para ele.
func relook(v: Variant) -> void:
	_looks_next = Parts.clean_looks(v)

var _looks_next := {}

func _dress() -> void:
	if not _looks_next.is_empty():
		looks = _looks_next
		_looks_next = {}
	(_body.body as Node3D).queue_free()
	_body = Kit.soldier(self, cls, Match.COLORS[team], fit, looks)

## Volta com outra classe: corpo, roupa e arma novos. Quem chama o põe em jogo em seguida (revive).
func become(c: String, f: String) -> void:
	_unbend()
	reloading = false
	hold_pistol(false)
	cls = c
	fit = Wear.valid(c, f)
	gun = guns[c]
	table = tables[c]
	_dress()

func revive(p: Vector2) -> void:
	if Match.FALLS_RESET:
		falls = 0
	alive = true
	down = false
	unrest = 0.0
	stam.fill()
	_rest = false
	nades = Nade.count(cls)
	tqs = Match.TQ
	collision_layer = 2
	supp = 0.0
	raze = Vector3.INF
	aware.clear()
	_veil.clear()
	buf.clear()
	hold_pistol(false)
	if not _looks_next.is_empty():
		_unbend()
		reloading = false
		fit = Wear.valid(cls, fit)
		_dress()
	_ammo2 = guns.pistol.mag
	ammo = gun.mag
	spare = Roster.CLASSES[cls].spare
	reload_t = 0.0
	task = ""
	dest = Vector2.INF
	path = PackedVector2Array()
	_perch = []
	_show_arm(false, false)
	visible = true
	global_position = _w3(p, 0.0)

func short() -> bool:
	return spare < Roster.CLASSES[cls].spare or (_ammo2 if pist else ammo) < guns[cls].mag or Roster.has_pistol(cls) and (ammo if pist else _ammo2) < guns.pistol.mag

## Caixa de suprimentos (Match._crates).
func restock() -> void:
	spare = Roster.CLASSES[cls].spare
	ammo = gun.mag
	_ammo2 = guns[cls].mag if pist else guns.pistol.mag

## O que passa para quem assume este bot. `pist`: qual das duas armas está na mão.
func state() -> Dictionary:
	return {"cls": cls, "fit": Wear.valid(cls, fit), "p": Net._a3(global_position), "yaw": snappedf(wrapf(yaw, -PI, PI), 0.001), "pitch": snappedf(pitch, 0.001), "st": stance, "pist": pist,
		"ammo": _ammo2 if pist else ammo, "ammo2": ammo if pist else _ammo2, "spare": spare, "nades": nades, "tqs": tqs, "falls": falls, "supp": snappedf(supp, 0.01), "stam": snappedf(stam.left, 0.01)}

## Uma pessoa assumiu este bot: ele some da rodada.
func vanish() -> void:
	_unbend()
	_drop_all()
	down = false
	fetch = false
	velocity = Vector3.ZERO
	speed = 0.0
	buf.clear()
	visible = false
	_out_t = 99.0

## Pessoa de outra máquina assume um bot: o boneco dela aparece no lugar dele.
func take_over(s: Dictionary) -> void:
	become(str(s.cls), str(s.fit))
	revive(p2())
	falls = int(s.falls)
	nades = int(s.nades)
	tqs = int(s.tqs)
	global_position = Net._v3(s.p)
	yaw = float(s.yaw)
	pitch = float(s.pitch)
	stance = str(s.st)
	hold_pistol(s.pist == true)

func _walk_out(dt: float) -> void:
	_out_t += dt
	if not visible:
		return
	if _out_t > 9.0:
		visible = false
		return
	while _way_out.size() > 1 and p2().distance_to(_way_out[0]) < 0.3:
		_way_out.remove_at(0)
	var to := (_way_out[0] if not _way_out.is_empty() else game.base(team)) - p2()
	yaw = lerp_angle(yaw, atan2(-to.x, -to.y), minf(1.0, dt * 4.0))
	pitch = 0.0
	speed = 1.5 if _out_t > 1.0 else 0.0
	var n := p2() + to.limit_length(speed * dt)
	global_position = Vector3(n.x, world.floor_y(n, global_position.y), n.y)

## Há espaço para a arma na direção em que mira? A conta é igual em todas as máquinas da sala: só usa a pose.
func _room() -> void:
	if not alive or act != 0:
		raised = false
		return
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var o := global_position + Vector3.UP * (eye - 0.08) + side(eye)
	var need := Reach.short(get_world_3d().direct_space_state, o, o, -b.z, reach(), stance == "deitado")
	raised = need > (-Reach.HYST if raised else 0.0)

## Do ombro à ponta do cano, m.
func reach() -> float:
	return (0.46 if pist else 0.24) + (0.3 if stance == "deitado" else 0.0) - Kit.muzzle_z("pistol" if pist else main_gun())

## Com a arma erguida, a mão esquerda continua no guarda-mão.
func _hold_hand(up: float) -> void:
	var a := _body.arm as Node3D
	if up <= 0.0:
		a.transform = Transform3D()
		return
	var s := Vector3(-0.23, 0.50, 0.0)
	var g: Vector3 = (_body.gun as Node3D).position
	var h := Vector3(0.05, 0.42, -0.48)
	var to := g + Basis(Vector3.RIGHT, 1.0 * up) * (h - g) if not pist else h
	var b := Basis(Quaternion((h - s).normalized(), (to - s).normalized()))
	a.transform = Transform3D(b, s - b * s)

## Recarrega à vista de todos. up: quanto a arma está erguida.
func _reload_pose(dt: float, up: float) -> void:
	var c := "pistol" if pist else main_gun()
	var at := 1.0 - reload_t / _reload_d
	var on := reload_t > 0.0
	if puppet:                             # só se sabe que está recarregando: o tempo corre aqui
		_re_t = _re_t + dt if reloading else 0.0
		on = reloading
		at = _re_t / Roster.info(c).reload
	on = on and alive and act == 0
	_re.tick(dt, on, c, at)
	for k: String in _re.sounds(on):
		sfx.reload(k, ((_body.pistol if pist else _body.gun) as Node3D).global_position)
	if not _re.active():
		_unbend()
		return
	if not _bent:
		_bent = true
		(_body.arm as Node3D).visible = false
		(_body.arm_r as Node3D).visible = false
		for a: Node3D in _body.bent:
			a.visible = true
	var g := (_body.pistol if pist else _body.gun) as Node3D
	var add := _re.pose()
	var flat := (1.0 - _crouch) * (1.0 - _prone)      # agachado ou deitado o cano não sobe
	g.rotation += Vector3(add[1].x * flat, add[1].y * 0.5, add[1].z) * (1.0 - 0.8 * up)
	var arms := _body.arms as Node3D
	var hold: Transform3D = arms.transform * (arms.get_child(0) as Node3D).transform
	var pouch := hold.affine_inverse() * (Vector3(-0.10, 0.21, -0.27).lerp(Vector3(-0.30, 0.18, -0.06), _prone))
	var rest: Vector3 = (_body.arm as Node3D).transform * Kit.LIMB[1][2]
	_re.solve(g, g.transform, rest, Kit.LIMB[0][2], pouch, (hold.basis.inverse() * (_body.body as Node3D).basis.inverse()) * Vector3.DOWN)
	Kit.bend_arm(_body.bent[0], 0, _re.right)
	Kit.bend_arm(_body.bent[1], 1, _re.left)

func _unbend() -> void:
	if not _bent:
		return
	_bent = false
	_re.w = 0.0
	Recarga.rest(_body.pistol if pist else _body.gun)
	for a: Node3D in _body.bent:
		a.visible = false
	(_body.arm as Node3D).visible = not (_body.up as Node3D).visible
	(_body.arm_r as Node3D).visible = true

const BOW := 0.70                ## quanto o tronco se curva agachado, rad: o topo do capacete fica em Player.LOW
func _animate(dt: float) -> void:
	eye = lerpf(eye, EYE[stance], minf(1.0, dt * 8.0))
	_crouch = move_toward(_crouch, 1.0 if stance == "agachado" else 0.0, dt * 4.0)
	_prone = move_toward(_prone, 1.0 if stance == "deitado" else 0.0, dt * 2.5)
	var h: float = {"em pé": 1.76, "agachado": Player.LOW, "deitado": 0.55}[stance]
	var off: float = lean * LEAN[stance]
	if _cap.height != h or not is_equal_approx(_off, off):
		_cap.height = h
		_off = off
		var ax := Vector3(off, h, 0).normalized()
		_col.transform = Transform3D(Basis(Quaternion(Vector3.UP, ax)), ax * h * 0.5)
	rotation.y = yaw
	var b: Node3D = _body.body
	b.position.y = lerpf(lerpf(0.84, 0.24, _crouch), 0.2, _prone)
	b.position.z = 0.25 * _crouch          # curvado, a cabeça fica sobre os pés e não entra no cover
	# quadril desloca um pouco, tronco inclina, pés ficam no lugar
	b.position.x = off * 0.35
	b.rotation.z = -atan2(off * 0.65, 0.75)
	b.rotation.x = -_prone * 1.38 - _crouch * BOW
	(_body.head as Node3D).rotation.x = _crouch * BOW
	_tuck_t -= dt
	if _tuck_t <= 0.0:                     # agachado de cara para o cover: baixa a arma, senão o cano aparece do outro lado
		_tuck_t = 0.1
		_room()
		var o := global_position + Vector3.UP * 0.6
		_tucked = stance == "agachado" and not down and not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(o, o - Basis(Vector3.UP, yaw).z * maxf(1.0, reach() + 0.1), 1)).is_empty()
	_tuck = move_toward(_tuck, 1.0 if _tucked else 0.0, dt * 5.0)
	_raise = move_toward(_raise, 1.0 if raised else 0.0, dt * 6.0)
	var up := smoothstep(0.0, 1.0, _raise) * (1.0 - _crouch)      # agachado a arma baixa: erguida, apareceria por cima do cover
	(_body.arms as Node3D).rotation.x = _crouch * (BOW - 0.75 * _tuck) + 0.35 * up
	var tip := -0.7 if down else pitch * (1.0 - _tuck) * (1.0 - up) + _prone * 1.38 + 1.0 * up
	var low := _tuck * _crouch
	(_body.gun as Node3D).rotation = Vector3(0, 0.9 * low, 0)      # e cruza a arma à frente do corpo
	tip -= 0.25 * low
	_hold_hand(up)
	(_body.gun as Node3D).rotation.x = tip
	if _body.pistol:
		(_body.pistol as Node3D).rotation = Vector3(tip, 0, 0)
	_reload_pose(dt, up)
	_steps.tick(self, bbs, world, sfx, dt)
	_step = (_steps.phase + 0.5) * PI          # a perna está toda à frente quando o pé toca o chão
	for i in 2:
		var sw := sin(_step + i * PI) * clampf(speed / 3.0, 0.0, 1.0) * 0.65
		var hip: Node3D = _body.legs[i][0]
		var knee: Node3D = _body.legs[i][1]
		hip.rotation.z = -b.rotation.z - off * 0.35 / 0.8
		hip.rotation.x = sw * (1.0 - _prone) + _crouch * (BOW + (2.05 if i == 0 else 1.10))
		knee.rotation.x = -maxf(0.0, -sw) * 1.1 - _crouch * (2.05 if i == 0 else 2.55)
