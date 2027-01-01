class_name Net
extends Node
## Sala com código. Conexão direta entre navegadores (WebRTC), montada pela página
## (web/net.js); o broker só apresenta um ao outro. Quem hospeda roda a partida; os
## outros enviam pose e tiros e recebem o estado 20 vezes por segundo.

signal lobby_changed
signal starting(info: Dictionary)
signal finished                          ## partida acabou, de volta ao saguão
signal class_denied                      ## outra pessoa pegou antes a classe escolhida para a volta
signal crate_denied(why: String)          ## quem hospeda recusou a caixa de suprimentos
signal closed(why: String)
signal pasted(text: String)              ## Ctrl+V na tela da sala

const VERSION := 55
const MAX_PEOPLE := 12
const FULL := "Esse esquadrão já tem 4 pessoas."
const STANCES := ["em pé", "agachado", "deitado"]
const PX := 54.0                         ## posição em 1/54 m (cabe até 606 m)
const LETTERS := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"

var role := ""                           ## "", "host", "client"
var code := ""
var me := ""
var people := {}                         ## id -> {nick, cls, team, squad (em Squad.NAMES)}
var cfg := {}
var running := false
var game: Match
var rtt := 0.0
var nick := "Jogador"
var _js: Variant
var _cb: Variant
var _send_t := 0.0
var _ping_t := 0.0
var _shots: Array = []                   ## tiros a repassar no próximo pacote
var _off := 0.0                          ## relógio de quem hospeda - relógio local
var _synced := false
var _last := -1.0
var _silent := 0.0
var _voice_t := 0.0
var mic := -1.0                          ## nível do próprio microfone
var voice_raw := ""
var levels := {}                         ## id -> nível da voz recebida

func _ready() -> void:
	if available():
		_js = JavaScriptBridge.get_interface("airsoftNet")
		_cb = JavaScriptBridge.create_callback(_event)
		_js.on = _cb

static func available() -> bool:
	return OS.has_feature("web") and JavaScriptBridge.get_interface("airsoftNet") != null

## Liga o Ctrl+V do navegador, só enquanto a tela da sala está aberta.
func want_paste(on: bool) -> void:
	if _js:
		_js.paste = on

# ---------- sala ----------
func create(n: String, c: Dictionary) -> void:
	nick = clean(n)
	role = "host"
	me = "host"
	cfg = c
	code = ""
	for i in 5:
		code += LETTERS[randi() % LETTERS.length()]
	people = {me: {"nick": nick, "cls": c.cls, "team": 0, "squad": 0, "fit": Wear.chosen(c.cls), "pecas": Parts.looks()}}
	_js.host(code)

func enter(c: String, n: String) -> void:
	nick = clean(n)
	role = "client"
	code = c.strip_edges().to_upper()
	people = {}
	_js.join(code)

func leave() -> void:
	if role != "":
		_js.close()
	_reset()

func _reset() -> void:
	role = ""
	running = false
	people = {}
	game = null
	_synced = false
	mic = -1.0
	levels.clear()
	_shots.clear()

static func clean(n: String) -> String:
	var s := ""
	for ch in n.strip_edges().left(16):
		if ch.unicode_at(0) >= 32 and not ch in "[]":
			s += ch
	return s if s != "" else "Jogador"

func _fail(why: String) -> void:
	if role == "":
		return
	_js.close()
	_reset()
	closed.emit(why)

func _event(a: Array) -> void:
	var kind := str(a[0])
	var peer := str(a[1])
	var data := str(a[2])
	match kind:
		"ready": lobby_changed.emit()
		"paste": pasted.emit(data)
		"error": _fail(data)
		"open":
			if role == "client":
				me = ""
				_json("host", {"t": "hello", "v": VERSION, "nick": nick, "cls": cfg.get("cls", "assault"), "fit": Wear.chosen(cfg.get("cls", "assault")), "pecas": Parts.looks()})
		"close":
			if role == "client":
				_fail("A sala foi fechada ou a conexão caiu.")
			elif people.has(peer):
				people.erase(peer)
				if game and is_instance_valid(game):
					game.drop(peer)
					_all({"t": "drop", "p": peer})
				_lobby()
		"msg":
			if data.begins_with("J"):
				var j: Variant = JSON.parse_string(data.substr(1))
				if j is Dictionary:
					if role == "host":
						_from_client(peer, j)
					elif role == "client":
						_from_host(j)
			elif data.begins_with("B"):
				var b := StreamPeerBuffer.new()
				b.data_array = Marshalls.base64_to_raw(data.substr(1))
				if b.get_size() > 4:
					if role == "host":
						_read_client(peer, b)
					elif role == "client":
						_read_snap(b)

func _json(to: String, d: Dictionary) -> void:
	_js.send(to, "J" + JSON.stringify(d), true)

func _all(d: Dictionary) -> void:
	for p in people:
		if p != me:
			_json(p, d)

func _bytes(to: String, b: StreamPeerBuffer, reliable := false) -> void:
	_js.send(to, "B" + Marshalls.raw_to_base64(b.data_array), reliable)

func _lobby() -> void:
	_all({"t": "lobby", "people": people, "cfg": cfg, "run": running})
	lobby_changed.emit()

func _count(team: int) -> int:
	return people.values().filter(func(p: Dictionary) -> bool: return int(p.team) == team).size()

## Um support por time também entre pessoas.
func _allowed(id: String, cls: String, team: int) -> bool:
	if not Roster.CLASSES.has(cls):
		return false
	var n := 0
	for p in people:
		if p != id and int(people[p].team) == team and people[p].cls == cls:
			n += 1
	return n < Roster.CLASSES[cls].limit

## Escolha de classe ou time de quem está nesta máquina.
func choose(cls: String, team: int) -> bool:
	var fit := Wear.chosen(cls)
	if role == "client":
		_json("host", {"t": "pick", "cls": cls, "team": team, "fit": fit, "pecas": Parts.looks()})
		return true
	if not _allowed(me, cls, team):
		return false
	people[me].cls = cls
	_move(me, team)
	people[me].fit = fit
	people[me].pecas = Parts.looks()
	_lobby()
	return true

## Pessoas em cada esquadrão de um time, sem contar `but`: [n, n, n].
func crews(team: int, but := "") -> Array:
	var n := Squad.NAMES.map(func(_s: String) -> int: return 0)
	for p in people:
		if p != but and int(people[p].team) == team:
			n[int(people[p].get("squad", 0))] += 1
	return n

## O esquadrão `want` nesse time ou, se está cheio, o primeiro com vaga. Cabem todos: a sala tem 12 pessoas, e o time, 3 x 4.
func _vacancy(id: String, team: int, want: int) -> int:
	var n := crews(team, id)
	if n[want] < Squad.SIZE:
		return want
	for i in n.size():
		if n[i] < Squad.SIZE:
			return i
	return want

## Troca de time: fica no esquadrão de mesmo nome, se há vaga.
func _move(id: String, team: int) -> void:
	people[id].squad = _vacancy(id, team, int(people[id].get("squad", 0)))
	people[id].team = team

func _join_squad(id: String, i: int) -> bool:
	if i < 0 or i >= Squad.NAMES.size() or crews(int(people[id].team), id)[i] >= Squad.SIZE:
		return false
	people[id].squad = i
	_lobby()
	return true

## Escolha do esquadrão de quem está nesta máquina. Vale a partir da próxima partida.
func choose_squad(i: int) -> bool:
	if role == "client":
		_json("host", {"t": "esq", "i": i})
		return true
	return _join_squad(me, i)

## Armas mudadas no meio da partida: os outros as veem a partir da próxima vida de quem mudou.
func send_looks() -> void:
	if game == null or game.player == null:
		return
	if role == "client":
		_json("host", {"t": "armas", "pecas": Parts.looks()})
	elif role == "host":
		people[me].pecas = Parts.looks()
		_all({"t": "armas", "a": game.player.id, "pecas": people[me].pecas})

func set_cfg(c: Dictionary) -> void:
	cfg = c.duplicate()
	if role == "host":
		_lobby()

func _from_client(peer: String, d: Dictionary) -> void:
	match d.get("t"):
		"hello":
			if int(d.get("v", 0)) != VERSION:
				_json(peer, {"t": "no", "why": "Versões diferentes do jogo. Todos precisam do mesmo arquivo."})
				return
			if people.size() >= MAX_PEOPLE:
				_json(peer, {"t": "no", "why": "A sala está cheia."})
				return
			var team := 0 if _count(0) <= _count(1) else 1
			var cls := str(d.get("cls", "assault"))
			people[peer] = {"nick": clean(str(d.get("nick", ""))), "cls": cls if _allowed(peer, cls, team) else "assault", "team": team, "squad": _vacancy(peer, team, 0), "fit": str(d.get("fit", "")).left(24), "pecas": Parts.clean_looks(d.get("pecas"))}
			_json(peer, {"t": "you", "id": peer})
			_lobby()
		"pick":
			if people.has(peer):
				var c := str(d.get("cls"))
				var t := clampi(int(d.get("team", 0)), 0, 1)
				var ok := _allowed(peer, c, t)
				if ok:
					people[peer].cls = c
					_move(peer, t)
					people[peer].fit = str(d.get("fit", "")).left(24)
					people[peer].pecas = Parts.clean_looks(d.get("pecas"))
				_lobby()
				if not ok:
					_json(peer, {"t": "say", "m": "Já há um Support nesse time."})
		"esq":
			if people.has(peer) and not _join_squad(peer, int(d.get("i", -1))):
				_json(peer, {"t": "say", "m": FULL})
		"armas":
			if game and game.peers.has(peer) and people.has(peer) and game.peers[peer] is Bot:
				people[peer].pecas = Parts.clean_looks(d.get("pecas"))
				game.peers[peer].relook(people[peer].pecas)
				_all({"t": "armas", "a": game.peers[peer].id, "pecas": people[peer].pecas})
		"ping": _json(peer, {"t": "pong", "a": d.get("a"), "c": game.clock if game else 0.0})
		"tag":
			if game and game.peers.has(peer) and game.peers[peer].alive:
				var i := int(d.get("i", -1))
				if i >= 0 and i < game.units.size() and game.units[i].alive and game.units[i].team != game.peers[peer].team:
					game.peers[peer].squad.tag(game.units[i])
		"nade":
			if game and game.peers.has(peer) and game.peers[peer].alive:
				var u: Node3D = game.peers[peer]
				var p := _v3(d.get("p"))
				var v := _v3(d.get("v"))
				if p.is_finite() and v.is_finite() and v.length() < 25.0 and p.distance_to(u.global_position) < 5.0:
					game.throw_nade(u, p, v, game.clock - float(d.get("c", 0.0)), u.id * 1000 + posmod(int(d.get("k", 0)), 1000))
		"solta":
			if game and game.peers.has(peer):
				game.drop_case(game.peers[peer])
		"chama":
			if game and game.peers.has(peer) and d.get("x") is float and d.get("y") is float:
				var no := game.call_crate(game.peers[peer], Vector2(d.x, d.y))
				if no != "":
					_json(peer, {"t": "nchama", "why": no})
		"fob":
			if game and game.peers.has(peer) and d.get("x") is float and d.get("y") is float:
				var no := game.call_fob(game.peers[peer], Vector2(d.x, d.y))
				if no != "":
					_json(peer, {"t": "nchama", "why": no})
		"onde":
			if game and game.peers.has(peer):
				game.at_fob[game.peers[peer]] = d.get("f") == true
		"cls":
			if game and game.peers.has(peer):
				var u: Node3D = game.peers[peer]
				if not game.pick_class(u, str(d.get("c")), str(d.get("f", "")).left(24)):      # não deu: fica a que valia antes
					_json(peer, {"t": "cls", "a": u.id, "c": game.next_class(u), "no": 1})
		"take":
			if game and game.peers.has(peer):
				var i := int(d.get("b", -1))
				if i >= 0 and i < game.units.size():
					game.take_bot(game.peers[peer], game.units[i])
		"mark":
			var p := _v3(d.get("p"))
			if game and game.peers.has(peer) and p.is_finite() and p.length() < 1000.0:
				var u: Node3D = game.peers[peer]
				if u.alive or u.down:
					u.squad.ping(u, p)
					_tell_mark(u, p)

func _from_host(d: Dictionary) -> void:
	match d.get("t"):
		"no": _fail(str(d.why))
		"you": me = str(d.id)
		"say": closed.emit("!" + str(d.m))
		"lobby":
			people = d.people
			cfg = d.cfg
			running = d.run
			lobby_changed.emit()
		"go":
			running = true
			_synced = false
			_last = -1.0
			_silent = 0.0
			starting.emit(d.info)
		"end":
			if game:
				game.points = [float(d.p[0]), float(d.p[1])]
				game._end(int(d.w), str(d.why))
		"lob":
			running = false
			game = null
			finished.emit()
		"armas":
			if game:
				var u: Node3D = game.units[int(d.a)]
				if u is Bot:                     # a própria já tem as suas
					u.relook(d.get("pecas"))
		"drop":
			if game:
				game.drop(str(d.p))
		"hit":
			if game:
				var who: Node3D = game.units[int(d.a)]
				var by: Node3D = game.units[int(d.b)]
				game.apply_hit(who, by, float(d.d), float(d.e), str(d.get("w", "")))
		"nega":
			if game:
				game.apply_deny(game.units[int(d.a)], game.units[int(d.b)])
		"save":
			if game:
				var who: Node3D = game.units[int(d.a)]
				var at := _v3(d.p)
				if at.is_finite():
					who.global_position = at
				game.apply_save(who, game.units[int(d.b)])
		"bled":
			if game:
				var who: Node3D = game.units[int(d.a)]
				if game.comes_back():
					game.respawn[who] = Match.BLED_BACK
				game.apply_bleed(who)
		"out":
			if game:
				var u: Node3D = game.units[int(d.a)]
				if game.comes_back():
					game.respawn[u] = float(d.r)
				game.apply_out(u)
		"rev":
			if game:
				var u: Node3D = game.units[int(d.a)]
				game.respawn.erase(u)
				game.recast(u, str(d.get("c", u.cls)), str(d.get("f", "")))
				u.revive(Vector2(float(d.x), float(d.y)))
		"cls":
			if game:
				var u: Node3D = game.units[int(d.a)]
				if game.can_pick(u):
					game.picks[u] = {"cls": str(d.c), "fit": u.fit}      # a roupa certa vem na volta
				if d.has("no") and u == game.player and not u.alive:
					class_denied.emit()
		"take":
			if game:
				game.apply_take(game.units[int(d.a)], game.units[int(d.b)], d.s)
		"caixa":
			if game:
				game.apply_crate(game.units[int(d.a)], _v3(d.p), float(d.c))
		"fob":
			if game:
				game.apply_fob(game.units[int(d.a)], _v3(d.p), float(d.c))
		"fobv":
			if game:
				game.tell_fob(int(d.k))
		"fobx":
			if game:
				game.break_fob(int(d.k), game.units[int(d.b)])
		"mark":
			var p := _v3(d.get("p"))
			if game and p.is_finite():
				var u: Node3D = game.units[int(d.a)]
				u.squad.ping(u, p)
		"nchama": crate_denied.emit(str(d.why))
		"uav":
			if game:
				game.uav()
		"nade":
			if game:
				var u: Node3D = game.units[int(d.a)]
				if u != game.player:             # a própria já está no ar
					u.nades = maxi(u.nades, 1)
					game.throw_nade(u, _v3(d.p), _v3(d.v), game.clock - float(d.c), int(d.k))
		"boom":
			if game:
				game.burst(int(d.k), game.units[int(d.a)], _v3(d.p), int(d.s), maxf(0.0, game.clock - float(d.c)), d.get("f") == true)
		"mala":
			if game and game.maleta:
				var i := int(d.a)
				game.move_case(str(d.k), game.units[i] if i >= 0 else null, _v3(d.p))
		"near":
			if game:
				game.too_close.emit(game.player, float(d.m))
		"pong":
			var now := Time.get_ticks_msec() * 0.001
			rtt = now - float(d.a)
			var o: float = float(d.c) + rtt * 0.5 - now
			_off = o if not _synced else lerpf(_off, o, 0.25)
			_synced = true

## Três números vindos da rede; INF se não forem.
static func _v3(a: Variant) -> Vector3:
	if not a is Array or a.size() != 3 or not a.all(func(x: Variant) -> bool: return x is float or x is int):
		return Vector3.INF
	return Vector3(a[0], a[1], a[2])

static func _a3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]

func _nade(n: Nade) -> void:
	var d := {"t": "nade", "a": n.from.id, "k": n.key, "p": _a3(n.p0), "v": _a3(n.v0), "c": snappedf(n.t0, 0.001)}
	if role == "host":
		_all(d)
	elif n.from == game.player:
		_json("host", d)

## Quem hospeda repassa o local indicado só às pessoas do esquadrão de `u`.
func _tell_mark(u: Node3D, p: Vector3) -> void:
	var q: Squad.Cell = u.squad.cell_of(u)
	for k in people:
		if k != me and q and game.peers.has(k) and game.peers[k] != u and game.peers[k] in q.men:
			_json(k, {"t": "mark", "a": u.id, "p": _a3(p)})

func tag(u: Node3D) -> void:
	game.player.squad.tag(u)
	if role == "client":
		_json("host", {"t": "tag", "i": u.id})

func drop_case() -> void:
	_json("host", {"t": "solta"})

## Pede a caixa de suprimentos; quem hospeda decide e avisa a sala.
func call_crate(p: Vector2) -> void:
	_json("host", {"t": "chama", "x": p.x, "y": p.y})

func call_fob(p: Vector2) -> void:
	_json("host", {"t": "fob", "x": p.x, "y": p.y})

## Onde a pessoa quer renascer: na FOB ou na base.
func pick_home(fob: bool) -> void:
	_json("host", {"t": "onde", "f": fob})

## Eliminado escolhe a classe da volta: já aparece aqui; quem hospeda confirma ou desfaz.
func pick_class(c: String, fit: String) -> void:
	game.picks[game.player] = {"cls": c, "fit": fit}
	_json("host", {"t": "cls", "c": c, "f": fit})

## Eliminação: pede para assumir um bot; quem hospeda decide e avisa a sala.
func take_bot(b: Node3D) -> void:
	_json("host", {"t": "take", "b": b.id})

func mark(p: Vector3) -> void:
	game.player.squad.ping(game.player, p)
	if role == "client":
		_json("host", {"t": "mark", "p": _a3(p)})
	else:
		_tell_mark(game.player, p)

# ---------- partida ----------
## Quem hospeda começa: a mesma semente e a mesma lista em todas as máquinas.
func launch(c: Dictionary, air: Air) -> Dictionary:
	cfg = c.duplicate()
	cfg.erase("seed")
	var humans := []
	for p in people:
		var h: Dictionary = people[p].duplicate()
		h.peer = p
		humans.append(h)
	var a := {}
	for k in Air.KEYS:
		a[k] = air.get(k)
	var info := {"cfg": cfg, "seed": int(c.get("seed", randi() % 1000000)), "plan": Match.make_plan(cfg, humans), "air": a}
	running = true
	_all({"t": "go", "info": info})
	return info

func attach(g: Match, bbs: BBManager) -> void:
	game = g
	_shots.clear()
	if not bbs.launched.is_connected(_launched):
		bbs.launched.connect(_launched)
	g.nade_thrown.connect(_nade)
	if role == "host":
		g.nade_burst.connect(func(n: Nade, p: Vector3, s: int) -> void:
			_all({"t": "boom", "k": n.key, "a": n.from.id, "p": _a3(p), "s": s, "c": snappedf(g.clock, 0.001), "f": n.smoke}))
		g.hit_called.connect(func(who: Node3D, by: Node3D, dist: float, e: float, wp: String) -> void:
			_all({"t": "hit", "a": who.id, "b": by.id, "d": snappedf(dist, 0.1), "e": snappedf(e, 0.001), "w": wp}))
		g.denied.connect(func(who: Node3D, by: Node3D) -> void: _all({"t": "nega", "a": who.id, "b": by.id}))
		g.saved.connect(func(who: Node3D, by: Node3D) -> void: _all({"t": "save", "a": who.id, "b": by.id, "p": _a3(who.global_position)}))
		g.bled.connect(func(who: Node3D) -> void: _all({"t": "bled", "a": who.id}))
		g.out_called.connect(func(u: Node3D) -> void: _all({"t": "out", "a": u.id, "r": snappedf(g.back_time(u.team, u.p2()), 0.1)}))
		g.revived.connect(func(u: Node3D, p: Vector2) -> void: _all({"t": "rev", "a": u.id, "x": p.x, "y": p.y, "c": u.cls, "f": u.fit}))
		g.class_picked.connect(func(u: Node3D, c: String) -> void: _all({"t": "cls", "a": u.id, "c": c}))
		g.taken.connect(func(u: Node3D, b: Node3D, s: Dictionary) -> void: _all({"t": "take", "a": u.id, "b": b.id, "s": s}))
		g.case_moved.connect(func(k: String, u: Node3D, p: Vector3) -> void: _all({"t": "mala", "k": k, "a": u.id if u else -1, "p": _a3(p)}))
		g.crate_called.connect(func(u: Node3D, p: Vector3, t: float) -> void: _all({"t": "caixa", "a": u.id, "p": _a3(p), "c": t}))
		g.fob_placed.connect(func(u: Node3D, p: Vector3, t: float) -> void: _all({"t": "fob", "a": u.id, "p": _a3(p), "c": t}))
		g.fob_known.connect(func(t: int) -> void: _all({"t": "fobv", "k": t}))
		g.fob_broken.connect(func(t: int, by: Node3D) -> void: _all({"t": "fobx", "k": t, "b": by.id}))
		g.uav_called.connect(func() -> void: _all({"t": "uav"}))
		g.ended.connect(func(w: int, why: String) -> void: _all({"t": "end", "w": w, "why": why, "p": g.points}))
		g.too_close.connect(func(by: Node3D, m: float) -> void:
			for p in g.peers:
				if g.peers[p] == by and p != me:
					_json(p, {"t": "near", "m": m}))

func to_lobby() -> void:
	running = false
	game = null
	if role == "host":
		_all({"t": "lob"})
		_lobby()

func _launched(s: BBManager.Shot, origin: String) -> void:
	if s.weapon == "granada":              # cada máquina gera as suas a partir da semente
		return
	if game == null or role == "" or (role == "client" and not s.is_player):
		return
	_shots.append([s, origin, game.clock - s.lag, s.bb.vel, s.bb.omega])

func _put_shot(b: StreamPeerBuffer, q: Array) -> void:
	var s: BBManager.Shot = q[0]
	var v: Vector3 = q[3]
	var w: Vector3 = q[4]
	b.put_u8(s.from.id)
	b.put_u8(Roster.WEAPONS.find(s.weapon))
	for x: float in [s.muzzle.x, s.muzzle.y, s.muzzle.z]:
		b.put_16(clampi(roundi(x * PX), -32767, 32767))
	for x: float in [v.x, v.y, v.z]:
		b.put_16(clampi(roundi(x * 200.0), -32767, 32767))
	for x: float in [w.x, w.y, w.z]:
		b.put_16(clampi(roundi(x * 4.0), -32767, 32767))
	b.put_float(q[2])
	b.put_u16(s.leaf_seed)

func _get_shot(b: StreamPeerBuffer, origin: String) -> void:
	var id := b.get_u8()
	var wi := b.get_u8()
	var f := []
	for k in [PX, PX, PX, 200.0, 200.0, 200.0, 4.0, 4.0, 4.0]:
		f.append(b.get_16() / k)
	var t := b.get_float()
	var leaf := b.get_u16()
	if id >= game.units.size() or wi >= Roster.WEAPONS.size():
		return
	var u: Node3D = game.peers.get(origin) if role == "host" else game.units[id]
	if u == null or not u.alive or not u is Bot:
		return
	var w: String = Roster.WEAPONS[wi]
	if role == "host" and not w in Roster.primaries(u.cls) and (w != "pistol" or not Roster.has_pistol(u.cls)):
		return
	var m := Vector3(f[0], f[1], f[2])
	game.bbs.spawn(game.guns[w], w, m, Vector3(f[3], f[4], f[5]), Vector3(f[6], f[7], f[8]), u, u.global_position.y, game.clock - t, leaf, origin)
	if u._snd <= 0.0:
		u._snd = 0.04
		game.sfx.shot(w, m)
	if role == "host":
		game.shot_fired(u, m)

## Voz: diz à página onde cada um está. No saguão todos se ouvem igual.
func _voice(dt: float) -> void:
	_voice_t -= dt
	if role == "" or me == "" or _voice_t > 0.0:
		return
	_voice_t = 0.1
	var s := "0"
	if running and game and is_instance_valid(game) and game.player:
		for p in game.peers:
			var u: Variant = game.peers[p]
			if p != me and is_instance_valid(u):
				s += ";%s,%.2f,%.2f,%.2f" % [p, u.global_position.x, u.global_position.y + 1.6, u.global_position.z]
	_js.people(me, ",".join(people.keys()))
	voice_raw = str(_js.place(s))
	var o := voice_raw.split(";")
	mic = o[0].to_float()
	levels.clear()
	for i in range(1, o.size()):
		var q := o[i].split(",")
		if q.size() > 2:
			levels[q[0]] = q[1].to_float() * maxf(0.0, q[2].to_float())

func _process(dt: float) -> void:
	_voice(dt)
	if role == "" or not running or game == null or not is_instance_valid(game):
		return
	if role == "client":
		_silent += dt
		if _silent > 12.0:
			_fail("Sem resposta de quem hospeda.")
			return
		_ping_t -= dt
		if _ping_t <= 0.0:
			_ping_t = 0.4 if not _synced else 2.0
			_json("host", {"t": "ping", "a": Time.get_ticks_msec() * 0.001})
		if _synced:
			var c := Time.get_ticks_msec() * 0.001 + _off
			game.clock = c if absf(c - game.clock) > 0.4 else lerpf(game.clock, c, 0.1)
	_send_t -= dt
	if _send_t > 0.0:
		return
	_send_t = 0.05 if role == "host" else 0.04
	if role == "host":
		var enc := {}
		for t in 2:
			enc[t] = _snap(t)
		for p in people:
			if p != me and game.peers.has(p):
				var b := StreamPeerBuffer.new()
				b.data_array = enc[game.peers[p].team]
				b.seek(b.get_size())
				var list := _shots.filter(func(q: Array) -> bool: return q[1] != p and is_instance_valid(q[0].from)).slice(0, 60)
				b.put_u8(list.size())
				for q in list:
					_put_shot(b, q)
				_bytes(p, b)
		_shots.clear()
	elif _synced:
		_send_pose()

func _send_pose() -> void:
	var u := game.player
	var b := StreamPeerBuffer.new()
	b.put_u8(2)
	b.put_float(game.clock)
	b.put_16(roundi(u.global_position.x * PX))
	b.put_16(roundi(u.global_position.z * PX))
	b.put_16(clampi(roundi(u.global_position.y * PX), -32767, 32767))
	b.put_16(roundi(wrapf(u.yaw, -PI, PI) * 10000.0))
	b.put_16(roundi(u.pitch * 10000.0))
	b.put_8(clampi(roundi(u.velocity.x * 15.0), -127, 127))
	b.put_8(clampi(roundi(u.velocity.z * 15.0), -127, 127))
	b.put_u8(STANCES.find(u.stance) | (4 if u.alive else 0) | (8 if u.slot == 1 else 0) | (16 if u.down else 0) | (64 if u.reload_t > 0.0 else 0) | (128 if u.scope_aim() else 0))
	b.put_8(roundi(u.lean * 100.0))
	b.put_u8(u.act)
	b.put_u8(u.act_on.id if u.act != 0 else 0)
	_bytes("host", b)
	if not _shots.is_empty():               # tiros vão pelo canal que não perde nada
		var s := StreamPeerBuffer.new()
		s.put_u8(3)
		s.put_u8(mini(_shots.size(), 30))
		for q in _shots.slice(0, 30):
			_put_shot(s, q)
		_bytes("host", s, true)
		_shots.clear()

func _read_client(peer: String, b: StreamPeerBuffer) -> void:
	if game == null or not game.peers.has(peer):
		return
	var u: Node3D = game.peers[peer]
	match b.get_u8():
		2:
			if b.get_size() < 21:
				return
			var t := b.get_float()
			var p := Vector2(b.get_16(), b.get_16()) / PX
			var h := b.get_16() / PX
			var y := b.get_16() / 10000.0
			var pt := b.get_16() / 10000.0
			var v := Vector2(b.get_8(), b.get_8()) / 15.0
			var f := b.get_u8()
			var ln := clampf(b.get_8() / 100.0, -1.0, 1.0)
			if u.alive and f & 4 and maxf(absf(p.x), absf(p.y)) < Nav.LIM + 2 and is_finite(t):
				u.push(minf(t, game.clock + 0.2), p, y, pt, STANCES[mini(f & 3, 2)], v, ln, h)
				u.hold_pistol(f & 8 != 0)
				u.reloading = f & 64 != 0
				u.aimed = f & 128 != 0
				var act := b.get_u8()
				var on := b.get_u8()
				u.act = act if act <= 2 and on < game.units.size() else 0
				u.act_on = game.units[on] if u.act != 0 else null
			elif u.down and f & 16 and game.can_crawl(u) and is_finite(t) and p.distance_to(u.p2()) < 3.0 and absf(h - u.global_position.y) < 4.0:
				u.crawl_to = Vector3(p.x, h, p.y)      # abatido: arrasta-se, no ritmo que quem hospeda permite
				u.yaw = y
		3:
			var n := b.get_u8()
			for i in n:
				if b.get_available_bytes() < 26:
					return
				_get_shot(b, peer)

func _snap(team: int) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(1)
	b.put_float(game.clock)
	b.put_u16(roundi(maxf(0.0, game.left)))
	for t in 2:                          # para baixo: o placar mostra o mesmo inteiro em todas as máquinas
		b.put_u16(floori(game.points[t] * 10.0 + 1e-3))
		b.put_u8(game.floors[t] / Match.STEP)
		b.put_u8(game.fobs[t].hp if game.fobs[t] else 0)
	if game.hot:
		for i in game.hot.count():
			b.put_16(roundi(game.hot.at[i].x * PX))
			b.put_16(roundi(game.hot.at[i].y * PX))
		if game.hot.single:
			b.put_u8(game.inside[0] | game.inside[1] << 4)      # até 12 por time
		b.put_u8(roundi(game.hot.level * 80.0))
		b.put_8(game.hot.lead)
	b.put_u8(game.flags.size())
	for f in game.flags:
		b.put_8(f.owner)
		b.put_8(roundi(f.prog * 100.0))
	if game.mode == "sequencia":         # o que cada esquadrão do time está fazendo
		b.put_u8(game.squads[team].cells.size())
		for c in game.squads[team].cells:
			b.put_u8(c.role)
	b.put_u8(game.units.size())
	for u in game.units:
		var pist: bool = u.pist if u is Bot else u.slot == 1
		b.put_u8(STANCES.find(u.stance) | (4 if u.alive else 0) | (8 if pist else 0) | (16 if u.down else 0) | (32 if u.down and game.downed.get(u, {}).get("puller") != null else 0) | (64 if u.reload_t > 0.0 or u is Bot and u.reloading else 0) | (128 if u.scope_aim() else 0))
		b.put_16(roundi(u.global_position.x * PX))
		b.put_16(roundi(u.global_position.z * PX))
		b.put_16(clampi(roundi(u.global_position.y * PX), -32767, 32767))
		b.put_16(roundi(wrapf(u.yaw, -PI, PI) * 10000.0))
		b.put_8(clampi(roundi(u.pitch * 80.0), -127, 127))
		b.put_8(clampi(roundi(u.velocity.x * 15.0), -127, 127))
		b.put_8(clampi(roundi(u.velocity.z * 15.0), -127, 127))
		b.put_8(roundi(u.lean * 100.0))
		b.put_u8(mini(u.kills, 255))
		b.put_u8(mini(u.deaths, 255))
		b.put_u8(u.tqs)
		if u.down:
			var k: Dictionary = game.downed.get(u, {})
			b.put_u8(clampi(ceili(k.get("left", 0.0) * 8.0), 0, 255))
			b.put_u8(roundi(k.get("prog", 0.0) * 250.0))
	var tg := game.squads[team].tagged()
	b.put_u8(tg.size())
	for w in tg:
		b.put_u8(w.id)
		b.put_u8(clampi(roundi((game.squads[team].tags[w] - game.clock) * 40.0), 0, 255))
	return b.data_array

func _read_snap(b: StreamPeerBuffer) -> void:
	if game == null or b.get_u8() != 1:
		return
	_silent = 0.0
	var t := b.get_float()
	var fresh := t > _last                 # o canal rápido pode entregar fora de ordem
	_last = maxf(_last, t)
	var left := b.get_u16()
	var pts := []
	var low := []
	var fob := []
	for i in 2:
		pts.append(b.get_u16() / 10.0)
		low.append(b.get_u8() * Match.STEP)
		fob.append(b.get_u8())
	var hz := []
	var who := 0
	if game.hot:
		for i in game.hot.count():
			hz.append(Vector2(b.get_16(), b.get_16()) / PX)
		if game.hot.single:
			who = b.get_u8()
		hz.append(b.get_u8() / 80.0)
		hz.append(b.get_8())
	var fl := []
	for i in b.get_u8():
		fl.append([b.get_8(), b.get_8() / 100.0])
	var roles := []
	if game.mode == "sequencia":
		for i in b.get_u8():
			roles.append(b.get_u8())
	if fresh and not game.over:
		game.left = left
		game.points = pts
		game.floors = low
		for i in 2:                      # montar e destruir vêm por aviso próprio
			if game.fobs[i] and fob[i] > 0:
				game.fobs[i].hp = mini(game.fobs[i].hp, fob[i])
		if game.hot:
			for i in game.hot.count():
				game.hot.put(i, hz[i])
			game.hot.level = hz[-2]
			game.hot.lead = hz[-1]
			game.inside = [who & 15, who >> 4]
		for i in mini(roles.size(), game.player.squad.cells.size()):
			game.player.squad.cells[i].role = clampi(roles[i], 0, Sequencia.ROLES.size() - 1)
		for i in mini(fl.size(), game.flags.size()):
			game.flags[i].prog = fl[i][1]
			if fl[i][0] != game.flags[i].owner:
				game.flags[i].owner = fl[i][0]
				game.flag_changed(i)
	var n := b.get_u8()
	if n != game.units.size():
		return
	for u in game.units:
		var f := b.get_u8()
		var p := Vector2(b.get_16(), b.get_16()) / PX
		var h := b.get_16() / PX
		var y := b.get_16() / 10000.0
		var pt := b.get_8() / 80.0
		var v := Vector2(b.get_8(), b.get_8()) / 15.0
		var ln := b.get_8() / 100.0
		var k := b.get_u8()
		var d := b.get_u8()
		var tq := b.get_u8()
		var wait := [b.get_u8() / 8.0, b.get_u8() / 250.0] if f & 16 else []
		if not fresh:
			continue
		u.tqs = tq
		if u.down and f & 16 and game.downed.has(u):
			game.downed[u].left = wait[0]
			game.downed[u].prog = wait[1]
			if u is Bot:
				u.push(t, p, y, pt, STANCES[mini(f & 3, 2)], v, ln, h)
			else:
				# a posição é da pessoa enquanto ela se arrasta; de quem hospeda, na queda, puxada, socorrida ou muito longe
				game.downed[u].hauled = f & 32 != 0
				var at := Vector3(p.x, h, p.y)
				var off := absf(h - u.global_position.y) > 2.5 or p.distance_to(u.p2()) > 1.0
				u.drag_to = at if off or not game.can_crawl(u) else Vector3.INF
		u.kills = k
		u.deaths = d
		if u is Bot and u.alive and f & 4:
			u.push(t, p, y, pt, STANCES[mini(f & 3, 2)], v, ln, h)
			u.hold_pistol(f & 8 != 0)
			u.reloading = f & 64 != 0
			u.aimed = f & 128 != 0
	var q := game.player.squad
	var c := {}
	for i in b.get_u8():
		var id := b.get_u8()
		c[game.units[mini(id, n - 1)]] = t + b.get_u8() / 40.0
	if fresh:
		for w in q.tags:                  # tag recém-dado aqui: vale até quem hospeda confirmar
			if not c.has(w) and q.tags[w] - game.clock > Squad.TAG_TIME - 0.8:
				c[w] = q.tags[w]
		q.tags = c
	for i in b.get_u8():
		if b.get_available_bytes() < 26:
			return
		_get_shot(b, "host")
