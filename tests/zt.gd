extends Node
## Cada arma toca o som certo, no jogador e à distância.
func w(n): for i in n: await get_tree().physics_frame
func _ready():
	var m = load("res://main.tscn").instantiate(); add_child(m); await w(5)
	var cc = m.setup.cfg.duplicate(); cc.merge({"allies": 0, "foes": 1, "cls": "assault", "map": "pequeno", "seed": 5}, true); m.menu.visible = false; m.start("mata", cc); await w(5)
	var g = m.game; var p = m.player; for u in g.squads[1].units: u.set_physics_process(false); u.global_position.y = 90
	for c in ["assault", "dmr", "support", "sniper"]:
		p.equip(c, g.guns); m.sfx._queue.clear(); await w(3); p.shoot(); var q = m.sfx._queue.map(func(x): return [x[1], snappedf(x[0] - m.sfx._t, .01), snappedf(x[3], .1)])
		m.sfx._queue.clear(); m.sfx.shot(c, p.cam.global_position + Vector3(0, 0, -40)); print(c, " perto ", q, "  a 40 m ", m.sfx._queue.map(func(x): return [x[1], snappedf(x[3], .1)]))
	get_tree().quit()
