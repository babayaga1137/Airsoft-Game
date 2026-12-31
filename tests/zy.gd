extends Node
## Pulo, transposição de obstáculos baixos e BB saindo da ponta do cano; por fim, em sala (duas máquinas no mesmo processo).
## Conferência: godot --headless --path . --fixed-fps 60 tests/zy.tscn   (ZY_PARTE=1 a 3; a sala é a 4, sem --fixed-fps)
## Imagens em /tmp/zy_*.png: ZY_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/zy.tscn
class Pipe:
	extends RefCounted
	var other: Net; var mine := ""
	func send(_to, data, _rel): other._event.call_deferred(["msg", mine, data])
	func host(_c): pass
	func join(_c): pass
	func close(): pass
	func people(_a, _b): pass
	func place(_s): return "0"
var m
var bad := 0
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	print("OK     " if c else "FALHA  ", t)
	if not c: bad += 1
func key(k, on):
	var e = InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = on; Input.parse_input_event(e)
func tap(k): key(k, true); await w(1); key(k, false)
func shot(n):
	RenderingServer.render_loop_enabled = true
	for i in 3: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/zy_%s.png" % n); RenderingServer.render_loop_enabled = false
func begin(place, cls, sd := 7):
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 2, "foes": 3, "cls": cls, "map": "medio", "seed": sd, "mode": "dominio", "place": place}, true); m.start("mata", cc); await w(5)
	for u in m.game.units: if u is Bot: u.set_physics_process(false)
	m.game._quiet = -1e9
const Y := 60.0
## Laje alta e plana, longe de tudo, para medir sem o relevo.
func pad():
	m.world.box(Vector3(60, 0.2, 60), Vector3(0, Y - 0.1, 0), Color.WHITE, "madeira"); await w(2)
func put(p, z, yaw := 0.0, st := "em pé"):
	p.active = true; p.stam.fill(); p.alive = true; p._still(); p.velocity = Vector3.ZERO; p.yaw = yaw; p.pitch = 0.0; if p.stance != st: p.set_stance(st)
	p.global_position = Vector3(0, Y + 0.02, z); await w(12)
func over(p, box):          # aperta espaço e espera acabar; devolve [atravessou, altura máxima, s]
	var top = 0.0; var t = 0; await tap(KEY_SPACE)
	for i in 120:
		await w(1); t += 1; top = maxf(top, p.global_position.y - Y); if t > 3 and not p.airborne(): break
	return [p.global_position.z < box, snappedf(top, .01), t / 60.0]
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	if OS.get_environment("ZY_IMG") != "": await images(); get_tree().quit(); return
	var part = OS.get_environment("ZY_PARTE")      # 1 pulo e obstáculos, 2 peças dos mapas, 3 cano, 4 sala; vazio, tudo
	if part in ["", "1"]: await alone()
	if part in ["", "2"]: await pieces()
	if part in ["", "3"]: await bore()
	if part in ["", "4"]: await room()
	print("FIM, falhas: ", bad); get_tree().quit(1 if bad else 0)

func alone():
	await begin("mata", "assault"); await pad(); var p = m.player
	# 1. pulo
	await put(p, 0.0); var r = await over(p, -99.0)
	ok(absf(r[1] - 0.46) < 0.04 and absf(p.global_position.y - Y) < 0.03 and r[2] < 0.75, "pulo parado: sobe %.2f m, %.2f s" % [r[1], r[2]])
	p.stam.fill(); p.jump(); ok(p.velocity.y <= 0.0, "não emenda um pulo no outro"); await w(30)
	await put(p, 0.0, 0.0, "deitado"); await tap(KEY_SPACE); await w(3); ok(p.stance == "em pé" and not p.airborne(), "deitado, o espaço levanta")
	await put(p, 0.0, 0.0, "agachado"); r = await over(p, -99.0); ok(p.stance == "em pé" and r[1] > 0.4, "agachado, levanta e pula")
	await put(p, 0.0); p.velocity = Vector3(0, 0, -6.5); key(KEY_W, true); key(KEY_SHIFT, true); await w(20); var z0 = p.global_position.z; await tap(KEY_SPACE); await w(2); ok(p.unrest >= 5.0, "no ar a dispersão é a de quem corre")
	while p.airborne(): await w(1)
	print("  pulo correndo: %.1f m" % (z0 - p.global_position.z)); key(KEY_W, false); key(KEY_SHIFT, false); await w(20)
	# 2. obstáculos: [largura x, altura, espessura, passa?]
	for q in [[3.0, 0.9, 0.3, true], [3.0, 1.1, 0.5, true], [3.0, 1.2, 0.16, true], [3.0, 0.8, 1.3, true], [3.0, 1.4, 0.3, false], [3.0, 2.1, 0.16, false], [3.0, 1.0, 1.8, false]]:
		var b = m.world.box(Vector3(q[0], q[1], q[2]), Vector3(0, Y + q[1] * 0.5, -3.0), Color.WHITE, "madeira"); await w(2)
		for how in ["parado", "correndo", "cedo", "agachado"]:
			var face = -3.0 + q[2] * 0.5
			await put(p, face + (0.6 if how in ["parado", "agachado"] else 4.0), 0.0, "agachado" if how == "agachado" else "em pé")
			if how in ["correndo", "cedo"]:
				key(KEY_W, true); key(KEY_SHIFT, true)
				while p.global_position.z > face + (0.9 if how == "correndo" else 1.8): await w(1)
			r = await over(p, -3.0 - q[2] * 0.5); key(KEY_W, false); key(KEY_SHIFT, false); await w(5)
			ok(r[0] == q[3] and absf(p.global_position.y - Y) < 0.05, "%.1f m de altura, %.2f m de espessura, %s: %s (%.2f m, %.2f s)" % [q[1], q[2], how, "passou" if r[0] else "não passou", r[1], r[2]]); await w(20)
		b.free()
	# em diagonal, de costas, janela, teto baixo, parede logo depois
	var b1 = m.world.box(Vector3(6, 1.0, 0.3), Vector3(0, Y + 0.5, -3.0), Color.WHITE, "madeira"); await w(2)
	await put(p, -2.2, deg_to_rad(35)); r = await over(p, -3.15); ok(r[0], "em diagonal de 35 graus passa"); await w(20)
	await put(p, -2.4, PI); r = await over(p, -3.15); ok(not r[0], "de costas para o obstáculo, só pula"); await w(20)
	await put(p, -2.4); p.scoped = true; p.lean = 1.0; await tap(KEY_SPACE); await w(6); p._clicked = true; var a0 = p.ammo; await w(4); ok(not p._vault.is_empty() and p.ammo == a0 and not p.scoped, "durante a transposição não mira nem atira")
	# atingido no meio: cai no chão, fora do obstáculo
	p.fall(null); await w(3); ok(p.down and absf(p.global_position.y - m.world.floor_y(p.p2(), p.global_position.y)) < 0.1 or absf(p.global_position.y - Y) < 0.1, "atingido no meio, não fica pendurado: y %.2f" % (p.global_position.y - Y)); p.stand(); p.gun.visible = true; p.set_stance("em pé")
	var lid = m.world.box(Vector3(6, 0.2, 0.3), Vector3(0, Y + 2.0, -3.0), Color.WHITE, "madeira"); await w(2)
	await put(p, -2.4); r = await over(p, -3.15); ok(not r[0], "janela com 0,9 m de vão: não passa"); lid.free(); await w(20)
	var back = m.world.box(Vector3(6, 3, 0.2), Vector3(0, Y + 1.5, -3.6), Color.WHITE, "madeira"); await w(2)
	await put(p, -2.4); r = await over(p, -3.15); ok(not r[0], "sem lugar do outro lado: não passa"); back.free(); b1.free(); await w(20)

## Peças baixas dos dois mapas, pelos dois lados.
func pieces():
	var p; var sp
	for place in (["mata", "cidade", "fabrica"] if OS.get_environment("ZY_MAPA") == "" else [OS.get_environment("ZY_MAPA")]):
		await begin(place, "assault"); p = m.player; sp = p.get_world_3d().direct_space_state; var n = {}; var yes = {}; var fails = 0
		for o in m.world.obstacles:
			if not o.has("half") or not o.low: continue
			for s in [1.0, -1.0]:
				var at = o.c + o.n * s * (o.half.y + 0.5); var y0 = m.world.floor_y(at, m.world.height(at.x, at.y) + 0.1); var pos = Vector3(at.x, y0 + 0.03, at.y)
				if not Vault.room(sp, pos, 1.75): continue
				var k = "%.1f" % (o.half.y * 2.0); n[k] = n.get(k, 0) + 1
				p._still(); p.velocity = Vector3.ZERO; p.global_position = pos; p.yaw = atan2(o.n.x * s, o.n.y * s); p.active = true; p.alive = true
				for i in 12:
					await w(1); if p.is_on_floor(): break
				p.stam.fill(); p.jump()
				if p._vault.is_empty(): await w(1); continue
				yes[k] = yes.get(k, 0) + 1
				while not p._vault.is_empty(): await w(1)
				await w(8); var c = (p.p2() - o.c).dot(o.n * s)
				if c > -o.half.y or not Vault.room(sp, p.global_position + Vector3.UP * 0.12, 1.6) or not p.is_on_floor(): fails += 1; print("   mal: ", o, " ", p.global_position, " c ", c, " chão ", m.world.floor_y(p.p2(), p.global_position.y), " no chão ", p.is_on_floor(), " cabe ", Vault.room(sp, p.global_position + Vector3.UP * 0.12, 1.6), " ar ", p._air_t)
		print("  %s, espessura -> tentativas %s, passou %s" % [place, n, yes]); ok(fails == 0 and not yes.is_empty(), "%s: quem passa termina do outro lado, no chão e livre" % place)

## A BB sai da ponta do cano.
func bore():
	await begin("mata", "assault"); await pad(); var p = m.player
	for c in ["assault", "dmr", "support", "sniper", "pistol"]:
		if c != "pistol": await begin("mata", c); await pad(); p = m.player
		else: p.swap(1)
		await put(p, 20.0); p.supp = 0.0; await w(60); var i0 = p.get_viewport().get_camera_3d(); var tip = p.cam.global_transform * p._tip(); var mz = p.muzzle()
		var o0 = p.cam.global_position; var fw = -p.cam.global_basis.z
		ok(mz.distance_to(tip) < 0.001 and (mz - o0).dot(p.cam.global_basis.x) > 0.1, "%s sem mirar: nasce na ponta do cano, %.2f m à direita, %.2f m abaixo e %.2f m à frente do olho" % [c, (mz - o0).dot(p.cam.global_basis.x), -(mz - o0).dot(p.cam.global_basis.y), (mz - o0).dot(fw)])
		# voo sem vento nem dispersão até uma parede: onde bate em relação ao centro da tela (cm: direita, acima)
		var res = []; var worst = 0.0; p.click_e = 5.0
		for d in [1.6, 2.0, 3.0, 5.0, 10.0, 20.0, 40.0, 60.0]:
			var wl = m.world.box(Vector3(30, 40, 0.1), Vector3(0, Y, 20.0 - d - 0.05), Color.WHITE, "madeira"); await w(3)
			var bb = p.load_.launch(m.bbs.air.calm(), p.muzzle(), p.barrel(), null); var f = -p.cam.global_basis.z; var o = p.cam.global_position; var c0 = o + f * ((o.z - 20.0 + d) / -f.z); var last = bb.pos
			bb.ground_ref = p.global_position.y
			while bb.pos.z > 20.0 - d and bb.time < 3.0: last = bb.pos; bb.step(1.0 / 960)
			var hit = last.lerp(bb.pos, (last.z - 20.0 + d) / (last.z - bb.pos.z)); var e = hit - c0; res.append("%s m: %+.1f %+.1f" % [d, e.x * 100, e.y * 100])
			worst = maxf(worst, maxf(absf(e.x), absf(e.y) if d <= p.load_.zero_dist else 0.0)); wl.free()
		p.click_e = 0.0; await w(2); ok(worst < 0.03, "%s: bate no centro da tela de 1,6 a 60 m; na vertical, até o zero (%d m). Pior %.1f cm. %s" % [c, p.load_.zero_dist, worst * 100, res])
		var s0 = m.bbs.shots.size(); p.shoot(); var sh = m.bbs.shots[-1]; ok(m.bbs.shots.size() == s0 + 1 and sh.muzzle.distance_to(p.cam.global_transform * p._tip()) < 0.06, "%s: a BB sai dali" % c); m.bbs.shots.clear()
		if c == "support": p.scoped = true; ok(not p.scoped, "support não mira"); continue
		p.scoped = true; await w(60); mz = p.muzzle(); o0 = p.cam.global_position; ok(mz.distance_to(o0 - p.cam.global_basis.z * 0.45 - p._level().y * p.load_.sight_height) < 0.003 and p._aimed() > 0.99, "%s mirando: como antes, sob a linha de mira" % c); p.scoped = false
	await put(p, 20.0); var wall = m.world.box(Vector3(6, 4, 0.1), Vector3(0, Y + 2, 19.6), Color.WHITE, "madeira"); await w(20)
	ok(p.muzzle().z > 19.65, "encostado na parede, a BB nasce deste lado (z %.2f)" % p.muzzle().z); wall.free()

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
		var p = gb.player if who == "amigo" else ga.player; var seen = ga.peers.amigo if who == "amigo" else gb.units[ga.player.id]; var wd = b.world if who == "amigo" else a.world; var o
		for q in wd.obstacles:
			if q.has("half") and q.low:
				for s in [1.0, -1.0]:
					var at = q.c + q.n * s * (q.half.y + 0.5); var pos = Vector3(at.x, wd.height(at.x, at.y) + 0.05, at.y); if o == null and Vault.room(p.get_world_3d().direct_space_state, pos, 1.75) and not Vault.find(p.get_world_3d().direct_space_state, pos, Vector3(-q.n.x * s, 0, -q.n.y * s), pos.y, 1.75).is_empty(): o = [pos, atan2(q.n.x * s, q.n.y * s), q]
		p.active = true; p.global_position = o[0]; p.yaw = o[1]; p.velocity = Vector3.ZERO; await w(60); var y0 = seen.global_position.y; var hi = 0.0; p.stam.fill(); p.jump(); ok(not p._vault.is_empty(), "%s começa a passar o obstáculo" % who)
		for i in 70: await w(1); hi = maxf(hi, seen.global_position.y - y0)
		ok(hi > 0.6 and seen.p2().distance_to(p.p2()) < 0.15, "a outra máquina o vê subir %.2f m e chegar ao mesmo lugar" % hi)
	# hit no meio do pulo: os dois lados o põem no mesmo chão
	var p = gb.player; var u = ga.peers.amigo; await w(30); p.velocity = Vector3.ZERO; p.yaw += PI; await w(20); p.stam.fill(); p.jump()
	for i in 60:
		await w(1); if u.airborne(): break
	await w(3); ga.body_hit(u, ga.units.filter(func(x): return x.team != u.team)[0], 25.0, 1.0, 0.0, "assault"); await w(40)
	ok(p.down and u.down and p.global_position.distance_to(u.global_position) < 0.2 and absf(u.global_position.y - a.world.floor_y(u.p2(), u.global_position.y)) < 0.1, "atingido no ar: no chão, no mesmo lugar nas duas máquinas (%.2f m)" % p.global_position.distance_to(u.global_position))
	ok(Vault.room(u.get_world_3d().direct_space_state, u.global_position, 1.1), "fora do obstáculo, dá para socorrer")
	a.queue_free(); b.queue_free(); await w(2)

func images():
	RenderingServer.render_loop_enabled = false; await begin("mata", "assault"); var p = m.player; var o
	for q in m.world.obstacles: if o == null and q.has("half") and q.low and q.half.y > 0.4: o = q
	var at = o.c + o.n * (o.half.y + 0.6); p.global_position = Vector3(at.x, m.world.height(at.x, at.y) + 0.05, at.y); p.yaw = atan2(o.n.x, o.n.y); p.pitch = -0.25; p.active = true; await w(30); await shot("antes"); p.stam.fill(); p.jump(); print(p._vault); await w(12); await shot("meio"); await w(10); await shot("fim"); await w(40)
	for c in ["assault", "sniper"]:
		await begin("mata", c); p = m.player; p.active = true; p.pitch = 0.0; await w(40); m.bbs.set_physics_process(false)
		for t in [0.0, 0.25, 0.6, 1.2, 2.5, 5.0, 10.0]:      # a mesma linha de tiro, em vários instantes
			p.shoot(); await w(1); var q = m.bbs.shots[-1]; var v = q.bb.vel.normalized(); q.bb.pos = q.muzzle + v * t; q.prev = q.bb.pos; p.ammo = 50; p._recoil = 0.0; await w(20)
		await shot("tiro_" + c)
