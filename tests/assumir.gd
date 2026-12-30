extends Node
## Assumir um bot na Eliminação: sozinho (teclas e toque) e em sala (duas máquinas no mesmo processo).
## godot --headless --path . --fixed-fps 60 tests/assumir.tscn
## Imagens em /tmp/assumir_*.png: ASSUMIR_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/assumir.tscn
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

var pair = []

func w(n):
	for i in n:
		await get_tree().physics_frame
		if not pair.is_empty():
			pair[1].net._off = pair[0].game.clock - Time.get_ticks_msec() * 0.001
			pair[1].game.clock = pair[0].game.clock

func ok(c, t):
	print("OK     " if c else "FALHA  ", t)

func key(k):
	for on in [true, false]:
		var e = InputEventKey.new()
		e.physical_keycode = k
		e.pressed = on
		Input.parse_input_event(e)

func tap(m, i):
	var e = InputEventScreenTouch.new()
	e.position = m.assumir.get_global_transform_with_canvas() * m.assumir.card(i).get_center()
	e.pressed = true
	m.get_viewport().push_input(e, true)

func freeze(g):
	for u in g.units:
		if u is Bot and not u.puppet:
			u.set_physics_process(false)
	for q in g.squads:
		q._next = 1e9

func _ready():
	await solo()
	if OS.get_environment("ASSUMIR_IMG") == "":
		await room()
	print("FIM")
	get_tree().quit()

func shot(n):
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/assumir_%s.png" % n)
	RenderingServer.render_loop_enabled = false      # sem placa de vídeo, só desenha o que vai ser salvo; depende de --fixed-fps

func kill(g, u, by):
	g.body_hit(u, by, 20.0, 1.0, 0.0, "assault")
	await w(3)
	g.downed[u].left = 0.01
	await w(4)

func up(g, t):
	return g.squads[t].alive().size()

func solo():
	var img = OS.get_environment("ASSUMIR_IMG") != ""
	RenderingServer.render_loop_enabled = not img
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await w(5)
	m.menu.visible = false
	var cc = m.setup.cfg.duplicate()
	cc.skill = "Veterano"
	cc.merge({"allies": 5, "foes": 5, "cls": "assault", "map": "medio", "seed": 7, "mode": "dominio"}, true)
	m.start("mata", cc)
	await w(5)
	freeze(m.game)
	await kill(m.game, m.player, m.game.squads[1].units[0])
	await w(100)
	ok(not m.assumir.visible and m.game.takeable(m.player).is_empty() and m.troca.visible, "Domínio: nada muda, só a troca de classe")
	cc.mode = "eliminacao"
	m.start("mata", cc)
	await w(5)
	var g = m.game
	var p = m.player
	freeze(g)
	var foe = g.squads[1].units[0]
	var bots = g.squads[0].units.filter(func(u): return u is Bot)
	ok(not m.assumir.visible and g.takeable(p).is_empty() and not g.take_bot(p, bots[0]), "vivo não assume")
	g.body_hit(p, foe, 20.0, 1.0, 0.0, "assault")
	await w(100)
	ok(p.down and not m.assumir.visible and not g.take_bot(p, bots[0]), "abatido à espera de socorro não assume")
	g.downed[p].left = 0.01
	await w(4)
	key(KEY_SPACE)
	await w(3)
	ok(not p.alive and not m.assumir.visible, "a escolha não aparece antes de 1,3 s")
	await w(90)
	ok(m.assumir.visible and m.assumir.bot.cell == g.squads[0].cell_of(p) and not m.hud.killcam.is_empty(), "eliminado: escolha na tela, um do próprio esquadrão, ainda vendo quem acertou")
	if img:
		await shot("killcam")
	key(KEY_D)
	await w(3)
	ok(m._look and m.hud.killcam.is_empty(), "D leva a câmera ao bot")
	var b0 = m.assumir.bot
	key(KEY_D)
	await w(3)
	var b1 = m.assumir.bot
	key(KEY_A)
	await w(3)
	ok(b1 != b0 and m.assumir.bot == b0, "D e A percorrem os bots")
	await kill(g, b0, foe)
	ok(m.assumir.bot != b0 and m.assumir.bot.alive and not b0 in g.takeable(p), "o escolhido caiu: passa a outro de pé")
	while m.assumir.bot.cls != "sniper" and m.assumir.bot.cls != "dmr":
		key(KEY_RIGHT)
		await w(3)
	if img:
		await w(90)
		await shot("bot")
		m.assumir.touch = true
		m.hud.touch = true
		get_window().content_scale_factor = 1.36
		await w(5)
		await shot("celular")
		get_window().content_scale_factor = 1.0
		m.assumir.touch = false
		m.hud.touch = false
	# estado do bot: pistola na mão, munição gasta, deitado, visto e mirado pelo adversário
	var b = m.assumir.bot
	var cell = b.cell
	b.ammo = 17
	b.hold_pistol(true)
	b.ammo = 9
	b.spare = 2
	b.tqs = 1
	b.falls = 1
	b.yaw = 1.0
	b.stance = "agachado"
	g.squads[1].tag(b)
	foe.aware[b] = 1.2
	foe.target = b
	var n = up(g, 0)
	var at = b.global_position
	key(KEY_SPACE)
	await w(3)
	ok(p.alive and p.active and not b.alive and not b.visible and up(g, 0) == n and not m.assumir.visible, "Espaço assume: pessoa em jogo, bot fora, time com os mesmos %d de pé" % n)
	ok(p.global_position.distance_to(at) < 0.8 and absf(p.yaw - 1.0) < 0.01 and p.stance == "agachado" and not p.airborne(), "no lugar do bot, mesma direção e postura, sem pular (%.2f m)" % p.global_position.distance_to(at))
	ok(p.cls == b.cls and p.fit == Wear.valid(b.cls, b.fit) and p.wep == "pistol" and p.ammo == 9 and p.slots[0].ammo == 17 and p.slots[0].spare == 2 and p.tqs == 1 and p.falls == 1, "classe, roupa, arma na mão, munição, torniquetes e quedas do bot")
	key(KEY_1)
	await w(40)
	ok(p.wep == p.cls and p.ammo == 17, "tecla 1: arma principal com o que restava")
	ok(g.squads[0].cell_of(p) == cell and b.cell != null and b in b.cell.men and g.squads[0].cells.map(func(q): return q.men.size()).reduce(func(a, c): return a + c) == 6, "entra no esquadrão do bot")
	ok(foe.target == p and foe.aware.has(p) and g.squads[1].tags.has(p) and not g.squads[1].tags.has(b), "quem mirava e marcava o bot continua com a pessoa")
	ok(p.cam.current and g.replaced[b] == p.nick, "câmera nos olhos; placar diz quem assumiu")
	if img:
		await shot("assumido")
		return
	# de novo, por toque, com a partida correndo
	await kill(g, p, foe)
	ok(p.falls == 2 and not p.alive, "atingido de novo, conta como a 2a queda")
	await w(90)
	tap(m, 2)
	await w(3)
	tap(m, 2)
	await w(3)
	var c = m.assumir.bot
	tap(m, 1)
	await w(3)
	ok(p.alive and not c.alive and p.cls == c.cls, "toque: assume outro (%s)" % c.nick)
	for u in g.units:
		if u is Bot:
			u.set_physics_process(true)
	for q in g.squads:
		q._next = 0.0
	await w(240)
	var qp = g.squads[0].cell_of(p)
	ok(not p.alive or qp.lead == p, "a pessoa conduz o esquadrão")
	freeze(g)
	for u in g.squads[0].alive():
		if u != p:
			await kill(g, u, foe)
	if p.alive:
		await kill(g, p, foe)
	else:
		g.downed[p].left = 0.01
	await w(5)
	ok(g.over and up(g, 0) == 0 and g.takeable(p).is_empty(), "sem bot de pé, a rodada acaba")
	await w(100)
	ok(not m.assumir.visible, "e não há o que assumir")
	# todos os bots, de cada cenário, no meio da partida: a pessoa nunca fica presa numa parede
	var stuck = 0
	var tot = 0
	for map in ["mata", "cidade", "fabrica"]:
		cc.place = map
		cc.merge({"allies": 11, "foes": 6}, true)
		m.start("mata", cc)
		g = m.game
		p = m.player
		await w(5)
		await kill(g, p, g.squads[1].units[0])
		for k in 9:
			await w(60)
			if g.over or p.down:
				break
			if p.alive:
				p.hit(null)
			var l = g.takeable(p)
			if l.is_empty():
				break
			g.take_bot(p, l.pick_random())
			tot += 1
			if not Vault.room(p.get_world_3d().direct_space_state, p.global_position, p.shape.height):
				stuck += 1
			await w(20)
	ok(tot >= 12 and stuck == 0, "%d trocas no meio da partida, nos três cenários: %d sem espaço" % [tot, stuck])
	m.queue_free()
	await w(2)

func make():
	var v = SubViewport.new()
	v.own_world_3d = true
	v.size = Vector2i(1440, 810)
	add_child(v)
	var x = load("res://main.tscn").instantiate()
	v.add_child(x)
	x.menu.visible = false
	return x

func room():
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
	var cc = a.setup.cfg.duplicate()
	cc.skill = "Veterano"
	cc.merge({"allies": 4, "foes": 3, "cls": "assault", "map": "pequeno", "mode": "eliminacao"}, true)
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
	freeze(ga)
	var h = ga.player
	var f = gb.player
	var hf = ga.units[f.id]
	var fh = gb.units[h.id]
	var foe = ga.squads[1].units[0]
	ok(not ga.takeable(hf).has(h) and not gb.takeable(f).has(fh), "pessoa não pode ser assumida")
	await kill(ga, hf, foe)
	await w(100)
	ok(b.assumir.visible and not a.assumir.visible, "amigo eliminado: escolha só na tela dele")
	ok(not gb.takeable(f).is_empty() and not gb.takeable(f).has(fh) and gb.takeable(f).map(func(u): return u.id) == ga.takeable(hf).map(func(u): return u.id), "mesma lista nos dois lados, só bots")
	var x = b.assumir.bot
	var hx = ga.units[x.id]
	hx.ammo = 33
	b._take_bot()
	await w(30)
	ok(f.alive and hf.alive and not x.alive and not hx.alive and not hx.visible and not x.visible, "amigo assume: igual nos dois lados")
	ok(f.cls == hx.cls and hf.cls == hx.cls and f.fit == hf.fit and f.ammo == 33 and f.p2().distance_to(hf.p2()) < 0.3 and hf.visible, "classe, roupa, munição e lugar (%.2f m)" % f.p2().distance_to(hf.p2()))
	ok(ga.squads[0].cells.map(func(q): return q.men.map(func(u): return u.id)) == gb.squads[0].cells.map(func(q): return q.men.map(func(u): return u.id)), "esquadrões iguais")
	var got = []
	ga.bbs.launched.connect(func(s, _o): got.append(s.from))
	b.bbs.fire(f.load_, f.global_position + Vector3(0, 1.5, 0), Basis(), f, true, f.global_position.y)
	await w(20)
	ok(got.has(hf), "o tiro dele vale para quem hospeda")
	await kill(ga, hf, foe)
	await w(10)
	ok(not f.alive and not f.down, "pode ser eliminado de novo")
	# os dois querem o mesmo bot
	await kill(ga, h, foe)
	await w(100)
	var y = a.assumir.bot
	b.assumir.bot = gb.units[y.id]
	b._take_bot()
	a._take_bot()
	await w(10)
	ok(h.alive and fh.alive and not f.alive and not hf.alive and b.assumir.visible and b.assumir.bot.id != y.id, "dois pedem o mesmo: fica com um, o outro escolhe de novo")
	b.net._json("host", {"t": "take", "b": foe.id})
	b.net._json("host", {"t": "take", "b": 999})
	b.net._json("host", {"t": "take", "b": h.id})
	await w(10)
	ok(not hf.alive and foe.alive and h.alive, "pedido inválido é ignorado")
	pair = []
	a.queue_free()
	b.queue_free()
	await w(2)
