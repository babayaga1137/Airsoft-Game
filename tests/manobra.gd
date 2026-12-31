extends Node
## IA: com dois esquadrões contra o mesmo adversário, um o fixa e o outro vai pelo lado, inteiro e por caminho curto e
## escondido. E, em cada lance, os dois da dupla correm para abrigos separados.
## Conferência: godot --headless --path . --fixed-fps 60 tests/manobra.tscn
var m
var bad := 0
var all := [0, 0]      ## nos três mapas: chegou ao lado, manobras. Por mapa são poucas para um limite
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)
func seen(g, s, p, n):
	s.contacts = {}
	for i in n:
		var x = p + Vector2(i % 3 - 1, i / 3) * 3.0
		s.contacts[g.squads[0].units[i]] = {"pos": x, "t": g.clock, "err": 1.0, "y": g.world.height(x.x, x.y)}
func ready_cell(g, q, at):
	q.lead = q.men[0]; q.anchor = at; q.near = 4; q.fallen = null; q.wait = false; q.route = {}; q.route_t = -99.0; q.mood = ""; q.odds = 1.0; q.focus = Vector2.INF
	for i in 4:
		var p = g.nav.free_near(at + Vector2(i % 2, i / 2) * 3.0)
		q.men[i].global_position = Vector3(p.x, g.world.height(p.x, p.y), p.y)

func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	for place in (["mata", "cidade", "fabrica"] if OS.get_environment("Z_MAPA") == "" else [OS.get_environment("Z_MAPA")]):
		print(place)
		var tot = 0; var got = 0; var lat = 0; var clear = 0; var one = 0; var weak = 0; var side = 0; var there = 0; var gap = 0.0; var gaps = 0
		for sd in 10:
			var c = m.setup.cfg.duplicate(); c.skill = "Veterano"; c.merge({"place": place, "allies": 8, "foes": 8, "cls": "assault", "map": "medio", "seed": sd + 1, "mode": "eliminacao", "watch": true}, true)
			m.start("mata", c); await w(3)
			var g = m.game; var s = g.squads[1]      # só de bots
			for u in g.squads[0].units: u.set_physics_process(false)
			g.clock = 100.0
			var o = s.cells[0]; var q = s.cells[1]
			var home = g.nav.free_near(s.legal(g.base(1) * 0.45))
			var foe = g.nav.free_near(s.legal(home - g.base(1).normalized() * 42.0))
			var back = g.nav.free_near(s.legal(home + g.base(1).normalized() * 10.0))
			seen(g, s, foe, 3)
			ready_cell(g, o, home); ready_cell(g, q, back)
			o.focus = foe; o.focus_t = g.clock; o.odds = 0.4                       # quem fixaria não aguenta
			s._maneuver([o, q]); weak += int(q.route.is_empty()); q.route = {}; q.route_t = -99.0
			o.odds = 1.2; o.route_t = 1e9                                          # agora aguenta; o da frente não é quem sai
			s._maneuver([o, q]); tot += 1
			if not q.route.is_empty():
				got += 1
				var via = q.route.via
				lat += int(absf((via - foe).angle_to(o.anchor - foe)) > 0.9 and via.distance_to(foe) > 18.0)
				clear += int(Squad._far(g.nav.path(q.anchor, via, foe, 20.0), foe) >= 14.0)
				one += int(o.route.is_empty())
				var a0 = absf((q.anchor - foe).angle_to(o.anchor - foe))
				o.route_t = -99.0
				for t in 60:
					seen(g, s, foe, 3); await w(60)
					if absf((q.anchor - foe).angle_to(o.anchor - foe)) > 0.85: break
				side += 1; there += int(absf((q.anchor - foe).angle_to(o.anchor - foe)) > 0.85 and a0 < 0.85)
			# dupla: destinos do lance
			ready_cell(g, o, home); o.close = true
			s._rush(o, [o.men[0], o.men[1]], g.nav.free_near(home.move_toward(foe, 12.0)), foe)
			while not o.job.is_empty(): s._study(o)
			if o.movers.size() == 2: gap += o.men[0].post.distance_to(o.men[1].post); gaps += 1
		ok(weak == tot, "  não sai se quem fixa está em desvantagem: %d de %d" % [weak, tot])
		ok(got >= 3, "  manobrou: %d de %d (nos outros, nenhum caminho curto e escondido)" % [got, tot])
		ok(lat == got and clear == got and one == got, "  vai pelo lado %d, passa longe dele %d, e só um sai %d, de %d" % [lat, clear, one, got])
		all[0] += there; all[1] += side; print("       em até 60 s está a mais de 50 graus do outro esquadrão: %d de %d" % [there, side])
		ok(gaps > 0 and gap / maxi(gaps, 1) > 6.0, "  a dupla corre para abrigos a %.1f m um do outro, em média de %d" % [gap / maxi(gaps, 1), gaps])
	ok(all[0] >= all[1] * 0.6, "chegou ao lado, somando os mapas: %d de %d" % all)
	print("FIM, falhas: ", bad); get_tree().quit()
