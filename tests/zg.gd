extends Node
## Agachado atrás do cover, nada do corpo aparece para quem está de pé do outro lado. Confere todos os covers dos dois mapas.
## Conferência: godot --headless --path . --fixed-fps 60 tests/zg.tscn
## Imagens em /tmp/zg_*.png: ZG_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/zg.tscn
var m
var bad := 0
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)
func ray(a, b): return get_viewport().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))
func open(place, sd, cls := "assault"):
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 1, "foes": 1, "cls": cls, "map": "medio", "seed": sd, "place": place}, true); m.start("mata", cc); await w(4)
	for u in m.game.units: if u is Bot: u.set_physics_process(false)
## vértices visíveis do corpo de um bot, em coordenadas do mundo
func verts(u):
	var o = []
	for mi in u.find_children("*", "MeshInstance3D", true, false):
		if not mi.is_visible_in_tree(): continue
		for s in mi.mesh.get_surface_count():
			for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]: o.append(mi.global_transform * v)
	return o
func crouch(u):
	u.lean = 0.0; u.speed = 0.0; u.velocity = Vector3.ZERO; u.stance = "agachado"; u.pitch = 0.0
	for i in 60: u._animate(1.0 / 60)
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	if OS.get_environment("ZG_IMG") != "": await images(); get_tree().quit(); return
	# 1. o desenho, a área de acerto e os olhos, agachado
	for fit in ["", "ghillie"]:
		await open("mata", 3); var u = m.game.units.filter(func(q): return q is Bot)[0]
		if fit != "":
			for n in u._body.body.get_parent().get_children(): if n == u._body.body: n.free()
			u._body = Kit.soldier(u, "sniper", Color.RED, Wear.GHILLIES.keys()[0])
		crouch(u); var top = 0.0; var low = 9.0; var front = 0.0; var back = 0.0
		for v in verts(u):
			var q = u.to_local(v); top = maxf(top, q.y); low = minf(low, q.y); back = maxf(back, q.z); if q.y > 0.7: front = minf(front, q.z)
		ok(top <= 1.02, "%s agachado: topo %.2f m, pés %.2f, frente %.2f, costas %.2f" % [fit if fit else "farda", top, low, front, back])
		ok(absf(u._cap.height - top) < 0.05, "  área de acerto até %.2f m; olhos a %.2f m" % [u._cap.height, u.eye])
	var p = m.player; p.stance = "em pé"; p.set_stance("agachado"); ok(p.shape.height <= 1.02 and is_equal_approx(p.EYE["agachado"], Bot.EYE["agachado"]), "jogador agachado: %.2f m, olhos a %.2f m, como o bot" % [p.shape.height, p.EYE["agachado"]])
	# 2. todos os covers baixos: quem está de pé a 12, 25 e 45 m, de frente e a 20 graus, no mesmo nível
	for place in (["mata", "cidade", "fabrica"] if OS.get_environment("ZG_MAPA") == "" else [OS.get_environment("ZG_MAPA")]):
		var tot = {}; var see = {}; var hit = {}; var tops = {}
		for sd in [1, 2, 3, 4]:
			await open(place, sd); var u = m.game.units.filter(func(q): return q is Bot)[0]; crouch(u)
			var vs = verts(u).map(func(v): return u.to_local(v)).filter(func(v): return v.y > 0.6); vs.sort_custom(func(a, b): return a.y > b.y); vs = vs.slice(0, 400).filter(func(v): return true)
			for k in m.game.nav.covers.filter(func(q): return q.has("post")):      # janelas, parapeitos e trincheiras, vistos do mesmo nível
				for d in [6.0, 12.0, 25.0]:
					var g = Vector3(k.c.x, k.y, k.c.y); var t = k.c + k.n * d; var e = Vector3(t.x, maxf(k.y, m.world.height(k.c.x, k.c.y) if not k.both else k.y + Build.DEPTH) + 1.6, t.y)
					if not Vault.room(get_viewport().get_world_3d().direct_space_state, e - Vector3.UP * 1.2, 1.6): continue
					var kind = "posto da trincheira" if k.both else "janela ou parapeito"; tot[kind] = tot.get(kind, 0) + 1; var bs = Basis(Vector3.UP, atan2(-k.n.x, -k.n.y)); var n = 0
					for i in range(0, vs.size(), 7): if ray(e, g + bs * vs[i]).is_empty(): n += 1
					if n: see[kind] = see.get(kind, 0) + 1
			for k in m.game.nav.covers:
				if not k.low or k.has("post"): continue
				for side in [1.0, -1.0]:
					for deg in [-20.0, 0.0, 20.0]: for d in [12.0, 25.0, 45.0]:
						var t = k.c + (k.n * side).rotated(deg_to_rad(deg)) * d; var s = Nav.spot(k, t)
						if s.is_empty() or m.game.nav.is_shut(s.hide): continue
						var g = Vector3(s.hide.x, m.world.height(s.hide.x, s.hide.y), s.hide.y); var e = Vector3(t.x, g.y + 1.6, t.y)
						if place != "mata" and not Vault.room(get_viewport().get_world_3d().direct_space_state, e - Vector3.UP * 1.2, 1.6): continue
						# só vale se o próprio cover está entre os dois: raio na altura do joelho
						var f = ray(e, g + Vector3.UP * 0.35)
						if f.is_empty() or Vector2(f.position.x, f.position.z).distance_to(k.c) > k.half.length() + 0.1: continue
						var kind = name_of(k, place); tot[kind] = tot.get(kind, 0) + 1
						var bs = Basis(Vector3.UP, atan2(-(t - s.hide).x, -(t - s.hide).y)); var n = 0
						for i in range(0, vs.size(), 7): if ray(e, g + bs * vs[i]).is_empty(): n += 1
						if n: see[kind] = see.get(kind, 0) + 1
						if ray(e, g + Vector3.UP * (u._cap.height - 0.02)).is_empty(): hit[kind] = hit.get(kind, 0) + 1
						var c3 = Vector3(k.c.x, g.y, k.c.y); var r = ray(c3 + Vector3.UP * 2.0, c3); if r: tops[kind] = [minf(tops.get(kind, [9, 0])[0], r.position.y - g.y), maxf(tops.get(kind, [9, 0])[1], r.position.y - g.y)]
		for kind in tot:
			ok(see.get(kind, 0) <= tot[kind] * 0.02, "%s, %s: %d situações; corpo à vista em %d, acertável em %d; altura %.2f a %.2f m" % [place, kind, tot[kind], see.get(kind, 0), hit.get(kind, 0), tops.get(kind, [0, 0])[0], tops.get(kind, [0, 0])[1]])
	print("FIM, falhas: ", bad); get_tree().quit()
func name_of(k, place):
	if place != "mata":
		for q in m.world.city._props: if q.p.distance_to(k.c) < 0.05: return q.kind + (" (ponta)" if k.half.x < k.half.y else "")
		return "outro"
	return "tora" if absf(k.half.y - 0.25) > 0.01 else "sacos"
## conta os pontos do corpo na tela, com o bot pintado de uma cor só: pega diferença entre o desenho e a colisão Só acima de uns 40 cm: por baixo de um carro se vê mesmo.
func images():
	get_tree().physics_interpolation = false      # senão a câmera e o bot aparecem a caminho do lugar
	var sv = SubViewport.new(); sv.size = Vector2i(640, 480); sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS; add_child(sv); sv.world_3d = get_viewport().world_3d; get_viewport().disable_3d = true      # tela própria: a do jogo muda de tamanho e de câmera
	var cam = Camera3D.new(); sv.add_child(cam); cam.near = 0.05; var pink = StandardMaterial3D.new(); pink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; pink.albedo_color = Color(1, 0, 1); pink.disable_fog = true
	var shot = func(e, at, fov, file):
		RenderingServer.render_loop_enabled = true; m.process_mode = Node.PROCESS_MODE_DISABLED
		cam.global_position = e; cam.look_at(at); cam.fov = fov; cam.make_current(); await get_tree().process_frame; await get_tree().process_frame; await RenderingServer.frame_post_draw
		var im = sv.get_texture().get_image(); if file: im.save_png(file)
		RenderingServer.render_loop_enabled = false; m.process_mode = Node.PROCESS_MODE_INHERIT      # exige --fixed-fps
		return im
	var count = func(e, g):
		var im = await shot.call(e, g + Vector3.UP * 0.9, 13.0, ""); im.convert(Image.FORMAT_RGB8); var px = im.get_data(); var n = 0
		for i in range(0, 640 * 350 * 3, 6): if px[i] > 220 and px[i + 1] < 60 and px[i + 2] > 220: n += 1
		return n
	for place in (["mata", "cidade", "fabrica"] if OS.get_environment("ZG_MAPA") == "" else [OS.get_environment("ZG_MAPA")]):
		var done = {}; var seen = {}
		for sd in [1, 2]:
			await open(place, sd); m.hud.visible = false; var u = m.game.units.filter(func(q): return q is Bot)[0]; m.player.visible = false
			for q in m.find_children("*", "CanvasLayer", true, false): q.visible = false
			for k in m.game.nav.covers:
				if not k.low or k.has("post"): continue
				var kind = name_of(k, place); if done.get(kind, 0) >= 10 * sd: continue
				var t = k.c + k.n.rotated(randf_range(-0.35, 0.35)) * 9.0; var s = Nav.spot(k, t); if s.is_empty() or m.game.nav.is_shut(s.hide): continue
				var g = Vector3(s.hide.x, m.world.height(s.hide.x, s.hide.y), s.hide.y); var e = Vector3(t.x, g.y + 1.6, t.y)
				if not Vault.room(get_viewport().get_world_3d().direct_space_state, e - Vector3.UP * 1.2, 1.6): continue      # ponto de vista dentro de uma parede
				var f = ray(e, g + Vector3.UP * 0.35); if f.is_empty() or Vector2(f.position.x, f.position.z).distance_to(k.c) > k.half.length() + 0.1: continue
				u.global_position = g; u.yaw = atan2(-(t - s.hide).x, -(t - s.hide).y); crouch(u); u.visible = true
				var first = not done.has(kind)
				if first: await shot.call(e, g + Vector3.UP * 0.9, 20.0, "/tmp/zg_%s_%s.png" % [place, kind.replace(" ", "_")])
				for mi in u.find_children("*", "MeshInstance3D", true, false):      # sem as pernas: por baixo de um carro, os pés aparecem mesmo
					mi.set_meta("mo", mi.material_override); mi.material_override = pink if not u._body.legs.any(func(l): return l[0].is_ancestor_of(mi)) else null
				var n = await count.call(e, g)
				if first:                    # controle: em pé, tem de aparecer
					u.stance = "em pé"; for i in 60: u._animate(1.0 / 60)
					ok(await count.call(e, g) > 200, "  controle, %s: em pé aparece" % kind); crouch(u)
				for mi in u.find_children("*", "MeshInstance3D", true, false): mi.material_override = mi.get_meta("mo")
				if n > 3 and not seen.has(kind): print("  à vista: ", kind, " ", n, " pontos"); await shot.call(e, g + Vector3.UP * 0.9, 13.0, "/tmp/zg_falha_%s.png" % kind.replace(" ", "_"))
				done[kind] = done.get(kind, 0) + 1; if n > 3: seen[kind] = seen.get(kind, 0) + 1
		for kind in done: ok(not seen.has(kind), "na tela, %s, %s: %d de %d com algo do corpo à vista" % [place, kind, seen.get(kind, 0), done[kind]])
	# a pose, de lado e de frente
	await open("cidade", 1); var u = m.game.units.filter(func(q): return q is Bot)[0]; for q in m.find_children("*", "CanvasLayer", true, false): q.visible = false
	var o = m.game.base(0); u.global_position = Vector3(o.x, 0, o.y); u.yaw = 0.0; crouch(u)
	for q in [["lado", Vector3(3, 0.9, 0)], ["frente", Vector3(0.8, 1.0, -3)], ["tras", Vector3(-1.5, 1.4, 2.6)]]: await shot.call(u.global_position + q[1], u.global_position + Vector3.UP * 0.5, 40.0, "/tmp/zg_pose_%s.png" % q[0])
	print("FIM, falhas: ", bad)
