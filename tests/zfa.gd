extends "res://tests/zm.gd"
## Fábrica abandonada: o que nunca pode faltar, malha espelhada, acesso, abrigos, mapa igual em toda máquina, bots.
## Conferência: godot --headless --path . --fixed-fps 60 tests/zfa.tscn   (ZFA_PARTE=1 mapas, 2 salas e galpão, 3 bots andando; ZFA_N=sementes, ZFA_DE=primeira)
## Imagens em /tmp/zfa_*.png: ZFA_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/zfa.tscn
func fab(s, size, extra := {}): await open(s, size, {"place": "fabrica"}.merged(extra, true))
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	if OS.get_environment("ZFA_IMG") != "": await images(); get_tree().quit(); return
	var part = OS.get_environment("ZFA_PARTE")
	if part in ["", "1"]: await maps()
	if part in ["", "2"]: await same(); await inside()
	if part in ["", "3"]: await walkers()
	print("FIM, falhas: ", bad); get_tree().quit()
func maps():
	var n = int(OS.get_environment("ZFA_N")) if OS.get_environment("ZFA_N") != "" else 12; var from = int(OS.get_environment("ZFA_DE")) if OS.get_environment("ZFA_DE") != "" else 1
	var asym = 0; var lost = 0; var far = 0; var shut = 0; var npost = 0; var hides = 0; var stuck = 0; var ms = 0; var lack = []; var wood = []; var types = {}; var rub = []; var sp = get_viewport().get_world_3d().direct_space_state; var blocked = 0
	for s in range(from, from + n):
		var size = ["pequeno", "medio", "grande", "enorme"][s % 4]; var t0 = Time.get_ticks_msec(); await fab(s, size, {"allies": 1, "foes": 1}); ms = maxi(ms, Time.get_ticks_msec() - t0)
		var wd = m.world; var c = wd.city; var nav = m.game.nav; sp = get_viewport().get_world_3d().direct_space_state
		var area = c.lots.filter(func(q): return q[1] == "mata").reduce(func(x, q): return x + q[0].get_area(), 0.0) / pow(c.lim * 2.0, 2); wood.append(area)
		var outer = wd.builds.filter(func(b): return not b is Galpao); var heap = c._props.filter(func(q): return q.kind in ["monte", "escombro"]).size(); rub.append(heap)
		if wd.builds.filter(func(b): return b is Galpao).size() != 1: lack.append([s, "galpão"])
		if area < 0.10 or c.trees.size() < 15: lack.append([s, "mata", area, c.trees.size()])
		if outer.size() < 4: lack.append([s, "construções", outer.size()])
		if heap < 8: lack.append([s, "entulho", heap])
		for b in outer: var k = b.type if b is Casa else b.kind; types[k] = types.get(k, 0) + 1
		for i in range(-Nav.LIM, Nav.LIM + 1): for j in range(0, Nav.LIM + 1): if nav.grid.is_point_solid(Vector2i(i, j)) != nav.grid.is_point_solid(Vector2i(-i, -j)): asym += 1
		var raw = Nav.new(); raw.build(wd.obstacles, wd.posts); var here = 0
		for i in range(-c.lim + 1, c.lim): for j in range(0, c.lim): if nav.grid.is_point_solid(Vector2i(i, j)) and not raw.grid.is_point_solid(Vector2i(i, j)):
			here += 1
			if OS.get_environment("ZFA_V") != "": print("  fechado ", s, " ", Vector2i(i, j))
		lost += here
		for f in wd.flags:
			var r = nav.path(wd.bases[0], f.pos); if r.is_empty() or r[-1].distance_to(f.pos) > 4: far += 1; print("  ponto sem caminho ", s, " ", f)
		for k in wd.posts:
			npost += 1; var g = Vector2(k.way[0].x, k.way[0].z) if not k.way.is_empty() else k.c; var r = nav.path(wd.bases[0], g)
			if r.is_empty() or r[-1].distance_to(g) > 1.05: shut += 1; print("  posto fechado ", s, " ", k)
			var q = PhysicsShapeQueryParameters3D.new(); q.shape = SphereShape3D.new(); q.shape.radius = 0.2; q.collision_mask = 1; q.transform.origin = Vector3(k.c.x, k.y + 0.8, k.c.y)
			if not sp.intersect_shape(q, 1).is_empty(): blocked += 1; print("  posto ocupado ", s, " ", k)
		for k in nav.covers: if not k.has("post") and k.has("half"): for d in [k.n, -k.n]:
			var h = Nav.spot(k, k.c - d * 20.0); if h.is_empty(): continue
			hides += 1; var q = PhysicsShapeQueryParameters3D.new(); q.shape = SphereShape3D.new(); q.shape.radius = 0.15; q.collision_mask = 1; q.transform.origin = Vector3(h.hide.x, 0.8, h.hide.y)
			var x = sp.intersect_shape(q, 1); if not x.is_empty(): stuck += 1; if stuck < 6: print("  abrigo ocupado ", s, " ", k, " por ", x[0].collider.get_meta("kind", ""))
	ok(lack.is_empty(), "%d mapas, todos com galpão, mata, construções e entulho %s" % [n, lack]); wood.sort(); rub.sort()
	print("       mata: %d%% a %d%% da área; montes de entulho: %d a %d; construções %s" % [wood[0] * 100, wood[-1] * 100, rub[0], rub[-1], types])
	ok(asym == 0, "malha espelhada (%d diferenças)" % asym); ok(lost == 0, "%d pontos abertos sem acesso" % lost); ok(far == 0, "os três pontos têm caminho")
	ok(shut == 0 and blocked == 0, "%d postos de tiro, %d sem caminho, %d ocupados" % [npost, shut, blocked]); ok(stuck == 0, "%d lugares de abrigo, %d dentro de algo" % [hides, stuck]); print("       montagem do mapa: até %d ms" % ms)
func same():
	for s in [3, 8]:
		var sig = []
		for lt in [false, true, false]:
			World.light = lt; await fab(s, "medio"); var l = m.world.find_children("*", "CollisionShape3D", true, false).filter(func(q): return q.get_parent().get_meta("kind", "") != "corpo").map(func(q): return "%s %s" % [q.global_transform.origin.snapped(Vector3.ONE * 0.01), q.shape.get_class()]); l.sort(); sig.append(hash([l, m.world.obstacles.map(func(o): return [o.c, o.get("half", 0)]), m.world.posts.map(func(q): return [q.c, q.y]), m.world.city.bushes]))
		World.light = false; ok(sig[0] == sig[1] and sig[0] == sig[2], "semente %d: mapa igual em todas as máquinas, no computador e no modo leve" % s)
func inside():
	for s in [1, 2, 3, 4]:
		await fab(s, "medio"); for u in m.game.units: if u is Bot: u.set_physics_process(false)
		var p = m.player; var h = m.world.city.hall; print("  semente %d: galpão %d x %d m, %s, giro %d" % [s, h.a * 2, h.b * 2, m.world.city.theme, int(h.yaw > 0)])
		for q in m.world.city._props: if h.rect().has_point(q.p): q.set("in", true)
		var r = await walk(p, h, Vector2(h.gate + 2, -h.b - 2), Vector2(h.gate + 2, -h.b + 1.2), 3); ok(h.to_local(p.p2()).y > -h.b + 0.9, "entra pelo portão"); ok(m.world.surface(p.p2(), r.y) == "concreto", "  piso soa a concreto")
		r = await walk(p, h, Vector2(h.a - 6, -h.b + 5.8), Vector2(h.a - 6, -h.b + 1.2), 5); ok(absf(r.y - 2.7) < 0.1, "  sobe a escada do mezanino: %.2f m" % r.y)
		r = await walk(p, h, Vector2(h.a - 6, -h.b + 0.9), Vector2(h.a - 3, -h.b + 0.9), 3, 2.7); ok(absf(r.y - 2.7) < 0.1 and h.to_local(p.p2()).x > h.a - 4.2, "  passa da escada para o mezanino"); ok(m.world.surface(p.p2(), r.y) == "concreto", "  piso do mezanino")
		r = await walk(p, h, Vector2(h.a - 3, -5), Vector2(h.a - 9, -5), 2, 2.7); ok(r.y > 2.6, "  guarda-corpo segura quem está em cima")
		var k = m.game.nav.covers.filter(func(q): return q.has("post") and h.holds(q.c, 0) and q.y > 2); ok(k.size() == 8, "  %d postos no mezanino" % k.size())
		for q in k.slice(0, 4):
			var u = m.game.units.filter(func(x): return x is Bot)[0]; u._leave_cover(); var o = m.game.nav.free_near(h.to_world(Vector2(h.gate + 2, -h.b - 4))); u.global_position = Vector3(o.x, 0, o.y); u.cov_k = q; u.cov = Nav.spot(q, q.c + q.n * 30); u._go(u.cov.hide, true); var got = -1.0; var thru = 0; var last = u.global_position
			for i in 3600:
				u._move(1.0 / 60); if ray(last + Vector3.UP * 1.3, u.global_position + Vector3.UP * 1.3): thru += 1
				last = u.global_position; if u._in_cover(): got = i / 60.0; break
			if got < 0 or thru: print("    parou em ", h.to_local(u.p2()), " y ", u.global_position.y, " posto ", h.to_local(q.c))
			ok(got > 0 and thru == 0, "  bot sobe ao posto em %.1f s, sem atravessar parede (%d)" % [got, thru]); u._leave_cover(); u._go(o, true)
			for i in 1500:
				u._move(1.0 / 60); if ray(last + Vector3.UP * 1.3, u.global_position + Vector3.UP * 1.3): thru += 1
				last = u.global_position
			ok(thru == 0 and u.global_position.y < 0.05, "  e desce (%d)" % thru)
func walkers():
	var cut = 0; var walked = 0.0; var late = 0
	for sd in [11, 12, 13, 14, 15, 16]:
		await fab(sd, "medio", {"allies": 1, "foes": 1}); var u = m.game.units.filter(func(q): return q is Bot)[0]
		u.global_position = Vector3(m.world.bases[0].x, 0, m.world.bases[0].y)
		for goal in m.world.flags.map(func(f): return f.pos + Vector2(2, 2)) + [m.world.bases[1]]:
			u._leave_cover(); u._go(goal, true); var last = u.global_position; var hit = false; var done = false
			for i in 4000:
				u._move(1.0 / 60); var x = ray(last + Vector3.UP * 0.9, u.global_position + Vector3.UP * 0.9); var now = x and not x.is_empty()
				if now and not hit: cut += 1; print("  corta ", sd, " ", u.p2(), " ", x.collider.get_meta("kind", ""))
				hit = now; walked += last.distance_to(u.global_position); last = u.global_position
				if u._pi >= u.path.size(): done = true; break
			if not done: late += 1
	ok(cut == 0 and late == 0, "bot atravessa 6 fábricas, %.0f m: %d quinas cortadas, %d trajetos sem chegar" % [walked, cut, late])
	await fab(3, "medio"); var c = m.world.city
	for down in [false, true]:
		var len = []
		for s in (c.cross if down else c.streets): for x in range(-c.lim + 4, c.lim - 4, 3): for d in [-1, 1]:
			var a = Vector3(x, 1.6, s[0] + s[1] * 0.5); var v = Vector3(200 * d, 0, 0)
			if down: a = Vector3(a.z, 1.6, a.x); v = Vector3(0, 0, v.x)
			if m.game.nav.is_shut(Vector2(a.x, a.z)): continue
			var h = ray(a, a + v); len.append(a.distance_to(h.position) if h else 200.0)
		len.sort(); print("       vista ao longo da rua (%s): mediana %.0f m, 90%% até %.0f m, máximo %.0f m" % ["Z" if down else "X", len[len.size() / 2], len[int(len.size() * 0.9)], len[-1]])
func shot(n):
	RenderingServer.render_loop_enabled = true
	for i in 3: await RenderingServer.frame_post_draw
	print(n, "  desenhos ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "  triângulos ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	get_viewport().get_texture().get_image().save_png("/tmp/zfa_%s.png" % n); RenderingServer.render_loop_enabled = false
func images():
	RenderingServer.render_loop_enabled = false
	var cam = Camera3D.new(); add_child(cam); cam.far = 500; cam.fov = 70; var s = int(OS.get_environment("ZFA_S")) if OS.get_environment("ZFA_S") != "" else 2
	await fab(s, "medio"); m.game.process_mode = 4; m.hud.visible = false; m.set_process(false); m.player.gun.visible = false; m.player.visible = false
	var c = m.world.city; var h = c.hall; var env = m.world.find_children("*", "WorldEnvironment", true, false)[0].environment; print("tema ", c.theme, "  lotes ", c.lots.map(func(q): return q[1]))
	var go = func(e, t, nm): cam.position = e; cam.look_at(t); cam.make_current(); await w(2); await shot("%d_%s" % [s, nm])
	env.fog_enabled = false; await go.call(Vector3(0, c.lim * 1.05, c.lim * 1.1), Vector3(0, 0, 6), "alto"); env.fog_enabled = true
	var e = h.to_world(Vector2(-h.a + 3, -h.b + 2.5)); var t = h.to_world(Vector2(h.a - 2, 4)); await go.call(Vector3(e.x, 1.65, e.y), Vector3(t.x, 2.4, t.y), "dentro")
	e = h.to_world(Vector2(h.a - 3.5, -h.b + 4)); t = h.to_world(Vector2(-h.a * 0.4, 2)); await go.call(Vector3(e.x, 4.4, e.y), Vector3(t.x, 0.8, t.y), "mezanino")
	e = h.to_world(Vector2(h.a + 14, -h.b - 13)); t = h.to_world(Vector2(3, -h.b + 4)); await go.call(Vector3(e.x, 6.0, e.y), Vector3(t.x, 3.0, t.y), "fora")
	var f = m.world.flags[0]; await go.call(Vector3(f.pos.x + 9, 5, f.pos.y + 9), Vector3(f.pos.x - 1, 0.6, f.pos.y - 1), "ponto_" + f.kind)
	for k in ["mata", "entulho", "predio", "patio", "tanques"]:
		var l = c.lots.filter(func(q): return q[1] == k and q[0].get_center().y > 0 and q[0].end.y < c.lim); if l.is_empty(): continue
		var r = l[0][0]; for q in l: if q[0].get_area() > r.get_area(): r = q[0]
		var x0 = r.position.x - 3 if r.get_center().x > 0 else r.end.x + 3; await go.call(Vector3(x0, 1.75 if k == "mata" else 3.4, r.position.y - 3), Vector3(r.get_center().x, 1.2, r.get_center().y), k)
