extends Node
## Recarga de cada arma: mãos, carregador e peças, em primeira pessoa e no boneco.
## Conferência: godot --headless --path . --fixed-fps 60 tests/zd.tscn
## Imagens em /tmp/zd_*.png: ZD_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/zd.tscn
## Sala (duas máquinas no mesmo processo): ZD_SALA=1, sem --fixed-fps
## Quadros de cada recarga em /tmp/zd_filme_*/, 30 por segundo: ZD_FILME=1, com xvfb como acima
## (ZD_ARMA=assault, dmr, support, sniper ou pistol faz só uma)
class Pipe:
	extends RefCounted
	var other: Net; var mine := ""
	func send(_to, data, _rel): other._event.call_deferred(["msg", mine, data])
	func host(_c): pass
	func join(_c): pass
	func close(): pass
	func people(_a, _b): pass
	func place(_s): return "0"
const Y := 60.0
const ALL := ["assault", "dmr", "support", "sniper", "pistol"]
var m
var bad := 0
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)
func begin(cls):
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 2, "foes": 3, "cls": "sniper" if cls == "pistol" else cls, "map": "medio", "seed": 7, "place": "mata"}, true); m.start("mata", cc); await w(5)
	for u in m.game.units: if u is Bot: u.set_physics_process(false)
	m.game._quiet = -1e9; box(Vector3(60, 0.2, 60), Vector3(0, Y - 0.1, 0)); if cls == "pistol": m.player.swap(1)
	var p = m.player; p.active = true; p._still(); p.velocity = Vector3.ZERO; p.yaw = 0.0; p.pitch = 0.0; p.global_position = Vector3(0, Y + 0.02, 8); await w(50)
func box(s, p): return m.world.box(s, p, Color(0.6, 0.55, 0.5), "madeira")
func arms(): var e = OS.get_environment("ZD_ARMA"); return ALL if e == "" else [e]
## um boneco parado com a arma pedida
func man(c, i, fit := "multicam"):
	var u = m.game.units.filter(func(q): return q is Bot)[i]; for n in u.get_children(): if n == u._body.body: n.free()
	u.cls = "sniper" if c == "pistol" else c; u._body = Kit.soldier(u, u.cls, Color.ROYAL_BLUE, fit); u.pist = false; u._bent = false; u._re = Recarga.new(); if c == "pistol": u.hold_pistol(true)
	u.pitch = 0.0; u.yaw = 0.0; u.speed = 0.0; u.velocity = Vector3.ZERO; u.alive = true; u.lean = 0.0; u.reload_t = 0.0; return u
func pose(u, st, f, d):
	u.stance = st; u._reload_d = d; u.reload_t = (1.0 - f) * d
	for i in (70 if u._re.w == 0.0 else 1): u._animate(1.0 / 60)
func gun(u): return u._body.pistol if u.pist else u._body.gun
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	if OS.get_environment("ZD_FILME") != "": await film(); get_tree().quit(); return
	if OS.get_environment("ZD_IMG") != "": await images(); get_tree().quit(); return
	if OS.get_environment("ZD_SALA") != "": await room(); print("FIM, falhas: ", bad); get_tree().quit(1 if bad else 0); return
	for c in arms():
		await begin(c); var p = m.player; var d = Roster.info(c).reload; var mag = p.model.get_node("mag")
		# 1. primeira pessoa
		var rest_l = p.arms.left.transform; p.ammo = 1; p.spare = 4; p._reload(); var n = 0; var far = 0.0; var jump = 0.0; var seen = 0; var last = p.gun.transform * p.arms.hand_l; var gone = false; var slid = 0.0; var held = 0.0
		while p.reload_t > 0.0 and n < 600:
			await w(1); n += 1; var h = p._re.left; jump = maxf(jump, h.distance_to(last)); last = h; far = maxf(far, mag.position.length()); var sc = p.cam.unproject_position(p.cam.global_transform * h)
			if Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).has_point(sc) and h.z < 0: seen += 1
			if p.cam.unproject_position(p.cam.global_transform * p.gun.transform * (mag.position + Recarga.GRAB[c].mag)).y > get_viewport().get_visible_rect().size.y or not mag.visible: gone = true
			for k in ["slide", "bolt", "lid"]: if p.model.has_node(k): slid = maxf(slid, maxf(p.model.get_node(k).position.z - (Kit.LID_AT.z if k == "lid" else 0.0), -p.model.get_node(k).rotation.x))
			if p._re.f > Recarga.SPEC[c].hold[0] and p._re.f < Recarga.SPEC[c].hold[1]: held = maxf(held, (p.gun.transform * (mag.position + Recarga.GRAB[c].mag)).distance_to(h))
		ok(absf(n / 60.0 - d) < 0.05 and p.ammo == p.load_.mag and p.spare == 3, "%s: %.2f s (Roster %.1f), carregador cheio" % [c, n / 60.0, d])
		ok(far > 0.25 and gone and held < 0.002, "  o carregador sai da tela na mão e volta (%.2f m; folga da mão %.4f)" % [far, held]); ok(jump < 0.06, "  a mão não salta: até %.3f m por quadro; à vista em %d%% do tempo" % [jump, 100 * seen / n]); ok(slid > 0.03 or c == "assault", "  peça móvel: %.2f" % slid)
		await w(20); ok(mag.position == Vector3.ZERO and p.arms.left.transform == rest_l and p.gun.position.distance_to(p.HIP) < 0.01 and p.gun.rotation.length() < 0.01, "  no fim, tudo no lugar")
		# sons: cada gesto uma vez, na hora do movimento; interrompida, cala-se; recomeça do primeiro
		var snd = m.sfx; snd.set_process(false); var plan = Recarga.SOUND[c]; p.spare = 4; p.ammo = 1; p.reload_t = 0.0; await w(3); snd._queue.clear(); p._reload(); var t0 = snd._t; var got = []; var k0 = 0
		while p.reload_t > 0.0:
			await w(1); k0 += 1
			for q in snd._queue: if q[1].begins_with("re_"): got.append([q[1].substr(3), k0 / 60.0, q[3]])
			snd._queue.clear()
		var late = 0.0; for i in mini(got.size(), plan.size()): late = maxf(late, absf(got[i][1] - plan[i][0] * d))
		ok(got.map(func(q): return q[0]) == plan.map(func(q): return q[1]) and late < 0.04, "  %d sons, em ordem, no máximo %.3f s fora do movimento; %.0f dB" % [got.size(), late, got[0][2] if got else 0.0])
		p.ammo = 1; p.spare = 4; p._reload(); await w(int(d * 60 * (plan[1][0] + 0.02))); snd._queue.clear(); p.reload_t = 0.0; await w(int(d * 60)); var after = snd._queue.size(); p._reload(); await w(int(d * 60 * plan[0][0]) + 3); ok(after == 0 and snd._queue.any(func(q): return q[1] == "re_" + plan[0][1]), "  interrompida: cala-se, e a próxima começa do primeiro som"); p.reload_t = 0.0; await w(20)
		var bz = man(c, 1); for dist in [3.0, 60.0]:
			bz.global_position = p.global_position + Vector3(0, 0, -dist); snd._queue.clear(); bz._reload_d = d; bz.reload_t = d; var n1 = 0; var db = -99.0
			for i in int(d * 60) + 2:
				bz.reload_t = maxf(0.0, d - (i + 1) / 60.0); bz._animate(1.0 / 60); for q in snd._queue: if q[1].begins_with("re_"): n1 += 1; db = maxf(db, q[3])
				snd._queue.clear()
			ok(n1 == plan.size() if dist < 10 else db < -50.0, "  boneco a %d m: %d sons, até %.0f dB" % [dist, n1, db])
		bz.reload_t = 0.0; bz._animate(1.0 / 60); bz.global_position = Vector3(20, Y, 20); snd.set_process(true)
		# 2. interrompida: volta ao lugar
		p.ammo = 1; p._reload(); await w(int(d * 60 * 0.4)); p.reload_t = 0.0; await w(20); ok(mag.position == Vector3.ZERO and mag.visible and p.arms.left.transform == rest_l and p.ammo == 1, "  interrompida: volta ao lugar, sem munição nova")
		# 3. mirando: sai da mira e volta a ela
		if p.optic != "none": p.scoped = true; await w(40); p.ammo = 1; p._reload(); await w(int(d * 30)); var off = p.gun.position.distance_to(p.aim_pos()); await w(int(d * 30) + 40); ok(p.scoped and off > 0.1 and p.gun.position.distance_to(p.aim_pos()) < 0.01, "  mirando: a arma sai da mira (%.2f m) e volta" % off); p.scoped = false
		# 4. perto da parede, em todas as distâncias: a ponta não passa
		var wall = box(Vector3(8, 4, 0.1), Vector3(0, Y + 2, -0.05)); var worst = 9.0; var up = 0
		for i in 10:
			p._still(); p.velocity = Vector3.ZERO; p.global_position = Vector3(0, Y + 0.02, 0.32 + i * 0.12); await w(30); p.ammo = 1; p.spare = 5; p._reload()
			for k in int(d * 60): await w(1); worst = minf(worst, (p.cam.global_transform * p._tip()).z); up += int(p.raised)
		ok(worst > -0.001 and up > 0, "  recarregando perto da parede: a ponta fica a %.3f m dela" % worst); wall.free()
		# 5. agachado e no pulo sobre um muro
		p.global_position = Vector3(0, Y + 0.02, 1.0); await w(20); var low = box(Vector3(4, 0.8, 0.3), Vector3(0, Y + 0.4, -0.1)); await w(3); p.spare = 5; p.ammo = 1; p._reload(); await w(6); p.jump(); var v = not p._vault.is_empty(); await w(int(d * 60) + 5); ok(v and p.ammo == p.load_.mag, "  recarrega durante o vault"); low.free()
		# 6. boneco
		var u = man(c, 0); u.global_position = Vector3(4, Y, 4)
		for st in ["em pé", "agachado", "deitado"]:
			u.reload_t = 0.0; u._re.w = 0.0; u.stance = st; for i in 90: u._animate(1.0 / 60)
			var a = u._body.arm; var h0 = a.global_transform * Kit.LIMB[1][2]; var g0 = gun(u).global_transform; var top = 0.0; var low_y = 9.0; var tear = 0.0; var step = 0.0; var prev = h0; var dt = 0.0
			for i in 121:
				u._reload_d = d; u.reload_t = maxf(1e-4, d * (1.0 - i / 120.0)); u._animate(1.0 / 60); var x = u._body.bent[1].get_child(1).global_transform * Kit.LIMB[1][2]; var want = u._body.arms.get_child(0).global_transform * u._re.left
				tear = maxf(tear, x.distance_to(want)); step = maxf(step, x.distance_to(prev)); prev = x
				if i == 0: dt = x.distance_to(h0) + gun(u).global_transform.origin.distance_to(g0.origin)
				for v3 in verts(u, st == "agachado" and i % 6 == 0 or st == "deitado" and i % 12 == 0): top = maxf(top, v3.y - Y); low_y = minf(low_y, v3.y - Y)
			u.reload_t = 0.0; for i in 12: u._animate(1.0 / 60)
			ok(tear < 0.03 and step < 0.13 and dt < 0.01, "  boneco %s: a mão alcança tudo (falta até %.3f m), maior passo %.3f, começo %.4f" % [st, tear, step, dt])
			ok(u._body.arm.visible and u._body.arm_r.visible and not u._body.bent[0].visible and gun(u).get_node("mag").position == Vector3.ZERO, "    no fim, tudo no lugar")
			if st != "em pé": ok(top <= 1.03, "    recarregando, o topo fica a %.2f m; o mais baixo a %.2f m" % [top, low_y])
		# 7. marionete: só com o aviso da rede
		u.puppet = true; u.buf.clear(); u.reloading = true; u.stance = "em pé"; for i in int(d * 30): u._animate(1.0 / 60)
		var mid = u._re.f; var bent = u._bent; for i in int(d * 40): u._animate(1.0 / 60)
		var end = u._re.f; u.reloading = false; for i in 12: u._animate(1.0 / 60)
		ok(absf(mid - 0.5) < 0.03 and bent and end == 1.0 and not u._bent, "  marionete: na metade %.2f, no fim %.1f, solta" % [mid, end]); u.puppet = false
		# 8. atingido no meio da recarga
		u.reload_t = d * 0.5; u._reload_d = d; for i in 5: u._animate(1.0 / 60)
		u.fall(null); u._animate(1.0 / 60); ok(u._body.up.visible and not u._body.arm.visible and not u._body.bent[1].visible and u._body.arm_r.visible, "  atingido recarregando: só a mão levantada")
	print("FIM, falhas: ", bad); get_tree().quit(1 if bad else 0)
func verts(u, on):
	var o = []
	if not on: return o
	for mi in u.find_children("*", "MeshInstance3D", true, false):
		if mi.is_visible_in_tree(): var b = mi.global_transform * mi.get_aabb(); if b.end.y - Y > 0.95 or b.position.y < Y: for q in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]: o.append(mi.global_transform * q)
	return o

func make():
	var v = SubViewport.new(); v.own_world_3d = true; v.size = Vector2i(320, 200); add_child(v); var x = load("res://main.tscn").instantiate(); v.add_child(x); x.menu.visible = false; return x
func room():
	m.queue_free(); await w(3); var a = make(); var b = make(); await w(5)
	var pa = Pipe.new(); var pb = Pipe.new(); pa.other = b.net; pa.mine = "host"; pb.other = a.net; pb.mine = "amigo"; a.net._js = pa; b.net._js = pb
	var cc = a.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 1, "foes": 2, "cls": "assault", "map": "pequeno", "mode": "dominio"}, true)
	a.net.create("A", cc); b.net.cfg = cc.duplicate(); b.net.enter(a.net.code, "B"); b.net._event(["open", "host", ""]); await w(5)
	a._begin_net(a.net.launch(cc, a.air)); await w(90); var ga = a.game; var gb = b.game
	for u in ga.units: if u is Bot and not u.puppet: u.set_physics_process(false)
	for who in ["amigo", "host"]:
		var p = gb.player if who == "amigo" else ga.player; var seen = ga.peers.amigo if who == "amigo" else gb.units[ga.player.id]; var d = Roster.info(p.wep).reload; p.ammo = 1; p._reload(); var first = -1.0; var mid = 0.0; var t = 0.0
		while t < d + 0.6:
			await w(1); t += 1.0 / Engine.physics_ticks_per_second; if seen._bent and first < 0.0: first = t
			if seen._bent: mid = maxf(mid, seen._body.gun.get_node("mag").position.length())
		ok(first > 0.0 and first < 0.35 and mid > 0.15 and not seen._bent and p.ammo == p.load_.mag, "%s recarrega: a outra máquina vê depois de %.2f s, com o carregador saindo %.2f m, e acaba" % [who, first, mid])
	var bot = ga.units.filter(func(u): return u is Bot and not u.puppet)[0]; var twin = gb.units[bot.id]; bot.reload_t = 2.0; await w(30); ok(twin._bent, "bot de quem hospeda recarrega: a outra máquina vê"); bot.reload_t = 0.0; await w(40); ok(not twin._bent, "e acaba")
	a.queue_free(); b.queue_free(); await w(2)

func images():      # exige --fixed-fps: sem desenhar, a espera anda no relógio do jogo
	RenderingServer.render_loop_enabled = false
	for c in arms():
		await begin(c); var p = m.player; var d = Roster.info(c).reload; for q in m.find_children("*", "CanvasLayer", true, false): q.visible = false
		var u = man(c, 0); u.global_position = Vector3(-1.0, Y, 4.5); u.yaw = 0.0
		var sv = SubViewport.new(); sv.size = Vector2i(480, 480); sv.world_3d = get_viewport().world_3d; sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS; add_child(sv); var cam = Camera3D.new(); sv.add_child(cam); cam.cull_mask = 1
		cam.global_position = u.global_position + Vector3(-1.5, 1.5, -1.3); cam.look_at(u.global_position + Vector3(0, 1.15, -0.25)); cam.fov = 45; cam.make_current()
		var fs = [0.0, 0.08, 0.15, 0.24, 0.32, 0.45, 0.55, 0.64, 0.72, 0.80, 0.87, 0.94]; var a = Image.create(480 * 4, 270 * 3, false, Image.FORMAT_RGB8); var b = Image.create(480 * 4, 480 * 3, false, Image.FORMAT_RGB8)
		p.set_physics_process(false)
		for i in fs.size():
			for k in 30: p.reload_t = d * (1.0 - fs[i]); p._aim(1.0 / 60)
			p.set_process(false); u.reload_t = 0.0; u._re.w = 0.0; pose(u, "em pé", fs[i], d); pose(u, "em pé", fs[i], d)
			RenderingServer.render_loop_enabled = true
			for k in 3: await RenderingServer.frame_post_draw
			RenderingServer.render_loop_enabled = false
			var s = get_viewport().get_texture().get_image(); s.convert(Image.FORMAT_RGB8); s.resize(480, 270); a.blit_rect(s, Rect2i(0, 0, 480, 270), Vector2i(i % 4 * 480, i / 4 * 270))
			s = sv.get_texture().get_image(); s.convert(Image.FORMAT_RGB8); b.blit_rect(s, Rect2i(0, 0, 480, 480), Vector2i(i % 4 * 480, i / 4 * 480))
		a.save_png("/tmp/zd_%s_eu.png" % c); b.save_png("/tmp/zd_%s_boneco.png" % c); sv.queue_free(); print("img ", c)

func film():      # exige --fixed-fps, como images()
	RenderingServer.render_loop_enabled = false
	for c in arms():
		await begin(c); var p = m.player; var d = Roster.info(c).reload; for q in m.find_children("*", "CanvasLayer", true, false): q.visible = false
		p.set_physics_process(false); p.set_process(false); m.world.visible = false; var sun = DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, 40, 0); sun.light_energy = 1.6; p.add_child(sun); get_viewport().msaa_3d = 0; DirAccess.make_dir_recursive_absolute("/tmp/zd_filme_" + c); RenderingServer.render_loop_enabled = true
		for i in int((d + 0.8) * 30):
			var t = i / 30.0 - 0.4; p.reload_t = clampf(d - t, 0.0, d) if t > 0.0 else 0.0
			for k in 2: p._aim(1.0 / 60)
			await RenderingServer.frame_post_draw
			var s = get_viewport().get_texture().get_image(); s.convert(Image.FORMAT_RGB8); s.resize(640, 360); s.save_jpg("/tmp/zd_filme_%s/%04d.jpg" % [c, i], 0.92)
		RenderingServer.render_loop_enabled = false; print("filme ", c)
