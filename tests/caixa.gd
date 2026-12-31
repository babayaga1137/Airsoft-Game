extends Node
## Mapa (M) e caixa de suprimentos: sozinho e em sala (duas máquinas no mesmo processo).
## godot --headless --path . --fixed-fps 60 tests/caixa.tscn
## Imagens em /tmp/caixa_*.png: CAIXA_IMG=mata (ou cidade, fabrica) xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/caixa.tscn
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
var bad := 0

func w(n):
	for i in n:
		await get_tree().physics_frame
		if not pair.is_empty():
			pair[1].net._off = pair[0].game.clock - Time.get_ticks_msec() * 0.001
			pair[1].game.clock = pair[0].game.clock

func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)

func key(k):
	for on in [true, false]:
		var e = InputEventKey.new()
		e.physical_keycode = k
		e.pressed = on
		Input.parse_input_event(e)

func click(m, p):
	for on in [true, false]:
		var e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = p
		e.global_position = p
		e.pressed = on
		m.get_viewport().push_input(e, true)

func freeze(g):
	for u in g.units:
		if u is Bot and not u.puppet:
			u.set_physics_process(false)
	for q in g.squads:
		q._next = 1e9
	g._quiet = -1e9

func shot(n):                       # só desenha na hora da foto; precisa de --fixed-fps
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/caixa_%s.png" % n)
	RenderingServer.render_loop_enabled = false

func begin(m, place, mode, extra := {}):
	var cc = m.setup.cfg.duplicate()
	cc.merge({"allies": 5, "foes": 6, "cls": "assault", "place": place, "map": "medio", "seed": 7, "mode": mode, "clima": "sol", "minutes": 15}, true)
	cc.merge(extra, true)
	m.start("mata", cc)
	await w(5)
	freeze(m.game)

func _ready():
	var img = OS.get_environment("CAIXA_IMG")
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await w(5)
	m.menu.visible = false
	if img != "":
		RenderingServer.render_loop_enabled = false
		await images(m, img)
	else:
		await solo(m)
		await places(m)
		m.queue_free()
		await w(2)
		await room()
	print("FIM, falhas: ", bad)
	get_tree().quit(1 if bad else 0)

func solo(m):
	await begin(m, "mata", "dominio")
	var g = m.game
	var p = m.player
	var z = m.mapa
	key(KEY_M); await w(3)
	ok(z.visible and not p.active and not get_tree().paused and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE or z.visible and DisplayServer.get_name() == "headless", "M abre o mapa, solta o mouse e a partida segue")
	key(KEY_ESCAPE); await w(3)
	ok(not z.visible and not m.menu.visible and p.active, "Esc só fecha o mapa")
	key(KEY_M); await w(3)
	ok(z.at(g.base(0)).y > z.size.y * 0.5, "seu spawn fica embaixo")
	var want = p.p2() * 0.75
	ok(z.from(z.at(want)).distance_to(want) < 0.01, "tela e terreno batem")
	click(m, z.at(want)); await w(2)
	ok(z.mark != Vector3.INF and Vector2(z.mark.x, z.mark.z).distance_to(want) < 15.0 and g.crates.is_empty() and z._ask.visible, "clique marca o lugar, ainda sem chamar")
	click(m, z._ask.get_global_rect().get_center()); await w(2)
	ok(g.crates.size() == 1 and z.mark == Vector3.INF and not z._ask.visible and g.crate_wait(0) > 359.0, "botão chama; próxima em %.0f s" % g.crate_wait(0))
	ok(g.call_crate(p, want) != "" and g.crates.size() == 1, "segunda chamada é recusada")
	ok(g.crate_wait(1) == 0.0, "o outro time tem a própria conta")
	var c = g.crates[0]
	ok(c.global_position.y - c.spot.y > 50.0 and not c.landed, "aparece no alto")
	key(KEY_M); await w(2)
	var n = 0
	while not c.landed and n < 900: await w(1); n += 1
	ok(absf(n / 60.0 - 10.0) < 0.3, "pousa em %.1f s" % (n / 60.0))
	await w(5)
	ok(c.solid and g.nav.is_shut(c.p2()), "no chão é sólida e os bots a contornam")
	# munição
	p.ammo = 3; p.spare = 2; p.slots[1].ammo = 0; p.slots[1].spare = 0; p.nades = 0; p.tqs = 1
	await w(200)
	ok(p.spare == 2, "de longe não enche")
	var at = c.spot + Vector3(1.4, 0.1, 0)
	var stay = func(k):
		for i in k:
			p.global_position = at; p.velocity = Vector3.ZERO
			await w(1)
	await stay.call(170)
	ok(p.spare == 2 and c.prog.get(p, 0.0) > 2.0, "perto: ainda enchendo antes de 3 s")
	p.shot_at = m.bbs.clock
	await stay.call(100)
	ok(p.spare == 2, "atirar recomeça a conta")
	await stay.call(130)
	ok(p.ammo == 50 and p.spare == 16 and p.slots[1].ammo == 24 and p.slots[1].spare == 3, "enche a M4 e a pistola: %d+%d, %d+%d" % [p.ammo, p.spare, p.slots[1].ammo, p.slots[1].spare])
	ok(p.nades == 0 and p.tqs == 1 and m.hud.center.text == "Munição completa", "granadas e torniquetes não mudam; avisa na tela")
	p.swap(1); p.ammo = 1; p.slots[0].spare = 0
	await stay.call(220)
	ok(p.wep == "pistol" and p.ammo == 24 and p.slots[0].spare == 16, "com a pistola na mão também")
	var b = g.squads[0].units.filter(func(u): return u is Bot and u.cls == "support")[0]
	var e = g.squads[1].units[0]
	for u in [b, e]:
		u.ammo = 1; u.spare = 0
		u.global_position = c.spot + Vector3(-1.4, 0, 0)
	await w(200)
	ok(b.ammo == 200 and b.spare == 17 and e.spare == 0, "bot do time enche; adversário não")
	# recolhida e nova chamada
	var spot = c.p2()
	g.clock += 121.0; await w(3)
	ok(g.crates.is_empty() and not g.nav.is_shut(spot), "some 2 min depois e libera o caminho")
	g.clock = g.called[0] + 359.0
	ok(g.call_crate(p, want) != "", "aos 5:59 ainda não")
	g.clock = g.called[0] + 360.1
	ok(g.call_crate(p, want) == "", "aos 6:00 pode de novo")
	ok(g.crate_spot(0, g.base(1)).has("why") and g.crate_spot(0, Vector2(9999, 0)).has("why") and g.crate_spot(0, Vector2(NAN, 0)).has("why"), "recusa spawn adversário e fora do mapa")
	key(KEY_M); await w(2)
	g.apply_hit(p, e, 20.0, 1.0, "assault"); await w(3)
	ok(not z.visible and p.down, "abatido: o mapa fecha")
	key(KEY_M); await w(2)
	ok(not z.visible, "e não abre")

## Em todos os cenários e modos: quase todo lugar serve e a caixa nunca pousa em telhado, fechada ou no spawn deles.
func places(m):
	for q in [["mata", "eliminacao"], ["cidade", "posse"], ["fabrica", "dominio"]]:
		await begin(m, q[0], q[1])
		var g = m.game
		var h = m.world.half
		var got = 0
		var far = 0.0
		var good = true
		var t = 0
		for i in 15:
			for j in 15:
				var p = Vector2(i - 7, j - 7) / 7.5 * h
				if p.distance_to(g.base(1)) < World.ZONE_R: continue
				t += 1
				var r = g.crate_spot(0, p)
				if r.has("why"): continue
				got += 1
				var s = Vector2(r.p.x, r.p.z)
				far = maxf(far, s.distance_to(p))
				good = good and not g.nav.is_shut(s) and s.distance_to(g.base(1)) >= World.ZONE_R and absf(r.p.y - g.world.height(s.x, s.y)) < 0.3 and g.nav.path(g.base(0), s).size() > 0
		ok(good and got > t * 0.9, "%s, %s: %d de %d lugares servem, a até %.0f m do clique, no chão e com caminho desde a base" % [q[0], q[1], got, t, far])
		m._toggle_map(); await w(3)
		ok(m.mapa.visible, "  mapa abre"); m._toggle_map()

func images(m, place):
	await begin(m, place, "posse" if place == "cidade" else "dominio")
	var g = m.game
	var p = m.player
	await w(20)
	m._toggle_map()
	m.mapa.pick(p.p2() * 0.72 + Vector2(6, 0))
	await w(5)
	await shot(place + "_mapa")
	if place != "mata": return
	var f = -Basis(Vector3.UP, p.yaw).z
	var r = g.crate_spot(0, p.p2() + Vector2(f.x, f.z) * 14.0)
	print(g.call_crate(p, Vector2(r.p.x, r.p.z)))
	await w(8)
	await shot(place + "_chamada")
	m._toggle_map()
	var c = g.crates[0]
	while c.due() - g.clock > 1.3: await w(1)
	var d = c.p2() - p.p2()
	p.yaw = atan2(-d.x, -d.y)
	p.pitch = 0.2
	await shot(place + "_descendo")
	while not c.landed: await w(1)
	await w(120)
	p.global_position = c.spot + Vector3(-d.x, 0, -d.y).normalized() * 1.9 + Vector3.UP * 0.1
	p.pitch = -0.4
	p.spare = 1
	await w(100)
	await shot(place + "_enchendo")
	get_window().content_scale_factor = 1.36
	m.mapa.touch = true
	m._toggle_map(); await w(4)
	await shot(place + "_celular")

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
	pa.other = b.net; pa.mine = "host"
	pb.other = a.net; pb.mine = "amigo"
	a.net._js = pa
	b.net._js = pb
	var cc = a.setup.cfg.duplicate()
	cc.merge({"allies": 2, "foes": 2, "cls": "assault", "map": "pequeno", "mode": "dominio", "place": "mata"}, true)
	a.net.create("A", cc)
	b.net.cfg = cc.duplicate()
	b.net.enter(a.net.code, "B")
	b.net._event(["open", "host", ""])
	await w(5)
	a.net.choose("assault", 0)
	b.net.choose("assault", 1)
	await w(5)
	a._begin_net(a.net.launch(cc, a.air))
	pair = [a, b]
	await w(60)
	var ga = a.game
	var gb = b.game
	freeze(ga)
	var f = gb.player
	b._toggle_map(); await w(2)
	ok(b.mapa.at(gb.base(1)).y > b.mapa.size.y * 0.5, "Amarelo também vê o próprio spawn embaixo")
	b._call_crate(f.p2() * 0.8)
	await w(8)
	ok(ga.crates.size() == 1 and gb.crates.size() == 1 and ga.crates[0].spot.distance_to(gb.crates[0].spot) < 0.002 and ga.crates[0].team == 1, "pedido do amigo: a mesma caixa nas duas máquinas")
	ok(absf(ga.crates[0].global_position.y - gb.crates[0].global_position.y) < 0.5, "na mesma altura")
	ok(ga.feed.get_connections().size() > 0 and not a.hud.feed.any(func(x): return "caixa" in x[0]) and b.hud.feed.any(func(x): return "caixa" in x[0]), "só o time dele é avisado")
	b._call_crate(f.p2() * 0.8)
	await w(8)
	ok(ga.crates.size() == 1 and gb.crates.size() == 1 and "já chamou" in b.mapa._note, "segundo pedido recusado, com o motivo: %s" % b.mapa._note)
	b._toggle_map()
	f.spare = 1; f.ammo = 5
	var c = gb.crates[0]
	var n = 0
	while (not c.landed or f.spare == 1) and n < 1200:
		if c.landed: f.global_position = c.spot + Vector3(1.4, 0.1, 0)
		await w(1); n += 1
	ok(f.ammo == 50 and f.spare == 16, "amigo enche a munição na máquina dele")
	pair = []
	a.queue_free()
	b.queue_free()
	await w(2)
