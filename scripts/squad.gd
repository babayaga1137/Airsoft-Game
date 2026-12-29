class_name Squad
extends RefCounted
## Cérebro do time: junta o que todos viram e ouviram e distribui papéis.
## Quem suprime prende o alvo; quem flanqueia contorna; quem segura cobre os ângulos.

var id := 0
var units: Array = []
var game: Match
var contacts := {}                ## inimigo -> {pos, t, err}
var focus := Vector2.INF
var side := 1.0
var side_t := -99.0
var last_supp := -99.0            ## último instante em que alguém suprimiu o foco
var phase := 0
var ping := Vector2.INF
var ping_t := -99.0
var stats := {"flancos": 0, "supressao": 0, "angulos": 0, "laterais": 0}
var _next := 0.0
var _hunt := Vector2.INF

func now() -> float:
	return game.clock

func alive() -> Array:
	return units.filter(func(u: Node) -> bool: return is_instance_valid(u) and u.alive)

## Informação nova sobre um inimigo. err = incerteza da posição em metros.
func report(who: Node3D, pos: Vector2, err: float) -> void:
	var c: Variant = contacts.get(who)
	if c != null and err > 1.0 and now() - c.t < 2.5 and c.err < err:
		return                       # já temos coisa melhor e recente
	contacts[who] = {"pos": pos + Vector2(randfn(0, 1), randfn(0, 1)) * err * 0.5, "t": now(), "err": err}

func forget(who: Node3D) -> void:
	contacts.erase(who)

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
	_plan()

func _center(a: Array) -> Vector2:
	var c := Vector2.ZERO
	for u in a:
		c += u.p2() / a.size()
	return c

func _plan() -> void:
	var all := alive()
	var bots := all.filter(func(u: Node) -> bool: return u is Bot and not u.puppet)
	if bots.is_empty():
		return
	var c := _center(all)
	phase = int(now() / 5.0) % 2
	var cs := recent(18.0)
	if now() - ping_t < 20.0:
		cs.append({"pos": ping, "t": ping_t, "err": 3.0})
	if cs.is_empty():
		focus = Vector2.INF
		_advance(bots, c)
	else:
		_engage(bots, c, cs)

## Sem contato: avançar por lances. Metade anda, metade cobre.
func _advance(bots: Array, c: Vector2) -> void:
	var obj := game.objective(id)
	var own := game.mode == "dominio" and game.flag_owner == id
	if obj == Vector2.INF:            # eliminação: varrer o lado inimigo e depois o mapa
		if _hunt == Vector2.INF or c.distance_to(_hunt) < 14.0:
			_hunt = game.base(1 - id) * 0.45 if _hunt == Vector2.INF else Vector2(randf_range(-55, 55), randf_range(-60, 60))
		obj = _hunt
	var d := (obj - c).normalized() if obj.distance_to(c) > 6.0 else (game.base(1 - id) - obj).normalized()
	var enemy := (game.base(1 - id) - obj).normalized()
	var n := bots.size()
	for i in n:
		var b: Bot = bots[i]
		var lane := (i - (n - 1) * 0.5)
		if own or (game.mode == "dominio" and b.p2().distance_to(obj) < 20.0):
			# defender em leque: cada um segura um ângulo diferente
			var a := enemy.rotated(lane * 2.4 / maxi(n, 2))
			var back := 16.0 if b.cls in ["sniper", "dmr"] else (3.0 if i % 3 == 0 else 9.0)
			b.order("segurar", obj + (a * back if b.cls not in ["sniper"] else -enemy * 14.0 + a.orthogonal() * lane * 3.0), obj + a * 45.0)
			continue
		var depth := {"sniper": -16.0, "dmr": -9.0, "support": -5.0}.get(b.cls, 0.0) as float
		var to := obj + d.orthogonal() * lane * 8.0 + d * depth
		if game.mode != "dominio":
			to = c + d * minf(26.0, c.distance_to(obj)) + d.orthogonal() * lane * 8.0 + d * depth
		if i % 2 == phase or b.p2().distance_to(to) > 45.0 or game.clock < 9.0:
			b.order("avançar", to, to + d * 30.0)
		else:
			b.order("cobrir", b.p2(), b.p2() + d.rotated(clampf(lane * 0.25, -0.8, 0.8)) * 40.0)

func _engage(bots: Array, c: Vector2, cs: Array) -> void:
	# foco: contato fresco, perto de nós e acompanhado
	var best := -INF
	var old := focus
	for k in cs:
		var s: float = -(now() - k.t) * 0.12 - c.distance_to(k.pos) * 0.025 - k.err * 0.05
		for o in cs:
			if o != k and o.pos.distance_to(k.pos) < 15.0:
				s += 0.35
		if old != Vector2.INF and old.distance_to(k.pos) < 10.0:
			s += 0.4                   # não trocar de alvo à toa
		if game.mode == "dominio":
			s -= k.pos.length() * 0.02     # quem ameaça a bandeira importa mais
		if s > best:
			best = s
			focus = k.pos
	var d := (focus - c).normalized()
	var n := bots.size()
	bots.sort_custom(func(a: Bot, b: Bot) -> bool: return a.p2().distance_to(focus) < b.p2().distance_to(focus))
	var supp: Array = []
	var flank: Array = []
	var hold: Array = []
	# domínio: parte do time vai para a bandeira mesmo sob contato
	if game.mode == "dominio":
		var need := ceili(n * (0.25 if game.flag_owner == id else 0.4))
		var by_flag := bots.filter(func(b: Bot) -> bool: return b.cls != "sniper" and b.task != "flanquear")
		by_flag.sort_custom(func(a: Bot, b: Bot) -> bool: return a.p2().length() < b.p2().length())
		for b: Bot in by_flag.slice(0, need):
			bots.erase(b)
			if b.p2().length() > 9.0:
				b.order("avançar", (focus.normalized() * -4.0).rotated((bots.size() % 3 - 1) * 0.6), focus)
			else:
				b.order("segurar", b.p2().limit_length(6.0), focus)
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
	if now() - side_t > 14.0:
		var score := {}
		for s: float in [-1.0, 1.0]:
			var p := focus + d.orthogonal() * s * 26.0
			var v := 0.0 if absf(p.x) < 74.0 and absf(p.y) < 76.0 else 3.0
			for k in cs:
				if (k.pos - focus).dot(d.orthogonal()) * s > 4.0:
					v += 1.0
			for b: Bot in flank:
				if (b.p2() - c).dot(d.orthogonal()) * s > 0.0:
					v -= 0.3
			score[s] = v + randf() * 0.4
		side = -1.0 if score[-1.0] < score[1.0] else 1.0
		side_t = now()
	for i in supp.size():
		supp[i].order("suprimir", _safe(focus - d * supp[i].ideal()) + d.orthogonal() * (i * 9.0 - supp.size() * 4.0) * -side, focus)
	for i in flank.size():
		var s := side if i < 2 or flank.size() < 4 else -side      # com gente sobrando, pinça
		flank[i].flank(focus, d, s, i)
	for i in hold.size():
		var b: Bot = hold[i]
		# cobre o foco e também o lado por onde o inimigo pode contornar
		var a := (i % 3 - 1) * 0.45
		var face := b.p2() + (focus - b.p2()).rotated(a)
		b.order("segurar", _safe(focus - d * b.ideal()) + d.orthogonal() * (i * 11.0 - hold.size() * 5.0), face if i > 0 else focus)

## No Domínio ninguém monta posição dentro da base adversária.
func _safe(p: Vector2) -> Vector2:
	if game.mode == "dominio":
		var s := signf(game.base(1 - id).y)
		p.y = minf(p.y * s, 40.0) * s
	return p
