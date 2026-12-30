extends Node
## F3 e vento da partida: a curva do painel contra tiros reais do jogo, e imagens das telas.
var m
func w(n):
	for i in n: await get_tree().physics_frame
	for i in 3: await get_tree().process_frame
func shot(n):
	if OS.get_environment("ZH_K") != "": n += "_toque"
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png("/tmp/zh_%s.png" % n)
func ok(c, t): print("OK     " if c else "FALHA  ", t)
func _ready():
	if OS.get_environment("ZH_K") != "": get_window().content_scale_factor = float(OS.get_environment("ZH_K"))
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	m.start("estande"); m._update_active(); await w(20)
	var p = m.player
	var air = m.air
	air.zones_on = false; air.wind_speed = 3.0; air.turb = 0.0
	# disparo pelo motor do jogo (bb_manager), sem dispersão nem rajada, em três direções
	for yaw in [0.0, 0.7, -1.9]:
		air.wind_from = 60.0; air.gust = 0.0; air.refresh()
		p.yaw = yaw; p.pitch = 0.0
		var l = p.load_
		var t = Solver.run(l, air.facing(yaw), l.zero_elev, 40.0, p.eye, 0.0, -1.0, 1.0 / 120.0)
		var bar = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, l.zero_elev * 1e-3)
		var b = l.launch(air, Vector3(0, 0, air.origin_z), bar)
		b.ground_ref = l.sight_height - p.eye
		var o = b.pos
		var fw = -Basis(Vector3.UP, yaw).z
		while (b.pos - o).dot(fw) < 40.0: b.step(1.0 / 480.0)
		var dx = (b.pos - o).dot(Basis(Vector3.UP, yaw).x)
		ok(absf(dx - t.x[40]) < 0.01 and absf(b.pos.y - l.sight_height - t.y[40]) < 0.01, "direção %.1f: desvio %.3f / %.3f m, altura %.3f / %.3f m" % [yaw, dx, t.x[40], b.pos.y - l.sight_height, t.y[40]])
	p.yaw = 0.0; await w(3)
	m._toggle_hop(); await w(10); await shot("estande")
	var land = m.hop._num.land.text
	m.hop._s.value = p.load_.hop * 0.4; await w(4)
	ok(m.hop._num.land.text != land, "alcance muda com o hop: %s para %s" % [land, m.hop._num.land.text]); await shot("menos")
	m.hop._s.value = 1.0; await w(4); await shot("maximo")
	m.hop._s.value = 0.0; await w(4); await shot("zero")
	var t0 = Time.get_ticks_usec(); m.hop._simulate(); print("cálculo: %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	m.hop._s.value = m.hop._hop0; m._toggle_hop()
	# partida
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 0, "foes": 1, "cls": "dmr", "map": "medio", "seed": 7, "minutes": 40}, true)
	m.start("mata", cc); await w(10)
	var g = m.game
	var said = [0]; g.wind_changed.connect(func(): said[0] += 1)
	var v = []
	for t in [0.0, 150.0, 299.0, 305.0, 311.0, 599.0, 611.0, 1500.0]:
		g.clock = t; g._wind(); v.append(Vector2(air.wind_from, air.wind_speed)); print("  %4d s: %.2f m/s de %d graus" % [t, air.wind_speed, air.wind_from])
	ok(v[0] == v[1] and v[1] == v[2], "constante nos primeiros 5 min")
	ok(v[4] != v[2] and v[4].is_equal_approx(v[5]) and v[6] != v[5], "muda em 5 e em 10 min")
	ok(said[0] == 3, "avisos: %d" % said[0])
	# outra máquina, entrando direto em 611 s, chega ao mesmo vento
	var h = Match.new(); h.world = g.world; h.air = Air.new(); h._wind_rng.seed = g.world.map_seed; h.clock = 611.0; h._wind()
	ok(Vector2(h.air.wind_from, h.air.wind_speed).is_equal_approx(v[6]), "igual em outra máquina"); h.free()
	g.clock = 3.0; g._wind(); m._toggle_hop(); await w(10); await shot("partida")
	get_tree().quit()
