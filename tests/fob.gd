extends Node
## FOB: montar pelo mapa, 100 m, 4 min, 100 tiros, renascer nela; sozinho, com bots e em sala (duas máquinas no mesmo processo).
## godot --headless --path . --fixed-fps 60 tests/fob.tscn
## Imagens em /tmp/fob_*.png: FOB_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/fob.tscn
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
	get_viewport().get_texture().get_image().save_png("/tmp/fob_%s.png" % n)
	RenderingServer.render_loop_enabled = false

func begin(m, place, mode, extra := {}):
	var cc = m.setup.cfg.duplicate()
	cc.merge({"allies": 5, "foes": 6, "cls": "assault", "place": place, "map": "medio", "seed": 7, "mode": mode, "clima": "sol", "minutes": 15}, true)
	cc.merge(extra, true)
	m.start("mata", cc)
	await w(5)
	freeze(m.game)

func _ready():
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await w(5)
	m.menu.visible = false
	if OS.get_environment("FOB_IMG") != "":
		RenderingServer.render_loop_enabled = false
		await images(m)
	else:
		var part = OS.get_environment("FOB_PARTE")      # solo, lugares, bots, decide ou sala; vazio: tudo
		if part in ["", "solo"]: await solo(m)
		if part in ["", "lugares"]: await places(m)
		if part in ["", "bots"]: await bots(m)
		if part in ["", "decide"]: await decide(m)
		m.queue_free()
		await w(2)
		if part in ["", "sala"]: await room()
	print("FIM, falhas: ", bad)
	get_tree().quit(1 if bad else 0)

func out(g, u, by):
	g.apply_hit(u, by, 20.0, 1.0, "assault"); g.apply_bleed(u); g.respawn[u] = 3.0

func near(u, f): return u.p2().distance_to(f.p2())

func solo(m):
	await begin(m, "mata", "dominio")
	var g = m.game
	var p = m.player
	var z = m.mapa
	var e = g.squads[1].units[0]
	ok(g.fob_anchor(0).pos == g.base(0), "sem zona tomada, conta do próprio spawn")
	out(g, p, e); await w(3)
	ok(m.troca.visible and not m.troca.has_fob(), "sem FOB, só a escolha de classe")
	key(KEY_F); await w(2)
	ok(not g.to_fob(p), "F sem FOB não faz nada")
	g.respawn[p] = 0.02; await w(3)
	ok(p.alive and p.p2().distance_to(g.base(0)) < World.ZONE_R + 15, "volta na base")
	# zona tomada
	g.flags[1].owner = 0; g.flag_changed(1)
	g.flags[0].owner = 0; g.flag_changed(0)
	ok(g.fob_anchor(0).pos == g.flags[0].pos, "conta da última zona tomada")
	g.flags[0].owner = 1; g.flag_changed(0)
	ok(g.fob_anchor(0).pos == g.flags[1].pos and g.fob_anchor(1).pos == g.flags[0].pos, "perdida essa, vale a anterior que ainda é do time")
	var c = g.flags[1].pos
	key(KEY_M); await w(3)
	z.pick(c.move_toward(Vector2.ZERO, -1.0) + (g.base(0) - c).normalized() * 103.0); await w(2)
	ok(z.camp == Vector3.INF and "Longe" in z._far and not z._build.visible, "além de 100 m: %s" % z._far)
	click(m, z.at(c.move_toward(g.base(0), 40.0))); await w(2)
	ok(z.camp != Vector3.INF and z.mark != Vector3.INF and z._build.visible and z._ask.visible and g.fobs[0] == null, "clique mostra o lugar; oferece caixa e FOB")
	click(m, z._build.get_global_rect().get_center()); await w(3)
	var f = g.fobs[0]
	ok(f != null and g.fob_wait(0) > 239.0 and not z._build.visible and f.p2().distance_to(c) <= 100.0, "botão monta a %.0f m; próxima em %.0f s" % [f.p2().distance_to(c), g.fob_wait(0)])
	ok(g.call_fob(p, c) != "" and g.fobs[0] == f and g.fob_wait(1) == 0.0, "segunda é recusada; o outro time tem a própria conta")
	ok(g.nav.is_shut(f.p2()), "os bots a contornam")
	key(KEY_M); await w(2)
	# renascer
	out(g, p, e); await w(3)
	ok(m.troca.has_fob() and not g.to_fob(p), "eliminado: escolhe; de início, base")
	key(KEY_F); await w(2); ok(g.to_fob(p) and "na FOB" in m.hud.top.text, "F escolhe a FOB")
	key(KEY_B); await w(2); ok(not g.to_fob(p), "B volta para a base")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	click(m, m.troca.spot(1).get_center()); await w(2); ok(g.to_fob(p), "toque ou clique também")
	g.respawn[p] = 0.02; await w(3)
	ok(p.alive and near(p, f) < 7.0 and near(p, f) > 2.0, "renasce a %.1f m da FOB" % near(p, f))
	var all = g.squads[0].units.filter(func(u): return u is Bot)
	for u in all: out(g, u, e); g.respawn[u] = 0.02
	await w(3)
	ok(all.all(func(u): return u.alive and near(u, f) < 9.0), "bots renascem na FOB")
	var gap = 99.0
	for a in g.squads[0].units:
		for b in g.squads[0].units:
			if a != b: gap = minf(gap, a.p2().distance_to(b.p2()))
	ok(gap > 0.9, "sem um em cima do outro (%.1f m)" % gap)
	# tiros de verdade
	for u in g.squads[0].units: u.global_position += Vector3(0, 0, 0) if u == p else Vector3(0, 200, 0)
	p.global_position = Vector3(g.base(0).x, p.global_position.y, g.base(0).y)
	var shots = func(by, n, far):
		var at = Vector3.INF
		for i in 24:
			var v = Vector3(cos(i * TAU / 24), 0, sin(i * TAU / 24))
			var o = f.heart() + v * far + Vector3.UP * 0.3
			if get_viewport().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(o, f.heart() + v * 1.3, 1)).is_empty() and m.bbs.view(o, f.heart()) > 0.9:
				at = o; break
		for i in n:
			m.bbs.fire(g.guns["assault"], at, Basis.looking_at(f.heart() - at), by, false, f.spot.y)
			await w(1)
		await w(40)
	await shots.call(all[0], 10, 6.0)
	ok(f.hp == 100, "tiro do próprio time não conta")
	await shots.call(e, 10, 6.0)
	ok(f.hp == 90, "10 tiros do adversário: %d" % f.hp)
	ok(m.hud.feed.any(func(x): return "sob ataque" in x[0]), "o time é avisado do ataque")
	g.fob_shot(f, e, "granada"); ok(f.hp == 90, "granada não conta")
	for i in 89: g.fob_shot(f, e, "assault")
	ok(f.hp == 1 and g.fobs[0] == f, "com 99 ainda de pé")
	var q = f.p2()
	out(g, p, e)
	g.fob_shot(f, e, "assault"); await w(3)
	ok(g.fobs[0] == null and not g.nav.is_shut(q) and not is_instance_valid(f), "no centésimo cai e libera o caminho")
	g.respawn[p] = 0.02; await w(3)
	ok(p.alive and p.p2().distance_to(g.base(0)) < World.ZONE_R + 15, "destruída durante a espera: volta na base")
	ok(g.call_fob(p, c) != "", "destruir não adianta a próxima")
	g.clock = g.fob_at[0] + 240.1
	ok(g.call_fob(p, c.move_toward(g.base(0), 30.0)) == "", "aos 4:00 pode de novo")
	f = g.fobs[0]
	g.clock += 240.1
	ok(g.call_fob(p, c.move_toward(g.base(0), 60.0)) == "" and g.fobs[0] != f and g.fobs[0].p2().distance_to(f.p2()) > 10.0, "a nova substitui a anterior")
	await w(2); ok(not is_instance_valid(f), "a anterior some")
	ok(g.fob_spot(0, Vector2(NAN, 0)).has("why") and g.fob_spot(0, g.base(1)).has("why"), "recusa lugar inválido")

## Em todos os cenários: quase todo lugar no alcance serve, e de lá se vai a pé até o centro.
func places(m):
	for q in [["mata", "sequencia"], ["cidade", "posse"], ["fabrica", "zona"], ["cidade", "dominio"]]:
		await begin(m, q[0], q[1])
		var g = m.game
		var got = 0; var t = 0; var good = true; var born = true
		for i in 40:
			var p = g.base(0) + Vector2.from_angle(i * 2.4) * sqrt(i / 40.0) * 98.0
			if maxf(absf(p.x), absf(p.y)) > m.world.half - 4: continue
			t += 1
			var r = g.fob_spot(0, p)
			if r.has("why"): continue
			got += 1
			var s = Vector2(r.p.x, r.p.z)
			good = good and s.distance_to(g.base(0)) <= 100.0 and g.nav.path(g.base(0), s).size() > 0
			if got % 5 == 0:
				g.clock += 241.0
				if g.call_fob(m.player, p) != "": good = false; continue
				await w(1)
				var b = g.fob_spawn(0)
				born = born and b.distance_to(g.fobs[0].p2()) < 7.0 and not g.nav.is_shut(b) and g.nav.path(b, g.nav.free_near(Vector2.ZERO)).size() > 1
		ok(good and born and got > t * 0.8, "%s, %s: %d de %d lugares servem, com caminho; renasce junto dela" % [q[0], q[1], got, t])
	await begin(m, "mata", "eliminacao")
	ok(m.game.call_fob(m.player, m.game.base(0)) != "", "Eliminação: sem FOB, porque ninguém volta")
	m._toggle_map(); await w(2); m.mapa.pick(m.game.base(0) * 0.8); await w(2)
	ok(not m.mapa._build.visible and m.mapa._ask.visible, "  e o mapa só oferece a caixa"); m._toggle_map()

## Bots: o time sem ninguém monta a sua, e quem vê a do adversário atira nela até cair.
func bots(m):
	await begin(m, "mata", "dominio")
	var g = m.game
	await w(90); ok(g.fobs[1] == null, "bots não gastam a FOB antes de tomar uma zona")
	g.flags[2].owner = 1; g.flag_changed(2)
	await w(90)
	var f = g.fobs[1]
	ok(f != null and f.p2().distance_to(g.flags[2].pos) <= 100.0, "tomada uma zona, o time de bots monta a dele")
	ok(g.fobs[0] == null, "no time com uma pessoa, quem monta é ela")
	for u in g.units: u.global_position = Vector3(g.base(u.team).x, u.global_position.y, g.base(u.team).y)
	var n = 0
	for c in ["assault", "support"]:
		for u in g.squads[0].units:
			if u is Bot and u.cls == c and n < 2:
				for i in 108:
					var q = f.p2() + Vector2.from_angle(i * TAU / 36) * [26.0, 20.0, 32.0][i / 36]
					var at = Vector3(q.x, g.world.height(q.x, q.y), q.y)
					if g.nav.is_shut(q) or g.squads[0].units.any(func(o): return o != u and o.p2().distance_to(q) < 3.0): continue
					if m.bbs.view(at + Vector3.UP * 1.1, f.heart()) < 0.5: continue
					var h = m.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.1, f.heart(), 1))
					if h.is_empty() or h.collider != f.body: continue
					n += 1; u.global_position = at; u.set_physics_process(true); break
	var t0 = g.clock
	while g.fobs[1] != null and g.clock - t0 < 90.0:
		await w(1)
		if OS.has_environment("FOB_VER") and Engine.get_physics_frames() % 300 == 0:
			for u in g.squads[0].units:
				if u is Bot and u.is_physics_processing(): print(u.cls, " ", u.task, " d ", near(u, f), " raze ", u.raze != Vector3.INF, " hp ", f.hp, " bb ", u.ammo, "/", u.spare, " v ", u.speed, " supp ", u.supp, " ", u.stance, " raised ", u.raised, " cool ", u._cool, " yaw ", angle_difference(u.yaw, atan2(u.p2().x - f.p2().x, u.p2().y - f.p2().y)))
	ok(n == 2 and g.fobs[1] == null, "dois bots a destroem em %.0f s" % (g.clock - t0))

## A FOB na escolha dos esquadrões: descobrir, ir destruir a deles, voltar para defender a nossa, e quando não vale a pena.
func decide(m):
	for mode in ["dominio", "sequencia", "zona", "posse"]:
		await begin(m, "mata", mode, {"allies": 11, "foes": 12})
		var g = m.game
		var s = g.squads[1]                 # time só de bots
		g.squads[0].units.all(func(u): u.global_position = Vector3(g.base(0).x, u.global_position.y, g.base(0).y); return true)
		var at = g.fob_spot(0, g.base(0) * 0.75)
		g.call_fob(m.player, Vector2(at.p.x, at.p.z)); await w(2)
		var f = g.fobs[0]
		var cs = s.cells
		var put = func(q, c):
			for u in q.men:
				var k = q.men.find(u)
				var z = g.nav.free_near(c + Vector2.from_angle(k * 1.6) * 3.0)
				u.global_position = Vector3(z.x, g.world.height(z.x, z.y), z.y)
		var raiders = func(): return cs.filter(func(q): return q.camp == 0).size()
		var guards = func(): return cs.filter(func(q): return q.camp == 1).size()
		for q in cs: put.call(q, g.base(1))
		s._plan()
		ok(cs.size() == 3 and not f.known and raiders.call() == 0, "%s: sem saber onde ela fica, ninguém vai" % mode)
		if mode == "dominio":
			for i in 3: f.born.append(g.clock)
			g.clock += 1.0; await w(70)
			ok(f.known and not g.fobs[0].hit_t > 0, "três voltas nela a denunciam")
		else:
			var u = cs[0].men[0]
			for i in 72:
				var q = f.p2() + Vector2.from_angle(i * TAU / 24) * [20.0, 30.0, 12.0][i / 24]
				if g.nav.is_shut(q): continue
				u.global_position = Vector3(q.x, g.world.height(q.x, q.y), q.y)
				u.yaw = atan2(q.x - f.p2().x, q.y - f.p2().y) + PI
				await w(1)
				if g._sees_fob(u, f): bad += 1; print("FALHA   de costas não vê")
				u.yaw += PI
				if g._sees_fob(u, f): break
			await w(70)
			ok(f.known, "%s: quem olha para ela de perto a descobre" % mode)
		s._plan()
		ok(raiders.call() == 0, "  longe dela, seguem no objetivo")
		put.call(cs[0], g.nav.free_near(f.p2() + Vector2(24, 0)))
		for i in 4: f.born.append(g.clock)
		if mode == "dominio":              # com bandeira livre ao lado, ela vem antes
			s._plan(); ok(raiders.call() == 0 and cs[0].flag >= 0, "  com zona neutra para tomar, a zona vem antes")
			for i in 3: g.flags[i].owner = 1; g.flags[i].prog = -1.0
		f.hp = 70
		s._plan()
		ok(cs[0].camp == 0 and raiders.call() <= (2 if mode == "dominio" else 1) and cs[0].spot.distance_to(f.p2()) < 8.0, "  o esquadrão que está perto vai destruí-la; %d de 3 vão" % raiders.call())
		g.clock += s.RAID_TIME + 20.0; s._plan()
		ok(raiders.call() == 0, "  sem conseguir atirar nela, desiste e volta ao objetivo")
		# a própria
		put.call(cs[0], g.base(1))
		g.call_fob(cs[0].men[0], g.base(1) * 0.8); await w(2)
		var own = g.fobs[1]
		s._plan()
		ok(own != null and guards.call() == 0, "  a própria, sem ataque: ninguém fica de guarda")
		for i in 4: own.born.append(g.clock)
		for i in 70: g.fob_shot(own, m.player, "assault")
		s._plan()
		ok(guards.call() >= 1 and guards.call() < 3, "  sob tiros: %d de 3 esquadrões a defendem" % guards.call())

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
	var fr = gb.player
	var hf = ga.peers["amigo"]
	b._toggle_map(); await w(2)
	b._call_fob(gb.base(1) * 0.7)
	await w(8)
	ok(ga.fobs[1] and gb.fobs[1] and ga.fobs[1].spot.distance_to(gb.fobs[1].spot) < 0.002, "sala: a FOB do amigo fica no mesmo lugar nas duas máquinas")
	b._call_fob(gb.base(1) * 0.7); await w(8)
	ok("já montou" in b.mapa._note, "segundo pedido recusado, com o motivo")
	b._toggle_map()
	out(ga, hf, ga.player); ga.hit_called.emit(hf, ga.player, 20.0, 1.0, "assault"); ga.bled.emit(hf); await w(8)
	ok(b.troca.visible and b.troca.has_fob(), "amigo eliminado pode escolher")
	b._pick_home(true); await w(8)
	ok(ga.to_fob(hf), "a escolha chega a quem hospeda")
	for i in 30: ga.fob_shot(ga.fobs[1], ga.player, "assault")
	await w(10)
	ok(gb.fobs[1].hp == 70, "os tiros levados aparecem para o amigo: %d" % gb.fobs[1].hp)
	ga.respawn[hf] = 0.02; await w(12)
	ok(fr.alive and near(fr, gb.fobs[1]) < 7.0 and near(hf, ga.fobs[1]) < 7.0, "renasce na FOB nas duas máquinas")
	for i in 70: ga.fob_shot(ga.fobs[1], ga.player, "assault")
	await w(8)
	ok(ga.fobs[1] == null and gb.fobs[1] == null and not gb.nav.is_shut(gb.base(1) * 0.7), "destruída nas duas")
	ga.fob_at[0] = -999.0
	ok(ga.call_fob(ga.player, ga.base(0) * 0.7) == "", "a de quem hospeda"); await w(8)
	ok(not gb.fobs[0].known, "o amigo, adversário, ainda não sabe onde ela fica")
	for i in 3: ga.fobs[0].born.append(ga.clock)
	await w(80)
	ok(ga.fobs[0].known and gb.fobs[0].known and b.hud.feed.any(func(x): return "localizada" in x[0]), "descoberta: aparece para o amigo, com aviso")
	pair = []
	a.queue_free()
	b.queue_free()
	await w(2)

func images(m):
	await begin(m, "mata", "dominio")
	var g = m.game
	var p = m.player
	g.flags[1].owner = 0; g.flag_changed(1)
	await w(20)
	m._toggle_map()
	m.mapa.pick(g.flags[1].pos.move_toward(g.base(0), 45.0))
	await w(5)
	await shot("mapa")
	m.mapa.fob_at.emit(Vector2(m.mapa.camp.x, m.mapa.camp.z)); await w(5)
	m._toggle_map()
	var f = g.fobs[0]
	f.hp = 63
	for i in 36:
		var q = f.p2() + Vector2.from_angle(i * TAU / 36 + 0.6) * 7.0
		var at = Vector3(q.x, g.world.height(q.x, q.y), q.y)
		if not g.nav.is_shut(q) and m.bbs.view(at + Vector3.UP * 1.6, f.heart()) > 0.95 and absf(at.y - f.spot.y) < 0.5:
			p.place(q); break
	var d = f.p2() - p.p2()
	p.yaw = atan2(-d.x, -d.y); p.pitch = -0.02
	await w(30)
	await shot("campo")
	out(g, p, g.squads[1].units[0]); await w(3)
	g.at_fob[p] = true
	await w(200 if g.respawn[p] > 4 else 60)
	await shot("escolha")
