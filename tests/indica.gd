extends Node
## Botão do meio: o local indicado aparece na visão do esquadrão, e só dele. Sozinho e em sala (três máquinas no mesmo processo).
## godot --headless --path . --fixed-fps 60 tests/indica.tscn
## Imagens em /tmp/indica_*.png: INDICA_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/indica.tscn
class Hub:                          # quem hospeda fala com vários
	extends RefCounted
	var to := {}
	func send(k, data, _rel): to[k]._event.call_deferred(["msg", "host", data])
	func host(_c): pass
	func join(_c): pass
	func close(): pass
	func people(_a, _b): pass
	func place(_s): return "0"

class Pipe:
	extends Hub
	var other: Net
	var mine := ""
	var sent := []
	func send(_k, data, _rel): other._event.call_deferred(["msg", mine, data])

var pcs := []
var bad := 0

func w(n):
	for i in n:
		await get_tree().physics_frame
		for x in pcs.slice(1):
			x.net._off = pcs[0].game.clock - Time.get_ticks_msec() * 0.001
			x.game.clock = pcs[0].game.clock

func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)

func middle():
	for on in [true, false]:
		var e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_MIDDLE
		e.pressed = on
		Input.parse_input_event(e)

func freeze(g):
	for u in g.units:
		if u is Bot and not u.puppet:
			u.set_physics_process(false)
	for q in g.squads:
		q._next = 1e9
	g._quiet = -1e9

func shot(n):
	if OS.get_environment("INDICA_IMG") == "": return
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/indica_%s.png" % n)
	RenderingServer.render_loop_enabled = false

func _ready():
	RenderingServer.render_loop_enabled = false
	await solo()
	if OS.get_environment("INDICA_IMG") == "":
		await room()
	print("FIM, falhas: ", bad)
	get_tree().quit(1 if bad else 0)

func solo():
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await w(5)
	m.menu.visible = false
	var cc = m.setup.cfg.duplicate()
	cc.merge({"allies": 7, "foes": 8, "cls": "sniper", "place": "cidade", "map": "pequeno", "seed": 7, "mode": "dominio", "clima": "sol", "minutes": 15}, true)
	m.start("mata", cc)
	await w(30)
	var g = m.game
	var p = m.player
	var sq = p.squad
	var mine = sq.cell_of(p)
	freeze(g)
	p.pitch = -0.06
	await w(10)
	middle(); await w(2)
	var l = sq.pinged(mine.men)
	ok(l.size() == 1 and l[0].by == p, "botão do meio indica um local")
	var at = l[0].pos
	var s = m.hud.ping_px(p.cam, at)
	ok(s[1] and s[0].distance_to(m.hud.size * 0.5) < 3.0, "a marca fica no ponto para onde se olhava (%.1f px do centro)" % s[0].distance_to(m.hud.size * 0.5))
	var other = sq.cells.filter(func(q): return q != mine)[0]
	ok(sq.pinged(other.men).is_empty() and g.squads[1].pinged(g.squads[1].units).is_empty(), "o outro esquadrão e o adversário não veem")
	await shot("propria")
	var mate = mine.men.filter(func(u): return u != p)[0]
	var f = -Basis(Vector3.UP, p.yaw).z
	sq.ping(mate, p.global_position + (f * 22.0) + Basis(Vector3.UP, p.yaw).x * 5.0)
	sq.ping(other.men[0], p.global_position + f * 15.0)
	ok(sq.pinged(mine.men).size() == 2, "uma marca por pessoa do esquadrão")
	await w(20)
	await shot("colega")
	var y = p.yaw
	p.yaw = y + PI * 0.6; await w(40)
	s = m.hud.ping_px(p.cam, at)
	ok(not s[1] and s[0].x > m.hud.size.x * 0.5, "olhando para a esquerda, a seta vai à direita")
	await shot("seta")
	p.yaw = y - PI * 0.6; await w(40)
	s = m.hud.ping_px(p.cam, at)
	ok(not s[1] and s[0].x < m.hud.size.x * 0.5, "e o contrário")
	p.yaw = y; await w(40)
	# pela luneta
	Input.action_press("aim") if InputMap.has_action("aim") else null
	p.scoped = true
	var n = 0
	while m.hud._lens().z <= 0.0 and n < 200:
		p.scoped = true; await w(1); n += 1
	await w(40)
	var k = m.hud._lens()
	if k.z > 0.0:
		middle(); await w(2)
		at = sq.pinged([p])[0].pos
		s = m.hud.ping_px(p.cam, at)
		var c = Vector2(k.x, k.y)
		ok(s[1] and s[0].distance_to(c) < 6.0, "pela luneta, no centro da imagem ampliada (%.1f px)" % s[0].distance_to(c))
		var rt = p.cam.global_basis.x
		var d = p.cam.global_position.distance_to(at)
		var o = m.hud.ping_px(p.cam, at + rt * d * 0.01)[0].x - s[0].x
		var bare = p.cam.unproject_position(at + rt * d * 0.01).x - p.cam.unproject_position(at).x
		ok(o > bare * 2.0, "e desloca-se com a ampliação (%.0f px contra %.0f a olho nu)" % [o, bare])
		await shot("luneta")
	else:
		ok(false, "luneta não abriu")
	# bots do esquadrão recebem o lugar; some em 12 s
	sq.pings.clear()
	sq.contacts.clear()
	sq.ping(p, at)
	sq._next = 0.0
	sq._beat = 0.0
	await w(40)
	ok(mine.focus.distance_to(Vector2(at.x, at.z)) < 0.5, "bots do esquadrão dão atenção ao lugar")
	ok(other.focus == Vector2.INF or other.focus.distance_to(Vector2(at.x, at.z)) > 0.5, "os do outro, não")
	g.clock += 11.0; ok(sq.pinged(mine.men).size() == 1, "ainda aparece aos 11 s")
	g.clock += 2.0; ok(sq.pinged(mine.men).is_empty(), "some depois de 12 s")
	p.pitch = 1.2; await w(40); middle(); await w(2)
	ok(sq.pinged(mine.men).is_empty() or sq.pinged(mine.men)[0].pos.y > 1.0, "apontar para o céu não marca o chão")
	m.queue_free()
	await w(2)

func make():
	var v = SubViewport.new()
	v.own_world_3d = true
	v.size = Vector2i(1440, 810)
	add_child(v)
	var x = load("res://main.tscn").instantiate()
	v.add_child(x)
	x.menu.visible = false
	return x

func room():
	var a = make()
	var b = make()
	var c = make()
	await w(5)
	var hub = Hub.new()
	hub.to = {"amigo": b.net, "rival": c.net}
	a.net._js = hub
	for q in [[b, "amigo"], [c, "rival"]]:
		var pi = Pipe.new()
		pi.other = a.net; pi.mine = q[1]
		q[0].net._js = pi
	var cc = a.setup.cfg.duplicate()
	cc.merge({"allies": 2, "foes": 3, "cls": "assault", "map": "pequeno", "mode": "dominio", "place": "mata"}, true)
	a.net.create("A", cc)
	for q in [[b, "B"], [c, "C"]]:
		q[0].net.cfg = cc.duplicate()
		q[0].net.enter(a.net.code, q[1])
		q[0].net._event(["open", "host", ""])
		await w(5)
	a.net.choose("assault", 0)
	b.net.choose("assault", 0)
	c.net.choose("assault", 1)
	await w(5)
	a._begin_net(a.net.launch(cc, a.air))
	pcs = [a, b, c]
	await w(60)
	freeze(a.game)
	var seen = func(x): return x.player.squad.pinged(x.player.squad.cell_of(x.player).men)
	var all = func(x): return x.game.squads[0].pings.size() + x.game.squads[1].pings.size()
	b.player.pitch = -0.1; await w(5)
	b._ping(); await w(5)
	var at = seen.call(b)[0].pos
	ok(seen.call(a).size() == 1 and seen.call(a)[0].pos.distance_to(at) < 0.01 and seen.call(a)[0].by.nick == "B", "o amigo indica: quem hospeda vê no mesmo ponto, com o nome")
	ok(all.call(c) == 0, "o adversário não recebe nada")
	a.game.clock += 13.0; await w(5)
	a.player.pitch = -0.1; await w(5)
	a._ping(); await w(5)
	ok(seen.call(b).size() == 1 and seen.call(b)[0].by.nick == "A" and seen.call(b)[0].pos.distance_to(seen.call(a)[0].pos) < 0.01, "quem hospeda indica: o amigo vê")
	c.player.pitch = -0.1; await w(5)
	c._ping(); await w(5)
	ok(seen.call(c).size() == 1 and seen.call(a).size() == 1 and seen.call(b).size() == 1, "a do adversário só ele vê")
	await w(120)
	ok(b.net.role == "client" and a.game.units[2].global_position.distance_to(b.game.units[2].global_position) < 0.5, "a sala segue sincronizada")
	pcs = []
	for x in [a, b, c]: x.queue_free()
	await w(2)
