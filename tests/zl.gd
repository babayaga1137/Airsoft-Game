extends Node
## Dificuldade Realista: habilidades em curva normal e highlanders (3 hits em 2 s). ZL_PARTE=1 sorteio, 2 regras, 3 sala.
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
func ids(x): return x._queue.map(func(v): return v[1]).filter(func(k): return k.begins_with("negou"))
func make():
	var v = SubViewport.new(); v.own_world_3d = true; v.size = Vector2i(320, 200); add_child(v); var m = load("res://main.tscn").instantiate(); v.add_child(m); m.menu.visible = false; return m
func _ready():
	var k = OS.get_environment("ZL_PARTE")
	if k in ["", "1"]: draw()
	if k in ["", "2"]: await rules()
	if k in ["", "3"]: await room()
	print("FIM"); get_tree().quit()

func draw():
	seed(7)
	var l = []; var per = {}; var bad = 0
	for i in 2000:
		var plan = Match.make_plan({"allies": 7, "foes": 8, "skill": "Realista"}, [{"peer": "eu", "nick": "V", "cls": "assault", "team": 0}])
		for t in 2:
			var bots = plan.filter(func(d): return d.team == t and d.peer == "")
			for d in bots: l.append(d.level)
			var n = bots.filter(func(d): return d.hard).size(); per[n] = per.get(n, 0) + 1
		if plan.any(func(d): return d.peer != "" and d.get("hard", false)): bad += 1
	var m = l.reduce(func(x, y): return x + y) / l.size(); var sd = sqrt(l.reduce(func(x, y): return x + (y - m) * (y - m), 0.0) / l.size())
	var c = func(f): return 100.0 * l.filter(f).size() / l.size()
	ok(absf(m) < 0.02 and absf(sd - 0.62) < 0.03 and l.max() <= 1.4 and l.min() >= -1.4, "habilidade: média %.3f, desvio %.3f, de %.2f a %.2f" % [m, sd, l.min(), l.max()])
	print("       abaixo do Recruta %.1f%%, entre -0,5 e 0,5 %.1f%%, acima do Elite %.1f%%" % [c.call(func(x): return x < -1), c.call(func(x): return absf(x) < 0.5), c.call(func(x): return x > 1)])
	ok(per.keys().all(func(n): return n in [1, 2]) and bad == 0, "highlanders por time: %s; pessoas nunca" % per)
	for s in ["Recruta", "Veterano", "Elite"]:
		var plan = Match.make_plan({"allies": 7, "foes": 8, "skill": s}, [])
		ok(plan.all(func(d): return not d.hard and d.level == Roster.LEVELS[s]) and range(4).all(func(i): return is_equal_approx(Bot.trait_of(Roster.LEVELS[s], i), Bot.SKILL[s][i])) and is_equal_approx(Bot.windage(Roster.LEVELS[s]), Bot.WINDAGE[int(Roster.LEVELS[s]) + 1]), "%s segue igual, sem highlander" % s)
	for n in [0, 1, 3]:
		var plan = Match.make_plan({"allies": n, "foes": n, "skill": "Realista"}, []); ok(plan.filter(func(d): return d.hard).size() == 2 * mini(n, 1), "%d bots por time: %d highlander em cada" % [n, mini(n, 1)])
	print("       erro de mira (mrad) e reação (s): ", [-1.4, -1.0, 0.0, 1.0, 1.4].map(func(x): return "%.1f/%.2f" % [Bot.trait_of(x, 0), Bot.trait_of(x, 1)]))

func rules():
	var m = load("res://main.tscn").instantiate(); add_child(m); await w(5)
	ok(not m.setup._ctl.has("skill") and m.setup.cfg.skill == "Realista", "menu sem escolha de nível: sempre Realista")
	var cc = m.setup.cfg.duplicate(); cc.merge({"allies": 4, "foes": 5, "cls": "assault", "map": "pequeno", "seed": 5}, true); m.menu.visible = false; m.start("mata", cc); await w(5)
	var g = m.game; var p = m.player; var x: Sfx = m.sfx; x.set_process(false); p.active = false
	for u in g.units: if u is Bot: u.set_physics_process(false)
	g.squads[0]._next = 1e9; g.squads[1]._next = 1e9
	var hs = g.squads[1].units.filter(func(u): return u.hard); var f = hs[0]; var o = g.squads[1].units.filter(func(u): return not u.hard)[0]
	var vs = g.units.filter(func(u): return u is Bot and u.hard).map(func(u): return g._voice_of(u) % Sfx.DENIERS); ok(vs.all(func(v): return vs.count(v) == 1 and v >= 0), "cada highlander com a sua voz: %s" % [vs])
	ok(hs.size() in [1, 2] and g.squads[0].units.any(func(u): return u is Bot and u.hard), "highlanders nos dois times")
	var said = []; g.feed.connect(func(t, _k): said.append(t)); var called = []; g.hit_called.connect(func(u, _b, _d, _e, _w): called.append(u))
	f.global_position = p.global_position + Vector3(0, 0, -25); var hit = func(u): g.body_hit(u, p, 25.0, 1.0, 0.0, "assault")
	hit.call(o); ok(o.down, "bot comum cai no primeiro")
	x._queue.clear(); called.clear(); var k0 = p.kills
	hit.call(f); ok(f.alive and not f.down and ids(x).size() == 1 and called.is_empty() and p.kills == k0 and f.supp > 0.2, "1º hit: de pé, grita, sem contar ponto; supressão %.2f" % f.supp)
	ok(said.any(func(t): return "Não pegou, hein!" in t), "quem acertou lê: %s" % [said[-1]])
	ok(not x._queue.any(func(v): return v[1] == "abate"), "sem som de acerto confirmado")
	await w(30); hit.call(f); ok(f.alive and ids(x).size() == 1, "2º hit 0,5 s depois: de pé, sem gritar por cima do grito")
	await w(100); hit.call(f); ok(f.alive and ids(x).size() == 2, "3º hit a 2,17 s do primeiro: ainda de pé, grita de novo")
	await w(15); hit.call(f); ok(f.down and p.kills == k0 + 1 and called == [f] and x._queue.any(func(v): return v[1] == "abate"), "três em 1,9 s: abatido, conta uma vez, com o som de acerto")
	g.apply_save(f, g.squads[1].units.filter(func(u): return u.alive)[0]); hit.call(f); hit.call(f); ok(f.alive, "socorrido: a contagem recomeça"); hit.call(f); ok(f.down, "e o terceiro derruba de novo")
	# BBs de verdade, pela física: rajada do jogador no highlander
	g.apply_save(f, g.squads[1].units.filter(func(u): return u.alive)[0]); f.global_position = Vector3(0, 38.8, -10); await w(130); x._queue.clear()
	for u in g.units: if u != f and u != p: u.global_position = Vector3(0, -50, 0)
	m.bbs.leaves.clear(); var a = Vector3(0, 40, 0)      # no meio do mapa: parado no spawn adversário, sairia em 3 s
	f.global_position = a + Vector3(0, -1.2, -10); f.collision_layer = 2
	for i in 3:
		await w(20); m.bbs.fire(p.load_, a, Basis(), p, true, a.y); await w(14)
		if i < 2: ok(f.alive, "BB %d no corpo: de pé, %d grito" % [i + 1, ids(x).size()])
	ok(f.down, "BB 3: abatido")
	# granada
	var h = g.squads[0].units.filter(func(u): return u is Bot and u.hard)[0]; g.body_hit(h, o, 3.0, 1.0, 0.0, "granada"); ok(h.alive, "um estilhaço de granada não basta"); g.body_hit(h, o, 3.0, 1.0, 0.0, "granada"); g.body_hit(h, o, 3.0, 1.0, 0.0, "granada"); ok(h.down, "três, sim")
	m.queue_free(); await w(5)

func room():
	var a = make(); var b = make(); await w(5)
	var pa = Pipe.new(); var pb = Pipe.new(); pa.other = b.net; pa.mine = "host"; pb.other = a.net; pb.mine = "amigo"; a.net._js = pa; b.net._js = pb
	var cc = a.setup.cfg.duplicate(); cc.merge({"allies": 4, "foes": 4, "cls": "assault", "map": "pequeno"}, true)
	a.net.create("A", cc); b.net.cfg = cc.duplicate(); b.net.enter(a.net.code, "B"); b.net._event(["open", "host", ""]); await w(5)
	a._begin_net(a.net.launch(cc, a.air)); await w(30)
	var ga = a.game; var gb = b.game
	for u in ga.units: if u is Bot and not u.puppet: u.set_physics_process(false)
	ga.squads[0]._next = 1e9; ga.squads[1]._next = 1e9
	var q = gb.player; var f = ga.units.filter(func(u): return u is Bot and u.hard and u.team != q.team)[0]; var fb = gb.units[f.id]; var by = ga.units[q.id]
	ok(ga.units.all(func(u): return u == a.player or u.id == q.id or gb.units[u.id] is Bot and gb.units[u.id].hard == u.hard) and not by.hard, "mesmos highlanders nos dois lados; pessoas não são")
	a.sfx.set_process(false); b.sfx.set_process(false); a.sfx._queue.clear(); b.sfx._queue.clear(); var said = []; gb.feed.connect(func(t, _k): said.append(t))
	a.player.active = false; q.active = false; a.player.place(Vector2(0, 0)); q.place(Vector2(3, 0)); f.global_position = a.player.global_position + Vector3(0, 0, -12); await w(30)      # todos ao alcance do ouvido
	a.sfx._queue.clear(); b.sfx._queue.clear()
	ga.body_hit(f, by, 12.0, 1.0, 0.0, "assault"); await w(6)
	ok(f.alive and fb.alive and ids(a.sfx) == ids(b.sfx) and ids(a.sfx).size() == 1 and said.any(func(t): return "Não pegou" in t), "amigo acerta: de pé e o mesmo grito nos dois lados")
	ga.body_hit(f, by, 12.0, 1.0, 0.0, "assault"); ga.body_hit(f, by, 12.0, 1.0, 0.0, "assault"); await w(6)
	ok(f.down and fb.down, "o terceiro derruba nos dois lados")
