extends Node
## Killcam, dispersão em movimento, velocidade por classe e granada; por fim, a granada em sala (duas máquinas no mesmo processo).
## Conferência: godot --headless --path . --fixed-fps 60 tests/zk.tscn
## Imagens em /tmp/zk_*.png: ZK_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/zk.tscn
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
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t): print("OK     " if c else "FALHA  ", t)
func key(k, on):
	var e = InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = on; Input.parse_input_event(e)
func shot(n):
	RenderingServer.render_loop_enabled = true
	for i in 3: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/zk_%s.png" % n); RenderingServer.render_loop_enabled = false
func begin(cls, mode := "dominio"):
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 2, "foes": 3, "cls": cls, "map": "medio", "seed": 7, "mode": mode}, true); m.start("mata", cc); await w(5)
	for u in m.game.units: if u is Bot: u.set_physics_process(false)
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	if OS.get_environment("ZK_IMG") != "": await images(); get_tree().quit(); return
	if OS.get_environment("ZK_SALA") != "": await room(); print("FIM"); get_tree().quit(); return      # só a parte da sala
	# 1. velocidade medida de cada classe, em terreno plano
	var sp = {}; var run = {}
	for c in Roster.ORDER:
		await begin(c); m.game._quiet = -1e9; var p = m.player
		for fast in [false, true]:
			var r = run if fast else sp
			p.place(m.world.bases[0]); p.yaw = m.game.facing(0); key(KEY_W, true); if fast: key(KEY_SHIFT, true)
			await w(40); var a = p.p2(); await w(60); r[c] = a.distance_to(p.p2()); key(KEY_W, false); key(KEY_SHIFT, false); await w(20)
	print("  andando ", sp, "  correndo ", run)
	ok(sp.assault > sp.dmr * 1.12 and sp.dmr > sp.sniper * 1.12 and sp.sniper > sp.support * 1.12, "cada classe pelo menos 12% mais rápida que a seguinte")
	for c in Roster.ORDER:
		await begin(c); var q = m.player; q.throw_nade(); await w(2); var want = 2 if c in ["assault", "support"] else 0
		ok(m.game.nades.size() == mini(want, 1) and m.game.units.all(func(u): return u == q or u.nades == (2 if u.cls in ["assault", "support"] else 0)), "%s: %d granadas; bots pela mesma regra" % [c, want]); q.revive(q.p2()); ok(q.nades == want, "%s: %d depois da volta" % [c, q.nades])
	# 2. dispersão a 30 m, sem mira de verdade: 400 BBs por caso, mesma réplica
	await begin("assault"); var p = m.player; var g = m.game
	for wp in ["assault", "dmr", "support", "sniper", "pistol"]:
		var l = g.guns[wp]; var o = []
		for u in [0.0, 3.2 * Roster.info(wp).speed, 5.44 * Roster.info(wp).speed]:
			p.unrest = u; var s2 = 0.0; var hit = 0
			for i in 400:
				p.heat = 0.0; var s = m.bbs.fire(l, Vector3(0, 60, 0), Basis(), p, false, 0.0); var v = s.bb.vel; var x = -v.x / v.z * 30.0; var y = -v.y / v.z * 30.0
				s2 += x * x + y * y; if absf(x) < 0.24 and absf(y) < 0.8: hit += 1
			m.bbs.shots.clear(); o.append([snappedf(sqrt(s2 / 800.0) * 100, .1), hit / 4])
		ok(o[1][0] > o[0][0] * (1.6 if wp == "support" else 2.5) and o[2][0] > o[1][0], "%s, desvio na boca do cano projetado a 30 m (cm) e direções dentro do corpo (%%): parado %s, andando %s, correndo %s" % [wp, o[0], o[1], o[2]])
	await w(60); ok(p.unrest == 0.0, "parado, a arma firma")
	# 3. granada: 50 BBs, todas as direções
	p.place(m.world.bases[0]); p.yaw = g.facing(0); p.pitch = 0.1; await w(20)
	var bs = []; g.nade_burst.connect(func(n, q, s): bs.append([n, q, s, g.clock, n.touch, n.time])); var c0 = g.clock; p.throw_nade(); await w(2)
	ok(g.nades.size() == 1 and p.nades == 1, "arremesso gasta uma")
	p.throw_nade(); ok(p.nades == 1, "não arremessa duas de uma vez")
	var fell = -1.0                      # medido por fora: quando ela chega ao chão
	while bs.is_empty() and g.clock < c0 + 9:
		await w(1)
		for n in g.nades.values(): if fell < 0.0 and n.at().y - m.world.height(n.at().x, n.at().z) < 0.07: fell = g.clock
	var bb = m.bbs.shots.filter(func(s): return s.weapon == "granada"); var r0 = p.p2().distance_to(Vector2(bs[0][1].x, bs[0][1].z))
	ok(bb.size() == 50 and fell > c0 + 0.5 and absf(bs[0][3] - fell - 2.0) < 0.06, "%d BBs %.2f s depois de tocar o chão, a %.1f m de quem arremessou, %.2f m do chão" % [bb.size(), bs[0][3] - fell, r0, bs[0][1].y - m.world.height(bs[0][1].x, bs[0][1].z)])
	var ends = []; var left = bb.duplicate(); var t1 = g.clock; var dirs = bb.map(func(s): return s.bb.vel)
	while not left.is_empty() and g.clock < t1 + 13:
		await w(1);
		for s in left.duplicate():
			if s not in m.bbs.shots: left.erase(s); var sp0 = get_viewport().world_3d.direct_space_state; var low = sp0.intersect_ray(PhysicsRayQueryParameters3D.create(s.bb.pos + Vector3.UP * 0.02, s.bb.pos + Vector3.DOWN * 0.15, 3)); ends.append([not low.is_empty(), s.bb.vel.length(), s.bounces, g.clock - t1, s.bb.pos])
	var over_wall = func(x): return x[2] == 0 and maxf(absf(x[4].x), absf(x[4].z)) > m.world.half - 1.5      # passou por cima da barreira de 30 m e caiu fora do mapa
	print("       por cima da barreira: %d; explosão em %s, meia largura %.1f" % [ends.filter(over_wall).size(), bs[0][1], m.world.half])
	ok(left.is_empty() and ends.size() == 50 and ends.all(func(x): return over_wall.call(x) or x[0] and x[1] < 1.0), "as 50 BBs só somem paradas numa superfície: última aos %.1f s, até %d quiques; fora da regra: %s" % [ends.map(func(x): return x[3]).max(), ends.map(func(x): return x[2]).max(), ends.filter(func(x): return not x[0] or x[1] >= 1.0)])
	var oct = {}; for v in dirs: oct[[v.x > 0, v.z > 0]] = oct.get([v.x > 0, v.z > 0], 0) + 1
	ok(oct.size() == 4 and oct.values().min() >= 4, "espalhadas pelos quatro lados: %s" % [oct.values()])
	var sp1 = get_viewport().world_3d.direct_space_state; var d1 = Nade.rays(sp1, bs[0][1], 1); ok(d1 != Nade.rays(sp1, bs[0][1], 2) and d1 == Nade.rays(sp1, bs[0][1], 1), "sorteio muda a cada granada, e a mesma semente repete")
	# alcance: todo ângulo, parado, correndo e do alto
	p.active = false; var far = {}; var b0 = m.world.box(Vector3(60, 0.2, 60), Vector3(0, 58, 0), Color.WHITE, "madeira"); await w(2)
	for h in [1.6, 8.0]:
		far[h] = 0.0
		for a in range(-30, 81, 5): var e1 = Nade.landing(sp1, Vector3(0, 58.1 + h, 0), Vector3(0, sin(deg_to_rad(a)), -cos(deg_to_rad(a))) * Nade.THROW); far[h] = maxf(far[h], Vector2(e1.x, e1.z).length())
	b0.free(); ok(far[1.6] > 19.0 and far[1.6] <= Nade.REACH + 0.001 and far[8.0] <= Nade.REACH + 0.001 and Nade.REACH == 20.0, "alcance máximo: %.1f m do chão, %.1f m do alto de 8 m" % [far[1.6], far[8.0]])
	p.nades = 1; p._throw_t = 0.0; p.velocity = Vector3(0, 0, -6.5); p.throw_nade(); ok(g.nades.values().all(func(n): return n.v0.length() <= Nade.THROW + 0.01), "correr não aumenta o arremesso"); await w(420)
	# chance de hit por distância, com o motor real, alvo em pé
	var f = g.squads[1].units[0]; var res = []; g.cfg.minutes = 999; var got = []; var outs = []; f.hard = false; g.hit_called.connect(func(x, _b, _d, _e, k): got.append([x, k])); g.out_called.connect(func(x): outs.append(x))
	# cada explosão pega o alvo de pé e sem contagem aberta: a de uma queda anterior o eliminaria no meio do teste
	var fresh = func(): g.downed.clear(); g.zone.clear(); got.clear(); f.falls = 0; f.down = false; f.alive = true; f.collision_layer = 2
	for d in [0.0, 0.1, 2.0, 3.0, 5.0, 8.0]:
		var hits = 0
		for i in 100:
			var q = m.world.bases[0]; f.global_position = Vector3(q.x + d, m.world.height(q.x + d, q.y), q.y); fresh.call(); p.place(q + Vector2(0, 40)); await w(1)
			m.bbs.shots.clear(); g.burst(-1, p, Vector3(q.x, m.world.height(q.x, q.y) + 0.075, q.y), randi()); await w(16); if [f, "granada"] in got: hits += 1
		res.append("%.1f m %d%%" % [d, hits]); if d < 1.0: ok(hits == 100, "em cima da granada (%.1f m), sempre atingido: %d%%" % [d, hits])
	print("  hit em alvo em pé: ", res)
	# parede protege
	await w(30); var q0 = m.world.bases[0]; fresh.call(); f.global_position = Vector3(q0.x + 3, m.world.height(q0.x + 3, q0.y), q0.y); var wall = m.world.box(Vector3(0.2, 6, 12), f.global_position + Vector3(-1.5, 1, 0), Color.WHITE, "madeira"); await w(2)
	var hurt = [0, 0]; outs.clear()
	for k in 2:                          # com a parede e, de controle, sem ela
		for i in 40: fresh.call(); g.burst(-1, p, Vector3(q0.x, m.world.height(q0.x, q0.y) + 0.075, q0.y), randi()); await w(12); hurt[k] += int(not got.is_empty() or not f.alive)
		if k == 0: wall.free(); await w(2)
	ok(hurt[0] == 0 and hurt[1] >= 8 and outs.is_empty(), "atrás de uma parede ninguém é atingido em 40 explosões (%d); sem ela, %d" % hurt); fresh.call()
	# parede: a granada quica e não atravessa
	var wl = m.world.box(Vector3(12, 8, 0.1), Vector3(0, 60, -5), Color.WHITE, "madeira"); var fl = m.world.box(Vector3(12, 0.1, 12), Vector3(0, 58, 0), Color.WHITE, "madeira"); await w(2)
	var e = Nade.landing(sp1, Vector3(0, 59.5, 0), Vector3(0, 2, -15)); ok(e.z > -5.0 and absf(e.y - 58.05 - Nade.R) < 0.03, "para na laje e na parede, sem usar a altura do terreno: %s" % e)
	var lid = m.world.box(Vector3(12, 0.05, 12), Vector3(0, 59, 0), Color.WHITE, "madeira"); await w(2); var up = Vector3(0, 58.94, 0); ok(Nade.burst_point(sp1, up).y < 58.975 and Nade.burst_point(sp1, Vector3(0, 58.1, 0)).y > 58.13, "colada no teto, não explode do outro lado"); lid.free(); wl.free(); fl.free()
	# os 2 s contam do primeiro toque: parede, chão perto, e sem tocar em nada
	p.active = false; p.place(q0 + Vector2(0, 40)); await w(5)
	var w1 = m.world.box(Vector3(12, 12, 0.1), Vector3(0, 82, -5), Color.WHITE, "madeira"); await w(2)
	for c in [["parede a 5 m", Vector3(0, 82, 0), Vector3(0, 2, -12), 0.41, Nade.DELAY], ["parede a 1 m", Vector3(0, 82, -4), Vector3(0, 0, -12), 0.08, Nade.DELAY], ["sem tocar em nada", Vector3(0, 900, 20), Vector3(0, 12, 0), 0.0, Nade.AIR_MAX]]:
		bs.clear(); p.nades = 1; var a0 = g.clock; var nn = g.throw_nade(p, c[1], c[2]); await w(3); while bs.is_empty() and g.clock < a0 + 9: await w(1)
		ok(not bs.is_empty() and absf(bs[0][3] - a0 - c[3] - c[4]) < 0.06, "%s: explode %.2f s depois do arremesso" % [c[0], bs[0][3] - a0])
	w1.free(); m.bbs.shots.clear()
	# própria granada
	p.place(q0); await w(10); g.burst(-1, p, p.global_position + Vector3(0.4, 0.1, 0), 5); await w(10); g.apply_bleed(p); ok(not p.alive, "a própria granada elimina"); ok(m.hud.killcam.is_empty(), "sem killcam de si mesmo")
	g.respawn[p] = 0.05; await w(10); ok(p.alive and p.nades == 2, "volta com duas")
	# 4. killcam
	f.revive(p.p2() + Vector2(0, 30)); f.global_position = Vector3(p.p2().x, m.world.height(p.p2().x, p.p2().y - 25), p.p2().y - 25); await w(3)
	g.body_hit(p, f, 25.0, 1.0, 0.0, "assault"); g.apply_bleed(p); g.respawn[p] = 12.0; await w(20)
	var c = get_viewport().get_camera_3d(); ok(c == m.chase and m.hud.killcam.get("who") == f, "killcam aponta quem acertou: %s" % [m.hud.killcam.get("how")])
	await w(50); ok((-c.global_basis.z).angle_to(f.global_position + Vector3.UP - c.global_position) < 0.1, "a visão vira para ele")
	await w(60); ok(c.global_position.distance_to(f.global_position) < 5.0, "depois a câmera fica atrás dele (%.1f m)" % c.global_position.distance_to(f.global_position))
	f.global_position += Vector3(20, 0, 0); f.global_position.y = m.world.height(f.global_position.x, f.global_position.z); await w(40); ok(c.global_position.distance_to(f.global_position) < 5.0 and not p.alive, "acompanha se ele anda")
	var wb = m.world.box(Vector3(8, 8, 0.2), f.global_position + Basis(Vector3.UP, f.yaw).z * 1.5, Color.WHITE, "madeira"); wb.rotation.y = f.yaw; await w(40); ok(c.global_position.distance_to(f.global_position) < 2.6 and sp1.intersect_ray(PhysicsRayQueryParameters3D.create(f.global_position + Vector3.UP * 1.6, c.global_position, 1)).is_empty(), "parede no caminho aproxima a câmera"); wb.free()
	f.hit(null); await w(20); ok(m.hud.killcam.get("who") == f, "ele caiu: a câmera continua nele")
	while not p.alive and g.clock < 9e3: await w(1)
	await w(3); ok(get_viewport().get_camera_3d() == p.cam, "na volta, a visão é a própria de novo")
	if OS.get_environment("ZK_SOLO") == "": await room()
	print("FIM"); get_tree().quit()

func make():
	var v = SubViewport.new(); v.own_world_3d = true; v.size = Vector2i(320, 200); add_child(v); var x = load("res://main.tscn").instantiate(); v.add_child(x); x.menu.visible = false; return x
func room():
	m.queue_free(); await w(3); var a = make(); var b = make(); await w(5)
	var pa = Pipe.new(); var pb = Pipe.new(); pa.other = b.net; pa.mine = "host"; pb.other = a.net; pb.mine = "amigo"; a.net._js = pa; b.net._js = pb
	var cc = a.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 1, "foes": 2, "cls": "assault", "map": "pequeno", "mode": "dominio"}, true)
	a.net.create("A", cc); b.net.cfg = cc.duplicate(); b.net.enter(a.net.code, "B"); b.net._event(["open", "host", ""]); await w(5)
	a._begin_net(a.net.launch(cc, a.air)); await w(60); var ga = a.game; var gb = b.game
	for u in ga.units: if u is Bot and not u.puppet: u.set_physics_process(false)
	var la = []; var lb = []; a.bbs.launched.connect(func(s, _o): if s.weapon == "granada": la.append([s.leaf_seed, s.bb.vel.normalized()])); b.bbs.launched.connect(func(s, _o): if s.weapon == "granada": lb.append([s.leaf_seed, s.bb.vel.normalized()]))
	var pose = func(x): return la if x == a else lb
	var same = func():
		var A = pose.call(a); var B = pose.call(b); var n = 0      # na mesma ordem: duas BBs podem ter o mesmo sorteio
		for i in mini(A.size(), B.size()): if A[i][0] == B[i][0] and rad_to_deg(A[i][1].angle_to(B[i][1])) < 2.0: n += 1
		return [A.size(), B.size(), n]
	for who in ["amigo", "host"]:
		var x = b if who == "amigo" else a; la.clear(); lb.clear(); x.player.throw_nade(); await w(4)
		ok(ga.nades.size() == 1 and gb.nades.size() == 1 and ga.nades.keys() == gb.nades.keys(), "granada de %s no ar nos dois lados" % who)
		var ta = {}; var tb = {}
		for i in 100:
			for n in ga.nades.values(): ta[roundi(n.time * 60)] = n.at()
			for n in gb.nades.values(): tb[roundi(n.time * 60)] = n.at()
			await w(1)
		var worst = 0.0; var both = 0; for t in ta: if tb.has(t): both += 1; worst = maxf(worst, ta[t].distance_to(tb[t]))
		ok(both > 60 and worst < 0.02, "mesmo caminho nos dois lados: diferença máxima %.3f m em %d instantes" % [worst, both])
		for i in 400:
			await w(1); if pose.call(b).size() > 0: break
		var s = same.call(); ok(s[1] == 50 and s[2] == 50, "BBs iguais nos dois lados: %s" % [s]); await w(60)
	ok(ga.peers.amigo.nades == 1 and gb.player.nades == 1, "mesma contagem de granadas")
	# granada do host acerta o amigo: a killcam aparece na máquina dele
	var u = ga.peers.amigo; var h = ga.player; ga.cfg.ff = true
	for i in 12:
		if not gb.player.alive: break
		var at = u.global_position + Vector3(1.0, 0.1, 0); var s = randi() & 0x7fffffff; at = at.snapped(Vector3.ONE * 0.001); var n = Nade.new(); n.from = h; n.key = 900 + i; ga.nade_burst.emit(n, at, s); ga.burst(n.key, h, at, s); n.free(); await w(15)
	ok(u.down and gb.player.down, "granada abate nos dois lados"); ga.downed[u].left = 0.02; await w(8)
	ok(not u.alive and not gb.player.alive and b.hud.killcam.get("how", "").begins_with("granada"), "hit de granada vale para os dois e abre a killcam no amigo: %s" % [b.hud.killcam.get("how")])
	await w(120); ok(b.chase.global_position.distance_to(gb.units[h.id].global_position) < 6.0, "a câmera do amigo segue quem o acertou"); a.queue_free(); b.queue_free(); await w(2)

func images():
	RenderingServer.render_loop_enabled = false; await begin("assault"); var p = m.player; var g = m.game; var q = g.world.flags[1].pos; var ax = g.world.axis
	p.place(q + ax * 12); p.yaw = atan2(ax.x, ax.y); p.pitch = -0.05; p.active = true; await w(25); await shot("parado"); key(KEY_W, true); await w(20); p.active = true; await shot("andando"); key(KEY_W, false); await w(20)
	p.throw_nade(); await w(20); await shot("arremesso"); p.place(q + ax * 5); await w(60); await shot("aviso"); while not g.nades.is_empty(): await w(1)
	await w(2); await shot("explode"); await w(60)
	p.place(q + ax * 12); var f = g.squads[1].units[0]; var fp = q - ax * 9; f.global_position = Vector3(fp.x, g.world.height(fp.x, fp.y), fp.y); f.yaw = atan2(-ax.x, -ax.y); f._animate(0.1); await w(5); p.pitch = -0.3; p.yaw += 0.9
	g.body_hit(p, f, 21.0, 1.0, 0.0, "assault"); g.apply_bleed(p); await w(55); await shot("killcam1"); await w(70); await shot("killcam2")
