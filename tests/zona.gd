extends "res://tests/zn.gd"
## Modo Zona única: lugar e camadas da zona, maioria, pontos, fim, bots e sala.
## godot --headless --path . --fixed-fps 60 tests/zona.tscn   (ZONA_PARTE=1 zona, 2 regras, 3 sala, esta sem --fixed-fps; ZONA_MAPA=cidade)
## Imagens em /tmp/zona_*.png: ZONA_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/zona.tscn
var m; var g; var p
const ALL := ["mata", "cidade", "fabrica"]
func maps(): return ALL if OS.get_environment("ZONA_MAPA") == "" else [OS.get_environment("ZONA_MAPA")]
func begin(place, sd, extra := {}):
	var cc = m.setup.cfg.duplicate(); cc.merge({"place": place, "allies": 2, "foes": 3, "cls": "assault", "map": "medio", "seed": sd, "mode": "zona"}, true); cc.merge(extra, true); m.start("mata", cc); await w(3); g = m.game; p = m.player
	for u in g.units: if u is Bot: u.set_physics_process(false)
	for q in g.squads: q._next = 1e9
func at(u, q): u.global_position = Vector3(q.x, m.world.height(q.x, q.y), q.y)
func near(a, b, e): return absf(a - b) < e
func _ready():
	var only = OS.get_environment("ZONA_PARTE")
	if OS.get_environment("ZONA_IMG") != "": await images(); get_tree().quit(); return
	if only != "3": m = make(); await w(3)
	if only in ["", "1"]: await zone()
	if only in ["", "2"]: await rules()
	if only in ["", "3"]: await room()
	print("FIM"); get_tree().quit()
func zone():
	for place in maps():
		for size in ["pequeno", "medio", "grande"]:
			for sd in [1, 2, 3]:
				await begin(place, sd, {"map": size}); var h = g.hot; var n = h.layers; var tag = "%s %d %s" % [place, sd, size]; var D = g.base(0).distance_to(g.base(1))
				ok(h.single and g.maleta == null and h.get_child_count() == 1 and near(h.at[0].distance_to(g.base(0)), h.at[0].distance_to(g.base(1)), 12.0), "%s: uma zona de %.0f m, à mesma distância dos dois spawns (%.0f e %.0f m)" % [tag, h.radius, h.at[0].distance_to(g.base(0)), h.at[0].distance_to(g.base(1))])
				var st = {"bad": 0, "shut": 0, "top": 0.0, "near": INF, "ms": 0.0, "still": 0, "n": 0}; var o = h.at[0]
				run(h, 60.0, st); ok(h.lead == -1 and h.shut(0) == 0 and h.at[0] != o and st.top < HotZones.SPEED + 0.01, "%s, sem dono: nenhuma camada excluída e ela anda" % tag)
				g.inside = [2, 1]; run(h, 4.8, st); ok(h.lead == -1, "%s: maioria de menos de 5 s não muda o rumo" % tag); run(h, 0.3, st); ok(h.lead == 0, "%s: com 5 s, muda" % tag)
				run(h, 45.0 * n + 100.0, st); var d = [h.at[0].distance_to(g.base(0)), h.at[0].distance_to(g.base(1))]
				ok(h.shut(0) == n - 1 and d[0] > h.edge(n - 1) - 2.5 and d[1] < h.edge(1) + 2.5 and d[1] < d[0], "%s, Azul domina: foi a %.0f m do spawn azul e a %.0f do amarelo" % [tag, d[0], d[1]])
				g.inside = [1, 1]; var e = h.level; run(h, 20.0, st); ok(h.level == e and h.lead == 0, "%s, empate: a contagem para" % tag)
				g.inside = [1, 3]; run(h, 5.05, st); ok(h.lead == 1 and h.shut(0) == 0, "%s, Amarelo toma: inverte e libera as camadas" % tag); var t = 0.0
				while t < 200.0 and h.at[0].distance_to(g.base(1)) < d[1] + 5.0: run(h, 1.0, st); t += 1.0
				ok(t < 95.0, "%s: afasta-se 5 m do spawn amarelo em %.0f s" % [tag, t]); run(h, 45.0 * n + 100.0, st); d = [h.at[0].distance_to(g.base(0)), h.at[0].distance_to(g.base(1))]
				ok(h.shut(0) == n - 1 and d[1] > h.edge(n - 1) - 2.5 and d[0] < h.edge(1) + 2.5, "%s: foi a %.0f m do spawn azul e a %.0f do amarelo" % [tag, d[0], d[1]])
				ok(st.bad == 0 and st.shut == 0 and st.top < HotZones.HURRY + 0.01 and st.still < st.n * 0.05 and st.near > minf(World.ZONE_R + h.radius, D * 0.3) - 1.0, "%s: %d fora do lugar, %d em lugar fechado, até %.2f m/s, parada %d de %d, a %.0f m ou mais dos spawns, conta mais longa %.1f ms" % [tag, st.bad, st.shut, st.top, st.still, st.n, st.near, st.ms])
func run(h, t, st):
	for i in roundi(t / 0.05):
		var a = h.at[0]; var us = Time.get_ticks_usec(); h.move(0.05); st.ms = maxf(st.ms, (Time.get_ticks_usec() - us) / 1000.0); var b = h.at[0]
		st.top = maxf(st.top, a.distance_to(b) / 0.05); st.near = minf(st.near, minf(b.distance_to(g.base(0)), b.distance_to(g.base(1)))); st.bad += int(not h.fits(0, b)); st.still += int(a == b); st.n += 1
		if i % 20 == 0: st.shut += int(g.nav.free_near(b).distance_to(b) > 2.2)
func rules():
	await begin("mata", 7); var z = g.hot.at[0]; var R = g.hot.radius; var foe = g.squads[1].units; var ally = g.squads[0].units.filter(func(u): return u != p); p.active = false
	var set_in = func(a, b):                 # quantos de cada time dentro; o resto fica nos spawns
		for i in 3: at(p if i == 0 else ally[i - 1], g.hot.at[0] + Vector2(i * 2.0 - 3, 0) if i < a else g.base(0) + Vector2(i * 2.0, 0))
		for i in 3: at(foe[i], g.hot.at[0] + Vector2(i * 2.0 - 3, 4) if i < b else g.base(1) + Vector2(i * 2.0, 0))
	for c in [[0, 0, -1], [1, 0, 0], [1, 1, -1], [2, 1, 0], [2, 3, 1], [3, 3, -1]]:
		set_in.call(c[0], c[1]); await w(2); g.points = [0.0, 0.0]; await w(60)
		ok(g.inside == [c[0], c[1]] and g.zone_team() == c[2] and near(g.points[0], 0.5 if c[2] == 0 else 0.0, 0.02) and near(g.points[1], 0.5 if c[2] == 1 else 0.0, 0.02), "%d a %d dentro: em 1 s, %.2f a %.2f" % [c[0], c[1], g.points[0], g.points[1]])
	set_in.call(2, 1); at(ally[0], g.hot.at[0] + Vector2(R + 1.5, 0)); await w(3); ok(g.inside == [1, 1], "1,5 m fora da borda não conta")
	set_in.call(2, 1); await w(2); g.apply_hit(ally[0], foe[0], 30.0, 1.0, "assault"); await w(2); ok(g.inside == [1, 1], "abatido não conta"); g.downed.erase(ally[0]); ally[0].stand(); await w(2); ok(g.inside == [2, 1], "socorrido, volta a contar")
	var was = g.hot.at[0]; g.hot.put(0, g.base(0)); set_in.call(0, 0); await w(2); ok(g.inside == [0, 0], "no spawn ninguém conta, mesmo que a zona o cubra"); g.hot.put(0, was)
	ok(g.comes_back(), "quem é eliminado volta")
	for x in [[21.2, 20.0, 0], [20.9, 20.1, -1], [3.0, 10.0, 1]]:
		await begin("mata", 7); var res = []; g.ended.connect(func(a, _b): res.append(a)); g.points = [x[0], x[1]]; g.left = 0.001; await w(2); ok(res == [x[2]], "fim do tempo, %.1f a %.1f: %s" % [x[0], x[1], ["Azul", "Amarelo", "empate"][x[2]]])
func room():
	if m: m.queue_free(); await w(3)
	var a = make(); var b = make(); await w(5); var pa = Pipe.new(); var pb = Pipe.new(); pa.other = b.net; pa.mine = "host"; pb.other = a.net; pb.mine = "amigo"; a.net._js = pa; b.net._js = pb
	var cc = a.setup.cfg.duplicate(); cc.merge({"allies": 2, "foes": 3, "cls": "assault", "map": "pequeno", "mode": "zona"}, true)
	a.net.create("A", cc); b.net.cfg = b.setup.cfg.duplicate(); b.net.enter(a.net.code, "B"); b.net._event(["open", "host", ""]); await w(5); ok(b.setup.cfg.mode == "zona", "o saguão do amigo mostra o modo")
	a._begin_net(a.net.launch(cc, a.air)); await w(60); var ga = a.game; var gb = b.game; m = a; g = ga
	for u in ga.units: if u is Bot and not u.puppet: u.set_physics_process(false)
	for q in ga.squads: q._next = 1e9
	ok(ga.hot.at[0].distance_to(gb.hot.at[0]) < 0.1, "a zona no mesmo lugar")
	var f = gb.player; f.active = false; f.place(gb.hot.at[0]); await w(60); ok(ga.inside == gb.inside and ga.inside[f.team] == 1 and ga.zone_team() == f.team and gb.zone_team() == f.team, "o amigo entra: %s nos dois lados, %s pontua" % [gb.inside, Match.TEAMS[f.team]])
	await w(330); ok(ga.hot.lead == f.team and gb.hot.lead == f.team and absf(ga.hot.level - gb.hot.level) < 0.03, "mesmo dono e mesmas camadas (%.2f e %.2f)" % [ga.hot.level, gb.hot.level])
	ok(ga.points[f.team] > 2.0 and absf(ga.points[f.team] - gb.points[f.team]) < 0.2 and ga.hot.at[0].distance_to(gb.hot.at[0]) < 0.1, "mesmo placar (%.1f e %.1f) e mesmo lugar" % [ga.points[f.team], gb.points[f.team]])
	var n = 0
	for u in ga.units: if u.team != f.team and n < 2 and u is Bot: at(u, ga.hot.at[0] + Vector2(3 + n * 2, 0)); n += 1
	await w(20); ok(gb.zone_team() == 1 - f.team and gb.inside == ga.inside and gb.inside[1 - f.team] == 2, "dois adversários entram: a maioria muda nos dois lados, %s" % [gb.inside])
func shot(n):
	RenderingServer.render_loop_enabled = true
	for i in 4: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/zona_%s.png" % n); RenderingServer.render_loop_enabled = false
func images():
	get_window().size = Vector2i(1280, 720); RenderingServer.render_loop_enabled = false; m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	for place in maps():
		await begin(place, 7, {"weather": "sol", "allies": 7, "foes": 8}); m.hud._help_t = 0.01; var h = g.hot; var z = h.at[0]
		var o = g.nav.free_near(z + (g.base(0) - z).normalized() * (h.radius + 9.0)); at(p, o); var d = z - o; p.yaw = atan2(-d.x, -d.y); p.pitch = -0.05
		await w(40); await shot(place + "_vazia")
		for i in 3: at(g.squads[0].units.filter(func(u): return u != p)[i], g.nav.free_near(z + Vector2(i * 4 - 4, 3)))
		at(g.squads[1].units[0], g.nav.free_near(z + Vector2(2, -9))); h.lead = 0; h.level = 2.0; await w(20); await shot(place + "_azul")
		at(p, g.nav.free_near(z)); await w(20); await shot(place + "_dentro")
		if place == "mata": m.mapa.open(g, p); await w(10); await shot("mapa"); m.mapa.visible = false
