extends Node
## Clima: sorteio, visão dos bots, telhado, sol e ofuscamento.
## godot --headless --path . --fixed-fps 60 tests/clima.tscn
## Imagens em /tmp/clima_*.png: CLIMA_IMG=mata (ou cidade, fabrica) xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/clima.tscn
var m

func w(n):
	for i in n:
		await get_tree().physics_frame

func ok(c, t):
	print("OK     " if c else "FALHA  ", t)

func begin(place, k, sd = 7):
	var c = m.setup.cfg.duplicate()
	c.merge({"allies": 3, "foes": 3, "cls": "assault", "map": "pequeno", "seed": sd, "mode": "dominio", "place": place, "weather": k}, true)
	m.start("mata", c)
	await w(3)
	for u in m.game.units:
		if u is Bot:
			u.set_physics_process(false)
	for q in m.game.squads:
		q._next = 1e9

func look(yaw, pitch):
	m.player.yaw = yaw
	m.player.pitch = pitch

func at_sun(off = 0.0):
	var s = m.world.clima.sun_dir
	look(atan2(-s.x, -s.z) + off, asin(s.y))

func _ready():
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await w(5)
	m.menu.visible = false
	if OS.get_environment("CLIMA_IMG") != "":
		await images(OS.get_environment("CLIMA_IMG"))
	else:
		await logic()
	print("FIM")
	get_tree().quit()

func shot(n):
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/clima_%s.png" % n)
	RenderingServer.render_loop_enabled = false

func images(place):
	RenderingServer.render_loop_enabled = false      # só desenha o que vai ser salvo; depende de --fixed-fps
	m._update_active()
	var only = OS.get_environment("CLIMA_SO")          # ex.: CLIMA_SO=nublado,chuva
	for k in Clima.KINDS if only == "" else Array(only.split(",")):
		await begin(place, k)
		m._show_menu(false)
		m.hud.help.visible = false
		var s = m.world.clima.sun_dir
		look(atan2(-s.x, -s.z) + 0.75, 0.10)
		await w(70)
		await shot("%s_%s" % [place, k])
		if only != "":                    # só o céu
			m.player.pitch = 0.65
			await w(20)
			await shot("%s_%s_ceu" % [place, k])
		if k in ["chuva", "neve"]:        # de dentro de uma construção
			var b = m.world.builds.filter(func(q): return q.kind in ["casa", "cabana", "galpao", "casebre"] and (not q is Casa or q.open() and q.type != "patio"))[0]
			m.player.global_position = Vector3(b.c.x + 1.0, m.world.floor_y(b.c, 0.5) + 0.1, b.c.y + 0.5)
			await w(40)
			await shot("%s_%s_dentro" % [place, k])
		if k == "sol":
			at_sun(0.5)
			await w(30)
			await shot("%s_sol_glare" % place)
			at_sun()
			await w(80)
			var hh = m.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(m.player.cam.global_position, m.player.cam.global_position + s * 160.0, 3, [m.player.get_rid()]))
			if not hh.is_empty():
				print("tapado por ", hh.collider.get_meta_list(), hh.position)
			print("veu ", m.glare.veil, " sol ", m.glare.seen)
			await shot("%s_sol_cega" % place)
			at_sun(1.0)
			m.player.pitch = 0.0
			await w(24)
			await shot("%s_sol_depois" % place)

func logic():
	var n = {}
	for i in 2000:
		var k = Clima.pick({"weather": ""}, i)
		n[k] = n.get(k, 0) + 1
	print("sorteio em 2000 sementes: ", n)
	ok(n.size() == 5, "o sorteio dá os cinco climas")
	ok(Clima.pick({"weather": ""}, 5) == Clima.pick({"weather": ""}, 5) and Clima.pick({"weather": "neve"}, 5) == "neve" and Clima.pick({}, 5) == "nublado", "mesma semente, mesmo clima; o escolhido vale")
	var maps = []
	for k in Clima.KINDS:
		await begin("mata", k)
		maps.append(hash([m.world.flags, m.world.obstacles.size(), m.world.obstacles[50], m.world.height(13.0, 9.0)]))
		var c = m.world.clima
		print("%-8s visão a 20, 40, 60, 80 m: %.2f %.2f %.2f %.2f" % [k, c.clear(20), c.clear(40), c.clear(60), c.clear(80)])
	ok(maps.count(maps[0]) == 5, "o clima não muda o mapa")
	# bot de frente para um adversário em campo aberto
	for q in [["nublado", 55.0], ["neblina", 30.0], ["neblina", 55.0], ["neblina", 75.0]]:
		await begin("mata", q[0])
		var b = m.game.squads[1].units[0]
		var p = m.player
		b.global_position = Vector3(0, 60, 0)          # acima das copas: só o ar entre os dois
		p.global_position = Vector3(0, 60, q[1])
		b.yaw = PI
		var t = 0.0
		while t < 12.0 and b.target != p:
			p.global_position = Vector3(0, 60, q[1])
			b._perceive(0.1)
			t += 0.1
		print("%s a %d m: %s" % [q[0], q[1], "viu em %.1f s" % t if b.target == p else "não viu em 12 s"])
		if q[1] == 75.0:
			ok(b.target != p, "na neblina o bot não vê a 75 m")
		if q[1] == 30.0:
			ok(b.target == p, "na neblina o bot vê a 30 m")
	# telhado
	for place in ["mata", "cidade", "fabrica"]:
		await begin(place, "chuva")
		var c = m.world.clima
		var i = 0
		while not c.ready_cover and i < 600:
			await w(1)
			i += 1
		var inn = 0
		var tot = 0
		for b in m.world.builds:
			if b.kind in ["cabana", "casebre", "galpao"] or b is Casa and b.open() and b.type != "patio":
				tot += 1
				inn += int(c.covered(Vector3(b.c.x, m.world.floor_y(b.c, 0.5) + 1.6, b.c.y)))
		var s = m.world.bases[0]
		for b in m.world.builds:
			if b is Galpao:
				var g = 0
				for q in 60:
					g += int(c.covered(Vector3(b.c.x + randf_range(-9, 9), 1.6, b.c.y + randf_range(-6, 6))))
				print("galpão: %d de 60 pontos cobertos (faltam telhas)" % g)
		ok(inn >= tot * 0.6 and tot > 0 and not c.covered(Vector3(s.x, m.world.height(s.x, s.y) + 1.6, s.y)), "%s: coberto dentro de %d de %d construções, aberto no spawn; malha em %d quadros" % [place, inn, tot, i])
	# sol e ofuscamento
	await begin("mata", "sol")
	m._show_menu(false)
	m.player.global_position = Vector3(0, 60, 0)
	m.player.set_physics_process(false)
	m.player.set_process(false)
	var s = m.world.clima.sun_dir
	print("altura do sol %.0f graus" % rad_to_deg(asin(s.y)))
	ok(absf(Vector2(s.x, s.z).normalized().dot(m.world.axis)) < 0.5, "sol de lado para os dois times")
	m.player.cam.look_at(m.player.cam.global_position + s)
	await w(60)
	ok(m.glare.veil > 0.45 and m.glare.veil < 0.7, "olhar para o sol ofusca, sem tapar tudo (%.2f)" % m.glare.veil)
	m.player.cam.look_at(m.player.cam.global_position + Vector3(s.x, 0.0, s.z).rotated(Vector3.UP, 1.2))
	await w(20)
	ok(m.glare.veil > 0.2 and m.glare.after > 0.5, "ao desviar, a claridade diminui aos poucos e fica a mancha (%.2f)" % m.glare.veil)
	await w(200)
	ok(m.glare.veil < 0.03 and m.glare.after == 0.0, "a visão volta")
	var wall = m.world.box(Vector3(4, 4, 0.2), m.player.cam.global_position + s * 6.0, Color.WHITE, "madeira")
	wall.look_at(m.player.cam.global_position)
	m.player.cam.look_at(m.player.cam.global_position + s)
	await w(200)
	ok(m.glare.veil < 0.03 and m.glare.seen < 0.05, "parede na frente do sol: sem brilho nem ofuscamento")
	await begin("mata", "nublado")
	ok(not m.glare.visible, "nublado: sem brilho")
	# repetir a partida
	var same = 0
	for i in 4:
		await begin("mata", "" if i < 3 else "neve", 100 + i)
		var a = [m.world.clima.kind, m.world.clima.sun_dir]
		m._repeat()
		await w(2)
		same += int(a == [m.world.clima.kind, m.world.clima.sun_dir])
	ok(same == 4, "a partida repetida tem o mesmo clima, sorteado ou escolhido")
