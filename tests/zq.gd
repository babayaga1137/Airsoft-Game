extends Node
## Abatido, torniquete e puxar: jogo local, bots e sala (duas máquinas no mesmo processo).
## Conferência: godot --headless --path . --fixed-fps 60 tests/zq.tscn   (ZQ_SOLO=1 ou ZQ_SALA=1: só uma parte)
## Imagens em /tmp/zq_*.png: ZQ_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/zq.tscn
class Pipe:
	extends RefCounted
	var other: Net
	var mine := ""
	func send(_to, data, _rel): other._event.call_deferred(["msg", mine, data])
	func host(_c): pass
	func join(_c): pass
	func close(): pass
	func people(_a, _b): pass
	func place(_s): return "0"

var m
var pair = []                    ## [quem hospeda, amigo]

func w(n):
	for i in n:
		await get_tree().physics_frame
		if not pair.is_empty():          # --fixed-fps corre mais que o relógio real, que acerta o do amigo
			pair[1].net._off = pair[0].game.clock - Time.get_ticks_msec() * 0.001
			pair[1].game.clock = pair[0].game.clock

func ok(c, t):
	print("OK     " if c else "FALHA  ", t)

func key(k, on):
	var e = InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)

func begin(mode := "dominio"):
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"
	cc.merge({"allies": 2, "foes": 3, "cls": "assault", "map": "medio", "seed": 7, "mode": mode}, true)
	m.start("mata", cc)
	await w(5)
	for u in m.game.units:
		if u is Bot:
			u.set_physics_process(false)

## Põe `u` a `d` metros na frente de `p`, e `p` olhando para ele.
func front(p, u, d):
	p.yaw = m.game.facing(0) if m else p.yaw
	var at = p.p2() + Vector2(0, -d).rotated(-p.yaw)
	u.global_position = Vector3(at.x, p.world.height(at.x, at.y), at.y)
	p.pitch = -atan2(0.9, d)

func _ready():
	if OS.get_environment("ZQ_SALA") == "":
		m = load("res://main.tscn").instantiate()
		add_child(m)
		await w(5)
		m.menu.visible = false
		if OS.get_environment("ZQ_IMG") != "":
			await images()
			get_tree().quit()
			return
		await solo()
		await bots()
		m.queue_free()
		await w(3)
	if OS.get_environment("ZQ_SOLO") == "":
		await room()
	print("FIM")
	get_tree().quit()

func solo():
	await begin()
	var g = m.game
	var p = m.player
	var al = g.squads[0].units.filter(func(u): return u != p)
	var foe = g.squads[1].units[0]
	g.squads[0]._next = 1e9
	g.squads[1]._next = 1e9
	ok(g.units.all(func(u): return u.tqs == 3), "todos começam com 3 torniquetes")
	# abatido
	p.place(g.base(0) + Vector2(0, 0))
	await w(10)
	var a = al[0]
	front(p, a, 1.6)
	var ammo = a.ammo
	g.body_hit(a, foe, 20.0, 1.0, 0.0, "assault")
	await w(30)
	a._animate(0.5)
	ok(a.down and not a.alive and a.stance == "agachado" and a._body.up.visible and not a._body.rag.visible and not a._body.arm.visible, "atingido: agachado, mão levantada, sem o pano")
	ok(g.downed[a].left > 29.0 and g.downed[a].left < 29.6 and not g.respawn.has(a), "contagem de 30 s: %.1f" % g.downed[a].left)
	g.body_hit(a, foe, 20.0, 1.0, 0.0, "assault")
	ok(a.deaths == 1 and foe.kills == 1, "outro tiro no abatido não conta")
	await w(60)
	ok(g._cries.get(a, 0) >= 1, "gritou")
	# mira e alcance
	ok(p.care_target() == a, "na mira e perto: pode socorrer")
	p.yaw += 1.2
	await w(2)
	ok(p.care_target() == null, "sem mirar, não")
	front(p, a, 1.6)
	await w(2)
	var keep = a.global_position
	front(p, a, 4.0)
	await w(2)
	ok(p.care_target() == null, "a 4 m, não")
	a.global_position = keep
	await w(2)
	# torniquete com T: 5 s, solta no meio e recomeça
	p.active = true
	key(KEY_T, true)
	await w(90)
	var left = g.downed[a].left
	ok(p.act == 1 and g.downed[a].prog > 0.25 and g.downed[a].prog < 0.35, "segurando T: %.0f%% em 1,5 s" % (g.downed[a].prog * 100))
	var pos = p.p2()
	key(KEY_W, true)
	await w(20)
	key(KEY_W, false)
	ok(p.p2().distance_to(pos) < 0.1 and is_equal_approx(g.downed[a].left, left), "enquanto aplica: parado, e a contagem para")
	key(KEY_T, false)
	await w(5)
	ok(g.downed[a].prog == 0.0 and p.tqs == 3, "soltar cancela e não gasta")
	key(KEY_T, true)
	await w(293)
	ok(a.down, "ainda não aos 4,9 s")
	await w(10)
	key(KEY_T, false)
	ok(a.alive and not a.down and p.tqs == 2 and a.ammo == ammo and a.collision_layer == 2 and not a._body.up.visible and a._body.arm.visible, "aos 5 s volta a jogar no lugar, com a mesma munição; restam %d" % p.tqs)
	# puxar com X
	g.body_hit(a, foe, 20.0, 1.0, 0.0, "assault")
	front(p, a, 1.6)
	await w(3)
	var a0 = a.p2()
	pos = p.p2()
	key(KEY_X, true)
	key(KEY_S, true)
	key(KEY_SHIFT, true)
	await w(120)
	var moved = a.p2().distance_to(a0)
	ok(p.act == 2 and moved > 2.0 and a.p2().distance_to(p.p2()) < 1.7, "X puxa: quem puxa andou %.1f m em 2 s, o abatido %.1f m, distância %.2f m" % [p.p2().distance_to(pos), moved, a.p2().distance_to(p.p2())])
	ok(absf(a.global_position.y - g.world.height(a.p2().x, a.p2().y)) < 0.25, "o abatido segue o chão")
	key(KEY_X, false)
	await w(20)
	a0 = a.p2()
	await w(40)
	key(KEY_S, false)
	key(KEY_SHIFT, false)
	ok(a.p2() == a0, "soltou X: fica onde está")
	# parede entre os dois
	front(p, a, 1.6)
	var wall = g.world.box(Vector3(4, 4, 0.1), (p.global_position + a.global_position) * 0.5, Color.WHITE, "madeira")
	wall.rotation.y = p.yaw
	await w(3)
	ok(p.care_target() == null, "através de parede, não")
	wall.free()
	# adversário não socorre
	g.body_hit(foe, p, 20.0, 1.0, 0.0, "assault")
	front(p, foe, 1.5)
	a.global_position += Vector3(6, 0, 0)
	await w(3)
	ok(p.care_target() == null, "adversário abatido não pode ser socorrido")
	# quem visualiza a contagem
	front(p, a, 19.0)
	ok(m.hud.sees_bleed(a), "contagem visível a 19 m")
	front(p, a, 21.0)
	ok(not m.hud.sees_bleed(a), "e não a 21 m")
	# sem socorro
	g.downed[a].left = 0.05
	await w(6)
	ok(not a.down and not a.alive and a._body.rag.visible and g.respawn.get(a, 0) > 4.0 and a.deaths == 2, "sem socorro: eliminado, volta em %.1f s" % g.respawn.get(a, 0))
	g.respawn[a] = 0.02
	a.tqs = 0
	await w(4)
	ok(a.alive and a.tqs == 3 and a.p2().distance_to(g.base(0)) < 40, "volta na base com 3 torniquetes")
	# sem torniquete
	p.tqs = 0
	g.body_hit(a, foe, 20.0, 1.0, 0.0, "assault")
	front(p, a, 1.6)
	await w(3)
	key(KEY_T, true)
	await w(20)
	key(KEY_T, false)
	ok(p.act == 0 and g.downed[a].prog == 0.0, "sem torniquete não aplica")
	# o próprio jogador
	var at = p.p2()
	var yaw = p.yaw
	g.body_hit(p, foe, 23.0, 1.0, 0.0, "assault")
	await w(5)
	key(KEY_W, true)
	key(KEY_T, true)
	await w(152)                             # 0,6 s parado e 2 s se arrastando
	key(KEY_T, false)
	var cr = p.p2().distance_to(at)
	ok(p.down and cr > 0.6 and cr < 0.9 and p.active and get_viewport().get_camera_3d() == p.cam and p.act == 0, "abatido: arrasta-se %.2f m em 2 s, não se socorre, vê pelos próprios olhos" % cr)
	g.downed[p].prog = 0.01                  # alguém começou a aplicar
	at = p.p2()
	al[0].alive = true
	al[0].tqs = 3
	al[0].global_position = p.global_position + Vector3(1, 0, 0)
	al[0].act = 1
	al[0].act_on = p
	await w(40)
	ok(p.p2().distance_to(at) < 0.02 and g.downed[p].prog > 0.1, "durante o torniquete, não sai do lugar")
	al[0].act = 0
	key(KEY_W, false)
	await w(3)
	var ev = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	p._unhandled_input(ev)
	var n = m.bbs.shots.size()
	await w(5)
	ok(m.bbs.shots.size() == n and not p.gun.visible, "nem atira")
	p.active = true
	p.look(Vector2(100, 0))
	ok(p.yaw != yaw, "mas olha em volta")
	g.downed[p].left = 0.05
	await w(6)
	ok(m.hud.killcam.get("who") == foe and get_viewport().get_camera_3d() == m.chase, "sem socorro: killcam de quem acertou, até a volta")
	g.respawn[p] = 0.02
	await w(5)
	ok(p.alive and p.tqs == 3 and get_viewport().get_camera_3d() == p.cam, "volta com a própria visão")
	# cada queda dá menos tempo; a volta à base zera a conta
	var waits = []
	for i in 5:
		g.apply_hit(p, foe, 20.0, 1.0, "assault")
		waits.append(g.downed[p].left)
		g.apply_save(p, al[1])
	p.revive(p.p2())
	g.apply_hit(p, foe, 20.0, 1.0, "assault")
	waits.append(g.downed[p].left)
	g.apply_save(p, al[1])
	p.revive(p.p2())
	ok(waits == [30.0, 20.0, 10.0, 5.0, 5.0, 30.0], "tempo por queda e depois da volta: %s" % [waits])
	# granada também abate
	g.burst(-1, p, p.global_position + Vector3(0.4, 0.1, 0), 5)
	await w(12)
	ok(p.down, "granada também só abate")
	# toque
	g.apply_save(p, al[1])
	await w(3)
	m.pad = TouchPad.new()
	m.ui.add_child(m.pad)
	m.pad.player = p
	m.pad.game = g
	p.touch = true
	front(p, a, 1.6)
	p.active = true
	await w(3)
	var b = m.pad._buttons()
	ok(b.has("socorre") and b.has("puxa"), "toque: os dois botões aparecem junto do abatido")
	var hits = false
	for i in b:
		for j in b:
			if str(i) < str(j) and b[i][0].distance_to(b[j][0]) < b[i][1] + b[j][1]:
				hits = true
				print("  sobrepostos ", i, " ", j)
	ok(not hits, "toque: botões não se sobrepõem em %s" % m.pad.size)
	m.pad._press(1, b.socorre[0])
	await w(312)
	ok(a.alive and p.tqs == 2, "toque: segurar TORNIQ. socorre")
	m.pad._lift(1)
	front(p, a, 8.0)
	await w(3)
	ok(not m.pad._buttons().has("puxa"), "toque: longe, os botões somem")
	m.pad.queue_free()
	m.pad = null
	# eliminação
	await begin("eliminacao")
	g = m.game
	var o = [null]
	g.ended.connect(func(x, _y): o[0] = x)
	for u in g.squads[1].units:
		g.body_hit(u, m.player, 20.0, 1.0, 0.0, "assault")
		await w(3)
	ok(o[0] == 0, "Eliminação: time todo no chão perde na hora")

func bots():
	var done = 0
	var hauled = 0
	for s in 6:
		await begin()
		var g = m.game
		var p = m.player
		var b = g.squads[0].units.filter(func(u): return u is Bot)
		p.place(g.base(0) + Vector2(0, 0))
		for u in g.squads[1].units:
			u.global_position = Vector3(0, -50, 0)
			u.alive = false
		b[0].global_position = b[0]._w3(g.nav.free_near(g.base(0) * 0.6 + Vector2(s * 5, 0)), 0)
		b[1].global_position = b[1]._w3(g.nav.free_near(b[0].p2() + Vector2(14, 0)), 0)
		b[1].set_physics_process(true)
		b[0].set_physics_process(true)
		var foe = g.squads[1].units[0]
		if s % 2 == 1:                       # adversário conhecido de frente: deve puxar para um abrigo, se houver
			g.squads[0].contacts[foe] = {"pos": b[0].p2() * 0.5, "t": g.clock, "err": 0.0, "y": 0.0}
			foe.alive = true
			foe.global_position = b[0]._w3(b[0].p2() * 0.5, 0)
			foe.collision_layer = 0
		g.apply_hit(b[0], foe, 20.0, 1.0, "assault")
		var from = b[0].p2()
		for i in 60 * 29:
			await w(1)
			if b[0].alive:
				break
		if b[0].alive:
			done += 1
		if b[0].p2().distance_to(from) > 1.0:
			hauled += 1
	ok(done >= 5, "bot socorreu bot em %d de 6 casos; puxou antes em %d" % [done, hauled])
	await risk()
	await den()
	await pull()
	await begin()
	var g = m.game
	var p = m.player
	p.place(g.base(0) * 0.7)
	var b = g.squads[0].units.filter(func(u): return u is Bot)[0]
	b.global_position = b._w3(g.nav.free_near(p.p2() + Vector2(12, 3)), 0)
	b.set_physics_process(true)
	for u in g.squads[1].units:              # fora do jogo: vivos debaixo da terra, contariam como quem vê o abatido
		u.global_position = Vector3(0, -50, 0)
		u.alive = false
	await w(5)
	g.apply_hit(p, g.squads[1].units[0], 20.0, 1.0, "assault")
	for i in 60 * 29:
		await w(1)
		if p.alive:
			break
	ok(p.alive and b.tqs == 2, "bot socorre o jogador")
	# andar de cima
	var q = g.world.posts.filter(func(x): return not x.way.is_empty() and x.y > g.world.height(x.c.x, x.c.y) + 2.0)
	if not q.is_empty():
		var c = g.squads[0].units.filter(func(u): return u is Bot)[1]
		var best = q[0]
		c.global_position = Vector3(best.c.x, best.y, best.c.y)
		b.global_position = b._w3(g.nav.free_near(Vector2(best.way[0].x, best.way[0].z) + Vector2(8, 0)), 0)
		g.apply_hit(c, g.squads[1].units[0], 20.0, 1.0, "assault")
		for i in 60 * 29:
			await w(1)
			if c.alive:
				break
		ok(c.alive and absf(c.global_position.y - best.y) < 0.3, "bot sobe a escada e socorre no andar de cima")

## O adversário vê o abatido e ninguém dá cobertura: o bot espera. Fora de perigo, vai. Sob fogo no caminho, desiste.
func risk():
	var wait = 0; var went = 0; var quit = 0; var cries = 0; var cases = 0
	for s in 5:
		await begin()
		var g = m.game
		var b = g.squads[0].units.filter(func(u): return u is Bot)
		m.player.place(g.base(0))
		for u in g.squads[1].units:
			u.global_position = Vector3(0, -50, 0)
			u.alive = false
		var foe = g.squads[1].units[0]
		var at = Vector2.INF; var from = Vector2.INF
		for t in 400:                        # um lugar com 25 m de visão limpa
			var c = g.nav.free_near(Vector2(randf_range(-40, 40), randf_range(-40, 40)))
			var e = g.nav.free_near(c + Vector2.from_angle(randf() * TAU) * 25.0)
			if b[1].aid_seen(b[0]._w3(c, 0.8), [b[0]._w3(e, 1.4)]) == 1 and g.nav.path(c, c + Vector2(0, 12)).size() > 1:
				at = c; from = e; break
		if at == Vector2.INF: continue
		cases += 1
		b[0].global_position = b[0]._w3(at, 0)
		b[1].global_position = b[1]._w3(g.nav.free_near(at + (at - from).normalized() * 14.0), 0)
		foe.alive = true; foe.collision_layer = 0
		foe.global_position = foe._w3(from, 0)
		await w(2)
		g.apply_hit(b[0], foe, 25.0, 1.0, "assault")
		b[1].set_physics_process(true)
		var tried = false
		for i in 60 * 6:
			await w(1)
			tried = tried or b[1].rescue != null
		wait += int(not tried)
		foe.alive = false
		foe.global_position.y = -50
		for i in 60 * 5:
			await w(1)
			if b[1].rescue == b[0]: break
		went += int(b[1].rescue == b[0])
		b[1].supp = 1.0
		await w(20)
		quit += int(b[1].rescue == null)
		b[1].set_physics_process(false)
		await w(60 * 17)
		cries = maxi(cries, g._cries.get(b[0], 0))
	ok(cases >= 4 and wait == cases, "abatido na mira do adversário, sem cobertura: esperou em %d de %d" % [wait, cases])
	ok(went == cases, "adversário fora: foi socorrer em %d de %d" % [went, cases])
	ok(quit == cases, "sob fogo no caminho: desistiu em %d de %d" % [quit, cases])
	ok(cries >= 1 and cries <= 3, "no máximo %d gritos em 30 s" % cries)

## Caiu à vista do adversário, com cobertura por perto: arrasta-se para trás dela e fica onde cabe quem vem socorrer.
func den():
	var cases = 0; var hid = 0; var room_ = 0; var still = 0; var far = 0.0
	for s in 6:
		await begin()
		var g = m.game
		var b = g.squads[0].units.filter(func(u): return u is Bot)
		m.player.place(g.base(0))
		for u in g.squads[1].units:
			u.global_position = Vector3(0, -50, 0)
			u.alive = false
		var foe = g.squads[1].units[0]
		var at = Vector2.INF; var eye
		for t in 600:
			var c = g.nav.free_near(Vector2(randf_range(-40, 40), randf_range(-40, 40)))
			var e = g.nav.free_near(c + Vector2.from_angle(randf() * TAU) * 25.0)
			eye = foe._w3(e, 1.4)
			b[0].global_position = b[0]._w3(c, 0)
			if b[1].aid_seen(b[0]._w3(c, 0.8), [eye]) == 1 and not b[1].refuge(b[0], [eye], 20.0, 0.4).is_empty():
				at = c; foe.global_position = foe._w3(e, 0); break
		if at == Vector2.INF: continue
		cases += 1
		foe.alive = true; foe.collision_layer = 0
		await w(2)
		g.apply_hit(b[0], foe, 25.0, 1.0, "assault")
		b[0].set_physics_process(true)
		await w(60 * 26)
		hid += int(b[0].down and b[0].tucked(b[0].p2(), [eye]))
		far = maxf(far, b[0].p2().distance_to(at))
		room_ += int(range(24).any(func(i): return b[0].tucked(b[0].p2() + Vector2.from_angle(i * TAU / 24), [eye])))
		var stop = b[0].p2()
		await w(60)
		still += int(b[0].p2().distance_to(stop) < 0.05)
	ok(cases >= 4 and hid >= cases - 1, "bot caído à vista: chegou atrás da cobertura em %d de %d, até %.1f m" % [hid, cases, far])
	ok(room_ >= cases - 1 and still >= cases - 1, "e fica ali, com lugar escondido ao lado para quem socorre: %d e %d" % [still, room_])

## O jogador cai à vista do adversário, com cobertura a poucos passos: o bot puxa os dois para trás dela antes do torniquete.
func pull():
	var cases = 0; var saved = 0; var both = 0
	for s in 6:
		await begin()
		seed(40 + s)
		var g = m.game
		var p = m.player
		var b = g.squads[0].units.filter(func(u): return u is Bot)[0]
		for u in g.squads[1].units:
			u.global_position = Vector3(0, -50, 0)
			u.alive = false
		var foe = g.squads[1].units[0]
		var at = Vector2.INF; var eye; var way
		for t in 1500:
			var c = g.nav.free_near(Vector2(randf_range(-40, 40), randf_range(-40, 40)))
			var e = g.nav.free_near(c + Vector2.from_angle(randf() * TAU) * 30.0)
			eye = foe._w3(e, 1.4)
			p.place(c)
			if b.aid_seen(b._w3(c, 0.8), [eye]) != 1: continue
			way = b.refuge(p, [eye], 3.0, 1.1)
			if not way.is_empty() and p.p2().distance_to(way[-1]) < 3.3 and p.p2().distance_to(way[-1]) > 1.5:
				at = c; foe.global_position = foe._w3(e, 0); break
		if at == Vector2.INF: continue
		cases += 1
		foe.alive = true; foe.collision_layer = 0
		foe.yaw = atan2(eye.x - at.x, eye.z - at.y) + PI      # olha para o outro lado
		b.global_position = b._w3(g.nav.free_near(at + (at - Vector2(eye.x, eye.z)).normalized() * 5.0), 0)
		await w(2)
		g.apply_hit(p, foe, 25.0, 1.0, "assault")
		b.rescue = p
		b.set_physics_process(true)
		for i in 60 * 28:
			await w(1)
			if g.downed.has(p) and g.downed[p].prog > 0.9:
				both += int(b.tucked(p.p2(), [eye]) and b.tucked(b.p2(), [eye]))
				break
		await w(60)
		saved += int(p.alive)
	ok(cases >= 4 and saved >= cases - 1, "à vista, com cobertura ao lado: socorrido em %d de %d" % [saved, cases])
	ok(both >= cases - 2, "os dois atrás da cobertura durante o torniquete em %d de %d" % [both, cases])

func make():
	var v = SubViewport.new()
	v.own_world_3d = true
	v.size = Vector2i(320, 200)
	add_child(v)
	var x = load("res://main.tscn").instantiate()
	v.add_child(x)
	x.menu.visible = false
	return x

func room():
	m = null
	var a = make()
	var b = make()
	await w(5)
	var pa = Pipe.new()
	var pb = Pipe.new()
	pa.other = b.net
	pa.mine = "host"
	pb.other = a.net
	pb.mine = "amigo"
	a.net._js = pa
	b.net._js = pb
	var cc = a.setup.cfg.duplicate(); cc.skill = "Veterano"
	cc.merge({"allies": 2, "foes": 2, "cls": "assault", "map": "pequeno", "mode": "dominio"}, true)
	a.net.create("A", cc)
	b.net.cfg = cc.duplicate()
	b.net.enter(a.net.code, "B")
	b.net._event(["open", "host", ""])
	await w(5)
	a.net.choose("assault", 0)
	b.net.choose("assault", 0)
	await w(5)
	a._begin_net(a.net.launch(cc, a.air))
	pair = [a, b]
	await w(60)
	var ga = a.game
	var gb = b.game
	for u in ga.units:
		if u is Bot and not u.puppet:
			u.set_physics_process(false)
	ga.squads[0]._next = 1e9
	ga.squads[1]._next = 1e9
	var h = ga.player
	var f = gb.player
	var hf = ga.units[f.id]                  # o amigo, visto por quem hospeda
	var fh = gb.units[h.id]
	var foe = ga.squads[1].units[0]
	ok(h.team == f.team, "os dois no mesmo time")
	h.place(ga.base(0))
	h.yaw = ga.facing(0)
	h.pitch = -0.5
	h.active = false
	f.place(h.p2() + Vector2(0, -1.6).rotated(-h.yaw))
	f.active = false
	await w(30)
	# o amigo cai; quem hospeda puxa e socorre
	ga.body_hit(hf, foe, 20.0, 1.0, 0.0, "assault")
	await w(12)
	ok(hf.down and f.down and gb.downed.has(f), "abatido nos dois lados")
	for i in 60:
		await w(1)
	ok(absf(ga.downed[hf].left - gb.downed[f].left) < 0.35, "mesma contagem: %.1f e %.1f s" % [ga.downed[hf].left, gb.downed[f].left])
	f.active = true                          # o abatido se arrasta: a mesma posição nos dois lados
	f.t_move = Vector2(1, 0)
	var f0 = f.p2()
	await w(120)
	f.t_move = Vector2.ZERO
	await w(30)
	ok(f.p2().distance_to(f0) > 0.6 and f.p2().distance_to(f0) < 1.0 and hf.p2().distance_to(f.p2()) < 0.08, "o amigo abatido se arrasta %.2f m, com %.2f m de diferença" % [f.p2().distance_to(f0), hf.p2().distance_to(f.p2())])
	f.t_move = Vector2(-1, 0)
	await w(120)
	f.t_move = Vector2.ZERO
	f.active = false
	await w(20)
	h.active = true
	h.t_care = 2
	h.t_move = Vector2(0, 1)
	f0 = f.p2()
	await w(100)
	h.t_move = Vector2.ZERO
	await w(40)
	ok(f.p2().distance_to(f0) > 1.0 and f.global_position.distance_to(hf.global_position) < 0.1, "puxado %.1f m, mesma posição nos dois lados (%.2f m de diferença)" % [f.p2().distance_to(f0), f.global_position.distance_to(hf.global_position)])
	h.t_care = 0
	await w(2)
	h.t_care = 1
	await w(90)
	ok(gb.downed.has(f) and gb.downed[f].prog > 0.2, "o abatido vê o socorro: %.0f%%" % (gb.downed.get(f, {"prog": 0.0}).prog * 100))
	await w(225)
	h.t_care = 0
	ok(f.alive and hf.alive and h.tqs == 2 and fh.tqs == 2, "socorrido nos dois lados; torniquetes de quem hospeda: %d e %d" % [h.tqs, fh.tqs])
	f.active = true
	f.t_move = Vector2(0, -1)
	f0 = f.p2()
	await w(60)
	f.t_move = Vector2.ZERO
	await w(20)
	ok(f.p2().distance_to(f0) > 1.0 and hf.p2().distance_to(f.p2()) < 0.2, "volta a andar, igual nos dois lados")
	# quem hospeda cai; o amigo puxa e socorre
	ga.body_hit(h, foe, 20.0, 1.0, 0.0, "assault")
	await w(10)
	f.yaw = ga.facing(0)
	f.place(fh.p2() - Vector2(0, -1.6).rotated(-f.yaw))
	f.pitch = -0.5
	await w(20)
	ok(f.care_target() == fh, "o amigo mira o abatido")
	f.t_care = 2
	f.t_move = Vector2(0, 1)
	f0 = h.p2()
	await w(100)
	f.t_move = Vector2.ZERO
	await w(30)
	ok(h.p2().distance_to(f0) > 1.0 and h.global_position.distance_to(fh.global_position) < 0.15, "o amigo puxou quem hospeda %.1f m" % h.p2().distance_to(f0))
	f.t_care = 1
	await w(325)
	f.t_care = 0
	await w(5)
	ok(h.alive and fh.alive and f.tqs == 2 and hf.tqs == 2, "e socorreu; torniquetes do amigo: %d e %d" % [f.tqs, hf.tqs])
	# sem socorro
	ga.body_hit(hf, foe, 20.0, 1.0, 0.0, "assault")
	await w(20)
	ga.downed[hf].left = 0.1
	await w(20)
	ok(not f.down and not f.alive and not hf.down and gb.respawn.has(f) and b.hud.killcam.get("who") == gb.units[foe.id], "sem socorro: eliminado nos dois lados, com killcam")
	ga.respawn[hf] = 0.05
	await w(20)
	ok(f.alive and hf.alive and f.tqs == 3, "volta nos dois lados com 3 torniquetes")
	ok(ga._cries.size() == gb._cries.size() and ga._cries.values().max() - gb._cries.values().max() <= 1, "gritos nos dois lados: %s e %s" % [ga._cries.values(), gb._cries.values()])
	pair = []
	a.queue_free()
	b.queue_free()
	await w(2)

func shot(n):
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/zq_%s.png" % n)
	RenderingServer.render_loop_enabled = false

func images():
	RenderingServer.render_loop_enabled = false
	await begin()
	var g = m.game
	var p = m.player
	var al = g.squads[0].units.filter(func(u): return u != p)
	var foe = g.squads[1].units[0]
	g.squads[0]._next = 1e9
	p.place(g.base(0) * 0.8)
	await w(10)
	front(p, al[0], 3.2)
	front(p, al[1], 26.0)
	al[1].global_position += Vector3(3, 0, 0)
	p.pitch = -0.1
	for u in [al[0], al[1]]:
		g.body_hit(u, foe, 20.0, 1.0, 0.0, "assault")
		u.yaw = p.yaw + 2.6
	p.active = true
	for i in 200:
		for u in al:
			u._animate(1.0 / 60)
		await w(1)
	await shot("abatido")
	front(p, al[0], 1.7)
	p.pitch = -0.3
	await w(20)
	p.active = true
	await shot("perto")
	p.t_care = 1
	p.active = true
	await w(110)
	await shot("aplicando")
	p.t_care = 0
	await w(10)
	g.body_hit(p, foe, 23.0, 1.0, 0.0, "assault")
	p.pitch = -0.05
	await w(300)
	await shot("eu")
