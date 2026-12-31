extends Node
## M249 do Support: automático, cadência, dispersão e o quanto suprime e acerta um alvo a 30 m.
## Conferência: godot --headless --path . --fixed-fps 60 tests/suporte.tscn
const Y := 60.0
var m
var bad := 0
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 2, "foes": 3, "cls": "support", "map": "medio", "seed": 7, "mode": "dominio"}, true); m.start("mata", cc); await w(5)
	for u in m.game.units: if u is Bot: u.set_physics_process(false)
	m.game._quiet = -1e9; m.bbs.leaves.clear(); m.air.wind_speed = 0.0; m.air.gust = 0.0; m.air.refresh()
	m.world.box(Vector3(80, 0.2, 120), Vector3(0, Y - 0.1, 0), Color.WHITE, "madeira")
	var p = m.player; p.active = true; p.global_position = Vector3(0, Y + 0.02, 40); p.yaw = 0.0; p.pitch = 0.0; await w(40)
	# gatilho preso por 3 s
	p.touch = true; p.ammo = 200; p.cooldown = 0.0; p.t_fire = true
	var gaps = []; var last = p.ammo; var since = 0; var top = 0.0
	for i in 180:
		await w(1); since += 1; top = maxf(top, p._recoil)
		if p.ammo < last: gaps.append(since); since = 0; last = p.ammo
	var n = 200 - p.ammo; p.t_fire = false; await w(2); var a = p.ammo; await w(40)
	print("  em 3 s: %d BBs; maior intervalo %d quadros; a mira subiu %.1f graus" % [n, gaps.max(), rad_to_deg(top)])
	ok(p.load_.fire_mode == "auto" and absi(n - 45) <= 2 and gaps.max() <= 5, "automático a 15/s, sem pausa enquanto segura")
	ok(p.ammo == a, "soltou o gatilho, para")
	ok(top <= p.RECOIL_MAX + 1e-4, "o coice tem limite")
	p.ammo = 3; p.t_fire = true; await w(40); ok(p.ammo == 0, "para ao esvaziar"); p.t_fire = false; await w(5)
	# tiro contínuo abre o grupo; a pausa o fecha. Desvio da direção na boca do cano, em mrad, por segundo de rajada
	var out = []; var g = m.game.guns.support; var dt = g.cycle
	for sec in 6:
		var s2 = 0.0; var k = 0
		for rep in 40:
			p.heat = 0.0; p.shot_at = -99.0; m.bbs.clock += 10.0
			for i in 90:
				var q = m.bbs.fire(g, Vector3(0, 90, 0), Basis(), p, false, 0.0); m.bbs.clock += dt
				if int(i * dt) == sec: s2 += pow(q.bb.vel.x / q.bb.vel.z, 2) + pow(q.bb.vel.y / q.bb.vel.z, 2); k += 1
			m.bbs.shots.clear()
		out.append(snappedf(sqrt(s2 / k / 2) * 1000, 0.1))
	print("  desvio por segundo de tiro contínuo (mrad): ", out)
	ok(out[0] < out[1] and out[1] < out[2] and out[2] < out[3] and out[4] > out[0] * 1.8 and absf(out[5] - out[4]) < 2.5, "quanto mais tempo atira, mais espalha, até um limite")
	ok(p.heat == 1.0 and absf(Roster.cool(1.0, 3.1, dt) - 0.5) < 0.01 and Roster.cool(1.0, 6.2, dt) == 0.0 and Roster.cool(0.5, dt * 1.3, dt) == 0.5, "soltou o gatilho: metade em 3 s, normal em 6 s")
	ok(Roster.heat_spread("assault", 1.0) == 0.0 and Roster.heat_spread("pistol", 1.0) == 0.0, "só a M249")
	# caixa de 200 na partida: esvazia em 13 s, recarrega em 6,5 s
	p.become("support", ""); await w(3); var sp = p.spare; p.t_fire = true; var fr = 0
	while p.ammo > 0 and fr < 1200: await w(1); fr += 1
	ok(fr > 780 and fr < 830, "200 BBs acabam em %.1f s de gatilho preso" % (fr / 60.0))
	await w(120); ok(p.ammo == 0 and p.spare == sp, "vazia, não atira mais"); p.t_fire = false; p._reload(); await w(405); ok(p.ammo == 200 and p.spare == sp - 1, "recarrega 200 e gasta uma caixa")
	# sem mira: botão direito e toque não fazem nada
	p.scoped = true; await w(20); ok(not p.scoped and p._aimed() == 0.0, "o Support não mira")
	ok(not m.find_children("*", "", true, false).any(func(q): return q is TouchPad and q._buttons().has("mira")), "sem botão MIRA no toque")
	p.touch = false
	# alvo parado a 30 m: quantas acertam e quantas passam perto
	var s = Scenario.new(); s.air.wind_speed = 0.0; s.air.gust = 0.0; s.air.refresh(); s.height = 30.0
	for c in ["assault", "support"]:
		s.l = Roster.make(c, s.air); var r = MonteCarlo.run(s, 2000, 30.0); var hit = 0; var near = 0
		var mid = Vector2.ZERO
		for q in r.hits: mid += q / r.hits.size()
		for q in r.hits:
			var e = q - mid; if absf(e.x) < 0.23 and absf(e.y) < 0.45: hit += 1
			elif e.length() < 1.5: near += 1
		print("  %s a 30 m, arma firme: %.0f%% no tronco, %.0f%% de raspão" % [c, 100.0 * hit / r.hits.size(), 100.0 * near / r.hits.size()])
	print("FIM, falhas: ", bad); get_tree().quit(1 if bad else 0)
