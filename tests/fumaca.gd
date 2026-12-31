extends Node
## Pistola nas classes, fumaça do Support e o efeito dela na vista dos bots; por fim, em sala (duas máquinas no mesmo processo).
## godot --headless --path . --fixed-fps 60 tests/fumaca.tscn
## Imagens em /tmp/fumaca_*.png: FUMACA_IMG=mata (ou cidade, fabrica) xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/fumaca.tscn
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

const Y := 60.0
var m
var pair = []

func w(n):
	for i in n:
		await get_tree().physics_frame
		if not pair.is_empty():
			pair[1].net._off = pair[0].game.clock - Time.get_ticks_msec() * 0.001
			pair[1].game.clock = pair[0].game.clock

func ok(c, t):
	print("OK     " if c else "FALHA  ", t)

func begin(cls, extra := {}):
	var cc = m.setup.cfg.duplicate()
	cc.merge({"allies": 3, "foes": 4, "cls": cls, "map": "medio", "seed": 7, "mode": "dominio", "skill": "Veterano", "clima": "sol", "minutes": 999}, true)
	cc.merge(extra, true)
	m.start("mata", cc)
	await w(5)
	m.game._quiet = -1e9
	for u in m.game.units:
		if u is Bot:
			u.set_physics_process(false)
	for q in m.game.squads:
		q._next = 1e9

func shot(n):                       # só desenha na hora da foto; precisa de --fixed-fps
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/fumaca_%s.png" % n)
	RenderingServer.render_loop_enabled = false

func put(u, x, z):
	u.global_position = Vector3(x, Y, z)

## Segundos até o bot perceber o alvo, chamando a mesma percepção do jogo.
func spot(b, u, secs := 40.0):
	b.aware.clear()
	b._veil.clear()
	b.squad.contacts.clear()
	b.target = null
	b.seen = false
	b.yaw = 0.0
	var t = 0.0
	while t < secs:
		b._perceive(0.2)
		t += 0.2
		if b.aware.get(u, 0.0) >= 1.0:
			return t
	return INF

func _ready():
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await w(5)
	m.menu.visible = false
	if OS.get_environment("FUMACA_IMG") != "":
		await images()
		get_tree().quit()
		return
	if OS.get_environment("FUMACA_R") != "":      # só uma partida de bots: 0, 1, 2...
		await bots()
		get_tree().quit()
		return
	if OS.get_environment("FUMACA_CORTINA") != "":
		await screen()
		get_tree().quit()
		return
	if OS.get_environment("FUMACA_SALA") == "":
		await arms()
		await sight()
		await screen()
		await bots()
	await room()
	print("FIM")
	get_tree().quit()

func arms():
	for c in Roster.ORDER:
		await begin(c)
		var p = m.player
		var sup = c == "support"
		p.swap(1)
		ok((p.wep == "pistol") != sup and p.slots.size() == (1 if sup else 2), "%s: %s" % [c, "sem pistola" if sup else "pistola na tecla 2"])
		p.swap(0)
		ok(p.nades == (2 if c in ["assault", "support"] else 0), "%s: %d granadas" % [c, p.nades])
	ok(m.game.units.all(func(u): return u is Player or (u._body.pistol == null) == (u.cls == "support")), "bots: pistola em todos, menos no Support")
	# Assault bot: principal vazia com o adversário perto
	var b = m.game.squads[1].units.filter(func(u): return u.cls == "assault")[0]
	b.ammo = 0
	b.seen = true
	b._seen_at = b.squad.now()
	b._quick_draw(b.p2() + Vector2(0, 8))
	ok(b.pist and b.ammo == 24 and b.gun.name == "Pistola (GBB)", "Assault bot sem BBs a 8 m do adversário saca a pistola")
	b._quick_draw(b.p2() + Vector2(0, 40))
	ok(not b.pist and b.ammo == 0, "longe, volta à principal, que ainda está vazia")
	b._quick_draw(b.p2() + Vector2(0, 40))
	ok(not b.pist, "de longe não saca: recarrega")

func sight():
	await begin("support")
	var g = m.game
	m.world.box(Vector3(90, 0.2, 90), Vector3(0, Y - 0.1, 0), Color.WHITE, "madeira")
	await w(2)
	var p = m.player
	var b = g.squads[1].units.filter(func(u): return u.cls == "assault")[0]
	for u in g.units:
		if u != p and u != b:
			u.alive = false
	p.active = false
	b.level = 0.0
	for d in [12.0, 20.0, 30.0]:
		put(b, 0, d * 0.5)
		put(p, 0, -d * 0.5)
		await w(3)
		var clean = spot(b, p)
		g.burst(-1, p, Vector3(0, Y + 0.04, 0), 5, 3.0, true)
		await w(2)
		var v = g.veil(b.global_position + Vector3.UP * 1.6, p.global_position + Vector3.UP * 1.0)
		var foggy = spot(b, p)
		ok(is_equal_approx(v, 0.2) and foggy > clean * 3.0, "a %d m: vista pela fumaça %.2f; percebe em %.1f s sem ela e em %.1f s com ela" % [d, v, clean, foggy])
		if d == 20.0:
			ok(g.veil(Vector3(7, Y + 1.6, 10), Vector3(7, Y + 1, -10)) == 1.0, "a 7 m do lado, a linha de vista fica livre")
			g.burst(-1, p, Vector3(1, Y + 0.04, 0), 6, 3.0, true)
			ok(is_equal_approx(g.veil(b.global_position + Vector3.UP * 1.6, p.global_position + Vector3.UP), 0.2), "duas fumaças seguidas não passam de 20%")
		for s in g.smokes:
			s.time = 999.0
		await w(3)
		ok(g.smokes.is_empty(), "some no fim")
	# quem já via perde o alvo quando ela abre
	put(b, 0, 12)
	put(p, 0, -12)
	await w(2)
	spot(b, p)
	for i in 20:
		b._perceive(0.2)
	var was = b.seen
	b.squad.contacts.clear()
	g.burst(-1, p, Vector3(0, Y + 0.04, 0), 5, 0.0, true)
	var lost = INF
	for i in 30:
		await w(12)
		b._perceive(0.2)
		if not b.seen and lost == INF:
			lost = (i + 1) * 0.2
	ok(was and lost < 3.0, "quem já via o alvo o perde %.1f s depois de ela abrir" % lost)
	# dura LIFE; BB passa
	var c = g.smokes[0]
	c.time = 5.0
	var n = [0]
	m.bbs.launched.connect(func(_s, _o): n[0] += 1)
	var z = []
	var sh = m.bbs.fire(g.guns.assault, Vector3(0, Y + 1.4, 11), Basis(), b, false, 0.0)
	for i in 30:
		await w(1)
		z.append(sh.bb.pos.z)
	ok(z.min() < -5.0, "a BB atravessa a fumaça")
	c.time = Smoke.LIFE - 0.05
	ok(c.veil(Vector3(0, Y + 1, 9), Vector3(0, Y + 1, -9)) < 1.01, "conta no fim")
	await w(6)
	ok(g.smokes.is_empty(), "acaba aos %d s" % Smoke.LIFE)
	# parede: a fumaça fica do lado em que abriu
	m.world.box(Vector3(20, 8, 0.2), Vector3(0, Y + 4, -1), Color.WHITE, "madeira")
	await w(2)
	g.burst(-1, p, Vector3(0, Y + 0.04, 0), 9, 4.0, true)
	await w(2)
	ok(g.veil(Vector3(-9, Y + 1.5, -2.2), Vector3(9, Y + 1.5, -2.2)) > 0.9 and g.veil(Vector3(-9, Y + 1.5, 1), Vector3(9, Y + 1.5, 1)) < 0.3, "atrás da parede não há fumaça; na frente, sim")
	# arremesso de verdade
	p.revive(p.p2())
	put(p, 20, 20)
	await w(10)
	p.pitch = 0.1
	p.nades = 2
	p._throw_t = 0.0
	var bb = m.bbs.shots.size()
	var k = g.smokes.size()
	p.throw_nade()
	ok(p.nades == 1 and g.nades.values()[0].smoke, "arremesso gasta uma")
	await w(170)
	ok(g.smokes.size() == k + 1 and m.bbs.shots.size() == bb, "abre a fumaça, sem BBs")

## Support bot com um companheiro abatido à vista do adversário: joga a cortina entre os dois.
func screen():
	await begin("assault", {"allies": 4, "ff": false})
	var g = m.game
	var s = g.squads[0].units.filter(func(u): return u is Bot and u.cls == "support")[0]
	var d = g.squads[0].units.filter(func(u): return u is Bot and u != s)[0]
	var f = g.squads[1].units[0]
	# trecho limpo do mapa: o abatido à vista do adversário a 22 m, e o Support ao lado
	var at = Vector2.INF
	for i in 4000:
		var c = Vector2(randf_range(-40, 40), randf_range(-40, 40))
		var o = c + Vector2(0, -22)
		var h = c + Vector2(8, -4)
		if [c, o, h].any(func(q): return g.nav.is_shut(q)):
			continue
		d.global_position = d._w3(c, 0.0)
		f.global_position = f._w3(o, 0.0)
		s.global_position = s._w3(h, 0.0)
		if s.aid_seen(d.global_position + Vector3.UP * 0.8, [f._w3(o, 1.4)]) > 0:
			var goal = s._screen(c, o)
			if goal == Vector2.INF:
				continue
			var l = s.p2().distance_to(goal)
			var e = Nade.landing(s.get_world_3d().direct_space_state, s.global_position + Vector3.UP * 1.75, s._lob((goal - s.p2()) / l, l), true)
			if goal.distance_to(Vector2(e.x, e.z)) < 3.0:
				at = c
				break
	ok(at != Vector2.INF, "achou um trecho limpo")
	g.apply_hit(d, f, 22.0, 1.0, "assault")
	s.squad.report(f, f.p2(), 0.0)
	s._nade_cd = 0.0
	s._try_smoke(0.2, f.p2())
	ok(g.nades.size() == 1 and s.nades == 1, "Support bot joga a fumaça para o abatido à vista do adversário")
	await w(230)
	var q = Vector2(g.smokes[0].from.x, g.smokes[0].from.z)
	ok(q.distance_to(f.p2()) < q.distance_to(d.p2()) and [s, d].all(func(u): return u.p2().distance_to(q) > 7.9), "cai a %.0f m do inimigo, %.0f m do abatido e %.0f m de quem jogou" % [q.distance_to(f.p2()), q.distance_to(d.p2()), q.distance_to(s.p2())])
	ok(s._screen(f.p2() + Vector2(0, 11), f.p2()) == Vector2.INF and s._smokes_us(d.p2() + Vector2(5, 0)), "com o inimigo a 11 m do companheiro, ou a 5 m dele, não joga")
	var v = g.veil(f.global_position + Vector3.UP * 1.4, d.global_position + Vector3.UP * 0.8)
	ok(g.smokes.size() == 1 and v < 0.5 and s.aid_seen(d.global_position + Vector3.UP * 0.8, [f.global_position + Vector3.UP * 1.4]) == 0, "a cortina esconde o abatido: vista %.2f" % v)

func bots():
	# partidas inteiras: quantas o Support usa, e se a física aguenta
	for r in ([int(OS.get_environment("FUMACA_R"))] if OS.get_environment("FUMACA_R") != "" else [0, 1]):
		var cc = m.setup.cfg.duplicate()
		cc.merge({"allies": 11, "foes": 12, "cls": "assault", "map": "medio", "seed": 11 + r, "mode": "dominio", "skill": "Realista", "minutes": 999, "place": ["mata", "cidade", "fabrica"][r % 3]}, true)
		m.start("mata", cc)
		await w(5)
		var g = m.game
		var n = [0, 0, 0]
		g.hit_called.connect(func(_a, _b, _c, _d, _e): n[2] += 1)
		var where = []
		g.nade_burst.connect(func(x, q, _s):
			n[0 if x.smoke else 1] += 1
			if x.smoke:
				var near = [99.0, 99.0]
				for u in g.units:
					if u.alive or u.down:
						var k = 0 if u.team == x.from.team else 1
						near[k] = minf(near[k], u.p2().distance_to(Vector2(q.x, q.z)))
				where.append("%.0f m do time e %.0f m do inimigo" % near))
		var pistols = {}
		for i in 60 * 150:
			await get_tree().physics_frame
			for u in g.units:
				if u is Bot and u.pist and u.cls == "assault":
					pistols[u] = true
		print("  %s, 150 s, 24 jogadores, %d hits: %d fumaças, %d granadas de BBs, %d Assaults sacaram a pistola" % [cc.place, n[2], n[0], n[1], pistols.size()], "  ", where)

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
	m.queue_free()
	await w(3)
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
	cc.merge({"allies": 1, "foes": 2, "cls": "support", "map": "pequeno", "mode": "dominio", "skill": "Veterano"}, true)
	a.net.create("A", cc)
	var cb = cc.duplicate()
	b.net.cfg = cb
	b.net.enter(a.net.code, "B")
	b.net._event(["open", "host", ""])
	await w(5)
	b.net.pick("support", 1) if b.net.has_method("pick") else null
	a.net.people["amigo"].cls = "support"
	a.net.people["amigo"].team = 1
	a._begin_net(a.net.launch(cc, a.air))
	await w(60)
	pair = [a, b]
	var ga = a.game
	var gb = b.game
	for u in ga.units:
		if u is Bot and not u.puppet:
			u.set_physics_process(false)
	for x in [b, a]:
		var q = [ga.smokes.size(), gb.smokes.size()]
		x.player._throw_t = 0.0
		x.player.throw_nade()
		await w(10)
		ok(ga.nades.values().all(func(n): return n.smoke) and gb.nades.values().all(func(n): return n.smoke) and ga.nades.size() == 1 and gb.nades.size() == 1, "%s: granada de fumaça no ar nos dois lados" % x.net.role)
		await w(200)
		ok(ga.smokes.size() == q[0] + 1 and gb.smokes.size() == q[1] + 1, "abriu nos dois lados")
		var s = ga.smokes[-1]
		var t = gb.smokes[-1]
		var worst = 0.0
		for i in Smoke.N:
			worst = maxf(worst, (s._end[i] - t._end[i]).length())
		ok(worst < 0.05 and absf(s.time - t.time) < 0.2, "mesma nuvem: diferença de %.3f m e %.2f s" % [worst, absf(s.time - t.time)])
	ok(ga.peers.amigo.nades == 1 and gb.player.nades == 1, "mesma contagem")
	pair = []

func images():
	RenderingServer.render_loop_enabled = false
	m.hud.set_help(false)
	get_window().size = Vector2i(1280, 720)
	for place in [OS.get_environment("FUMACA_IMG")]:
		await begin("support", {"place": place})
		var g = m.game
		var p = m.player
		p.active = true
		m.hud.help.visible = false
		m.world.box(Vector3(60, 0.2, 60), Vector3(0, Y - 0.1, 0), Color("6f7a55"), "madeira")
		var i = 0
		for u in g.units:
			if u is Bot:
				put(u, -6.0 + i * 2.0, -13)
				u.yaw = PI
				u._animate(0.1)
				i += 1
		put(p, 0, 0)
		p.velocity = Vector3.ZERO
		p.yaw = 0.0
		p.pitch = 0.0
		await w(20)
		await shot(place + "_antes")
		g.burst(-1, p, Vector3(1, Y + 0.04, -8), 5, 0.0, true)
		for t in [30, 60, 240]:
			await w(t)
			await shot("%s_%d" % [place, t])
		m.hud.visible = false
		p.gun.visible = false
		await shot(place + "_limpa")
		m.hud.visible = true
		p.gun.visible = true
		put(p, 1, -7)
		await w(20)
		await shot(place + "_dentro")
