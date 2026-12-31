extends Node
## Construções: malha dos caminhos, pisos, escadas, trincheira, colisão, sons e bots nos postos.
## Conferência: godot --headless --path . --fixed-fps 60 tests/zc.tscn
## Imagens em /tmp/zc_*.png: ZC_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/zc.tscn
var m
var bad := 0
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)
func key(k, on):
	var e = InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = on; Input.parse_input_event(e)
func ray(a, b): return get_viewport().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))
## mapa com os tipos pedidos nos pontos: procura uma semente
func open(kinds: Array, size := "medio", bots := [2, 3]):
	for s in range(1, 400):
		seed(s); var t = World.new(); t.mode = "mata"; t.map_seed = s; t._hills.seed = s; t._hills.frequency = 0.012; t._plan({"map": size, "mode": m.setup.cfg.mode})
		var hit = t.flags[1].kind == kinds[0] and (kinds.size() < 2 or t.flags[0].kind == kinds[1]); t.free()
		if hit:
			var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": bots[0], "foes": bots[1], "cls": "assault", "map": size, "seed": s}, true); m.start("mata", cc); await w(6); return s
func find(k): for b in m.world.builds: if b.kind == k: return b
func at(b, x, z): return b.to_world(Vector2(x, z))
## anda com W do ponto a na direção de b e devolve o caminho
func walk(p, b, from, to, t, y := NAN):
	var a = at(b, from.x, from.y); var g = at(b, to.x, to.y) - a
	p.place(a); if not is_nan(y): p.global_position.y = b.y0 + y + 0.1
	p.yaw = atan2(-g.x, -g.y); await w(8); key(KEY_W, true)
	for i in int(t * 60):
		await w(1)
		if p.p2().distance_to(a) > g.length(): break
	key(KEY_W, false); await w(12); return p.global_position
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	if OS.get_environment("ZC_IMG") != "": await images(); get_tree().quit(); return
	# 1. todo mapa: espelhado, postos alcançáveis, chão desenhado igual ao calculado
	var worst = 0.0; var shut = 0; var npost = 0; var asym = 0; var gap = 0.0; var few = 99
	for s in range(1, 9):
		var size = ["pequeno", "medio", "grande", "enorme"][s % 4]; var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 1, "foes": 1, "map": size, "seed": s}, true)
		m.start("mata", cc); await w(3); var wd = m.world; var nav = m.game.nav; few = mini(few, wd.builds.size())
		for i in range(-Nav.LIM + 2, Nav.LIM - 1, 1): for j in range(0, Nav.LIM - 1, 3): if nav.grid.is_point_solid(Vector2i(i, j)) != nav.grid.is_point_solid(Vector2i(-i, -j)): asym += 1
		for k in wd.posts:
			npost += 1; var g = Vector2(k.way[0].x, k.way[0].z) if not k.way.is_empty() else k.c
			var r = nav.path(wd.bases[0], g)
			if r.is_empty() or r[-1].distance_to(g) > 1.05: shut += 1; print("  posto fechado ", s, " ", k)
		for b in wd.builds: for i in 60:
			var p = b.c + Vector2(randf_range(-14, 14), randf_range(-14, 14)); var h = wd.height(p.x, p.y)
			var q = PhysicsRayQueryParameters3D.create(Vector3(p.x, h + 0.35, p.y), Vector3(p.x, h - 1, p.y), 1); var x = get_viewport().get_world_3d().direct_space_state.intersect_ray(q)
			if x and x.collider.get_meta("kind") == "chao" and p.distance_to(b.c) < Build.PAD[b.kind] - 2.5: worst = maxf(worst, absf(x.position.y - h))
			elif not x and p.distance_to(b.c) < Build.PAD[b.kind] - 2.5: gap += 1
	ok(shut == 0, "%d postos de tiro, %d sem caminho" % [npost, shut]); ok(asym == 0, "malha dos caminhos espelhada (%d diferenças)" % asym)
	ok(worst < 0.06 and gap == 0, "chão com vala: erro máximo %.3f m, %d buracos; no mínimo %d construções por mapa" % [worst, gap, few])
	# 2. jogador dentro das construções
	await open(["cabana", "trincheira"]); var p = m.player; for u in m.game.units: if u is Bot: u.set_physics_process(false)
	var b = find("cabana"); var r = await walk(p, b, Vector2(-2, -6), Vector2(-2, -2), 4); ok(b.to_local(p.p2()).y > -2.6, "entra pela porta do casarão: %s" % [b.to_local(p.p2())])
	r = await walk(p, b, Vector2(3, -6.5), Vector2(3, -2), 3); ok(b.to_local(p.p2()).y < -4.2, "não atravessa a parede da janela")
	r = await walk(p, b, Vector2(4, 3.1), Vector2(4, -2.4), 5); ok(absf(r.y - b.y0 - 2.7) < 0.1, "sobe a escada do casarão: %.2f m" % (r.y - b.y0)); ok(m.world.surface(p.p2(), r.y) == "madeira", "andar de cima soa a madeira")
	ok(absf(m.world.floor_y(p.p2(), r.y) - r.y) < 0.06, "piso calculado para os bots bate com a colisão")
	r = await walk(p, b, Vector2(4, -2.4), Vector2(4, 3.0), 5, 2.7); ok(absf(r.y - b.y0) < 0.15, "desce a escada: %.2f m" % (r.y - b.y0))
	b = find("trincheira"); r = await walk(p, b, Vector2(-12.5, -2), Vector2(-5, -2), 5); ok(absf(r.y - b.y0 + 1.3) < 0.1, "desce a rampa da trincheira: %.2f m" % (r.y - b.y0)); ok(m.world.surface(p.p2(), r.y) == "madeira", "estrado de madeira no fundo")
	r = await walk(p, b, Vector2(-5, -2), Vector2(-5, 3), 2, -1.3); ok(r.y - b.y0 < -1.2, "a parede da trincheira segura")
	r = await walk(p, b, Vector2(5, 2), Vector2(12.5, 2), 5, -1.3); ok(absf(r.y - b.y0) < 0.25, "sai pela outra rampa: %.2f m" % (r.y - b.y0))
	b = find("torre"); r = await walk(p, b, Vector2(1, 7.6), Vector2(1, 0.5), 6); ok(absf(r.y - b.y0 - 3.6) < 0.1, "sobe a torre: %.2f m" % (r.y - b.y0))
	r = await walk(p, b, Vector2(0, 0), Vector2(0, -4), 2, 3.6); ok(r.y - b.y0 > 3.5, "o parapeito segura")
	await open(["ruina"]); p = m.player; b = find("ruina"); r = await walk(p, b, Vector2(5, 4.1), Vector2(5, -1), 5); ok(absf(r.y - b.y0 - 2.7) < 0.1 and m.world.surface(p.p2(), r.y) == "concreto", "sobe a ruína: %.2f m, %s" % [r.y - b.y0, m.world.surface(p.p2(), r.y)])
	# 3. BB, cano e som
	await open(["cabana"]); p = m.player; b = find("cabana"); for u in m.game.units: if u is Bot: u.set_physics_process(false)
	var v = func(x, y, z): var q = at(b, x, z); return Vector3(q.x, b.y0 + y, q.y)
	ok(ray(v.call(3, 1.5, -8), v.call(3, 1.5, -3)).is_empty(), "BB passa pela janela"); ok(not ray(v.call(1, 1.5, -8), v.call(1, 1.5, -3)).is_empty(), "BB para na parede"); ok(not ray(v.call(2, 1, 1), v.call(2, 4, 1)).is_empty(), "BB para no assoalho"); ok(not ray(v.call(2, 9, 1), v.call(2, 4, 1)).is_empty(), "BB para no telhado")
	ok(m.sfx.blocked(v.call(1, 1.6, -2), v.call(1, 1.6, -20)) == 2, "som de fora: parede abafa"); ok(m.sfx.blocked(v.call(3, 1.6, -3), v.call(3, 1.6, -20)) == 0, "pela janela, som livre"); ok(m.sfx.blocked(v.call(2, 1.6, 1), v.call(2, 2.9, 1)) == 2, "passos no andar de cima abafados")
	p.place(at(b, 0.8, -3.4)); var g = at(b, 0.8, -9) - p.p2(); p.yaw = atan2(-g.x, -g.y); await w(20); key(KEY_W, true); await w(40); key(KEY_W, false); await w(5); var mz = b.to_local(Vector2(p.muzzle().x, p.muzzle().z)); ok(mz.y > -4.0, "o cano não atravessa a parede: %.2f" % mz.y)
	# 4. bots: sobem ao posto, ficam e descem
	for pair in [["cabana", 2.7], ["torre", 3.6], ["ruina", 2.7], ["trincheira", -1.3]]:
		await open([pair[0]] if pair[0] != "torre" else ["clareira"]); b = find(pair[0]); var u = m.game.units.filter(func(q): return q is Bot)[0]
		for q in m.game.units: if q is Bot and q != u: q.set_physics_process(false); q.global_position.y -= 0
		var k = m.game.nav.covers.filter(func(q): return q.has("post") and q.c.distance_to(b.c) < 9 and absf(q.y - b.y0 - pair[1]) < 0.1)[0]
		u.global_position = Vector3(b.c.x, 0, b.c.y) + Vector3(15, 0, 3); u.global_position.y = m.world.height(u.global_position.x, u.global_position.z); u.set_physics_process(false)
		var t = k.c + k.n * 40.0; u.cov_k = k; u.cov = Nav.spot(k, t); u._go(u.cov.hide, true); var got = -1.0; var jump = 0.0; var last = u.global_position; var through = 0
		for i in 1500:
			u._move(1.0 / 60); jump = maxf(jump, absf(u.global_position.y - last.y)); if ray(last + Vector3.UP * 1.3, u.global_position + Vector3.UP * 1.3): through += 1
			last = u.global_position
			if u._in_cover(): got = i / 60.0; break
		ok(got > 0 and through == 0 and jump < 0.62, "bot chega ao posto (%s, %+.1f m) em %.1f s, sem atravessar parede (%d), salto máximo %.2f m" % [pair[0], u.global_position.y - b.y0, got, through, jump])
		u.stance = "em pé"; u.eye = 1.6; ok(ray(u.global_position + Vector3.UP * 1.6, Vector3(t.x, m.world.height(t.x, t.y) + 1.2, t.y)).get("collider", m).get_meta("tapa", false) == false or pair[0] == "trincheira", "  em pé, a construção não tapa a vista dele")
		u._leave_cover(); through = 0; u._go(b.c + Vector2(16, 10), true)
		for i in 1500:
			u._move(1.0 / 60); if ray(last + Vector3.UP * 1.3, u.global_position + Vector3.UP * 1.3): through += 1
			last = u.global_position
			if u.dest == Vector2.INF: break
		ok(u.dest == Vector2.INF and through == 0 and absf(last.y - m.world.height(last.x, last.z)) < 0.05, "  e volta ao chão, longe dali (%d travessias)" % through)
	print("FIM, falhas: ", bad); get_tree().quit()

func shot(n):
	RenderingServer.render_loop_enabled = true
	for i in 3: await RenderingServer.frame_post_draw
	print(n, "  desenhos ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "  triângulos ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	get_viewport().get_texture().get_image().save_png("/tmp/zc_%s.png" % n); RenderingServer.render_loop_enabled = false
func images():
	RenderingServer.render_loop_enabled = false
	var cam = Camera3D.new(); add_child(cam); cam.far = 400
	for q in [["cabana", "trincheira"], ["ruina", "serraria"], ["clareira", "cabana"]]:
		await open(q); m.game.process_mode = 4; m.hud.visible = false; m.set_process(false); m.player.gun.visible = false
		for i in 2:
			var f = m.world.flags[1 - i]; var d = Vector2(9, -13).rotated(-f.turn); var y = m.world.land(f.pos.x + d.x, f.pos.y + d.y)
			m.player.place(m.world.bases[0]); cam.position = Vector3(f.pos.x + d.x, y + 5.5, f.pos.y + d.y); cam.look_at(Vector3(f.pos.x, 1.2, f.pos.y)); cam.make_current(); await w(4); await shot(q[i])
		if q[0] == "clareira":
			for k in ["casebre", "vala", "torre"]:
				var b = find(k); var d = at(b, 7, 9); cam.position = Vector3(d.x, b.y0 + 4, d.y); cam.look_at(Vector3(b.c.x, b.y0 + 1, b.c.y)); await w(4); await shot(k)
			var b = find("torre"); eye(cam, b, Vector3(0, 5.2, 0.8), Vector3(0, 4.4, -10)); await w(2); await shot("vista_torre")
		if q[0] == "cabana":
			var b = find("cabana"); eye(cam, b, Vector3(1.0, 1.6, 3.4), Vector3(4, 1.6, -2)); await w(2); await shot("dentro_terreo"); eye(cam, b, Vector3(-2, 4.3, 3), Vector3(3, 3.8, -3)); await w(2); await shot("dentro_andar")
			b = find("trincheira"); eye(cam, b, Vector3(-8, 0.3, -2), Vector3(-2, -0.4, -1.7)); await w(2); await shot("dentro_trincheira")
		if q[0] == "ruina": eye(cam, find("ruina"), Vector3(-3, 1.6, 0), Vector3(5, 2.2, -1)); await w(2); await shot("dentro_ruina")
func eye(cam, b, from, to):
	var f = at(b, from.x, from.z); var t = at(b, to.x, to.z); cam.position = Vector3(f.x, b.y0 + from.y, f.y); cam.look_at(Vector3(t.x, b.y0 + to.y, t.y))
