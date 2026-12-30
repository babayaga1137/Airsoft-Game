extends Node
## Cidade: malha dos caminhos, simetria, passagens, limite de altura, abrigos e subida às casas.
## Conferência: godot --headless --path . --fixed-fps 60 tests/zm.tscn   (ZM_N=sementes; ZM_PARTE=1 só mapas, 2 só movimento)
## Imagens em /tmp/zm_*.png: ZM_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/zm.tscn
var m
var bad := 0
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)
func key(k, on):
	var e = InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = on; Input.parse_input_event(e)
func ray(a, b): return get_viewport().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))
func open(s, size, extra := {}):
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"place": "cidade", "allies": 2, "foes": 3, "cls": "assault", "map": size, "seed": s}, true); cc.merge(extra, true); m.start("mata", cc); await w(3)
func at(b, x, z): return b.to_world(Vector2(x, z))
func walk(p, b, from, to, t, y := 0.0):
	var a = at(b, from.x, from.y); var g = at(b, to.x, to.y) - a
	p.place(a); p.global_position.y = y + 0.1; p.yaw = atan2(-g.x, -g.y); await w(8); key(KEY_W, true)
	for i in int(t * 60):
		await w(1)
		if p.p2().distance_to(a) > g.length(): break
	key(KEY_W, false); await w(12); return p.global_position
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	if OS.get_environment("ZM_IMG") != "": await images(); get_tree().quit(); return
	var part = OS.get_environment("ZM_PARTE")
	var total = 0 if part == "2" else int(OS.get_environment("ZM_N")) if OS.get_environment("ZM_N") != "" else 8
	var asym = 0; var lost = 0; var npost = 0; var shut = 0; var high = 0.0; var far = 0; var hides = 0; var stuck = 0; var ms = 0; var cars = 0; var types = {}
	for s in range(1, total + 1):
		var size = ["pequeno", "medio", "grande", "enorme"][s % 4]; var t0 = Time.get_ticks_msec(); await open(s, size, {"allies": 1, "foes": 1}); ms = maxi(ms, Time.get_ticks_msec() - t0)
		var wd = m.world; var nav = m.game.nav; cars += wd.city._props.filter(func(q): return q.kind in ["sedan", "picape", "queimado", "van", "caminhao"]).size()
		for i in range(-Nav.LIM, Nav.LIM + 1): for j in range(0, Nav.LIM + 1): if nav.grid.is_point_solid(Vector2i(i, j)) != nav.grid.is_point_solid(Vector2i(-i, -j)): asym += 1
		# tudo o que é interior de casa aberta e toda rua se alcança: compara com a malha antes de fechar o inalcançável
		var raw = Nav.new(); raw.build(wd.obstacles, wd.posts)
		for i in range(-wd.city.lim + 1, wd.city.lim): for j in range(0, wd.city.lim): if nav.grid.is_point_solid(Vector2i(i, j)) and not raw.grid.is_point_solid(Vector2i(i, j)): lost += 1
		for f in wd.flags:
			var r = nav.path(wd.bases[0], f.pos); if r.is_empty() or r[-1].distance_to(f.pos) > 4: far += 1; print("  ponto sem caminho ", s, " ", f)
		for k in wd.posts:
			npost += 1; var g = Vector2(k.way[0].x, k.way[0].z) if not k.way.is_empty() else k.c
			var r = nav.path(wd.bases[0], g)
			if r.is_empty() or r[-1].distance_to(g) > 1.05: shut += 1; print("  posto fechado ", s, " ", k)
		for b in wd.builds: types[b.type if b is Casa else b.kind] = types.get(b.type if b is Casa else b.kind, 0) + 1; high = maxf(high, 2.7 * (b.floors if b is Casa else 1))
		# abrigos soltos: ninguém fica dentro de parede
		for k in nav.covers: if not k.has("post") and k.has("half"): for d in [k.n, -k.n]:
			var h = Nav.spot(k, k.c - d * 20.0); if h.is_empty(): continue
			hides += 1; var q = PhysicsShapeQueryParameters3D.new(); q.shape = SphereShape3D.new(); q.shape.radius = 0.15; q.collision_mask = 1; q.transform.origin = Vector3(h.hide.x, 0.8, h.hide.y)
			if not get_viewport().get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty(): stuck += 1
	ok(asym == 0, "malha espelhada (%d diferenças)" % asym); ok(lost == 0, "%d pontos abertos sem acesso" % lost); ok(far == 0, "os três pontos têm caminho"); ok(shut == 0, "%d postos de tiro, %d sem caminho" % [npost, shut])
	ok(high <= 5.4, "no máximo 2 andares; construções %s; %.0f veículos por mapa" % [types, float(cars) / maxi(total, 1)]); ok(stuck == 0, "%d lugares de abrigo, %d dentro de parede" % [hides, stuck]); print("       montagem do mapa: até %d ms" % ms)
	if part == "1": print("FIM, falhas: ", bad); get_tree().quit(); return
	# salas: a mesma semente dá o mesmo mapa e as mesmas colisões, também no modo leve
	for s in [3, 8]:
		var sig = []
		for lt in [false, true, false]:
			World.light = lt; await open(s, "medio"); var l = m.world.find_children("*", "CollisionShape3D", true, false).filter(func(q): return q.get_parent().get_meta("kind", "") != "corpo").map(func(q): return "%s %s" % [q.global_transform.origin.snapped(Vector3.ONE * 0.01), q.shape.get_class()]); l.sort(); sig.append(hash([l, m.world.obstacles.map(func(o): return [o.c, o.get("half", 0)]), m.world.posts.map(func(q): return [q.c, q.y])]))
		World.light = false; ok(sig[0] == sig[1] and sig[0] == sig[2], "semente %d: mapa igual em todas as máquinas, no computador e no modo leve" % s)
	# jogador: atravessa a casa, sobe ao andar e ao terraço
	for t in ["casa", "sobrado", "loja"]:
		for s in range(1, 30):
			await open(s, "medio"); var l = m.world.builds.filter(func(b): return b is Casa and b.type == t and absf(b.c.y) < 40)
			if not l.is_empty(): break
		for u in m.game.units: if u is Bot: u.set_physics_process(false)
		var p = m.player; var b = m.world.builds.filter(func(q): return q is Casa and q.type == t and absf(q.c.y) < 40 and absf(q.c.x) < m.world.city.lim - 12)[0]; var a = b._slot(b.df); var x = b.hw - 1
		var r = await walk(p, b, Vector2(a, -b.hd - 1), Vector2(a, -b.hd + 2), 3); ok(b.to_local(p.p2()).y > -b.hd + 1.5, "%s: entra pela porta" % t); ok(m.world.surface(p.p2(), r.y) == "concreto", "  piso soa a concreto")
		r = await walk(p, b, Vector2(b._slot(1 - b.df), -b.hd - 1), Vector2(b._slot(1 - b.df), -b.hd + 2), 2); ok(b.to_local(p.p2()).y < -b.hd, "  a janela não deixa passar")
		r = await walk(p, b, Vector2(x, 3.1), Vector2(x, -1.9), 5); ok(absf(r.y - 2.7) < 0.1, "  sobe a escada: %.2f m" % r.y)
		r = await walk(p, b, Vector2(x - 2, -b.hd + 1.5), Vector2(x - 2, -b.hd - 2), 2, 2.7); ok(r.y > 2.6, "  parede ou parapeito segura quem está em cima")
		# bot sobe ao posto e desce
		var u = m.game.units.filter(func(q): return q is Bot)[0]; var k = m.game.nav.covers.filter(func(q): return q.has("post") and b.holds(q.c, 0) and q.y > 2 and q.n.dot(Vector2(0, 1).rotated(-b.yaw)) > 0.9)[0]
		u.global_position = Vector3(b.doors()[0].x, 0, b.doors()[0].y); u.cov_k = k; u.cov = Nav.spot(k, k.c + k.n * 30); u._go(u.cov.hide, true); var got = -1.0; var thru = 0; var last = u.global_position
		for i in 1800:
			u._move(1.0 / 60); if ray(last + Vector3.UP * 1.3, u.global_position + Vector3.UP * 1.3): thru += 1
			last = u.global_position
			if u._in_cover(): got = i / 60.0; break
		if got < 0: print("    parou em ", b.to_local(u.p2()), " y ", u.global_position.y, " destino ", b.to_local(k.c), " via ", k.way.map(func(q): return b.to_local(Vector2(q.x, q.z))), " caminho ", u._pi, "/", u.path.size(), " dest ", u.dest, " largura ", b.hw, "x", b.hd, " alive ", u.alive)
		ok(got > 0 and thru == 0, "  bot sobe ao posto dos fundos em %.1f s, sem atravessar parede (%d)" % [got, thru]); u._leave_cover(); u._go(m.world.bases[u.team], true)
		for i in 600:
			u._move(1.0 / 60); if ray(last + Vector3.UP * 1.3, u.global_position + Vector3.UP * 1.3): thru += 1
			last = u.global_position
		ok(thru == 0 and u.global_position.y < 0.05, "  e desce para a rua (%d)" % thru)
	# linhas de visão na altura do olho, na rua
	# bot atravessa o bairro inteiro sem cortar quina de parede, muro ou carro
	var cut = 0; var walked = 0.0; var late = 0
	for sd in [11, 12, 13, 14]:
		await open(sd, "medio", {"allies": 1, "foes": 1}); var u = m.game.units.filter(func(q): return q is Bot)[0]
		u.global_position = Vector3(m.world.bases[0].x, 0, m.world.bases[0].y)
		for goal in m.world.flags.map(func(f): return f.pos + Vector2(2, 2)) + [m.world.bases[1]]:
			u._leave_cover(); u._go(goal, true); var last = u.global_position; var hit = false; var done = false
			for i in 4000:
				u._move(1.0 / 60); var now = ray(last + Vector3.UP * 0.9, u.global_position + Vector3.UP * 0.9) != null and not ray(last + Vector3.UP * 0.9, u.global_position + Vector3.UP * 0.9).is_empty()
				if now and not hit: cut += 1
				hit = now; walked += last.distance_to(u.global_position); last = u.global_position
				if u._pi >= u.path.size(): done = true; break
			if not done: late += 1
	ok(cut == 0 and late == 0, "bot atravessa 4 bairros, %.0f m: %d quinas cortadas, %d trajetos sem chegar" % [walked, cut, late])
	await open(3, "medio"); var c = m.world.city
	for down in [false, true]:
		var len = []
		for s in (c.cross if down else c.streets): for x in range(-c.lim + 4, c.lim - 4, 3): for d in [-1, 1]:
			var a = Vector3(x, 1.6, s[0] + s[1] * 0.5); var v = Vector3(150 * d, 0, 0)
			if down: a = Vector3(a.z, 1.6, a.x); v = Vector3(0, 0, v.x)
			if m.game.nav.is_shut(Vector2(a.x, a.z)): continue
			var h = ray(a, a + v); len.append(a.distance_to(h.position) if h else 150.0)
		len.sort(); print("       vista ao longo da rua (%s): mediana %.0f m, 90%% até %.0f m, máximo %.0f m; %d ruas" % ["Z" if down else "X", len[len.size() / 2], len[int(len.size() * 0.9)], len[-1], (c.cross if down else c.streets).size() * 2])
	print("FIM, falhas: ", bad); get_tree().quit()

func shot(n):
	RenderingServer.render_loop_enabled = true
	for i in 3: await RenderingServer.frame_post_draw
	print(n, "  desenhos ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "  triângulos ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	get_viewport().get_texture().get_image().save_png("/tmp/zm_%s.png" % n); RenderingServer.render_loop_enabled = false
func images():
	RenderingServer.render_loop_enabled = false
	var cam = Camera3D.new(); add_child(cam); cam.far = 400; cam.fov = 70
	for s in ([2, 5, 7] if OS.get_environment("ZM_S") == "" else [int(OS.get_environment("ZM_S"))]):
		await open(s, "pequeno" if s == 2 else "medio"); m.game.process_mode = 4; m.hud.visible = false; m.set_process(false); m.player.gun.visible = false; m.player.visible = false
		var c = m.world.city; var env = m.world.find_children("*", "WorldEnvironment", true, false)[0].environment
		cam.make_current(); env.fog_enabled = false; cam.position = Vector3(0, c.lim * 1.05, c.lim * 1.05); cam.look_at(Vector3(0, 0, 4)); await w(2); await shot("%d_alto" % s); env.fog_enabled = true
		for i in 2: var f = m.world.flags[i]; cam.position = Vector3(f.pos.x + 9, 4.5, f.pos.y + 8.5); cam.look_at(Vector3(f.pos.x - 1, 0.5, f.pos.y - 1)); await w(2); await shot("%d_%s" % [s, f.kind])
		for i in 2:
			var st = c.streets[i]; var x = -20.0 + i * 25
			var eye = func(): return Vector3(x, 1.65, st[0] + st[1] / 2.0)
			while x < c.lim - 12 and (m.game.nav.is_shut(Vector2(x, st[0] + st[1] / 2.0)) or ray(eye.call(), eye.call() + Vector3(9, 0, 0))): x += 1
			cam.position = Vector3(x, 1.65, st[0] + st[1] / 2.0); cam.look_at(cam.position + Vector3(10, -0.3, 0)); await w(2); await shot("%d_rua%d" % [s, i])
		var b = m.world.builds.filter(func(q): return q is Casa and q.type == "sobrado")[0]; var e = at(b, b.hw - 2.6, b.hd - 1.2); var t = at(b, -b.hw + 1, -b.hd)
		cam.position = Vector3(e.x, 1.6, e.y); cam.look_at(Vector3(t.x, 1.2, t.y)); await w(2); await shot("%d_dentro" % s)
		b = m.world.builds.filter(func(q): return q is Casa and q.type in ["casa", "loja"])[0]; e = at(b, -b.hw + 1.5, b.hd - 1.2); t = at(b, 0, -b.hd - 6)
		cam.position = Vector3(e.x, 4.4, e.y); cam.look_at(Vector3(t.x, 2.6, t.y)); await w(2); await shot("%d_terraco" % s)
