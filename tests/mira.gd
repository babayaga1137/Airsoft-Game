extends Node
## Quanto a mira do jogador balança sob supressão, por postura: valor eficaz e máximo em 20 s, em graus.
## godot --headless --path . --fixed-fps 60 tests/mira.tscn
var m
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m)
	for i in 5: await get_tree().physics_frame
	m.menu.visible = false
	var cc = m.setup.cfg.duplicate(); cc.merge({"allies": 1, "foes": 1, "cls": "assault", "seed": 7, "mode": "dominio"}, true); m.start("mata", cc)
	for i in 5: await get_tree().physics_frame
	for u in m.game.units: if u is Bot: u.set_physics_process(false); u.collision_layer = 0
	var p = m.player; p.set_process(false); p.set_physics_process(false); var o = {}
	for st in ["em pé", "agachado", "deitado"]:
		for ar in [false, true]:
			p.stance = st; p.holding = ar; p.breath = 5.0; p._agit = 0.0; var r = []
			for s in [0.0, 0.3, 1.0]:
				var q = 0.0; var top = 0.0; var v = 0.0; var last = Vector2.ZERO
				for i in 1200:
					p._t = i / 60.0; p.supp = s; p._jolt = Vector2.ZERO; p._jolt_to = Vector2.ZERO; p._recoil = 0.0; p.pitch = 0.0; p.yaw = 0.0; p._aim(1.0 / 60)
					var a = Vector2(p.cam.rotation.x, p.cam.rotation.y); q += a.length_squared(); top = maxf(top, a.length()); if i > 0: v += a.distance_to(last) * 60
					last = a
				r.append([snappedf(rad_to_deg(sqrt(q / 1200)), .01), snappedf(rad_to_deg(top), .01), snappedf(rad_to_deg(v / 1199), .1)])
			o[[st, ar]] = r; print("  ", st, " sem ar" if ar else "", "  supressão 0, 0,3 e 1 [eficaz, máximo, graus/s]: ", r)
			print("OK     " if r[2][0] > r[1][0] and r[1][0] > r[0][0] and r[2][0] > 0.25 and r[2][1] < 3.5 else "FALHA  ", "mais supressão, mais balanço")
	print("FIM"); get_tree().quit()
