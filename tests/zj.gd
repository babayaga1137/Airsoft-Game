extends "res://tests/zn.gd"
## Modo Posse: pegar, carregar, soltar (B), bip de 3 s, Hot Zones, pontos com pisos de 10 em 10, eliminações e sala.
## godot --headless --path . --fixed-fps 60 tests/zj.tscn   (ZJ_PARTE=1 lugares, 2 regras, 3 sala, esta sem --fixed-fps)
## Imagens em /tmp/zj_*.png: ZJ_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/zj.tscn
var m; var g; var p
func key(x):
	var e = InputEventKey.new(); e.physical_keycode = KEY_B; e.pressed = true; x._input(e)
func begin(place, sd, extra := {}):
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"place": place, "allies": 2, "foes": 3, "cls": "assault", "map": "medio", "seed": sd, "mode": "posse"}, true); cc.merge(extra, true); m.start("mata", cc); await w(3); g = m.game; p = m.player
	for u in g.units: if u is Bot: u.set_physics_process(false)
	for q in g.squads: q._next = 1e9
func at(u, q): u.global_position = Vector3(q.x, m.world.floor_y(q, 50.0) if false else m.world.height(q.x, q.y), q.y)
func near(a, b, e): return absf(a - b) < e
func _ready():
	var only = OS.get_environment("ZJ_PARTE")
	if OS.get_environment("ZJ_IMG") != "": await images(); get_tree().quit(); return
	if only != "3": m = make(); await w(3)
	if only in ["", "1"]: await places()
	if only in ["", "1", "4"]: await zones()
	if only in ["", "2"]: await rules()
	if only in ["", "3"]: await room()
	print("FIM"); get_tree().quit()
func places():
	for place in (["mata", "cidade", "fabrica"] if OS.get_environment("ZJ_MAPA") == "" else [OS.get_environment("ZJ_MAPA")]):
		for sd in [1, 2, 3, 4, 5, 6]:
			await begin(place, sd); var h = g.maleta.home; var far = []
			for t in 2: var r = g.nav.path(g.base(t), Vector2(h.x, h.z)); far.append(r[-1].distance_to(Vector2(h.x, h.z)) if r.size() else INF)
			ok(far.max() < 1.0 and Vector2(h.x, h.z).length() < 12.0 and absf(h.y - m.world.floor_y(Vector2(h.x, h.z), h.y)) < 0.05, "%s %d (%s): a maleta nasce a %.0f m do centro e os dois times chegam a ela" % [place, sd, m.world.flags[1].name, Vector2(h.x, h.z).length()])
func zones():                              # as duas zonas e as camadas, só com as contas
	for place in (["mata", "cidade", "fabrica"] if OS.get_environment("ZJ_MAPA") == "" else [OS.get_environment("ZJ_MAPA")]):
		for size in ["pequeno", "medio", "grande"]:
			for sd in [1, 2, 3]:
				await begin(place, sd, {"map": size}); var h = g.hot; var n = h.layers; var c = g.maleta; var T = HotZones.STEP_T; var tag = "%s %d %s" % [place, sd, size]
				ok(h.radius == {"mata": 50.0, "cidade": 30.0, "fabrica": 40.0}[place] and n == (4 if g.base(0).length() > 100.0 else 3) and h.at[0].distance_to(-h.at[1]) < 1.0 and absf(h.at[0].distance_to(g.base(0)) - h.at[0].distance_to(g.base(1))) < 12.0, "%s: raio %.0f m, %d camadas, começam espelhadas" % [tag, h.radius, n])
				var st = {"bad": 0, "shut": 0, "top": 0.0, "back": 0, "gone": 0.0, "still": 0, "over": 0, "n": 0, "late": 0.0, "enemy": INF}; var from = h.at.duplicate()
				run(h, 100.0, st, from); ok(h.lead == -1 and h.shut(0) == 0 and st.gone > 12.0 and st.top < HotZones.SPEED + 0.01, "%s, maleta no chão: nenhuma camada excluída; andam até %.2f m/s" % [tag, st.top])
				c.holder = g.squads[0].units[0]; var steps = []; var want = []; var mid = (n - 1) * 0.5
				for i in n: run(h, T - 0.5, st, from); steps.append([h.shut(0), h.shut(1)]); var x = mini(n - 1, floori(mid + i + 0.98)); want.append([x, -x]); run(h, 0.5, st, from)
				ok(steps == want and h.level == n - 1.0, "%s, com o Azul: exclui uma camada a cada 45 s, %s" % [tag, steps])
				run(h, 100.0, st, from); var d = [h.at[0].distance_to(g.base(0)), h.at[1].distance_to(g.base(1))]
				ok(d[0] > h.edge(n - 1) - 2.5 and d[1] < h.edge(1) + 2.5, "%s: a do Azul foi a %.0f m do spawn dele (além de %.0f), a do Amarelo a %.0f m do seu (aquém de %.0f)" % [tag, d[0], h.edge(n - 1), d[1], h.edge(1)])
				c.holder = null; var e = h.level; run(h, 20.0, st, from); ok(h.level == e and h.shut(0) == n - 1, "%s, no chão: a contagem para" % tag)
				d = h.at[0].distance_to(g.base(0)); c.holder = g.squads[1].units[0]; steps = []; var t = 0.0
				run(h, 0.05, st, from); ok(h.shut(0) == 0 and h.shut(1) == 0, "%s, o Amarelo toma: as camadas se liberam na hora" % tag)
				while t < 200.0 and h.at[0].distance_to(g.base(0)) > d - 5.0: run(h, 1.0, st, from); t += 1.0
				ok(t < 95.0, "%s: a do Azul volta 5 m em %.0f s" % [tag, t]); var late = 260.0 * maxf(1.0, (h.edge(2) - h.edge(1)) / 130.0); run(h, late - t, st, from)      # no mapa grande a travessia é mais longa
				d = [h.at[0].distance_to(g.base(0)), h.at[1].distance_to(g.base(1))]; c.holder = null
				ok(h.shut(0) == 1 - n and d[0] < h.edge(1) + 2.5 and d[1] > h.edge(n - 1) - 2.5, "%s: %.0f s depois, a do Azul está a %.0f m do spawn dele (aquém de %.0f) e a do Amarelo a %.0f m do seu (além de %.0f)" % [tag, late, d[0], h.edge(1), d[1], h.edge(n - 1)])
				ok(st.enemy > minf(World.ZONE_R + HotZones.CLEAR + h.radius, g.base(0).length() * 0.9) - 1.0, "%s: o centro nunca chega a menos de %.0f m do spawn adversário" % [tag, st.enemy])
				ok(st.bad == 0 and st.shut == 0 and st.back == 0 and st.top < HotZones.HURRY + 0.01 and st.still < st.n * 0.07, "%s: %d fora do lugar, %d em lugar fechado, %d de volta a uma camada excluída, até %.2f m/s, paradas %d de %d, sobrepostas %d%%, até %.0f s para sair de uma camada, conta mais longa %.1f ms" % [tag, st.bad, st.shut, st.back, st.top, st.still, st.n, 100 * st.over * 2 / st.n, st.late, st.ms])
func run(h, t, st, from):
	for i in roundi(t / 0.05):
		var a = h.at.duplicate(); var x = [h.excess(0, a[0]), h.excess(1, a[1])]; var us = Time.get_ticks_usec(); h.move(0.05); st.ms = maxf(st.get("ms", 0.0), (Time.get_ticks_usec() - us) / 1000.0)
		for k in 2:
			st.top = maxf(st.top, a[k].distance_to(h.at[k]) / 0.05); st.gone = maxf(st.gone, h.at[k].distance_to(from[k])); st.enemy = minf(st.enemy, h.at[k].distance_to(g.base(1 - k))); st.still += int(a[k] == h.at[k]); st.n += 1; st.bad += int(not h.fits(k, h.at[k]))
			if x[k] <= 0.0: st["t%d" % k] = 0.0
			else: st["t%d" % k] = st.get("t%d" % k, 0.0) + 0.05; st.late = maxf(st.late, st["t%d" % k])
			st.back += int(x[k] <= 2.5 and h.excess(k, h.at[k]) > 2.6 and h.shut(k) == st.get("s%d" % k, 99)); st["s%d" % k] = h.shut(k)
			if i % 20 == 0: st.shut += int(g.nav.free_near(h.at[k]).distance_to(h.at[k]) > 2.2)      # 2,12 m é a célula vizinha na diagonal, com o arredondamento
		st.over += int(h.at[0].distance_to(h.at[1]) < 2.0 * h.radius)
func rules():
	await begin("mata", 7); var c = g.maleta; var foe = g.squads[1].units[0]; var ally = g.squads[0].units.filter(func(u): return u != p)[0]
	var open = g.nav.free_near(g.base(0) * 0.45); c.global_position = Vector3(open.x, m.world.height(open.x, open.y), open.y); c.home = c.global_position
	var bips = []; var was = g.bip_t
	for i in 600: await w(1); if g.bip_t != was: was = g.bip_t; bips.append(was)
	ok(bips.size() == 3 and near(bips[1] - bips[0], 3.0, 0.03) and near(bips[2] - bips[1], 3.0, 0.03) and g.bip_at.distance_to(c.p2()) < 0.1, "no chão, um bip a cada %.2f s, no lugar dela" % (bips[1] - bips[0]))
	at(p, open + Vector2(4, 0)); await w(5); ok(c.holder == null, "a 4 m, não pega")
	at(p, open + Vector2(1, 0)); await w(3); ok(c.holder == p and g.held.has(p), "passou por cima: pegou")
	p.active = true; p.t_move = Vector2(0, -1); await w(40); var v = p.move_speed; p.t_move = Vector2.ZERO; ok(v < 4.0 and v > 2.0, "com a maleta não corre: %.1f m/s" % v)
	await w(185); ok(g.bip_at.distance_to(c.p2()) < 0.6 and c.p2().distance_to(p.p2()) < 0.6, "carregada, o bip mostra onde ela está")
	key(m); await w(2); ok(c.holder == null and c.p2().distance_to(p.p2()) < 1.2, "B solta a %.1f m" % c.p2().distance_to(p.p2()))
	await w(60); ok(c.holder == null, "quem soltou não a pega de volta parado ali"); at(ally, c.p2()); await w(2); ok(c.holder == ally, "um companheiro pega")
	g.apply_hit(ally, foe, 30.0, 1.0, "assault"); at(p, open + Vector2(20, 0)); await w(2); ok(c.holder == null and c.p2().distance_to(ally.p2()) < 0.7, "quem cai larga a maleta onde está")
	g.downed.erase(ally); ally.stand(); await w(2); ok(c.holder == ally, "socorrido em cima dela, pega de novo")
	# pontos
	at(ally, g.hot.at[1]); g.points = [7.0, 0.0]; g.floors = [0, 0]; await w(120); ok(c.holder == ally and g.points[0] == 7.0 and not g.scoring(), "na zona adversária: nem ganha nem perde (%.1f)" % g.points[0])
	at(ally, g.hot.at[0] + Vector2(g.hot.radius + 2.0, 0)); await w(60); ok(g.points[0] == 7.0, "2 m fora da própria zona: idem")
	at(ally, g.hot.at[0]); g.points = [0.0, 0.0]; g.floors = [0, 0]; await w(600); ok(near(g.points[0], 5.0, 0.1) and g.points[1] == 0.0, "10 s na própria zona: %.1f a %.1f" % [g.points[0], g.points[1]])
	g.points = [0.0, 0.0]; g.floors = [0, 0]; g.score(0, 9.0); g.score(1, 14.0); at(ally, g.hot.at[0]); await w(120)
	ok(near(g.points[1], 13.5, 0.05), "sem a maleta, cai: 14 a %.1f em 2 s" % g.points[1]); await w(1080); ok(g.points[1] == 10.0 and g.floors[1] == 10, "e para no piso: %.1f" % g.points[1])
	ok(g.floors[0] == 10 and near(g.points[0], 19.0, 0.2), "passou de 10 na posse: piso %d, com %.1f pontos" % [g.floors[0], g.points[0]])
	for x in [[7.0, 0], [9.9, 0], [10.0, 10], [20.0, 20], [34.0, 30], [101.0, 100]]: g.points[1] = 0.0; g.floors[1] = 0; g.score(1, x[0]); ok(g.floors[1] == x[1], "chegou a %.1f: piso %d" % [x[0], g.floors[1]])
	g.points = [0.0, 8.5]; g.floors = [0, 0]; at(ally, open); g.apply_hit(ally, foe, 30.0, 1.0, "assault"); c.from = null; at(p, open + Vector2(30, 0)); await w(120)
	ok(g.points[0] == 0.0 and near(g.points[1], 8.0, 0.05), "no chão, os dois perdem; o hit ainda não vale ponto"); var had = g.points[1]
	g.downed[ally].left = 0.01; await w(2); ok(near(g.points[1], had + 2.0, 0.05) and g.floors[1] == 10, "eliminado: +2 para quem acertou (%.1f, piso %d)" % [g.points[1], g.floors[1]]); ok(g.respawn.has(ally), "e volta depois")
	# spawn e esquecida
	c.home = Vector3(0, m.world.height(0, 0), 0); at(p, c.p2()); await w(2); ok(c.holder == p, "peguei outra vez"); at(p, g.base(0) * 0.98); await w(2); ok(c.holder == null and c.global_position == c.home, "no spawn: volta ao centro")
	c.global_position = Vector3(open.x, m.world.height(open.x, open.y), open.y); at(p, open + Vector2(30, 0)); c.loose = 44.9; await w(10); ok(c.global_position == c.home, "45 s esquecida: volta ao centro")
	# fim
	for x in [[21.2, 20.0, 0], [20.4, 20.9, -1], [3.0, 10.0, 1]]:
		await begin("mata", 7); var res = []; g.ended.connect(func(a, b): res.append(a)); g.points = [x[0], x[1]]; g.floors = [int(x[0]) / 10 * 10, int(x[1]) / 10 * 10]; g.left = 0.001; await w(2); ok(res == [x[2]], "fim do tempo, %d a %d: %s" % [x[0], x[1], ["Azul", "Amarelo", "empate"][x[2]]])
func room():
	if m: m.queue_free(); await w(3)
	var a = make(); var b = make(); await w(5); var pa = Pipe.new(); var pb = Pipe.new(); pa.other = b.net; pa.mine = "host"; pb.other = a.net; pb.mine = "amigo"; a.net._js = pa; b.net._js = pb
	var cc = a.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 2, "foes": 3, "cls": "assault", "map": "pequeno", "mode": "posse"}, true)
	a.net.create("A", cc); b.net.cfg = b.setup.cfg.duplicate(); b.net.enter(a.net.code, "B"); b.net._event(["open", "host", ""]); await w(5); ok(b.setup.cfg.mode == "posse", "o saguão do amigo mostra o modo")
	a._begin_net(a.net.launch(cc, a.air)); await w(60); var ga = a.game; var gb = b.game; m = a
	for u in ga.units: if u is Bot and not u.puppet: u.set_physics_process(false)
	for q in ga.squads: q._next = 1e9
	ok(gb.maleta and ga.maleta.global_position.distance_to(gb.maleta.global_position) < 0.01, "a maleta no mesmo lugar")
	var f = gb.player; f.active = false; f.place(gb.maleta.p2() + Vector2(0.8, 0)); await w(20); var hf = ga.units[f.id]
	ok(ga.maleta.holder == hf and gb.maleta.holder == f, "o amigo pega, nos dois lados"); ga.points = [0.0, 0.0]
	f.place(gb.maleta.p2() + Vector2(6, 0)); await w(200); while fmod(ga.clock, 3.0) < 0.5 or fmod(ga.clock, 3.0) > 2.5: await w(1)
	ok(ga.maleta.p2().distance_to(gb.maleta.p2()) < 0.2 and ga.bip_at.distance_to(gb.bip_at) < 0.3 and absf(ga.bip_t - gb.bip_t) < 0.1, "mesmo lugar e mesmo bip (%.2f s de diferença)" % absf(ga.bip_t - gb.bip_t))
	ga.score(0, 12.0); ga.score(1, 25.0); await w(10); ok(gb.floors == ga.floors and ga.floors == [10, 20] and int(ga.points[0]) == int(gb.points[0]) and absf(ga.points[1] - gb.points[1]) < 0.2, "mesmo placar: %.1f a %.1f, pisos %s" % [gb.points[0], gb.points[1], gb.floors])
	ok(ga.hot.at[0].distance_to(gb.hot.at[0]) < 0.1 and ga.hot.at[1].distance_to(gb.hot.at[1]) < 0.1 and gb.hot.heading[0].dot(ga.hot.heading[0]) > 0.9 and gb.hot.heading[1].dot(ga.hot.heading[1]) > 0.9 and ga.hot.lead >= 0 and gb.hot.lead == ga.hot.lead and absf(ga.hot.level - gb.hot.level) < 0.03, "as zonas no mesmo lugar, no mesmo rumo e com as mesmas camadas (%.2f e %.2f)" % [ga.hot.level, gb.hot.level])
	f.active = true; key(b); await w(15); ok(ga.maleta.holder == null and gb.maleta.holder == null and ga.maleta.p2().distance_to(gb.maleta.p2()) < 0.05, "B do amigo solta nos dois lados")
	f.active = false; f.place(f.p2() + Vector2(8, 0)); await w(15); a.player.active = false; a.player.place(ga.maleta.p2()); await w(10); ok(ga.holds(a.player) and gb.maleta.holder == gb.units[a.player.id], "quem hospeda pega; o amigo vê")
	ga.body_hit(a.player, ga.squads[1 - a.player.team].units[0], 20.0, 1.0, 0.0, "assault"); await w(15); ok(gb.maleta.holder == null and ga.maleta.p2().distance_to(gb.maleta.p2()) < 0.05, "cai e larga, nos dois lados")
	f.place(ga.maleta.p2()); await w(15); a.net._event(["close", "amigo", ""]); await w(3); ok(ga.maleta.holder == null, "quem sai da sala larga a maleta")
func shot(n):
	RenderingServer.render_loop_enabled = true
	for i in 4: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/zj_%s.png" % n); RenderingServer.render_loop_enabled = false
func zone(q): g.hot.put(0, q); g.hot.put(1, -q); g.hot._way = [PackedVector2Array(), PackedVector2Array()] as Array[PackedVector2Array]
func images():
	get_window().size = Vector2i(1280, 720); RenderingServer.render_loop_enabled = false; m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	for place in (["mata", "cidade", "fabrica"] if OS.get_environment("ZJ_MAPA") == "" else [OS.get_environment("ZJ_MAPA")]):
		await begin(place, 7); m.hud._help_t = 0.01; var c = g.maleta; var o = g.nav.free_near(c.p2() + Vector2(4, 4)); at(p, o); var d = c.p2() - o; p.yaw = atan2(-d.x, -d.y); p.pitch = -0.2; await w(182); await shot(place + "_chao")
		var ally = g.squads[0].units.filter(func(u): return u != p)[0]; var foe = g.squads[1].units[0]; g.score(0, 23.0); g.score(1, 14.0); at(foe, c.p2()); foe.yaw = p.yaw + 1.2; zone(g.nav.free_near(p.p2() - d.normalized() * 12.0)); await w(178)
		for i in 5: foe._animate(0.1)
		await shot(place + "_adversario"); g.move_case("pega", p, c.global_position); await w(60); m.hud.board.visible = place == "mata"; await shot(place + "_comigo"); m.hud.board.visible = false; zone(p.p2() + d.normalized() * 22.0); await w(30); await shot(place + "_perto"); g.hot.level = 2.0; zone(p.p2()); await w(30); await shot(place + "_dentro")
