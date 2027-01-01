extends Node
## Dominação em sequência: caminho das cinco zonas nos três cenários, regras, decisão dos esquadrões e sala.
## Conferência: godot --headless --path . --fixed-fps 60 tests/sequencia.tscn
## SEQ_PARTE=mapas, regras, ia ou sala roda só uma; SEQ_N=sementes por tamanho (mapas).
## Imagens em /tmp/seq_*.png: SEQ_IMG=mata (ou cidade, fabrica) xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/sequencia.tscn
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

var m
var bad := 0
var pair := []

func w(n):
	for i in n:
		await get_tree().physics_frame
		if not pair.is_empty():
			pair[1].net._off = pair[0].game.clock - Time.get_ticks_msec() * 0.001
			pair[1].game.clock = pair[0].game.clock

func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)

func make():
	var x = load("res://main.tscn").instantiate()
	add_child(x)
	return x

func open(place, size, s, n := 1, watch := false):
	var c = m.setup.cfg.duplicate()
	c.merge({"place": place, "allies": n if watch else n - 1, "foes": n, "cls": "assault", "map": size, "seed": s, "mode": "sequencia", "weather": "nublado", "skill": "Veterano", "watch": watch}, true)
	m.start("mata", c)
	await w(2)

func walk(a, b):
	var r = m.game.nav.path(a, b)
	var d = 0.0
	var p = a
	if r.is_empty() or r[-1].distance_to(b) > 4.0: return INF
	for q in r:
		d += p.distance_to(q)
		p = q
	return d

func _ready():
	m = make()
	await w(5)
	m.menu.visible = false
	var img = OS.get_environment("SEQ_IMG")
	if img != "":
		await images(img)
		get_tree().quit()
		return
	var only = OS.get_environment("SEQ_PARTE")
	if only in ["", "mapas"]: await maps()
	if only in ["", "regras"]: await rules()
	if only in ["", "ia"]: await orders()
	if only in ["", "sala"]:
		m.queue_free()
		await w(2)
		await room()
	print("FIM, falhas: ", bad)
	get_tree().quit(1 if bad else 0)

# ---------- mapas ----------
func maps():
	var n = int(OS.get_environment("SEQ_N")) if OS.get_environment("SEQ_N") != "" else 3
	for place in ["mata", "cidade", "fabrica"]:
		var seen = {}; var five = 0; var order = 0; var leg = 0.0; var gap = INF; var ratio = 0.0; var foot = 0.0; var shut = 0; var clear = INF; var turn = 0; var k = 0; var mirror = 0; var asym = 0
		for size in ["pequeno", "medio", "grande"]: for s in range(1, n + 1):
			await open(place, size, s)
			k += 1
			var f = m.world.flags.map(func(q): return q.pos)
			var b = m.world.bases
			if f.size() != 5: print("  sem cinco zonas: ", size, " ", s); continue
			five += 1
			seen[str(f)] = true
			mirror += int(f[2] == Vector2.ZERO and f[3] == -f[1] and f[4] == -f[0])
			# a seguinte é a mais próxima das que faltam, e cada uma fica mais longe da base que a anterior
			var good = true
			for i in 4:
				for j in range(i + 2, 5): good = good and f[i].distance_to(f[i + 1]) <= f[i].distance_to(f[j]) + 0.01
			good = good and f[0].distance_to(b[0]) < f[1].distance_to(b[0]) and f[1].distance_to(b[0]) <= f[1].distance_to(b[1]) + 1.0
			order += int(good)
			for i in 4: leg = maxf(leg, f[i].distance_to(f[i + 1]) / (m.world.half * 2.0))
			for i in 5: for j in i: gap = minf(gap, f[i].distance_to(f[j]))
			clear = minf(clear, f[0].distance_to(b[0]) - World.ZONE_R - m.world.flag_r)
			for i in 4:
				var x = walk(f[i], f[i + 1])
				if x == INF: shut += 1; print("  sem caminho ", place, " ", size, " ", s, " ", i)
				else: ratio = maxf(ratio, x / f[i].distance_to(f[i + 1]))
			var p = walk(b[0], f[0]); var q = walk(b[1], f[4])
			if p == INF or q == INF: shut += 1
			else: foot = maxf(foot, absf(p - q) / p)
			for i in range(-Nav.LIM + 2, Nav.LIM - 1): for j in range(0, Nav.LIM - 1): asym += int(m.game.nav.grid.is_point_solid(Vector2i(i, j)) != m.game.nav.grid.is_point_solid(Vector2i(-i, -j)))
		ok(five == k, "%s: %d mapas com cinco zonas, %d caminhos diferentes" % [place, five, seen.size()])
		ok(order == k, "  a zona seguinte é sempre a mais próxima das que faltam (%d de %d)" % [order, k])
		ok(leg < 0.47, "  trecho mais longo: %.0f%% da largura do mapa; zonas a pelo menos %.0f m uma da outra" % [leg * 100.0, gap])
		ok(gap > 2.0 * m.world.flag_r and clear > 0.0, "  círculos separados entre si e da área do spawn (folga de %.0f m)" % clear)
		ok(shut == 0, "  todas se alcançam a pé; o maior desvio é de %.1f vezes a linha reta" % ratio)
		ok(mirror == k and asym == 0 and foot < 0.2, "  igual para os dois times: malha girada 180 graus (%d diferenças); o caminho que os bots acham até a primeira zona difere em até %.0f%%" % [asym, foot * 100.0])
	# modo Domínio e os outros seguem com três lugares
	for mode in ["dominio", "posse"]:
		var c = m.setup.cfg.duplicate(); c.merge({"place": "cidade", "allies": 1, "foes": 1, "map": "medio", "seed": 2, "mode": mode}, true); m.start("mata", c); await w(2)
		ok(m.world.flags.size() == 3, "%s continua com três lugares" % mode)

# ---------- regras ----------
func stand(u, p):
	u.global_position = Vector3(p.x, m.world.floor_y(p, m.world.height(p.x, p.y) + 0.5) + 0.05, p.y)
	u.velocity = Vector3.ZERO

func run(g, s):      # só a captura, sem bots andando
	for i in int(s * 20.0): g._chain(0.05)

func rules():
	await open("mata", "pequeno", 3, 4, true)
	var g = m.game
	g.set_physics_process(false)
	for u in g.units: u.set_physics_process(false); u.process_mode = Node.PROCESS_MODE_DISABLED
	var f = g.flags
	var a = g.squads[0].units
	var b = g.squads[1].units
	ok(g.front(0) == 0 and g.front(1) == 4, "Azul começa por A; Amarelo, por E")
	stand(a[0], f[2].pos); run(g, 30)
	ok(f[2].owner == -1 and f[2].prog == 0.0, "zona fora da ordem não é tomada")
	stand(a[0], f[0].pos); run(g, 13.5); var early = f[0].owner; run(g, 1)
	ok(early == -1 and f[0].owner == 0 and g.points[0] == 1.0, "um jogador toma a zona em 14 s, e o placar conta zonas")
	for i in 3: stand(a[i], f[1].pos)
	run(g, 6.5); early = f[1].owner; run(g, 1)
	ok(early == -1 and f[1].owner == 0 and g.front(0) == 2, "três tomam a segunda em uns 7 s; a próxima é C")
	ok(range(5).map(func(i): return g.chain_time(i, 0)) == [14.0, 22.0, 30.0, 38.0, 46.0] and range(5).all(func(i): return g.chain_time(i, 1) == g.chain_time(4 - i, 0)), "quanto mais adiante na ordem de cada time, mais demora: 14 a 46 s para uma pessoa")
	for i in 3: stand(b[i], f[4].pos)
	run(g, 5)
	for i in 3: stand(b[i], f[3].pos)
	run(g, 8)
	ok(g.front(1) == 2 and g.front(0) == 2, "os dois times disputam C")
	stand(a[0], f[2].pos); stand(b[0], f[2].pos); stand(a[1], f[1].pos); stand(a[2], f[1].pos); run(g, 5)
	stand(a[1], f[2].pos); run(g, 15)
	ok(f[2].prog == 0.0, "um adversário dentro da zona já impede a captura, mesmo em minoria")
	stand(b[0], g.base(1)); run(g, 15.5)
	ok(f[2].owner == 0, "sem ele, dois do Azul tomam C em 15 s")
	for i in 3: stand(a[i], f[3].pos); stand(b[i], g.base(1))
	stand(b[3], f[2].pos); stand(a[3], f[1].pos)
	run(g, 13)
	ok(f[3].owner == -1 and g.front(0) == 3 and g.front(1) == 3, "D neutralizada: o Amarelo precisa retomá-la antes de voltar a C")
	var c0 = f[2].prog; run(g, 2)
	ok(f[2].owner == 0 and f[2].prog >= c0, "enquanto isso, C não pode ser tomada")
	var eta = g.chain_left(3, 0, 3); run(g, eta - 0.5); early = f[3].owner; run(g, 1)
	ok(early == -1, "o tempo que falta, mostrado na tela, confere (%.0f s)" % eta)
	ok(f[3].owner == 0 and g.points == [4.0, 1.0], "Azul com quatro zonas")
	for i in 3: stand(a[i], f[4].pos)
	run(g, 3); var half_ = f[4].prog
	for i in 4: stand(a[i], g.base(0)); stand(b[i], g.base(1))
	stand(a[0], f[4].pos + Vector2(m.world.flag_r + 1.0, 0)); run(g, 10)
	ok(f[4].prog < half_ and f[4].owner == 1, "captura abandonada se desfaz aos poucos; a 1 m do círculo de %.0f m não conta" % m.world.flag_r)
	var won = [-9, ""]
	g.ended.connect(func(x, why): won[0] = x; won[1] = why)
	for i in 3: stand(a[i], f[4].pos)
	run(g, 32)
	ok(won[0] == 0 and g.over, "quem toma a última zona ganha na hora: %s" % won[1])
	# tempo
	await open("mata", "pequeno", 3, 2, true)
	g = m.game; won[0] = -9
	g.ended.connect(func(x, _y): won[0] = x)
	g.flags[0].owner = 0; g.flags[0].prog = 1.0; g.flags[1].owner = 0; g.flags[1].prog = 1.0; g.flags[4].owner = 1; g.flags[4].prog = -1.0
	g.left = 0.03; await w(6)
	ok(won[0] == 0, "no fim do tempo ganha quem tem mais zonas")

# ---------- decisão ----------
func crowd(g, t, n):      # deixa n de pé no time
	for i in g.squads[t].units.size():
		g.squads[t].units[i].alive = i < n

func known(g, t, p, n):
	g.squads[t].contacts = {}
	for i in n:
		var u = g.squads[1 - t].units[i]
		if u.alive: g.squads[t].contacts[u] = {"pos": p + Vector2(i, 0), "t": g.clock, "err": 1.0, "y": 0.0}

func decide(g, t):      # quantos esquadrões atacam, depois de alguns segundos na mesma situação
	var s = g.squads[t]
	s.chief = null
	for i in 8:
		s._plan()

	return s.chief.count

func own(g, k):      # o Amarelo, todo de bots, tem as k zonas do lado dele; o Azul, o resto
	for i in 5:
		g.flags[i].owner = 1 if i > 4 - k else 0
		g.flags[i].prog = -1.0 if i > 4 - k else 1.0
	g.points = [5.0 - k, float(k)]

func orders():
	for n in [8, 12]:
		await open("mata", "medio", 4, n)
		var g = m.game
		g.set_physics_process(false)
		for u in g.units: u.process_mode = Node.PROCESS_MODE_DISABLED
		g.clock = 200.0
		var k = n / 4
		var s = g.squads[1]
		own(g, 3); known(g, 1, Vector2.ZERO, 0)
		ok(decide(g, 1) == 2, "%d x %d, ninguém visto perto de C: 2 de %d esquadrões atacam" % [n, n, k])
		known(g, 1, g.flags[2].pos, 2)
		var even = decide(g, 1)
		ok(even == k - 1, "  dois vistos perto de C: %d atacam, os outros defendem" % even)
		ok(s.cells.all(func(q): return q.flag == (1 if q.role == Sequencia.ATACA else 2)), "  quem ataca vai para B; quem defende, para C")
		crowd(g, 0, n / 3)
		ok(decide(g, 1) == k, "  adversário com um terço de pé: todos atacam")
		crowd(g, 0, n); known(g, 1, g.flags[2].pos, 4); g.flags[2].prog = -0.5
		ok(decide(g, 1) == 0, "  C sendo tomada e quatro vistos perto dela: todos defendem")
		own(g, 3); known(g, 1, Vector2.ZERO, 0); g.left = 60.0
		var late = decide(g, 1)
		own(g, 2)
		var behind = decide(g, 1)
		ok(late < 2 and behind == k, "  último minuto: com mais zonas, %d atacam; com menos, %d" % [late, behind])
		g.left = 600.0
		for i in 5: g.flags[i].owner = -1; g.flags[i].prog = 0.0
		s.chief = null; s._plan()
		var go = s.cells.map(func(q): return q.flag)
		go.sort()
		ok(go[-1] == 4 and go[0] == 5 - k, "  no começo, um toma E e os outros já vão para a frente: %s" % [go])
		own(g, 3); decide(g, 1)      # o ataque gasto se reúne antes de tentar de novo
		var x = s.cells.filter(func(q): return q.role == Sequencia.ATACA)
		for q in x: q.near = 1
		s.chief._pace(x, g.flags[1].pos)
		ok(not s.chief.go and x.all(func(q): return q.role == Sequencia.REUNE), "  ataque com um só de pé em cada esquadrão: reúne-se")
		for q in x: q.near = 4; q.role = Sequencia.ATACA; q.anchor = x[0].anchor
		s.chief._pace(x, g.flags[1].pos)
		ok(s.chief.go and x.all(func(q): return q.role == Sequencia.ATACA), "  completo e junto: sai de novo")

# ---------- sala ----------
func room():
	var a = make()
	var b = make()
	await w(5)
	var pa = Pipe.new()
	var pb = Pipe.new()
	pa.other = b.net; pa.mine = "host"
	pb.other = a.net; pb.mine = "amigo"
	a.net._js = pa
	b.net._js = pb
	var cc = a.setup.cfg.duplicate()
	cc.merge({"allies": 7, "foes": 7, "cls": "assault", "map": "pequeno", "mode": "sequencia", "place": "cidade"}, true)
	a.net.create("A", cc)
	b.net.cfg = cc.duplicate()
	b.net.enter(a.net.code, "B")
	b.net._event(["open", "host", ""])
	await w(5)
	a.net.choose("assault", 0)
	b.net.choose("assault", 1)
	await w(5)
	a._begin_net(a.net.launch(cc, a.air))
	pair = [a, b]
	await w(60)
	var ga = a.game
	var gb = b.game
	ok(gb.mode == "sequencia" and gb.flags.size() == 5 and ga.flags.map(func(f): return f.pos) == gb.flags.map(func(f): return f.pos), "sala: as mesmas cinco zonas nas duas máquinas")
	for i in 3: ga.flags[i].owner = 0; ga.flags[i].prog = 1.0
	ga.flags[4].owner = 1; ga.flags[4].prog = -1.0
	ga.flags[3].prog = -0.4
	await w(90)
	ok(gb.flags.map(func(f): return f.owner) == [0, 0, 0, -1, 1] and gb.front(1) == ga.front(1), "  donos e próxima zona chegam a quem entrou")
	ok(gb.points[0] == 3.0 and gb.points[1] == 1.0, "  placar: %s" % [gb.points])
	ok(gb.squads[1].cells.map(func(q): return q.role) == ga.squads[1].cells.map(func(q): return q.role) and gb.squads[1].cells.any(func(q): return q.role > 0), "  o que cada esquadrão faz também")

# ---------- imagens ----------
func shot(t):
	RenderingServer.render_loop_enabled = true
	await w(4)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/seq_%s.png" % t)
	RenderingServer.render_loop_enabled = false

func images(place):
	RenderingServer.render_loop_enabled = false
	await open(place, "medio", 5, 8)
	var g = m.game
	var p = m.player
	await w(30)
	for i in 3: g.flags[i].owner = 0; g.flags[i].prog = 1.0; g.flag_changed(i)
	for i in [3, 4]: g.flags[i].owner = 1; g.flags[i].prog = -1.0; g.flag_changed(i)
	g.flags[3].prog = -0.45
	var c = g.nav.free_near(g.flags[2].pos + (g.flags[1].pos - g.flags[2].pos).normalized() * 22.0)
	stand(p, c)
	var d = g.flags[3].pos - c
	p.yaw = atan2(-d.x, -d.y)
	await w(70)
	await shot(place + "_jogo")
	stand(p, g.nav.free_near(g.flags[3].pos - g.flags[3].pos.normalized() * 9.0))
	await w(20)
	await shot(place + "_tomando")
	m._toggle_map()
	await w(4)
	await shot(place + "_mapa")
