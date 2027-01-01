extends Node
## Peças das armas: miras, distância ao olho, suporte, zero, tela, partida e o que chega pela rede.
## godot --headless --path . --fixed-fps 60 tests/pecas.tscn (PECAS_IMG=1, com xvfb e --rendering-driver opengl3, grava /tmp/pecas_*.png)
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
	if OS.get_environment("PECAS_IMG") == "":
		return
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/pecas_%s.png" % n)

## Altura da BB em relação ao centro da mira a d metros, atirando do jeito que o jogo atira.
func miss(p, d):
	var l = p.load_
	var t = Solver.run(l, p.bbs.air.calm(), l.zero_elev, d + 2.0, 60.0)
	return t.y[int(d)]

func _ready():
	var keep = FileAccess.get_file_as_bytes(Parts.CFG) if FileAccess.file_exists(Parts.CFG) else null
	DirAccess.remove_absolute(Parts.CFG)
	# 1. de fábrica, nada muda
	for c in Roster.WEAPONS:
		var l = Loadout.new()
		Roster.apply(l, c)
		var z = l.zero_dist
		Parts.apply(l, c, Parts.stock(c))
		ok(l.zero_dist == z and is_equal_approx(l.sight_height, 0.055), "%s de fábrica: zero de %d m, mira a 5,5 cm" % [c, z])
	ok(Parts.GUNS.assault.sights.all(func(q): return Parts.SIGHTS[q].kind != "scope") and Parts.GUNS.dmr.sights == ["lpvo"] and Parts.GUNS.sniper.sights.all(func(q): return q.begins_with("luneta")), "Assault só 1x, DMR só LPVO, Sniper só luneta")
	var cf = ConfigFile.new()
	cf.set_value("pecas", "assault", {"mira": "lpvo", "tinta": "tan"})
	cf.save(Parts.CFG)
	ok(Parts.chosen("assault").mira == "holo" and Parts.chosen("assault").tinta == "tan", "quem tinha LPVO guardada na M4 volta à holográfica, com o resto igual")
	DirAccess.remove_absolute(Parts.CFG)
	# 2. valor estranho do arquivo ou da rede
	var odd = Parts.clean("assault", {"mira": "canhao", "dist": 900, "alt": -4, "cor": 7, "zero": NAN, "tinta": ["x"]})
	ok(odd.mira == "holo" and odd.dist == 40 and odd.alt == 0 and odd.cor == "vermelho" and odd.zero == 40 and odd.tinta == "fabrica", "valor inválido volta ao de fábrica ou ao limite")
	ok(Roster.WEAPONS.all(func(k): return Parts.clean_looks("x").has(k)) and Parts.clean("support", {"mira": "dot"}).mira == "", "Support segue sem mira")
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await w(5)
	var p = m.player
	m._show_menu(false)
	# 3. cada mira de cada arma, no estande
	for c in Roster.WEAPONS:
		m.panel.apply_preset(Roster.info(c).preset)
		p.refit()
		for s in Parts.GUNS[c].sights:
			var d = Parts.stock(c)
			d.mira = s
			d.zero = Parts.GUNS[c].zero[0] + 10
			Parts.keep(c, d)
			m._refit(c)
			p.scoped = true
			await w(60)
			var k = Parts.SIGHTS[s]
			ok(p.wep == c and p.optic == k.kind and p.scoped and p.gun.position.distance_to(p.aim_pos()) < 0.004 and p.scope_on() == (k.kind == "scope")
				and absf(miss(p, d.zero)) < 0.01, "%s com %s: mira alinhada; a %d m a BB passa a %.1f cm do centro" % [c, k.title, d.zero, miss(p, d.zero) * 100.0])
			if k.kind == "scope":
				for i in 40: p._zoom(1.2)
				var hi = p.zoom
				for i in 40: p._zoom(1.0 / 1.2)
				ok(hi == k.zoom[1] and p.zoom == k.zoom[0], "   aumento de %.0f a %.0fx" % [p.zoom, hi])
			await pic("%s_%s" % [c, s])
			p.scoped = false
	# 4. distância do red dot e suporte
	m.panel.apply_preset(Roster.CLASSES.assault.preset)
	p.refit()
	var eye = []
	for dist in [10, 25, 40]:
		var d = Parts.stock("assault")
		d.mira = "dot"
		d.dist = dist
		d.alt = 2
		Parts.keep("assault", d)
		m._refit("assault")
		p.scoped = true
		await w(60)
		eye.append(p.aim_pos().z)
		ok(is_equal_approx(p.sight[2], dist * 0.01) and is_equal_approx(p.load_.sight_height, 0.071), "red dot a %d cm do olho, suporte alto: 7,1 cm acima do cano" % dist)
		await pic("dist_%d" % dist)
	ok(is_equal_approx(eye[0], eye[1]) and is_equal_approx(eye[1], eye[2]), "o rosto não sai do lugar na coronha: só a mira anda")
	p.scoped = false
	# 5. a tela: abre com o que está guardado, muda, guarda e volta ao de fábrica
	m._show_menu(true)
	m._open_armory("assault", "menu")
	await w(3)
	var a = m.armory
	ok(a.visible and not p.active and a.look.dist == 40 and a._rows.dist[1].value == 40, "tela aberta com o que estava guardado")
	a._rows.dist[1].value = 22
	ok(Parts.chosen("assault").dist == 22 and is_equal_approx(p.sight[2], 0.22), "controle de distância: guardado e já na arma do estande")
	for c in Roster.WEAPONS:
		a.show_gun(c)
		await w(20)
		await pic("tela_" + c)
		ok(get_viewport().get_visible_rect().encloses(a.get_global_rect()), "tela de %s cabe" % c)
	a.show_gun("assault")
	a._change("mira", "dot")
	a._change("tinta", "tan")
	a._change("punho", "angular")
	a._rows.zero[1].value = 50
	await w(20)
	await pic("tela_lpvo")
	if OS.get_environment("PECAS_IMG") != "":      # de lado, para conferir a peça no trilho
		a._drag = 99.0
		for q in [["assault", "dot", 40], ["assault", "dot", 10], ["assault", "holo", 40], ["assault", "ferro", 15], ["dmr", "lpvo", 0], ["sniper", "luneta9", 0], ["sniper", "luneta4", 0], ["pistol", "mini", 0]]:
			a.show_gun(q[0]); a._change("mira", q[1]); a._change("dist", q[2]); a._turn = -PI / 2 + 0.25; a._tilt = 0.1
			await w(3)
			await pic("lado_%s_%s_%d" % q)
		a.show_gun("assault"); a._change("mira", "dot")
	a.show_gun("dmr")
	ok(a.look.mira == "lpvo" and not a._rows.dist[0].visible and not a._rows.ret[0].visible and a._rows.aumento[0].visible, "com luneta: aumento no lugar de distância e retículo")
	a.show_gun("assault")
	a.closed.emit()
	ok(m.menu.visible and not a.visible, "Pronto volta ao menu")
	a.open("dmr")
	a.closed.emit()
	ok(p.wep == "dmr", "no estande, sai com a arma mexida na mão")
	m._open_setup()
	m.setup.customize.emit("assault")
	ok(a.visible and not m.setup.visible, "da partida também abre")
	a.closed.emit()
	ok(m.setup.visible, "e volta para a partida")
	await w(20)
	await pic("partida")
	# 6. na partida: peças em uso, e a troca no meio só vale na próxima vida
	m._begin({"cls": "assault", "allies": 1, "foes": 1, "skill": "Realista", "mode": "dominio", "ff": false, "minutes": 15, "place": "mata", "map": "pequeno", "wood": "", "weather": "sol", "seed": 5})
	await w(5)
	p = m.player
	var bots = m.game.units.filter(func(u): return u is Bot)
	ok(p.parts.mira == "dot" and p.optic == "holo" and p.load_.zero_dist == 50.0 and absf(miss(p, 50)) < 0.01, "partida: red dot na M4, zero de 50 m")
	ok(m.game.guns.assault.zero_dist == 40.0 and bots.all(func(b): return b.looks.is_empty()), "bots seguem com as de fábrica")
	m._show_menu(true)
	m._open_armory("assault", "menu")
	ok(get_tree().paused, "sozinho, a partida fica parada com a tela aberta")
	a._change("mira", "ferro")
	a.closed.emit()
	m._show_menu(false)
	ok(p.parts.mira == "dot", "no meio da partida, a arma na mão não muda")
	p.revive(p.p2())
	ok(p.parts.mira == "ferro" and p.optic == "iron" and p.load_.zero_dist == 50.0, "na volta, já é a nova")
	p.swap(1)
	ok(p.wep == "pistol" and p.optic == "holo" and p.load_.zero_dist == 15.0, "pistola com o mini red dot e o zero dela")
	# 7. sala: a peça viaja com a pessoa e aparece no boneco
	var plan = Match.make_plan({"allies": 0, "foes": 0}, [{"peer": "x", "nick": "X", "cls": "dmr", "team": 0, "fit": "", "pecas": JSON.parse_string(JSON.stringify({"sniper": {"mira": "luneta4", "tinta": "tan"}, "assault": {"mira": "lpvo"}, "dmr": {"mira": "luneta9"}}))}])
	var look = Parts.clean_looks(plan[0].pecas)
	ok(look.sniper.mira == "luneta4" and look.sniper.tinta == "tan" and look.assault.mira == "holo" and look.dmr.mira == "lpvo", "peças chegam pela rede; mira que a classe não usa cai na de fábrica")
	var n0 = Node3D.new()
	add_child(n0)
	var s0 = Kit.soldier(n0, "sniper", Color.RED, "multicam")
	var s1 = Kit.soldier(n0, "sniper", Color.RED, "multicam", look)
	var size = func(g): return g.get_child(0).mesh.get_aabb()
	ok(size.call(s0.gun) != size.call(s1.gun), "o boneco da outra pessoa mostra a mira dela")
	m.queue_free()
	await w(2)
	await room()
	if keep == null:
		DirAccess.remove_absolute(Parts.CFG)
	else:
		FileAccess.open(Parts.CFG, FileAccess.WRITE).store_buffer(keep)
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

## Duas máquinas no mesmo processo. O arquivo de peças é um só: cada uma lê o que está nele na hora de se apresentar.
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
	cc.merge({"allies": 1, "foes": 1, "cls": "assault", "map": "pequeno", "mode": "dominio"}, true)
	var set_sight = func(s, col):
		var d = Parts.stock("assault")
		d.mira = s
		d.tinta = col
		Parts.keep("assault", d)
	set_sight.call("holo", "tan")
	a.net.create("A", cc)
	set_sight.call("dot", "verde")
	b.net.cfg = cc.duplicate()
	b.net.enter(a.net.code, "B")
	b.net._event(["open", "host", ""])
	await w(5)
	ok(a.net.people.amigo.pecas.assault.mira == "dot" and b.net.people.host.pecas.assault.mira == "holo", "sala: cada um recebe as peças do outro")
	b._open_lobby()
	b.setup.customize.emit("assault")
	b.armory._change("mira", "ferro")
	b.armory.closed.emit()
	await w(5)
	ok(b.setup.visible and a.net.people.amigo.pecas.assault.mira == "ferro", "trocar no saguão avisa quem hospeda")
	b.setup.customize.emit("assault")
	a._begin_net(a.net.launch(cc, a.air))
	await w(30)
	ok(b.game != null and not b.armory.visible and b.player.active, "a partida começa com a tela de peças aberta: ela fecha")
	var f = a.game.units[b.game.player.id]
	var h = b.game.units[a.game.player.id]
	ok(f.looks.assault.mira == "ferro" and f.looks.assault.tinta == "verde" and h.looks.assault.tinta == "tan", "cada boneco com a arma do dono, nas duas máquinas")
	b._show_menu(true)
	b._open_armory("assault", "menu")
	ok(not get_tree().paused and b.armory.visible, "na sala a partida não para")
	b.armory.closed.emit()
	a.queue_free()
	b.queue_free()
	await w(2)
