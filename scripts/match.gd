class_name Match
extends Node3D
## Regras da partida. Unidades são Player ou Bot; as duas expõem os mesmos campos
## (team, alive, p2, eye, stance, speed, yaw, velocity, hit, revive, suppress).

signal feed(text: String, team: int)
signal ended(winner: int, why: String)
signal player_out(by: Node3D, dist: float, energy: float)

const COLORS: Array[Color] = [Color("2f8fe0"), Color("f0b323")]
const TEAMS := ["Azul", "Amarelo"]

var cfg := {"cls": "assault", "allies": 5, "foes": 6, "skill": "Veterano", "mode": "dominio", "ff": false, "minutes": 8, "watch": false}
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
var flag_owner := -1
var flag_prog := 0.0             ## -1 (amarelo) .. +1 (azul)
var over := false
var respawn := {}
var _heard := {}
var _hint := 0.0
var guns := {}
var tables := {}

const FLAG_R := 9.0
const GOAL := 150.0
const WAVE := 15.0

func setup(w: World, b: BBManager, s: Sfx, a: Air, p: Player, c: Dictionary) -> void:
	world = w; bbs = b; sfx = s; air = a; player = p
	cfg.merge(c, true)
	mode = cfg.mode
	left = cfg.minutes * 60.0
	nav.build(world.obstacles)
	for i in 2:
		var q := Squad.new()
		q.id = i
		q.game = self
		squads.append(q)
	for k in Roster.ORDER:
		guns[k] = Roster.make(k, air)
		tables[k] = _table(guns[k])
	var names := Roster.NAMES.duplicate()
	names.shuffle()
	var taken := []
	if player:
		taken = [cfg.cls]
		player.team = 0
		player.squad = squads[0]
		player.nick = "Você"
		units.append(player)
		squads[0].units.append(player)
		player.place(spawn(0, 0))
	for t in 2:
		var list := Roster.squad(cfg.allies if t == 0 else cfg.foes, taken if t == 0 else [])
		for i in list.size():
			var u := Bot.new()
			u.game = self; u.world = world; u.nav = nav; u.bbs = bbs; u.sfx = sfx
			u.team = t
			u.cls = list[i]
			u.squad = squads[t]
			u.foe = squads[1 - t]
			u.gun = guns[u.cls]
			u.table = tables[u.cls]
			u.skill = cfg.skill
			u.nick = names[units.size() % names.size()]
			u.process_mode = Node.PROCESS_MODE_PAUSABLE
			add_child(u)
			var sp := spawn(t, i + 1)
			u.global_position = Vector3(sp.x, world.height(sp.x, sp.y), sp.y)
			units.append(u)
			squads[t].units.append(u)

func _table(l: Loadout) -> Array:
	var o := []
	var calm := air.calm()
	for d in [10, 20, 30, 40, 50, 60, 70, 80]:
		var e := Solver.elevation_for(l, calm, d, -l.sight_height)
		var tr := Solver.run(l, calm, e, d + 1.0, 60.0)
		if d >= tr.t.size():
			break
		o.append([float(d), e, tr.t[d]])
	return o

func base(t: int) -> Vector2:
	return Vector2(0, 68.0 if t == 0 else -68.0)

func spawn(t: int, i: int) -> Vector2:
	return nav.free_near(base(t) + Vector2(((i + 1) / 2) * (4.0 if i % 2 else -4.0), (i % 3) * 2.0 * (1 if t == 0 else -1)))

## Volta longe dos adversários: escolhe o ponto mais seguro da linha de base.
func safe_spawn(t: int) -> Vector2:
	var best := -1.0
	var o := base(t)
	for x in [0.0, -24.0, 24.0, -48.0, 48.0]:
		var p := Vector2(x + randf_range(-4, 4), base(t).y)
		var d := 60.0 - absf(x) * 0.12
		for u in squads[1 - t].units:
			if u.alive:
				d = minf(d, u.p2().distance_to(p))
		if d > best:
			best = d
			o = p
	return nav.free_near(o)

func objective(_t: int) -> Vector2:
	return Vector2.ZERO if mode == "dominio" else Vector2.INF

func enemies_of(t: int) -> Array:
	return squads[1 - t].units

## Som do disparo: denuncia a posição aproximada para o outro time.
func shot_fired(u: Node3D, at: Vector3) -> void:
	if clock - _heard.get(u, -9.0) < 0.8:
		return
	_heard[u] = clock
	var r: float = {"assault": 60.0, "dmr": 55.0, "support": 75.0, "sniper": 34.0}[u.cls]
	var p := Vector2(at.x, at.z)
	for v in squads[1 - u.team].units:
		if is_instance_valid(v) and v.alive:
			var d: float = v.p2().distance_to(p)
			if d < r:
				squads[1 - u.team].report(u, p, 2.0 + d * 0.16)
				return

func body_hit(who: Node3D, by: Node3D, dist: float, energy: float) -> void:
	if over or not who.alive or not is_instance_valid(by):
		return
	if by.team == who.team and (not cfg.ff or by == who):
		return
	# hit de lado ou por trás: medida de que o flanco funcionou
	var to: Vector2 = by.p2() - who.p2()
	if by.team != who.team and absf(angle_difference(who.yaw, atan2(-to.x, -to.y))) > 1.0:
		squads[by.team].stats.laterais += 1
	who.hit(by)
	squads[1 - who.team].forget(who)
	if by.team != who.team:
		by.kills += 1
	feed.emit("%s  >  %s   %.0f m" % [by.nick, who.nick, dist], by.team)
	if who == player:
		player_out.emit(by, dist, energy)
	if mode == "dominio":
		# volta em ondas de 15 s: o time retorna junto, e não um por um
		var w := WAVE - fmod(clock, WAVE)
		respawn[who] = w if w > 4.0 else w + WAVE

func _physics_process(dt: float) -> void:
	clock += dt
	if over:
		return
	left -= dt
	for q in squads:
		q.tick(dt)
	if mode == "dominio":
		_flag(dt)
		for u in respawn.keys():
			respawn[u] -= dt
			if respawn[u] <= 0.0:
				respawn.erase(u)
				u.revive(safe_spawn(u.team))
	else:
		var n := [squads[0].alive().size(), squads[1].alive().size()]
		# poucos vivos e ninguém se achando: o rádio dá uma pista vaga para os dois lados
		if n[0] + n[1] <= 5 and clock - _hint > 18.0:
			_hint = clock
			for q in squads:
				var e := squads[1 - q.id].alive()
				if q.contacts.is_empty() and not e.is_empty():
					var u: Node3D = e.pick_random()
					q.report(u, u.p2(), 16.0)
		if n[0] == 0 or n[1] == 0:
			_end(0 if n[1] == 0 and n[0] > 0 else (1 if n[0] == 0 and n[1] > 0 else -1), "Time adversário eliminado")
	if left <= 0.0 and not over:
		var a: float = points[0] if mode == "dominio" else float(squads[0].alive().size())
		var b: float = points[1] if mode == "dominio" else float(squads[1].alive().size())
		_end(-1 if is_equal_approx(a, b) else (0 if a > b else 1), "Tempo esgotado")

func _flag(dt: float) -> void:
	var n := [0, 0]
	for u in units:
		if u.alive and u.p2().length() < FLAG_R:
			n[u.team] += 1
	if n[0] > 0 and n[1] == 0:
		flag_prog = minf(1.0, flag_prog + dt * minf(n[0], 3) / 14.0)
	elif n[1] > 0 and n[0] == 0:
		flag_prog = maxf(-1.0, flag_prog - dt * minf(n[1], 3) / 14.0)
	var o := flag_owner
	if flag_prog >= 1.0:
		flag_owner = 0
	elif flag_prog <= -1.0:
		flag_owner = 1
	elif flag_owner == 0 and flag_prog < 0.0 or flag_owner == 1 and flag_prog > 0.0:
		flag_owner = -1
	if o != flag_owner:
		feed.emit("%s tomou a bandeira" % TEAMS[flag_owner] if flag_owner >= 0 else "Bandeira neutralizada", maxi(flag_owner, 0))
		world.set_flag(COLORS[flag_owner] if flag_owner >= 0 else Color.WHITE)
	if flag_owner >= 0:
		points[flag_owner] += dt
		if points[flag_owner] >= GOAL:
			_end(flag_owner, "%d pontos" % GOAL)

func _end(w: int, why: String) -> void:
	over = true
	ended.emit(w, why)
