extends Node
## Sala com duas máquinas no mesmo processo (a página é trocada por um cano direto): UAV e desvio nos arbustos iguais nos dois lados.
## godot --headless --path . --fixed-fps 60 tests/zn.tscn
class Pipe:
	extends RefCounted
	var other: Net; var mine := ""
	func send(_to, data, _rel): other._event.call_deferred(["msg", mine, data])
	func host(_c): pass
	func join(_c): pass
	func close(): pass
	func people(_a, _b): pass
	func place(_s): return "0"
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t): print("OK     " if c else "FALHA  ", t)
func make():
	var v = SubViewport.new(); v.own_world_3d = true; v.size = Vector2i(320, 200); add_child(v); var m = load("res://main.tscn").instantiate(); v.add_child(m); m.menu.visible = false; return m
func _ready():
	var a = make(); var b = make(); await w(5)
	var pa = Pipe.new(); var pb = Pipe.new(); pa.other = b.net; pa.mine = "host"; pb.other = a.net; pb.mine = "amigo"; a.net._js = pa; b.net._js = pb
	var cc = a.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 1, "foes": 2, "cls": "assault", "map": "pequeno"}, true)
	a.net.create("A", cc); b.net.cfg = cc.duplicate(); b.net.enter(a.net.code, "B"); b.net._event(["open", "host", ""]); await w(5)
	ok(a.net.people.size() == 2 and b.net.people.size() == 2, "os dois na sala")
	a._begin_net(a.net.launch(cc, a.air)); await w(20)
	var ga = a.game; var gb = b.game; ok(ga != null and gb != null and gb.client, "partida nos dois lados")
	var same = a.bbs.leaves.size() == b.bbs.leaves.size(); for k in a.bbs.leaves: same = same and b.bbs.leaves.get(k) == a.bbs.leaves[k]
	ok(same and a.world._floors.map(func(f): return [f.c, f.kind]) == b.world._floors.map(func(f): return [f.c, f.kind]), "mesmos arbustos e pisos")
	for u in ga.units: if u is Bot and not u.puppet: u.set_physics_process(false)
	# a BB do amigo, nos dois lados
	var da = {}; var db = {}
	a.bbs.impact.connect(func(i): if i.kind == "folhagem": da[i.shot.leaf_seed] = da.get(i.shot.leaf_seed, []) + [i.shot.bb.vel.normalized()])
	b.bbs.impact.connect(func(i): if i.kind == "folhagem": db[i.shot.leaf_seed] = db.get(i.shot.leaf_seed, []) + [i.shot.bb.vel.normalized()])
	var p = b.player; p.active = false; b.air.gust = 0.0; a.air.gust = 0.0; a.air.turb = 0.0; b.air.turb = 0.0; a.air.refresh(); b.air.refresh(); var n = 0; var worst = 0.0
	for i in 40:
		var m = p.global_position + Vector3(0, 6.0, 0); var c = p.global_position + Vector3(randf_range(-3, 3), 6.0, -10.0)
		for x in [a, b]: x.bbs.leaves.clear(); x.bbs.add_leaf(c, 1.2)
		b.bbs.fire(p.load_, m, Basis.looking_at(c - m), p, true, p.global_position.y); await w(16)
	for k in db: if da.has(k): n += 1; worst = maxf(worst, rad_to_deg(da[k][0].angle_to(db[k][0])))
	ok(n == 40 and worst < 1.0, "%d de 40 BBs desviam igual nos dois lados (diferença máxima %.2f graus)" % [n, worst])
	# UAV: só quem hospeda conta o tempo
	var ta = []; var tb = []; ga.uav_called.connect(func(): ta.append(Engine.get_physics_frames())); gb.uav_called.connect(func(): tb.append(Engine.get_physics_frames()))
	ga._quiet = 19.0; await w(90); ok(ta.size() == 1 and tb.size() == 1 and absi(ta[0] - tb[0]) <= 2 and gb.uav_until - gb.clock < 1.0, "UAV nos dois lados, %s quadros de diferença" % [tb[0] - ta[0] if tb.size() else "?"])
	ga._quiet = 15.0; var f = ga.units.filter(func(u): return u.team != gb.player.team)[0]; ga.units[p.id].global_position = f.global_position + Vector3(0, 0, 25)
	b.bbs.fire(p.load_, f.global_position + Vector3(0, 1.5, 25), Basis(), p, true, 0.0); await w(8); ok(ga._quiet < 0.3, "tiro do amigo num adversário zera a contagem de quem hospeda")
	# andar de cima e fundo de trincheira: quem hospeda vê o amigo na altura certa
	ok(a.world.builds.map(func(x): return [x.c, x.kind, x.yaw, x.y0]) == b.world.builds.map(func(x): return [x.c, x.kind, x.yaw, x.y0]), "mesmas construções nos dois lados")
	for q in [["torre", Vector2(0, 0), 3.6], ["vala", Vector2(-3, -1), -1.3]]:
		var t = b.world.builds.filter(func(x): return x.kind == q[0])[0]; var at = t.to_world(q[1])
		p.global_position = Vector3(at.x, t.y0 + q[2] + 0.05, at.y); p.velocity = Vector3.ZERO; await w(40)
		var u = ga.units[p.id]; ok(u.alive and u.global_position.distance_to(p.global_position) < 0.05 and absf(p.global_position.y - t.y0 - q[2]) < 0.05, "%s: %+.2f m de um lado, %+.2f m do outro" % [q[0], p.global_position.y - t.y0, u.global_position.y - t.y0])
	print("FIM"); get_tree().quit()
