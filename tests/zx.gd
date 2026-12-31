extends Node
## Perto de uma parede ou cobertura a arma sobe em vez de atravessar; por cima de cover baixo, em janela e em quina, continua atirando.
## Conferência: godot --headless --path . --fixed-fps 60 tests/zx.tscn
## Imagens em /tmp/zx_*.png: ZX_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/zx.tscn
const Y := 60.0
var m
var bad := 0
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)
func begin(place, cls, sd := 7):
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 2, "foes": 3, "cls": cls, "map": "medio", "seed": sd, "place": place}, true); m.start("mata", cc); await w(5)
	for u in m.game.units: if u is Bot: u.set_physics_process(false)
	m.game._quiet = -1e9
func box(s, p): return m.world.box(s, p, Color(0.6, 0.55, 0.5), "madeira")
func put(p, z, st := "em pé", yaw := 0.0, pitch := 0.0, n := 40):
	p.active = true; p.alive = true; p._still(); p.velocity = Vector3.ZERO; p.supp = 0.0; p.yaw = yaw; p.pitch = pitch; p.scoped = false; if p.stance != st: p.set_stance(st)
	p.global_position = Vector3(0, Y + 0.02, z); await w(n)
func tip(p): return p.cam.global_transform * p._tip()
func fires(p):
	p.ammo = 20; p.cooldown = 0.0; p._burst = 0; p._clicked = true; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; p.touch = true; await w(4); var y = p.ammo < 20; p.touch = false; p._burst = 0; return y
func bot(): return m.game.units.filter(func(q): return q is Bot)[0]
func pose(u, p, yaw, st := "em pé", lean := 0.0, pitch := 0.0):
	u.global_position = p; u.yaw = yaw; u.stance = st; u.lean = lean; u.pitch = pitch; u.speed = 0.0; u.velocity = Vector3.ZERO; u.alive = true
	for i in 90: u._animate(1.0 / 60)
func btip(u): var g = u._body.pistol if u.pist else u._body.gun; var c = "pistol" if u.pist else u.cls; return g.global_transform * Vector3(0, Kit.BORE[c], Kit.muzzle_z(c))
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	if OS.get_environment("ZX_IMG") != "": await images(); get_tree().quit(); return
	for c in ["assault", "dmr", "support", "sniper", "pistol"]:
		if c != "pistol": await begin("mata", c); box(Vector3(60, 0.2, 60), Vector3(0, Y - 0.1, 0)); await w(2)
		else: m.player.swap(1)
		var p = m.player; var wall = box(Vector3(8, 4, 0.1), Vector3(0, Y + 2, -0.05)); await w(2)
		# a face da parede está em z = 0; o jogador olha para -z
		var log = []; var pass_ = 0; var lim = {}
		for st in ["em pé", "agachado"]:
			for aim in [false, true]:
				for i in 28:
					var d = 0.29 + i * 0.05; await put(p, d, st, 0.0, 0.0, 20); p.scoped = aim; await w(24)
					if tip(p).z < -0.001: pass_ += 1; print('   passa: ', st, aim, ' d %.2f ponta %.3f raise %.2f pull %.3f' % [d, tip(p).z, p._raise, p._pull])
					if not p.raised and not lim.has([st, aim]) and p.scoped == aim: lim[[st, aim]] = d
		ok(pass_ == 0, "%s: a ponta nunca passa a parede; deixa de erguer a (m do corpo, sem mirar/mirando) %s" % [c, lim.values().map(func(x): return snappedf(x, .01))])
		await put(p, 0.35); ok(p.raised and not await fires(p), "%s encostado: erguida e não atira" % c)
		p.scoped = true; await w(12); ok(not p.scoped, "  nem mira")
		p.yaw = PI; await w(20); ok(not p.raised and await fires(p), "  virou de costas: abaixa e atira em 0,33 s")
		await put(p, 3.0); ok(not p.raised and p._raise == 0.0 and await fires(p), "  a 3 m: normal")
		# no limite não treme
		var flips = 0; await put(p, lim.values()[0] - 0.01); var last = p.raised
		for i in 240:
			await w(1); if p.raised != last: flips += 1
			last = p.raised
		ok(flips <= 1, "  no limite da distância não treme (%d trocas em 4 s)" % flips)
		# correndo para a parede
		await put(p, 5.0); var worst = 9.0; var e = InputEventKey.new(); e.physical_keycode = KEY_W; e.pressed = true; Input.parse_input_event(e); var s = e.duplicate(); s.physical_keycode = KEY_SHIFT; Input.parse_input_event(s)
		for i in 120: await w(1); worst = minf(worst, tip(p).z)
		e = e.duplicate(); e.pressed = false; Input.parse_input_event(e); s = s.duplicate(); s.pressed = false; Input.parse_input_event(s); ok(worst > -0.02, "  correndo contra a parede: a ponta chega no máximo a %.2f m dela" % worst); await w(10)
		wall.free()
		# cover baixo, janela e quina
		var low = box(Vector3(4, 1.1, 0.4), Vector3(0, Y + 0.55, -0.2)); await put(p, 0.3); ok(not p.raised and await fires(p), "  por cima de um cover de 1,10 m: atira"); p.scoped = true; await w(20); ok(p.scoped == (c != "support") and await fires(p), "    e mira (o Support, não)")
		await put(p, 0.3, "agachado"); ok(p.raised, "  agachado atrás dele: erguida"); low.free()
		var a = box(Vector3(4, 0.95, 0.2), Vector3(0, Y + 0.475, -0.1)); var b = box(Vector3(4, 1, 0.2), Vector3(0, Y + 2.6, -0.1)); await put(p, 0.3); ok(not p.raised and await fires(p), "  em janela: atira"); a.free(); b.free()
		for k in [1.0, -1.0]:      # quina à esquerda (inclina para a direita) e à direita
			var q = box(Vector3(4, 4, 0.2), Vector3(-k * 2.0 - k * 0.0, Y + 2, -0.1)); await put(p, 0.35); p.global_position.x = -k * 0.12; await w(20); var before = p.raised; p.active = true; p.t_lean = k; await w(40)
			ok(not p.raised and await fires(p), "  quina, inclinado para a %s: atira (reto: %s)" % ["direita" if k > 0 else "esquerda", "erguida" if before else "livre"]); p.scoped = true; await w(20); ok(p.scoped == (c != "support") and await fires(p), "    e mira (o Support, não)"); p.t_lean = 0.0; q.free(); await w(20)
		await put(p, 5.0, "deitado", 0.0, -0.12); ok(not p.raised, "  deitado, apontando um pouco para baixo: o chão não ergue a arma")
		# recarga e troca de arma com a arma erguida
		wall = box(Vector3(8, 4, 0.1), Vector3(0, Y + 2, -0.05)); await put(p, 0.35); p.ammo = 1; p.spare = 5; p._reload(); await w(int(Roster.info(p.wep).reload * 60) + 10); ok(p.ammo == p.load_.mag and p.raised, "  recarrega com ela erguida"); wall.free(); await w(2)
	# o boneco que os outros veem
	for c in ["assault", "dmr", "support", "sniper"]:
		await begin("mata", "assault"); box(Vector3(60, 0.2, 60), Vector3(0, Y - 0.1, 0)); var wall = box(Vector3(8, 4, 0.1), Vector3(0, Y + 2, -0.05)); var u = bot(); u.cls = c; for n in u.get_children(): if n == u._body.body: n.free()
		u._body = Kit.soldier(u, c, Color.RED, "multicam"); await w(2); var out = 0; var lim = 9.0; var hand = 0.0
		for i in 24:
			pose(u, Vector3(0, Y, 0.40 + i * 0.05), 0.0); if btip(u).z < 0.0: out += 1
			if not u.raised: lim = minf(lim, 0.40 + i * 0.05)
		ok(out == 0 and lim < 1.3, "boneco %s em pé: a ponta nunca passa; baixa a arma a %.2f m" % [c, lim])
		for st in ["agachado", "deitado"]:
			var n = 0
			for i in 8: pose(u, Vector3(0, Y, 0.42 + i * 0.1), 0.0, st); if btip(u).z < 0.0: n += 1; print('   ', st, ' d %.2f ponta %s raised %s tuck %.1f' % [0.42 + i * 0.1, u.to_local(btip(u)), u.raised, u._tuck])
			print("  ", st, ": ponta do outro lado em ", n, " de 8")
	await maps(); print("FIM, falhas: ", bad); get_tree().quit(1 if bad else 0)

## Em todos os abrigos dos dois mapas, na posição em que o bot sai para atirar: com o alvo à vista, a arma cabe?
func maps():
	for place in ["mata", "cidade"]:
		var tot = {}; var no = {}; var clip = {}
		for sd in [1, 2]:
			await begin(place, "assault", sd); var u = bot(); var sp = u.get_world_3d().direct_space_state
			for k in m.game.nav.covers: for side in [1.0, -1.0]: for deg in [-25.0, 0.0, 25.0]:
				var n = k.n if "n" in k else (k.u if k.has("corner") else Vector2.RIGHT); var t = k.c + (n * side).rotated(deg_to_rad(deg)) * 25.0; var s = Nav.spot(k, t)
				if s.is_empty(): continue
				for i in s.peeks.size():
					var q = s.peeks[i]; if m.game.nav.is_shut(q) and not s.has("post"): continue
					var y = s.y if s.has("post") else m.world.height(q.x, q.y); var e = Vector3(t.x, m.world.height(t.x, t.y) + 1.4, t.y); var g = Vector3(q.x, y, q.y); var yaw = atan2(-(t - q).x, -(t - q).y)
					var ln = 0.0 if s.low or s.peeks.size() < 2 else (1.0 if i == 0 else -1.0); var o = g + Vector3.UP * 1.6 + Basis(Vector3.UP, yaw).x * ln * 0.38
					if not sp.intersect_ray(PhysicsRayQueryParameters3D.create(o, e, 1)).is_empty(): continue
					var kind = "posto" if s.has("post") else ("quina" if s.has("corner") else ("baixo" if s.low else "alto")); tot[kind] = tot.get(kind, 0) + 1
					var v = e - (o - Vector3.UP * 0.08); pose(u, g, yaw, "em pé", ln, atan2(v.y, Vector2(v.x, v.z).length()))
					if u.raised: no[kind] = no.get(kind, 0) + 1
					elif not sp.intersect_ray(PhysicsRayQueryParameters3D.create(g + Vector3.UP * 1.5 + u.side(1.5), btip(u), 1)).is_empty(): clip[kind] = clip.get(kind, 0) + 1
		print("  %s: posições com o alvo à vista %s; arma erguida %s; arma do boneco toca o abrigo %s" % [place, tot, no, clip])
		for kind in tot: ok(no.get(kind, 0) <= tot[kind] * 0.03, "%s, %s: atira de %d das %d" % [place, kind, tot[kind] - no.get(kind, 0), tot[kind]])

func images():
	await begin("mata", "assault"); RenderingServer.render_loop_enabled = false      # exige --fixed-fps
	for c in ["assault", "sniper", "support", "pistol"]:
		if c != "pistol": await begin("mata", c); box(Vector3(60, 0.2, 60), Vector3(0, Y - 0.1, 0)); box(Vector3(8, 1.9, 0.12), Vector3(0, Y + 0.95, -0.06))
		else: m.player.swap(1)
		await put(m.player, 2.5); await snap(c + "_longe"); await put(m.player, 0.36); await snap(c + "_perto")
	var p = m.player; m.process_mode = Node.PROCESS_MODE_DISABLED; var cam = Camera3D.new(); add_child(cam)
	var i = 0; var us = m.game.units.filter(func(q): return q is Bot)
	for c in ["assault", "sniper", "support", "pistol"]:
		var u = us[i % us.size()]; for n in u.get_children(): if n == u._body.body: n.free()
		u.cls = "sniper" if c == "pistol" else c; u._body = Kit.soldier(u, u.cls, Color.ROYAL_BLUE, "multicam"); u.pist = false; if c == "pistol": u.hold_pistol(true)
		pose(u, Vector3(-2.4 + i * 1.4, Y, 0.5), 0.0); i += 1
		if i == 4: break
	p.global_position = Vector3(20, Y, 20)
	for q in m.find_children("*", "CanvasLayer", true, false): q.visible = false
	RenderingServer.render_loop_enabled = false; cam.global_position = Vector3(1.5, Y + 1.7, 3.4); cam.look_at(Vector3(-0.4, Y + 1.1, 0.3)); cam.fov = 60; cam.make_current(); await snap("bonecos_a"); cam.global_position = Vector3(4.2, Y + 1.5, 0.9); cam.look_at(Vector3(0, Y + 1.2, 0.3)); await snap("bonecos_b")
	for u in us.slice(0, 4): pose(u, u.position, 0.0, "agachado")
	await snap("bonecos_c")
func snap(n):
	RenderingServer.render_loop_enabled = true
	for i in 3: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/zx_%s.png" % n); RenderingServer.render_loop_enabled = false; print("img ", n)
