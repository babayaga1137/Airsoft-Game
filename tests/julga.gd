extends Node
## IA: o esquadrão inteiro avança com superioridade de gente e posição, segura sem ela e recua em clara desvantagem.
## Os adversários ficam longe dali: o que conta é o que o time viu ou ouviu (contacts), não onde eles estão de verdade.
## Conferência: godot --headless --path . --fixed-fps 60 tests/julga.tscn
var m
var bad := 0
var all := [0, 0]      ## nos três mapas: avançou junto, avanços. Por mapa são poucos para um limite
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)

## n adversários dados como vistos agora em volta de p.
func seen(g, s, p, n):
	s.contacts = {}
	for i in n:
		var x = p + Vector2(i % 3 - 1, i / 3) * 3.0
		s.contacts[g.squads[0].units[i]] = {"pos": x, "t": g.clock, "err": 1.0, "y": g.world.height(x.x, x.y)}

func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	for place in (["mata", "cidade", "fabrica"] if OS.get_environment("Z_MAPA") == "" else [OS.get_environment("Z_MAPA")]):
		print(place)
		var res := {"superior": {}, "igual": {}, "inferior": {}}
		var runs := {"superior": [0, 0], "igual": [0, 0], "inferior": [0, 0]}
		var tot = 0; var away = 0; var near = 0; var none = 0; var still = 0; var push = 0; var safe = 0
		for sd in 8:
			var c = m.setup.cfg.duplicate(); c.skill = "Veterano"; c.merge({"place": place, "allies": 8, "foes": 8, "cls": "assault", "map": "medio", "seed": sd + 1, "mode": "eliminacao", "watch": true}, true)
			for k in ["superior", "igual", "inferior"]:
				m.start("mata", c); await w(3)
				var g = m.game; var s = g.squads[1]      # só de bots
				for u in g.squads[0].units: u.set_physics_process(false)
				g.clock = 100.0
				var q = s.cells[0]; var o = s.cells[1]
				var home = g.nav.free_near(s.legal(g.base(1) * 0.35))
				var foe = g.nav.free_near(s.legal(home - g.base(1).normalized() * 34.0))
				for i in 4:
					var p = g.nav.free_near(home + Vector2(i % 2, i / 2) * 3.0)
					q.men[i].global_position = Vector3(p.x, g.world.height(p.x, p.y), p.y)
				q.lead = q.men[0]; q.anchor = home
				q.route_t = 1e9; o.route_t = 1e9      # sem manobra entre esquadrões, que tem o seu teste (manobra.tscn)
				if k == "superior":                     # o outro esquadrão está junto; do outro lado sobraram dois
					for i in 4:
						var p = g.nav.free_near(home + Vector2(i % 2 - 3, i / 2) * 3.0)
						o.men[i].global_position = Vector3(p.x, g.world.height(p.x, p.y), p.y)
					for u in g.squads[0].units.slice(2): u.alive = false; u.gone = true
				else:
					for u in o.men: u.alive = false; u.gone = true
				var n = {"superior": 2, "igual": 4, "inferior": 8}[k]
				if k == "igual":
					for u in g.squads[0].units.slice(4): u.alive = false; u.gone = true
				var a0 = q.men.map(func(u): return u.p2())
				var first := ""
				for t in (20 if k == "superior" else 12):      # avançando, uma dupla vai enquanto a outra cobre: dá tempo às duas
					seen(g, s, foe, n); await w(60)
					if t == 1: first = q.mood
					if t > 2 and q.mood == "segurar":
						for u in q.men: near += 1; still += int((u.p2() - q.stand).dot((foe - q.stand).normalized()) < 9.0)
					if t > 2:
						for u in q.men:
							runs[k][0] += 1; runs[k][1] += int(q.men.filter(func(x): return x != u).map(func(x): return x.p2().distance_to(u.p2())).min() > 15.0)
				res[k][first] = res[k].get(first, 0) + 1
				var d = range(4).map(func(i): return q.men[i].p2().distance_to(foe) - a0[i].distance_to(foe))
				if k == "inferior" and first == "recuar":
					tot += 1; away += int(d.filter(func(x): return x > 3.0).size() >= 3); none += int(d.min() > -4.0)
				if k == "superior" and first == "avançar": push += int(d.filter(func(x): return x < -3.0).size() >= 3); safe += 1
		print("  decisões: ", res)
		ok(res.superior.get("avançar", 0) >= 7, "  com superioridade, avança: %d de 8" % res.superior.get("avançar", 0))
		all[0] += push; all[1] += safe; print("       e vai junto: pelo menos 3 dos 4 em %d de %d" % [push, safe])
		ok(res.igual.get("avançar", 0) <= 3, "  sem superioridade, não avança: %d de 8" % (8 - res.igual.get("avançar", 0)))
		ok(near > 0 and still >= near * 0.88, "  quem segura não vai ao encontro do adversário: %.0f%% do tempo" % (100.0 * still / maxi(near, 1)))
		ok(res.inferior.get("avançar", 0) == 0 and tot >= 5, "  4 contra 8, recua: %d de 8" % tot)
		ok(away >= tot * 0.8 and none == tot, "  e recua junto: pelo menos 3 dos 4 em %d de %d; ninguém foi para a frente em %d" % [away, tot, none])
		for k in runs: ok(runs[k][1] <= runs[k][0] * 0.12, "  sozinho, a mais de 15 m dos seus (%s): %.0f%% do tempo" % [k, 100.0 * runs[k][1] / runs[k][0]])
	ok(all[0] >= all[1] * 0.7, "avança junto, somando os mapas: %d de %d" % all)
	print("FIM, falhas: ", bad); get_tree().quit()
