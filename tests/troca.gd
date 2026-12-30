extends Node
## Trocar de classe ao morrer: sozinho (teclas e toque) e em sala (duas máquinas no mesmo processo).
## godot --headless --path . --fixed-fps 60 tests/troca.tscn
## Imagens em /tmp/troca_*.png: TROCA_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/troca.tscn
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
	e.position = m.troca.get_global_transform_with_canvas() * m.troca.card(i).get_center()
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
	if OS.get_environment("TROCA_IMG") == "":
		await room()
	print("FIM")
	get_tree().quit()

func shot(n):
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/troca_%s.png" % n)

func kill(g, u, by):
	g.body_hit(u, by, 20.0, 1.0, 0.0, "assault")
	await w(3)
	g.downed[u].left = 0.01
	await w(4)

func solo():
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await w(5)
	m.menu.visible = false
	var cc = m.setup.cfg.duplicate()
	cc.skill = "Veterano"
	cc.merge({"allies": 3, "foes": 3, "cls": "assault", "map": "medio", "seed": 7, "mode": "dominio"}, true)
	m.start("mata", cc)
	await w(5)
	var g = m.game
	var p = m.player
	freeze(g)
	var foe = g.squads[1].units[0]
	var sup = g.squads[0].units.filter(func(u): return u is Bot and u.cls == "support")[0]
	var v0 = p.SPEED["em pé"] * Roster.CLASSES[p.cls].speed
	key(KEY_2)
	await w(3)
	ok(p.cls == "assault" and g.picks.is_empty() and not m.troca.visible, "vivo não troca")
	g.body_hit(p, foe, 20.0, 1.0, 0.0, "assault")
	await w(3)
	key(KEY_4)
	await w(3)
	ok(p.down and g.picks.is_empty() and not m.troca.visible, "abatido à espera de socorro não troca")
	if OS.get_environment("TROCA_IMG") != "":
		await shot("abatido")
	g.apply_save(p, g.squads[0].units[1])
	await w(3)
	ok(p.alive and p.cls == "assault", "socorrido mantém a classe")
	await kill(g, p, foe)
	ok(not p.alive and m.troca.visible and g.next_class(p) == "assault", "eliminado: opções na tela")
	key(KEY_4)
	await w(3)
	ok(g.next_class(p) == "sniper" and p.cls == "assault", "tecla 4: Sniper para a volta, por enquanto ainda Assault")
	key(KEY_2)
	await w(3)
	ok(g.next_class(p) == "dmr", "dá para mudar de ideia: DMR")
	if OS.get_environment("TROCA_IMG") != "":
		g.respawn[p] = 4.0
		await w(110)
		await shot("computador")
		m.troca.touch = true
		m.hud.touch = true
		get_window().content_scale_factor = 1.36
		await w(5)
		await shot("celular")
		get_window().content_scale_factor = 1.0
	g.respawn[p] = 0.02
	await w(5)
	ok(p.alive and p.cls == "dmr" and p.wep == "dmr" and p.slots.size() == 2 and p.nades == 0 and p.ammo == p.load_.mag and p.load_.mag == 100, "volta de DMR: SR-25, pistola, sem granada, carregador cheio")
	ok(not m.troca.visible and g.picks.is_empty() and Roster.CLASSES[p.cls].speed * p.SPEED["em pé"] < v0, "opções somem; velocidade da classe nova")
	if OS.get_environment("TROCA_IMG") != "":
		return
	await kill(g, p, foe)
	g.respawn[p] = 0.02
	await w(5)
	ok(p.alive and p.cls == "dmr", "sem escolher, volta com a mesma")
	await kill(g, p, foe)
	tap(m, 2)
	await w(3)
	ok(g.next_class(p) == "support", "toque no cartão: Support, mesmo com um bot nela")
	g.respawn[p] = 0.02
	await w(5)
	ok(p.cls == "support" and sup.cls == "support" and g.next_class(sup) == "dmr", "o bot Support passa a DMR na próxima volta")
	await kill(g, sup, foe)
	g.respawn[sup] = 0.02
	await w(5)
	ok(sup.alive and sup.cls == "dmr" and sup.gun == g.guns.dmr and sup._body.pistol != null and sup.ammo == sup.gun.mag, "bot voltou de DMR")
	ok(g.squads[0].units.filter(func(u): return u.cls == "support").size() == 1, "um Support no time")
	for u in g.units:
		if u is Bot:
			u.set_physics_process(true)
	for q in g.squads:
		q._next = 0.0
	await w(300)
	g._zones(0.0)
	p.global_position = Vector3(g.base(1).x, g.world.height(g.base(1).x, g.base(1).y), g.base(1).y)
	for i in 240:
		if p.alive:
			p.global_position = Vector3(g.base(1).x, g.world.height(g.base(1).x, g.base(1).y), g.base(1).y)
		await w(1)
	ok(not p.alive and (g.can_pick(p) or p.down), "eliminado no spawn adversário: também escolhe")
	cc.mode = "eliminacao"
	m.start("mata", cc)
	await w(5)
	freeze(m.game)
	await kill(m.game, m.player, m.game.squads[1].units[0])
	ok(not m.player.alive and not m.troca.visible and not m.game.can_pick(m.player), "Eliminação: ninguém volta, sem opções")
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
	freeze(ga)
	var h = ga.player
	var f = gb.player
	var hf = ga.units[f.id]
	var fh = gb.units[h.id]
	var foe = ga.squads[1].units[0]
	await kill(ga, hf, foe)
	await w(10)
	ok(b.troca.visible and not a.troca.visible, "amigo eliminado: opções só na tela dele")
	b._pick_class("sniper")
	await w(6)
	ok(gb.next_class(f) == "sniper" and ga.next_class(hf) == "sniper", "escolha chega a quem hospeda")
	ga.respawn[hf] = 0.02
	await w(20)
	ok(f.alive and hf.alive and f.cls == "sniper" and hf.cls == "sniper" and hf.fit == f.fit and hf._body.pistol != null, "amigo volta de Sniper nos dois lados, mesma roupa (%s)" % f.fit)
	var got = []
	ga.bbs.launched.connect(func(s, _o): got.append(s.weapon))
	f.global_position.y += 0.0
	b.bbs.fire(f.load_, f.global_position + Vector3(0, 1.5, 0), Basis(), f, true, f.global_position.y)
	await w(20)
	ok(got.has("sniper"), "o tiro da arma nova é aceito por quem hospeda: %s" % [got])
	# os dois querem Support ao mesmo tempo
	await kill(ga, hf, foe)
	await kill(ga, h, foe)
	await w(10)
	b._pick_class("support")
	a._pick_class("support")                 # chega antes: é quem hospeda
	await w(10)
	ok(ga.next_class(h) == "support" and ga.next_class(hf) == "sniper" and gb.next_class(f) == "sniper" and gb.next_class(fh) == "support", "dois pedem Support: fica com um, o outro mantém a sua")
	ok(b.hud.center.text == b.CLASS_TAKEN, "e é avisado")
	ok(not gb.class_free(f, "support"), "o cartão aparece ocupado para o outro")
	ga.respawn[h] = 0.02
	ga.respawn[hf] = 0.02
	await w(20)
	ok(h.cls == "support" and fh.cls == "support" and f.cls == "sniper" and hf.cls == "sniper", "voltam iguais nos dois lados")
	var bot = ga.squads[0].units.filter(func(u): return u != h and u != hf and ga.next_class(u) != u.cls)
	if not bot.is_empty():
		var u = bot[0]
		await kill(ga, u, foe)
		ga.respawn[u] = 0.02
		await w(20)
		var o = gb.units[u.id]
		ok(u.cls == o.cls and u.fit == o.fit and u.cls != "support", "bot que cedeu o lugar: %s nos dois lados" % u.cls)
	b.net._json("host", {"t": "cls", "c": "assault", "f": ""})      # vivo, ou nome inválido: ignorado
	b.net._json("host", {"t": "cls", "c": "bazuca", "f": ""})
	await w(10)
	ok(hf.cls == "sniper" and ga.picks.is_empty() and gb.picks.is_empty(), "pedido fora de hora ou inválido é ignorado")
	pair = []
	a.queue_free()
	b.queue_free()
	await w(2)
