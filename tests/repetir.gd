extends Node
## Repetir a partida: sozinho (menu do fim) e em sala (duas máquinas no mesmo processo).
## godot --headless --path . --fixed-fps 60 tests/repetir.tscn
## Imagens em /tmp/repetir_*.png: REPETIR_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/repetir.tscn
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

var img = OS.get_environment("REPETIR_IMG") != ""

func w(n):
	for i in n:
		await get_tree().physics_frame

func ok(c, t):
	print("OK     " if c else "FALHA  ", t)

func shot(n):
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/repetir_%s.png" % n)

func click(m, b):
	for on in [true, false]:
		var e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = b.get_global_rect().get_center()
		e.global_position = e.position
		e.pressed = on
		m.get_viewport().push_input(e, true)

## O que identifica o mapa.
func map_of(m):
	return [m.world.map_seed, m.world.half, m.world.bases, m.world.flags.map(func(f): return [f.name, f.pos]), m.world.obstacles.size(), hash(m.world.obstacles)]

func bots(m):
	return m.game.units.map(func(u): return [u.nick, u.cls])

func _ready():
	await solo()
	if not img:
		await room()
	print("FIM")
	get_tree().quit()

func solo():
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await w(5)
	ok(not m.again.visible, "menu inicial sem a opção")
	for r in [["mata", "dominio"], ["cidade", "posse"], ["fabrica", "eliminacao"]]:
		m._open_setup()
		for k in [["place", r[0]], ["mode", r[1]], ["allies", 3], ["foes", 4], ["minutes", 7]]:
			m.setup.cfg[k[0]] = k[1]
		m.setup._go.pressed.emit()
		await w(30)
		var old = m.game
		var a = map_of(m)
		var names = bots(m)
		m._show_menu(true)
		ok(not m.again.visible, "%s, %s: menu de pausa sem a opção" % r)
		m._show_menu(false)
		old.points = [40.0, 12.0]
		m.player.hit(null)
		await w(20)
		old._end(0, "teste")
		await w(280)
		ok(not m.menu.visible, "o placar aparece antes")
		await w(60)
		ok(m.menu.visible and m.again.visible and m.menu_title.text == "Vitória", "fim: menu com a opção")
		if img:
			await shot("menu_" + r[0])
		m.setup._ctl.minutes.call(20)              # mexer na tela de preparação não muda a partida repetida
		click(m, m.again)
		await w(5)
		var g = m.game
		ok(g != old and not m.over and not m.menu.visible and m.player.active and m.player.alive, "clique começa outra, com o jogador de pé")
		ok(map_of(m) == a and g.mode == r[1] and g.cfg.minutes == 7 and m.setup.cfg.minutes == 7, "mesmo mapa, modo e tempo")
		ok(g.points == [0.0, 0.0] and g.left > 415.0 and g.units.size() == 8 and g.units.all(func(u): return u.alive and u.kills == 0 and u.deaths == 0) and not m.hud.board.visible, "placar zerado, todos de pé")
		ok(bots(m) != names, "bots sorteados de novo")
		await w(400)
		ok(m.game == g and not m.menu.visible, "o fim da anterior não interrompe a nova")
		g._end(1, "teste")
		await w(320)
		m.again.pressed.emit()
		await w(5)
		ok(map_of(m) == a and not m.over, "repete quantas vezes quiser")
	m.start("estande")
	m._show_menu(true)
	ok(not m.again.visible, "no estande a opção some")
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
	await w(5)
	var pa = Pipe.new()
	var pb = Pipe.new()
	pa.other = b.net
	pa.mine = "host"
	pb.other = a.net
	pb.mine = "amigo"
	a.net._js = pa
	b.net._js = pb
	a.setup.cfg.merge({"allies": 3, "foes": 3, "map": "pequeno", "minutes": 5}, true)
	a.net.create("A", a.setup.cfg.duplicate())
	b.net.cfg = b.setup.cfg.duplicate()
	b.net.enter(a.net.code, "B")
	b.net._event(["open", "host", ""])
	await w(5)
	a._open_lobby()
	ok(not a.setup._again.visible, "saguão antes da primeira partida sem a opção")
	a.setup._go.pressed.emit()
	await w(60)
	var m0 = map_of(a)
	ok(a.game and b.game and map_of(b) == m0, "partida em sala começou")
	var ga = a.game
	var gb = b.game
	ga._end(0, "teste")
	await w(500)
	ok(a.game == null and b.game == null and a.setup.visible and a.setup._again.visible, "volta ao saguão, com a opção para quem hospeda")
	ok(b.setup.visible and not b.setup._again.visible, "o amigo não tem o botão")
	b.net.choose("sniper", 1)
	await w(5)
	a.setup._ctl.minutes.call(20)
	a.setup._again.pressed.emit()
	await w(60)
	ok(a.game and b.game and a.game != ga and b.game != gb and map_of(a) == m0 and map_of(b) == m0, "repete para os dois, no mesmo mapa")
	ok(bots(a) == bots(b) and a.game.cfg.minutes == 5 and int(b.game.cfg.minutes) == 5 and b.player.cls == "sniper" and b.player.team == 1, "mesma lista de jogadores; vale a classe e o time escolhidos no saguão")
	ok(b.player.active and not b.over and not a.over, "os dois jogando")
	a.game._end(1, "teste")
	await w(500)
	a.setup._go.pressed.emit()
	await w(60)
	ok(map_of(a) != m0 and map_of(a) == map_of(b), "Começar sorteia outro mapa")
	a.queue_free()
	b.queue_free()
	await w(2)
