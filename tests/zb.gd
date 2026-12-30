extends Node
## Sons da granada e do abate: quem ouve, quando, e o espectro (WAV em /tmp/zb_*.wav).
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t): print("OK     " if c else "FALHA  ", t)
func ids(x): return x._queue.map(func(v): return v[1])
func _ready():
	var m = load("res://main.tscn").instantiate(); add_child(m); await w(5)
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 1, "foes": 3, "cls": "assault", "map": "pequeno", "seed": 5}, true); m.menu.visible = false; m.start("mata", cc); await w(5)
	var g = m.game; var p = m.player; var x: Sfx = m.sfx; x.set_process(false)
	for u in g.units: if u is Bot: u.set_physics_process(false)
	for k in ["granada", "abate"]: x._s[k].save_to_wav("/tmp/zb_%s.wav" % k)
	var mate = g.squads[p.team].units.filter(func(u): return u != p)[0]
	var foes = g.squads[1 - p.team].units
	x._queue.clear(); g.apply_hit(foes[0], mate, 20.0, 1.0); ok(not "abate" in ids(x), "abate do companheiro não toca para você")
	x._queue.clear(); g.apply_hit(foes[1], p, 20.0, 1.0); g.apply_hit(foes[2], p, 20.0, 1.0, "granada")
	var q = x._queue.filter(func(v): return v[1] == "abate"); ok(q.size() == 2, "dois abates seus tocam duas vezes"); ok(q.size() == 2 and absf(q[1][0] - q[0][0] - 0.15) < 0.001 and is_equal_approx(q[0][0], x._t), "o primeiro na hora, o segundo 0,15 s depois")
	x._queue.clear(); g.apply_hit(p, foes[0], 20.0, 1.0); ok(not "abate" in ids(x), "ser abatido não toca")
	x._queue.clear(); g.burst(1, foes[0], p.cam.global_position + Vector3(0, 0, -10), 3); ok("granada" in ids(x), "granada toca ao explodir")
	print("FIM"); get_tree().quit()
