extends Node
## Brilho da luneta do Sniper: quem vê, de onde, quando, o que o bot percebe e o que passa pela sala.
## godot --headless --path . --fixed-fps 60 tests/brilho.tscn (BRILHO_IMG=1, com xvfb e --rendering-driver opengl3, grava /tmp/brilho_*.png)
class Pipe:
	extends RefCounted
	var other: Net
	var mine := ""
	func send(_to, data, _rel): other._event.call_deferred(["msg", mine, data])
	func host(_c): pass
	func join(_c): pass
	func close(): pass
	func people(_a, _b): pass
	func place(_s): return "0"

var bad = 0

func ok(c, t):
	print("OK     " if c else "FALHA  ", t)
	if not c:
		bad += 1

func w(n):
	RenderingServer.render_loop_enabled = false      # só com --fixed-fps: desenha apenas o que vira imagem
	for i in n:
		await get_tree().physics_frame

func pic(n):
	if OS.get_environment("BRILHO_IMG") == "":
		return
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/brilho_%s.png" % n)

func freeze(g):
	for u in g.units:
		if u is Bot:
			u.set_physics_process(false)

func glint(u):
	return u.get_children().filter(func(c): return c is Glint)[0]

func _ready():
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await w(3)
	m._begin({"cls": "dmr", "allies": 0, "foes": 5, "skill": "Realista", "mode": "dominio", "ff": false, "minutes": 15, "place": "mata", "map": "medio", "wood": "aberta", "weather": "sol", "seed": 5})
	await w(5)
	var g = m.game
	var p = m.player
	freeze(g)
	var s = g.units.filter(func(u): return u is Bot and u.cls == "sniper")[0]
	for u in g.units:
		if u != p and u != s:
			u.global_position = Vector3(0, -50, 0)
	# lugar com vista limpa, no alto, para medir só o brilho
	var put = func(d, off):
		p.set_physics_process(false)
		p.global_position = Vector3(0, 40, 0)
		p._prev = p.global_position
		p.yaw = 0.0
		p.pitch = 0.0
		s.global_position = Vector3(0, 40, -d)
		s.yaw = PI + deg_to_rad(off)
		s.pitch = 0.0
	put.call(60.0, 0.0)
	await w(20)
	ok(not s.scope_aim() and not glint(s).visible and Glint.reach(s, p.cam.global_position) == 0.0, "sem mirar: não brilha")
	await pic("sem")
	s.puppet = true
	s.aimed = true
	await w(20)
	var a = p.cam.global_position
	ok(glint(s).visible and glint(s)._see > 0.9 and Glint.reach(s, a) > 0.99, "mirando para cá, a 60 m: brilha inteiro")
	await pic("60m")
	p.scoped = true
	await w(40)
	await pic("60m_lpvo")
	for i in 20: p._zoom(1.2)
	await w(5)
	await pic("60m_lpvo6x")
	p.scoped = false
	await w(30)
	var r = []
	for off in [5.0, 15.0, 30.0]:
		put.call(60.0, off)
		await w(5)
		r.append(Glint.reach(s, a))
	ok(r[0] > 0.99 and r[1] > 0.1 and r[1] < 0.95 and r[2] == 0.0, "5, 15 e 30 graus fora da linha: %.2f, %.2f, %.2f" % r)
	put.call(10.0, 0.0)
	await w(5)
	ok(Glint.reach(s, a) == 0.0, "a 10 m: não brilha")
	await pic("10m")
	put.call(110.0, 0.0)
	await w(20)
	ok(Glint.reach(s, a) > 0.99 and glint(s)._see > 0.9, "a 110 m: brilha")
	await pic("110m")
	if OS.get_environment("BRILHO_IMG") != "":      # no chão, na mata
		m.hud.visible = false
		var eyes = Vector3.UP * 1.6
		seed(3)
		var spots = []
		for i in 20000:
			var x = Vector2(randf_range(-55, 55), randf_range(-55, 55))
			var y = x + Vector2.from_angle(randf() * TAU) * 65.0
			if maxf(absf(y.x), absf(y.y)) > 55.0:
				continue
			if Vector3(y.x - x.x, 0, y.y - x.y).normalized().dot(m.world.clima.sun_dir) > -0.3:      # de costas para o sol
				continue
			var e = Vector3(x.x, m.world.height(x.x, x.y), x.y)
			var f = Vector3(y.x, m.world.height(y.x, y.y), y.y)
			if m.world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(e + eyes, f + eyes, 1)).is_empty() and m.bbs.view(e + eyes, f + eyes) > 0.95:
				spots = [e, f]
				break
		if not spots.is_empty():
			p.global_position = spots[0]
			p._prev = spots[0]
			s.global_position = spots[1]
			var to = spots[1] - spots[0]
			p.yaw = atan2(-to.x, -to.z)
			s.yaw = p.yaw + PI
			for on in [false, true]:
				s.aimed = on
				await w(20)
				await pic("mata_%d" % int(on))
	put.call(60.0, 0.0)
	var wall = StaticBody3D.new()
	var cs = CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(6, 6, 0.3)
	wall.add_child(cs)
	m.world.add_child(wall)
	wall.global_position = Vector3(0, 41, -30)
	await w(10)
	ok(glint(s)._see == 0.0, "parede no meio: não aparece")
	wall.free()
	await w(10)
	s.hold_pistol(true)
	ok(not s.scope_aim(), "com a pistola: não brilha")
	s.hold_pistol(false)
	s.puppet = false
	# quando o bot leva a luneta ao olho
	s.speed = 0.0
	s.seen = true
	s._scope_tick(0.02)
	ok(s.scope_aim(), "bot Sniper vendo alguém: na luneta")
	s.seen = false
	s.guess = Vector3.INF
	s._scope_tick(0.3)
	ok(s.scope_aim(), "perdeu de vista: ainda um instante")
	s._scope_tick(0.4)
	ok(not s.scope_aim(), "depois tira o olho")
	s.seen = true
	s._scope_tick(0.02)
	s.reload_t = 1.0
	s._scope_tick(0.02)
	ok(not s.scope_aim(), "recarregando: sem brilho")
	s.reload_t = 0.0
	# o bot percebe mais rápido o Sniper que mira para ele
	p.become("sniper", "")
	p.revive(Vector2.ZERO)
	p.set_physics_process(true)
	p.active = true
	await w(30)
	p.scoped = true
	await w(20)
	p.set_physics_process(false)
	p.global_position = Vector3(0, 40, 0)
	p._prev = p.global_position
	p.yaw = 0.0
	p.pitch = 0.0
	ok(p.scope_aim(), "você, de luneta: brilha para os outros")
	var gain = []
	for on in [false, true]:
		p.scoped = on
		s.global_position = Vector3(0, 40, -60)
		s.yaw = PI
		s.aware = {}
		s._perceive(0.05)
		gain.append(s.aware.get(p, 0.0))
	ok(gain[0] > 0.0 and is_equal_approx(gain[1] / gain[0], 1.0 + Glint.LEAK), "bot na linha do brilho percebe %.1fx mais rápido" % (gain[1] / maxf(gain[0], 1e-9)))
	m.queue_free()
	await w(2)
	await room()
	print("FIM, %d falhas" % bad)
	get_tree().quit(1 if bad else 0)

func make():
	var v = SubViewport.new()
	v.own_world_3d = true
	add_child(v)
	var x = load("res://main.tscn").instantiate()
	v.add_child(x)
	x.menu.visible = false
	return x

## Duas máquinas no mesmo processo: cada Sniper brilha na tela do outro.
func room():
	var a = make()
	var b = make()
	await w(5)
	var pa = Pipe.new()
	var pb = Pipe.new()
	pa.other = b.net
	pa.mine = "host"
	pb.other = a.net
	pb.mine = "amigo"
	a.net._js = pa
	b.net._js = pb
	var cc = a.setup.cfg.duplicate()
	cc.merge({"allies": 1, "foes": 3, "cls": "sniper", "map": "pequeno", "mode": "dominio"}, true)
	a.net.create("A", cc)
	b.net.cfg = cc.duplicate()
	b.net.enter(a.net.code, "B")
	b.net._event(["open", "host", ""])
	await w(5)
	b.net.choose("sniper", 1)
	await w(5)
	a._begin_net(a.net.launch(cc, a.air))
	var sync = func(n):
		for i in n:
			await w(1)
			b.net._off = a.game.clock - Time.get_ticks_msec() * 0.001
			b.game.clock = a.game.clock
	await sync.call(20)
	freeze(a.game)
	var there = b.game.units[a.game.player.id]
	var here = a.game.units[b.game.player.id]
	var seen = []
	for on in [false, true, false]:
		for q in [a.game.player, b.game.player]:
			q.active = true
			q.pitch = 0.6
			q.scoped = on
		await sync.call(40)
		seen.append([there.scope_aim(), here.scope_aim()])
	ok(seen == [[false, false], [true, true], [false, false]], "sala: o brilho liga e desliga na tela do outro, nos dois sentidos %s" % [seen])
	var bot = a.game.units.filter(func(u): return u is Bot and not u.puppet)[0]
	bot.cls = "sniper"
	b.game.units[bot.id].cls = "sniper"
	bot._scope_t = 99.0
	await sync.call(20)
	ok(b.game.units[bot.id].scope_aim(), "e o do bot chega a quem entrou")
