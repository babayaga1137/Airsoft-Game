extends "res://tests/zn.gd"
## Escolher o esquadrão na sala: juntos ou separados, vagas, troca de time e a partida que sai disso (três máquinas no mesmo processo).
## godot --headless --path . --fixed-fps 60 tests/escolha.tscn
## Imagem em /tmp/escolha.png: ESCOLHA_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/escolha.tscn
class Hub:                                 # liga quem hospeda a vários amigos
	extends RefCounted
	var nets := {}
	var mine := ""
	func send(to, data, _rel): nets[to]._event.call_deferred(["msg", mine, data])
	func host(_c): pass
	func join(_c): pass
	func close(): pass
	func people(_a, _b): pass
	func place(_s): return "0"

func man(s, c := "assault"): return {"cls": c, "peer": "p%d" % randi(), "squad": s}
func plan(hs, bots): return hs.map(func(s): return man(s)) + Roster.squad(bots, []).map(func(c): return {"cls": c, "peer": ""})
func split(p):
	var w = Squad.assign(p); return Squad.used(p).map(func(i): return [Squad.NAMES[i], w.count(Squad.used(p).find(i))])

func _ready():
	rules()
	await room()
	print("FIM")
	get_tree().quit()

func rules():
	ok(split(plan([0, 0], 6)) == [["Alfa", 4], ["Bravo", 4]], "juntos, com 6 bots: 4 + 4")
	ok(split(plan([0, 1], 6)) == [["Alfa", 4], ["Bravo", 4]], "separados, com 6 bots: 4 + 4")
	ok(split(plan([0, 1], 0)) == [["Alfa", 1], ["Bravo", 1]], "dois separados sem bots: um em cada")
	ok(split(plan([2], 3)) == [["Charlie", 4]], "sozinho no Charlie com 3 bots: só o Charlie")
	ok(split(plan([0, 1, 2], 5)) == [["Alfa", 3], ["Bravo", 3], ["Charlie", 2]], "três separados com 5 bots: 3 + 3 + 2")
	var bad = 0; var n = 0
	for h in range(0, 13): for k in 40:
		for b in range(0, 13 - h):
			var c = [0, 0, 0]; var hs = []
			for i in h:
				var s = randi() % 3
				while c[s] >= 4: s = (s + 1) % 3
				c[s] += 1; hs.append(s)
			var p = plan(hs, b); p.shuffle(); n += 1
			var on = Squad.used(p); var w = Squad.assign(p)
			for i in p.size(): if p[i].peer != "" and on[w[i]] != p[i].squad: bad += 1
			for i in on.size(): if w.count(i) < 1 or w.count(i) > 4: bad += 1
	ok(bad == 0, "%d times sorteados: cada pessoa onde escolheu, esquadrões de 1 a 4" % n)
	ok(split(plan([0, 0, 0, 0, 0], 0)) == [["Alfa", 4], ["Bravo", 1]], "plano com 5 no mesmo: o quinto vai ao seguinte")

func lobby(m): return m.setup._people.get_parsed_text()

func room():
	var img = OS.get_environment("ESCOLHA_IMG") != ""
	var a = make(); var b = make(); var c = make(); await w(5)
	if img: a.get_parent().size = Vector2i(1280, 720); a.get_parent().render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var ha = Hub.new(); ha.mine = "host"; ha.nets = {"ana": b.net, "beto": c.net}; a.net._js = ha
	for q in [[b, "ana"], [c, "beto"]]:
		var h = Hub.new(); h.mine = q[1]; h.nets = {"host": a.net}; q[0].net._js = h
	var cc = a.setup.cfg.duplicate(); cc.merge({"allies": 5, "foes": 7, "map": "pequeno"}, true)
	a.setup.restore(cc); a.net.create("Lucas", cc); a.net.lobby_changed.emit()
	for q in [[b, "Ana"], [c, "Beto"]]:
		q[0].net.cfg = cc.duplicate(); q[0].net.enter(a.net.code, q[1]); q[0].net._event(["open", "host", ""]); await w(5)
	b.net.choose("sniper", 0); c.net.choose("dmr", 0); await w(5)
	var at = func(m): return ["host", "ana", "beto"].map(func(p): return int(m.net.people[p].squad))
	ok(at.call(a) == [0, 0, 0], "quem entra fica no Alfa, com os outros")
	b.setup._squads[1].pressed.emit(); c.setup._squads[1].pressed.emit(); await w(5)
	ok(at.call(a) == [0, 1, 1] and at.call(b) == at.call(a) and at.call(c) == at.call(a), "Ana e Beto escolhem o Bravo: as três máquinas sabem")
	ok(b.setup._squads[1].button_pressed and not b.setup._squads[0].button_pressed and b.setup._squads[1].text == "Bravo 2/4" and a.setup._squads[0].text == "Alfa 1/4", "botões: o escolhido marcado, com as vagas")
	print(lobby(a))
	ok(lobby(b).contains("Ana (Sniper)  você") and lobby(b).contains("Bravo"), "a lista mostra os esquadrões")
	if img:
		await w(10); await RenderingServer.frame_post_draw; a.get_viewport().get_texture().get_image().save_png("/tmp/escolha.png"); return
	var g = []                              # o que se vê no saguão é o que a partida monta
	a._begin_net(a.net.launch(a.setup.cfg, a.air)); await w(60)
	for m in [a, b, c]: g.append(m.game.squads.map(func(q): return q.cells.map(func(z): return [z.name, z.men.map(func(u): return u.nick)])))
	ok(g[0] == g[1] and g[0] == g[2], "partida: os mesmos esquadrões nas três máquinas")
	var A = a.game.squads[0]; var P = a.game.peers
	ok(A.cell_of(a.player).name == "Alfa" and A.cell_of(P.ana).name == "Bravo" and A.cell_of(P.beto) == A.cell_of(P.ana), "Lucas no Alfa; Ana e Beto no Bravo")
	ok(A.cells.map(func(z): return z.men.size()) == [4, 4], "bots completam os dois: 4 + 4")
	ok(A.cells[0].lead == a.player and A.cells[1].lead in [P.ana, P.beto], "cada esquadrão é conduzido por uma pessoa")
	ok(b.game.squads[0].cell_of(b.player).name == "Bravo", "na tela da Ana, o esquadrão dela é o Bravo")
	a.net.mark(Vector3(5, 1, 5)); await w(5)
	ok(b.player.squad.pings.is_empty(), "marca do Lucas não aparece para quem está em outro esquadrão")
	b.net.mark(Vector3(6, 1, 5)); await w(5)
	ok(c.player.squad.pings.size() == 1, "marca da Ana aparece para o Beto")
	a.net.to_lobby(); a._open_lobby(); await w(10)
	ok(at.call(a) == [0, 1, 1] and b.setup.visible and b.setup._squads[1].button_pressed, "de volta ao saguão, a escolha continua")
	# vagas e troca de time
	for i in 3: a.net.people["x%d" % i] = {"nick": "X", "cls": "assault", "team": 1, "squad": 1}
	a.net.people["x3"] = {"nick": "X", "cls": "assault", "team": 1, "squad": 1}
	for i in 4: ha.nets["x%d" % i] = Node.new(); ha.nets["x%d" % i].set_script(load("res://tests/surdo.gd"))
	b.net.choose("sniper", 1); await w(5)
	ok(at.call(a)[1] == 0 and int(a.net.people.ana.team) == 1, "Ana troca de time e o Bravo de lá está cheio: vai para o Alfa")
	ok(b.setup._squads[1].disabled and b.setup._squads[1].text == "Bravo 4/4", "esquadrão cheio fica desligado")
	b.net.choose_squad(1); await w(5)
	ok(at.call(a)[1] == 0 and b.setup._comp.text == Net.FULL, "pedido para um cheio é recusado, com aviso")
	b.net._json("host", {"t": "esq", "i": 9}); await w(5)
	ok(at.call(a)[1] == 0, "índice inválido é ignorado")
	a.setup._squads[2].pressed.emit(); await w(5)
	ok(at.call(b)[0] == 2, "quem hospeda também escolhe")
