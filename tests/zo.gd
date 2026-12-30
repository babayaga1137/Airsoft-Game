extends Node
## IA: muitas quedas num mesmo trajeto fazem o esquadrão inteiro contornar e chegar pelo lado de quem atirava.
## Conferência: godot --headless --path . --fixed-fps 60 tests/zo.tscn
var m
var bad := 0
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)

func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	for place in (["mata", "cidade", "fabrica"] if OS.get_environment("Z_MAPA") == "" else [OS.get_environment("Z_MAPA")]):
		print(place)
		var tot = 0; var none = 0; var got = 0; var away = 0; var side = 0; var clean = 0; var old = 0; var few = 0; var pair = 0
		for sd in 8:
			var c = m.setup.cfg.duplicate(); c.skill = "Veterano"; c.merge({"place": place, "allies": 8, "foes": 8, "cls": "assault", "map": "medio", "seed": sd + 1, "mode": "dominio", "watch": true}, true)
			m.start("mata", c); await w(3)
			var g = m.game; var s = g.squads[1]      # só de bots
			for u in g.units: u.set_physics_process(false)
			g.set_physics_process(false); g.clock = 100.0
			var q = s.cells[0]; var o = s.cells[1]
			var home = g.nav.free_near(s.legal(g.base(1) * 0.6)); var goal = g.nav.free_near(s.legal(g.base(0) * 0.45))
			var way = g.nav.path(home, goal); var hot = Squad._along(way, home.distance_to(goal) * 0.5)
			var from = g.nav.free_near(s.legal(Squad._along(way, home.distance_to(goal) * 0.5 + 24.0)))
			for cell in [q, o]:
				for u in cell.men: u.global_position = Vector3(home.x, g.world.height(home.x, home.y), home.y)
				cell.lead = cell.men[0]; cell.anchor = home; cell.fallen = null; cell.wait = false; cell.route = {}; cell.route_t = -99.0
			s.losses = []
			if s._detour(q, goal) == goal: none += 1
			for i in s.too_many() - 1: s.lost(hot + Vector2(i * 2.0, 0), from)
			if s._detour(q, goal) == goal: few += 1
			q.route_t = -99.0; s.lost(hot - Vector2(2, 0), from); tot += 1
			var via = s._detour(q, goal)
			if via != goal:
				got += 1
				away += int(via.distance_to(hot) > Squad.KILLZONE)
				side += int(absf((hot - from).angle_to(via - from)) > 0.7)
				clean += int(Squad._far(g.nav.path(home, via, hot, Squad.KILLZONE), hot) > 6.0)
				o.route_t = -99.0; pair += int(s._detour(o, goal) == goal)
			q.route = {}; q.route_t = -99.0; g.clock += Squad.GRIEF + 1.0
			s.losses = s.losses.filter(func(l): return g.clock - l.t < Squad.GRIEF)
			if s._detour(q, goal) == goal: old += 1
			g.set_physics_process(true)
		ok(none == tot and few == tot, "  sem quedas, ou com poucas, segue reto: %d e %d de %d" % [none, few, tot])
		ok(got >= tot * 0.6, "  com quedas demais, escolheu outra rota: %d de %d (nos outros, não havia rota melhor)" % [got, tot])
		ok(away == got and side == got, "  passa longe das quedas: %d de %d; chega de lado para quem atirava: %d" % [away, got, side])
		ok(clean >= got * 0.8, "  o caminho até lá não cruza o lugar das quedas: %d de %d" % [clean, got])
		ok(pair == got, "  enquanto um esquadrão contorna, o outro segura a frente: %d de %d" % [pair, got])
		ok(old == tot, "  90 s depois, esquece: %d de %d" % [old, tot])
	print("FIM, falhas: ", bad); get_tree().quit()
