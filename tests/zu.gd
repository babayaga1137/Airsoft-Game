extends Node
## Supressão: cada raspão borra a visão e desvia a mira, mais forte quanto mais perto passa a BB.
## Conferência: godot --headless --path . --fixed-fps 60 tests/zu.tscn
## Imagens em /tmp/zu_*.png: ZU_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/zu.tscn
var m
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t): print("OK     " if c else "FALHA  ", t)
func calm(): m.game.zone.clear(); m.player.calm_down(); m.bbs.shots.clear(); await w(2)
## BB vinda de 20 m à frente, reta, que cruza a linha da cabeça a `d` metros para o lado.
func pass_by(who, from, d, cls = "assault", up := 0.0):
	var f = -Basis(Vector3.UP, who.yaw).z; var r = Basis(Vector3.UP, who.yaw).x
	var at = who.global_position + Vector3.UP * (who.eye * 0.85 + up) + r * d; var l = m.game.guns[cls]; from.cls = cls
	return m.bbs.spawn(l, cls, at + f * 20.0, -f * 100.0, Vector3.ZERO, from, 0.0, 0.0, 1, "x")
func deg(a): return snappedf(rad_to_deg(a), 0.01)
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 2, "foes": 3, "cls": "assault", "map": "medio", "seed": 7, "mode": "dominio"}, true); m.start("mata", cc); await w(5)
	for u in m.game.units: if u is Bot: u.set_physics_process(false)
	if OS.get_environment("ZU_IMG") != "": await images(); get_tree().quit(); return
	var p = m.player; var foe = m.game.squads[1].units[0]; m.bbs.leaves.clear();
	# plataforma alta e vazia, para nada atrapalhar o voo
	m.world.box(Vector3(80, 0.2, 80), Vector3(0, 58, 0), Color.WHITE, "madeira"); p.global_position = Vector3(0, 58.3, 0); p.yaw = 0.0; p.pitch = 0.0; await w(40); m.game.zone.clear()
	print('  vivo ', p.alive, ' ', p.global_position)
	m.game.hit_called.connect(func(x, _b, d, _e, k): print('  hit em ', x.nick, ' ', d, ' ', k))
	for heavy in ["assault", "sniper"]:
		var b = []; var j = []
		for d in [0.4, 0.65, 0.9, 1.2, 1.7]:
			var bs = 0.0; var js = 0.0
			for i in 12:
				await calm(); m.air.wind_speed = 0.0; var y = p.yaw; var pi = p.pitch; pass_by(p, foe, d, heavy); var top = 0.0; var bl = 0.0
				for n in 24: await get_tree().process_frame; bl = maxf(bl, p.blur()); top = maxf(top, Vector2(p.yaw - y + p._jolt.y, p.pitch - pi + p._jolt.x).length())
				bs += bl / 12; js += top / 12; p.yaw = 0.0; p.pitch = 0.0
			b.append(snappedf(bs, .01)); j.append(deg(js))
		ok(b[0] > b[1] and b[1] > b[2] and b[2] > b[3] and b[3] > 0.0 and b[4] == 0.0, "%s, borrão a 0,4 0,65 0,9 1,2 1,7 m: %s" % [heavy, b])
		ok(j[0] > j[1] and j[1] > j[2] and j[2] > j[3] and j[4] == 0.0, "%s, desvio da mira em graus: %s" % [heavy, j])
	# um raspão da M249 suprime o dobro do da M4, com o mesmo tranco
	var sg = {}
	for c in ["assault", "support"]:
		await calm(); pass_by(p, foe, 0.65, c); await w(24); sg[c] = p.supp; p.yaw = 0.0; p.pitch = 0.0
	ok(absf(sg.support / sg.assault - 2.0) < 0.25 and Roster.flinch(1.0, "support") == Roster.flinch(1.0, "assault"), "raspão da M249: %.2f; da M4: %.2f" % [sg.support, sg.assault])
	# lado
	for s in [-1, 1]:
		await calm(); p.yaw = 0.0; pass_by(p, foe, 0.5 * s); await w(20); ok(signf(p.yaw + p._jolt.y) == s, "passou à %s, a mira foge para o outro lado" % ("direita" if s > 0 else "esquerda"))
	# o tiro sai para onde a mira foi empurrada
	await calm(); p.yaw = 0.0; p.pitch = 0.0; pass_by(p, foe, 0.4, "sniper"); await w(15); var bd = -p.barrel().z; ok(absf(atan2(-bd.x, -bd.z)) > 0.006, "o cano acompanha o desvio: %s graus" % deg(atan2(-bd.x, -bd.z)))
	# rajada: soma, com limite; depois passa
	await calm(); p.yaw = 0.0; p.pitch = 0.0; var one = 0.0
	for i in 15: pass_by(p, foe, 0.45 if i % 2 else -0.45); await w(4); if i == 3: one = p.supp
	await w(12); ok(p.supp > one and p.blur() > 0.9 and p._jolt_to.length() <= p.JOLT_MAX + 1e-4, "rajada soma até o limite: supressão %.2f, borrão %.2f" % [p.supp, p.blur()])
	var t = 0; while p.blur() > 0.02 and t < 900: await w(1); t += 1
	ok(t > 120 and t < 330, "visão limpa %.1f s depois do último tiro" % (t / 60.0)); ok(p._jolt.length() < 1e-3, "a mira parou")
	# hit não conta como raspão, morto não borra, volta limpo
	await calm(); var before = p.supp; pass_by(p, foe, 0.0); await w(24); ok(p.supp == before, "hit direto não é raspão")
	# atrás de uma parede: a BB para nela e vale metade; longe da parede, nada
	if not p.alive: p.revive(Vector2.ZERO)
	p.global_position = Vector3(0, 58.3, 0); p.yaw = 0.0; p.pitch = 0.0; await w(20); await calm()
	var wall = m.world.box(Vector3(6, 6, 0.2), Vector3(0, 60, -0.8), Color.WHITE, "madeira"); await w(2); pass_by(p, foe, 0.0); await w(24); var near = p.supp; wall.free()
	await calm(); wall = m.world.box(Vector3(6, 6, 0.2), Vector3(0, 60, -4), Color.WHITE, "madeira"); await w(2); pass_by(p, foe, 0.0); await w(24); ok(near > 0.0 and near < 0.16 and p.supp == 0.0, "no abrigo colado: %.2f; na parede a 4 m: %.2f" % [near, p.supp]); wall.free()
	# aliado não suprime
	await calm(); pass_by(p, m.game.squads[0].units.filter(func(u): return u != p)[0], 0.4); await w(24); ok(p.supp == 0.0, "tiro do próprio time não suprime")
	# bots sentem na mesma regra
	p.global_position = Vector3(30, 58.3, 30); foe.global_position = Vector3(0, 58.2, 0); foe.yaw = 0.0; foe.supp = 0.0; await w(3); pass_by(foe, p, 0.4); await w(24); var a = foe.supp; foe.supp = 0.0; pass_by(foe, p, 1.0); await w(24); ok(a > foe.supp and foe.supp > 0.0, "bot: %.2f a 0,4 m, %.2f a 1 m" % [a, foe.supp])
	p.supp = 1.0; p.hit(null); ok(p.blur() == 0.0, "eliminado, a visão fica limpa"); p.revive(Vector2.ZERO); ok(p.supp == 0.0 and p._jolt == Vector2.ZERO, "volta sem supressão")
	p.supp = 1.0; p.shock = 1.0; p._jolt_to = Vector2.ONE * 0.05; p.fall(null); ok(p.supp == 0.0 and p.blur() == 0.0 and p._jolt_to == Vector2.ZERO, "abatido, a visão fica limpa"); await w(3); p.stand(); ok(p.alive and p.blur() == 0.0, "volta pelo torniquete com a visão limpa")
	print("FIM"); get_tree().quit()

func images():
	RenderingServer.render_loop_enabled = false; var p = m.player; var q = m.game.world.flags[1].pos; var ax = m.game.world.axis
	p.place(q + ax * 14); p.yaw = atan2(ax.x, ax.y); p.active = true; await w(30)
	for c in [["0", 0.0, 0.0], ["longe", 0.06, 0.12], ["perto", 0.3, 0.7], ["rajada", 1.0, 1.0]]:
		p.supp = c[1]; p.shock = c[2]; p._calm = 9.0; await shot(c[0], c[2])
	p.scoped = true; p.supp = 0.0; await w(30); p.supp = 0.5; await shot("mira", 0.7)
	for lite in [false, true]:
		World.light = lite; var h = Haze.new(m); m.ui.add_child(h); World.light = false; m.ui.move_child(h, 0); h.visible = true
		for o in m.ui.get_children(): if o is Haze and o != h: o.free()
		p.scoped = false; p.supp = 1.0; await w(20); p.supp = 1.0; await shot("leve" if lite else "normal", 1.0)
func shot(n, s):
	RenderingServer.render_loop_enabled = true
	for i in 3: m.player.shock = s; await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/zu_%s.png" % n); RenderingServer.render_loop_enabled = false
