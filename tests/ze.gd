extends "res://tests/zn.gd"
## Esquadrões: divisão, formação em volta de quem joga, ângulos, socorro e sala.
## Conferência: godot --headless --path . --fixed-fps 60 tests/ze.tscn
## Imagens em /tmp/ze_*.png: ZE_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/ze.tscn
var m; var g; var p
func grp(q): return q.men.filter(func(u): return u != p and u.alive)
func begin(place, sd, mode := "dominio"):
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"place": place, "allies": 7, "foes": 8, "cls": "assault", "map": "medio", "seed": sd, "mode": mode}, true); m.start("mata", cc); await w(5); g = m.game; p = m.player; p.set_physics_process(false)
	for u in g.squads[1].units: u.set_physics_process(false); u.alive = false; u.visible = false      # sem adversário
func walk(to, sp, each):
	var path = g.nav.path(p.p2(), to); var i = 0
	while i < path.size():
		var a = p.p2().move_toward(path[i], sp / 60.0); p.global_position = Vector3(a.x, m.world.floor_y(a, p.global_position.y), a.y); p.speed = sp
		if a.distance_to(path[i]) < 0.05: i += 1
		await w(1); each.call()
	p.speed = 0.0
func spread(q):                            # graus do horizonte dentro dos 45 graus de cada lado de alguém
	var n = 0
	for a in range(0, 360, 10): if grp(q).any(func(u): return absf(angle_difference(u.yaw, deg_to_rad(a))) < PI / 4): n += 10
	return n
func _ready():
	var img = OS.get_environment("ZE_IMG") != ""
	if not img: rules()
	else: RenderingServer.render_loop_enabled = false      # só desenha nas fotos; exige --fixed-fps
	if img: m = load("res://main.tscn").instantiate(); add_child(m)
	else: m = make()
	await w(5); m.menu.visible = false
	for place in (["mata", "cidade", "fabrica"] if OS.get_environment("Z_MAPA") == "" else [OS.get_environment("Z_MAPA")]):
		await begin(place, 7); var q = g.squads[0].cell_of(p); print(place)
		ok(g.squads[0].cells.map(func(c): return c.men.size()) == [4, 4] and g.squads[1].cells.map(func(c): return c.men.size()) == [4, 4], "  8 x 8: dois esquadrões de 4 em cada time")
		await w(90); ok(q.lead == p and g.squads[0].cells[1].lead is Bot, "  você conduz o seu; o outro tem um bot à frente")
		var d = []; var see = []; var each = func(): if Engine.get_physics_frames() % 15 == 0: d.append(grp(q).map(func(u): return u.p2().distance_to(p.p2())).max()); see.append(spread(q))
		await walk(g.nav.free_near(p.p2() - p.p2().limit_length(125.0)), 2.6, each); d = d.slice(12); d.sort(); see.sort()
		ok(d[int(d.size() * 0.9)] < 15.0, "  andando a 2,6 m/s, o bot mais distante fica a %.1f m (mediana), 90%% do tempo a até %.1f m" % [d[d.size() / 2], d[int(d.size() * 0.9)]])
		print("         vigiado em marcha: mediana %d graus" % see[see.size() / 2])
		if img: await shot(place + "_marcha")
		await w(480); var far = grp(q).map(func(u): return u.p2().distance_to(p.p2())).max(); var gap = 360.0; var ys = grp(q).map(func(u): return u.yaw)
		for i in 3: for j in i: gap = minf(gap, rad_to_deg(absf(angle_difference(ys[i], ys[j]))))
		ok(far < 13.0, "  parado, todos a até %.1f m" % far); ok(gap > 35.0, "  cada um olha para um lado (menor diferença %d graus, vigiam %d graus)" % [gap, spread(q)])
		if img: await shot(place + "_parado"); continue
		# socorro: cai quem joga; vem alguém do esquadrão, e os outros fecham em volta
		var other = g.squads[0].cells[1]; g.apply_hit(p, g.squads[1].units[0], 30.0, 1.5, "assault"); var t = 0.0; var who = null
		while p.down and t < 32.0:
			await w(1); t += 1 / 60.0
			for u in g.units: if u is Bot and u.act == 1 and u.act_on == p: who = u
		ok(p.alive and who in q.men, "  você cai: alguém do esquadrão põe o torniquete em %.1f s" % t)
		# cai um bot do outro esquadrão, com os dois perto: quem vai é um dos dele
		var v = other.men.filter(func(u): return u != other.lead)[0]; g.apply_hit(v, g.squads[1].units[0], 30.0, 1.5, "assault"); t = 0.0; who = null
		while v.down and t < 32.0:
			await w(1); t += 1 / 60.0
			for u in g.units: if u is Bot and u.act == 1 and u.act_on == v: who = u
		ok(v.alive and who in other.men, "  bot cai: um dos dele socorre em %.1f s" % t)
		# um membro longe corre para se juntar
		v = grp(q)[0]; v._leave_cover(); v.global_position = Vector3(g.base(0).x, m.world.height(g.base(0).x, g.base(0).y), g.base(0).y); var l0 = v.p2().distance_to(p.p2()); t = 0.0
		while v.p2().distance_to(p.p2()) > 12.0 and t < 30.0 + l0 / 2.2: await w(1); t += 1 / 60.0
		ok(t < 30.0 + l0 / 2.2, "  quem volta do spawn alcança o esquadrão: %.0f m em %.0f s" % [l0, t])
	if not img: await room()
	get_tree().quit()
func shot(n):                             # de trás e do alto, com o esquadrão à vista
	var q = g.squads[0].cell_of(p); var c = Camera3D.new(); m.game.add_child(c); c.fov = 70.0; m.hud._help_t = 0.01; var best = -1.0; var space = m.world.get_world_3d().direct_space_state; var o = p.global_position + Vector3.UP * 1.2
	for a in range(0, 360, 15):
		var at = o + Vector3(sin(deg_to_rad(a)) * 9, 6.5, cos(deg_to_rad(a)) * 9); var v = 0.0
		for u in q.men: if space.intersect_ray(PhysicsRayQueryParameters3D.create(at, u.global_position + Vector3.UP, 1)).is_empty(): v += 1.0
		if v > best: best = v; c.position = at; c.look_at_from_position(at, o)
	RenderingServer.render_loop_enabled = true; p.set_process(false); p.gun.visible = false; p.cam.top_level = true; 
	for i in 5: p.cam.global_transform = c.global_transform; await w(1)
	p.cam.global_transform = c.global_transform; await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png("/tmp/ze_%s.png" % n); RenderingServer.render_loop_enabled = false; c.queue_free(); p.set_process(true); p.cam.top_level = false
func rules():
	var s = range(1, 13).map(func(n): return Squad.sizes(n)); print("       tamanhos ", s)
	ok(range(12).all(func(i): return s[i].reduce(func(a, b): return a + b) == i + 1 and s[i].size() == ceili((i + 1) / 4.0) and (i == 0 or s[i].min() > 1)), "de 1 a 12: esquadrões de 4, o último com o resto, ninguém sozinho")
	var plan = [{"cls": "sniper", "peer": "a"}, {"cls": "sniper", "peer": "b"}, {"cls": "assault", "peer": "c"}] + Roster.squad(9, []).map(func(c): return {"cls": c, "peer": ""}); var o = Squad.assign(plan)
	ok(o.slice(0, 3) == [0, 0, 0] and range(3).all(func(i): return o.count(i) == 4), "pessoas da sala no mesmo esquadrão; 12 jogadores em 3 de 4")
func room():
	m.queue_free(); await w(5); var a = make(); var b = make(); await w(5)
	var pa = Pipe.new(); var pb = Pipe.new(); pa.other = b.net; pa.mine = "host"; pb.other = a.net; pb.mine = "amigo"; a.net._js = pa; b.net._js = pb
	var cc = a.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 6, "foes": 7, "map": "pequeno"}, true)
	a.net.create("A", cc); b.net.cfg = b.setup.cfg.duplicate(); b.net.enter(a.net.code, "B"); b.net._event(["open", "host", ""]); await w(5); a._begin_net(a.net.launch(cc, a.air)); await w(60)
	var f = func(x): return x.game.squads.map(func(q): return q.cells.map(func(c): return [c.name, c.men.map(func(u): return u.nick)]))
	ok(f.call(a) == f.call(b) and f.call(a)[0].size() == 2, "sala: os mesmos esquadrões nas duas máquinas")
