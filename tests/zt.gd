extends Node
## Som: cada arma toca o som certo, perto e longe; níveis por distância e barricada no caminho.
func w(n): for i in n: await get_tree().physics_frame
func _ready():
	var m = load("res://main.tscn").instantiate(); add_child(m); await w(5)
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 0, "foes": 1, "cls": "assault", "map": "pequeno", "seed": 5}, true); m.menu.visible = false; m.start("mata", cc); await w(5)
	var g = m.game; var p = m.player; var x: Sfx = m.sfx; for u in g.squads[1].units: u.set_physics_process(false); u.global_position.y = 90
	for c in ["assault", "dmr", "support", "sniper"]:
		p.equip(c, g.guns); x._queue.clear(); await w(3); p.shoot(); var q = x._queue.map(func(v): return [v[1], snappedf(v[0] - x._t, .01), snappedf(v[3], .1)])
		x._queue.clear(); x.shot(c, p.cam.global_position + Vector3(0, 0, -40)); print(c, " perto ", q, "  a 40 m ", x._queue.map(func(v): return [v[1], snappedf(v[3], .1)]))
	var up := Vector3.UP * 60.0       # acima de tudo: caminho livre
	var last := 0.0
	for d in [0.4, 2, 5, 10, 20, 40, 80]:
		var h: Array = x.path("tiro_assault0", up, up + Vector3(0, 0, -d))
		print("a %5.1f m: direto %6.1f dB, eco %6.1f dB, corte %5.0f Hz, atraso %.3f s" % [d, h[0], h[1], h[2], h[3]]); if d >= 2: assert(h[0] < last); last = h[0]
	var f: Dictionary = m.world.obstacles.filter(func(q): return q.has("half") and q.has("tier")).filter(func(o): return not o.low)[0]
	var n: Vector2 = f.n; var c2: Vector2 = f.c; var y: float = m.world.height(c2.x, c2.y) + 1.2
	var a := Vector3(c2.x + n.x * 3, y, c2.y + n.y * 3); var b := Vector3(c2.x - n.x * 3, y, c2.y - n.y * 3)
	print("barricada entre os dois: ", x.blocked(a, b), "  tudo por cima: ", x.blocked(a + up, b + up)); assert(x.blocked(a, b) == 1 and x.blocked(a + up, b + up) == 0)
	print("OK"); get_tree().quit()
