extends Node
## Folhagem por classe, tag de 5 s e queda do som.
func w(n): for i in n: await get_tree().physics_frame
func key(k, on):
	var e = InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = on; Input.parse_input_event(e)
func _ready():
	var air = Air.new(); air.wind_speed = 0; air.gust = 0; air.refresh()
	for c in Roster.WEAPONS:
		var l = Roster.make(c, air); var row = ""
		for depth in [0.0, 0.5, 1.0, 2.0]:
			var b = BBManager.new(); b.air = air; add_child(b); b.set_physics_process(false)
			if depth > 0: b.add_leaf(Vector3(0, 1.5, -20), 40.0) if false else b.add_leaf(Vector3(0, 1.5, -20), depth * .5)
			var hit = 0; var n = 400; var e = Solver.elevation_for(l, air, 35.0)
			for i in n:
				b.fire(l, Vector3(0, 1.5, 0), Basis(Vector3.RIGHT, e * 1e-3), null, false, 0.0)
				var s = b.shots[0]; var q = s.bb
				while q.pos.z > -35 and q.time < 1.5:
					var p0 = q.pos; q.step(1.0 / 60)
					var v0 = q.vel; var f = b.next_leaf(s, p0, q.pos)
					if not f.is_empty(): q.step(b.through_leaf(s, f, p0.lerp(q.pos, f[0]), v0, 1.0 / 60))
				if q.time < 1.5 and absf(q.pos.x) < .25 and absf(q.pos.y - 1.5) < .45: hit += 1
				b.shots.clear()
			row += "%5d%%" % (100 * hit / n); b.free()
		print("%-8s %.2f g no torso a 35 m com 0 / 0,5 / 1 / 2 m de mato: %s" % [c, l.mass_g, row])
	for d in [4, 10, 20, 40, 60, 80, 100]: print("som a %d m: %.0f dB" % [d, Sfx.fall(d)])
	var m = load("res://main.tscn").instantiate(); add_child(m); await w(5)
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 2, "foes": 2, "cls": "sniper", "map": "pequeno", "seed": 5}, true); m.menu.visible = false; m.start("mata", cc); await w(5)
	var g = m.game; var p = m.player; var sq = g.squads[0]
	for u in g.units: if u is Bot: u.set_physics_process(false)
	for l in m.bbs.leaves.values(): l.clear()
	for n in m.world.get_children(): if n is StaticBody3D and n.get_meta("kind", "") == "madeira": n.collision_layer = 0
	var f = g.squads[1].units[0]; p.place(Vector2(0, 20)); p.yaw = 0; p.pitch = 0; f.global_position = Vector3(0, m.world.height(0, -10), -10); await w(5)
	sq.report(f, f.p2(), 0.0); print("visto pelo time, sem tag: no minimapa ", sq.tagged().size())
	var tap = func(): key(KEY_F, true); await w(2); key(KEY_F, false); await w(1)
	p.yaw = .5; await w(2); await tap.call(); print("F fora da mira: ", sq.tagged().size(), " | ", m.hud.center.text)
	p.yaw = 0; p.pitch = atan2(f.global_position.y + 1 - p.cam.global_position.y, 30); await w(3); var t = g.clock; await tap.call(); print("F na mira: ", sq.tagged().size(), " | ", m.hud.center.text, " | time adversário vê ", g.squads[1].tagged().size())
	while sq.tagged().size() > 0: await w(1)
	print("sumiu depois de %.2f s" % (g.clock - t))
	m.bbs.add_leaf(Vector3(0, 2, 5), 4.0); await tap.call(); print("F com 8 m de mato no meio: ", sq.tagged().size())
	get_tree().quit()
