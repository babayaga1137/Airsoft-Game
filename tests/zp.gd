extends Node
## Passos por piso, arbustos (som e desvio) e UAV.
## Conferência: godot --headless --path . --fixed-fps 60 tests/zp.tscn
## Imagens em /tmp/zp_*.png: ZP_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/zp.tscn
var m
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t): print("OK     " if c else "FALHA  ", t)
func key(k, on):
	var e = InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = on; Input.parse_input_event(e)
func shot(n):
	RenderingServer.render_loop_enabled = true       # desenha só o que vai ser gravado; precisa de --fixed-fps
	for i in 3: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/zp_%s.png" % n); RenderingServer.render_loop_enabled = false
var heard := []
func grab(): 
	for q in m.sfx._queue: if not q in heard: heard.append(q)
func walk(p, from, yaw, t, keys := [KEY_W]):
	heard.clear(); p.place(from); p.yaw = yaw; await w(2); m.sfx._queue.clear()
	for k in keys: key(k, true)
	for i in int(t * 60): await w(1); grab()
	for k in keys: key(k, false)
	await w(3)
	return heard.map(func(q): return q[1].rstrip("0123456789"))
func _ready():
	if OS.get_environment("ZP_IMG") != "": await images(); get_tree().quit(); return
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false; m.start("estande"); m._update_active(); await w(10)
	var p = m.player; m.sfx.set_process(false)      # a fila de sons fica parada para ser lida
	# 1. passos no estande: um trecho de cada piso
	var r = await walk(p, Vector2(-1.5, 76), -PI / 2, 5.0); print("  estande: ", r)
	for k in ["passo_concreto", "passo_brita", "passo_madeira", "passo_metal"]: ok(k in r, "estande toca " + k)
	r = await walk(p, Vector2(13.0, 75.8), -PI / 2, 1.5); ok("moita" in r, "andar na moita farfalha: %s" % [r])
	r = await walk(p, Vector2(14.8, 75.8), -PI / 2, 1.0, []); ok(r.is_empty(), "parado na moita, silêncio")
	r = await walk(p, Vector2(-30, 60), 0.0, 3.0); var a = r.size(); var va = heard[0][3]
	r = await walk(p, Vector2(-30, 60), 0.0, 3.0, [KEY_W, KEY_SHIFT]); ok(r.size() > a and heard[-1][3] > va + 3, "correndo: %d passos contra %d em 3 s, %+.1f dB" % [r.size(), a, heard[-1][3] - va])
	p.set_stance("agachado"); r = await walk(p, Vector2(-30, 60), 0.0, 3.0); ok(r.size() < a and heard[-1][3] < va - 4, "agachado: %d passos, %+.1f dB" % [r.size(), heard[-1][3] - va]); p.set_stance("em pé")
	# 2. desvio: motor real, em toda distância e fase, com a mesma réplica e BBs de pesos diferentes
	for c in m.world.get_children(): if c is StaticBody3D and c.get_meta("kind", "") != "chao": c.collision_layer = 0
	m.air.wind_speed = 0.0; m.air.gust = 0.0; m.air.gravity = 0.0; m.air.refresh(); m.bbs.leaves.clear()
	for i in 12: m.bbs.add_leaf(Vector3(i * 6.0 - 33.0, 30.0, 50.0 - i * 0.37), 0.8)
	var touched = {}; m.bbs.impact.connect(func(i): if i.kind == "folhagem": touched[i.shot] = i.shot.bb.vel.normalized())
	var med = {}
	for g in [0.20, 0.25, 0.28, 0.35, 0.40, 0.48]:
		var l = Loadout.new(); Roster.apply(l, "dmr"); l.mass_g = g; l.disp = 0.0; l.set_hop(0.0); touched.clear(); var n = 0
		for rep in 10:
			for i in 12: m.bbs.fire(l, Vector3(i * 6.0 - 33.0 + randf_range(-.4, .4), 30.0 + randf_range(-.3, .3), 68.0 + randf()), Basis(), null, i % 2 == 0, 0.0); n += 1
			await w(20); 
		var ang = touched.values().map(func(v): return rad_to_deg(Vector3(0, 0, -1).angle_to(Vector3(v.x, v.y, v.z)))); ang.sort()
		med[g] = ang[ang.size() / 2]; ok(touched.size() == n and ang[0] > 0.3, "%.2f g: %d de %d BBs desviadas, mediana %.1f graus (de %.1f a %.1f)" % [g, touched.size(), n, med[g], ang[0], ang[-1]]); m.bbs.shots.clear()
	var v = med.values(); ok(range(1, v.size()).all(func(i): return v[i] < v[i - 1]), "quanto mais leve, mais desvia")
	# a mesma BB em outra máquina (passo de bot, 30 Hz, estado arredondado pela rede) desvia igual
	var l2 = Roster.make("assault", m.air); var worst = 0.0; m.bbs.clear(); m.bbs.add_leaf(Vector3(0, 30, 45), 0.9); var dirs = {}
	m.bbs.impact.connect(func(i): if i.kind == "folhagem": dirs[i.shot] = i.shot.bb.vel.normalized())
	for i in 20:
		var s = m.bbs.fire(l2, Vector3(randf_range(-.5, .5), 30, 70), Basis(), null, true, 0.0)
		var q = func(x, k): return (x * k).round() / k
		var s2 = m.bbs.spawn(l2, "assault", q.call(s.muzzle, 108.0), q.call(s.bb.vel, 200.0), q.call(s.bb.omega, 4.0), null, 0.0, 0.08, s.leaf_seed, "x"); await w(24)
		worst = maxf(worst, rad_to_deg(dirs[s].angle_to(dirs[s2])))
	ok(worst < 1.0, "em duas máquinas a direção final difere no máximo %.2f graus" % worst)
	m.air.gravity = 9.81; m.air.refresh()
	# parede antes do arbusto segura a BB
	m.bbs.clear(); m.bbs.add_leaf(Vector3(0, 30, 50), 0.8); var wall = m.world.box(Vector3(4, 4, 0.2), Vector3(0, 30, 51.5), Color.WHITE, "madeira"); await w(2); touched.clear(); m.bbs.fire(l2, Vector3(0, 30, 70), Basis(), null, true, 0.0); await w(30); ok(touched.is_empty(), "parede antes da moita: não toca a folhagem"); wall.free()
	# 3. partida: pisos e UAV
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 2, "foes": 3, "cls": "assault", "map": "medio", "seed": 7}, true); m.start("mata", cc); await w(10); p = m.player
	var g = m.game; var seen = {}
	for x in range(-150, 151, 3): for z in range(-150, 151, 3): var k = m.world.surface(Vector2(x, z)); seen[k] = seen.get(k, 0) + 1
	var tot = 0; for k in seen: tot += seen[k]
	print("  pisos do mapa (%): ", seen.keys().map(func(k): return "%s %.1f" % [k, 100.0 * seen[k] / tot]))
	for u in g.units: if u is Bot: u.set_physics_process(false)
	var times = []; g.uav_called.connect(func(): times.append(snappedf(g.clock, .01)))
	g._quiet = 0.0; var t0 = g.clock
	while g.clock < t0 + 41: await w(1)
	ok(times.size() == 2 and absf(times[0] - t0 - 20) < .1 and absf(times[1] - times[0] - 20) < .1, "sem confronto: UAV em %s s" % [times.map(func(t): return snappedf(t - t0, .1))])
	ok(absf(g.uav_until - times[-1] - 1.0) < .03, "dura 1 s")
	var f = g.squads[1].units[0]; times.clear()
	while g._quiet < 15: await w(1)
	m.bbs.fire(p.load_, p.muzzle(), Basis.looking_at(Vector3.UP + Vector3(.1, 0, 0)), p, true, 0.0); await w(2); ok(g._quiet > 14.9, "tiro para o alto não conta")
	f.global_position = p.global_position + Vector3(0, 0, -30); await w(2)
	m.bbs.fire(p.load_, p.muzzle(), Basis(), p, true, 0.0); await w(2); ok(g._quiet < 0.2, "tiro num adversário zera a contagem")
	print("FIM"); get_tree().quit()

func images():
	RenderingServer.render_loop_enabled = false
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 2, "foes": 3, "cls": "assault", "map": "medio", "seed": 7}, true); m.start("mata", cc); await w(10); var p = m.player; var g = m.game
	for u in g.units: if u is Bot: u.set_physics_process(false)
	p.place(m.world.bases[0]); p.yaw = g.facing(0); p.pitch = -0.35; await w(20); await shot("base"); g.uav(); await w(2); await shot("uav"); await w(9); await shot("uav2"); await w(60); await shot("depois")
	for i in 2:
		var fl = m.world.flags[i]; p.place(fl.pos + Vector2(0, 11)); p.yaw = 0; p.pitch = -0.4; await w(25); await shot("ponto_%s_%s" % [i, fl.kind])
	for s in [3, 4, 9]:
		cc.seed = s; m.start("mata", cc); await w(10); m.game.process_mode = 4; for i in 2: var fl = m.world.flags[i]; m.player.place(fl.pos + Vector2(0, 11)); m.player.yaw = 0; m.player.pitch = -0.4; await w(25); await shot("ponto_%d%s_%s" % [s, i, fl.kind])
	m.start("estande"); await w(10); p = m.player; p.place(Vector2(3, 79)); p.yaw = -0.6; p.pitch = -0.2; await w(25); await shot("estande")
