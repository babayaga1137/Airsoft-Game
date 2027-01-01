extends Node
## Stamina: 10 s de corrida, 3 s de espera, 10 s para voltar; cada raspão recomeça a espera. Vale para pessoas e bots.
## godot --headless --path . --fixed-fps 60 tests/stamina.tscn
## Imagens em /tmp/stamina_*.png: STAMINA_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/stamina.tscn
var m
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t): print("OK     " if c else "FALHA  ", t)
func near(a, b, e := 0.12): return absf(a - b) <= e
func key(k, on):
	var e = InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = on; Input.parse_input_event(e)
## s até a condição valer; corre em círculo para caber na plataforma
func until(f, top := 30.0):
	var n = 0
	while not f.call() and n < top * 60: m.player.yaw += 0.02; m.game.zone.clear(); await w(1); n += 1
	return n / 60.0

func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	var c = m.setup.cfg.duplicate(); c.skill = "Veterano"; c.merge({"allies": 2, "foes": 3, "cls": "assault", "map": "medio", "seed": 7, "mode": "eliminacao"}, true); m.start("mata", c); await w(5)
	var g = m.game; var p = m.player; var st = p.stam; var foe = g.squads[1].units[0]
	for u in g.units: if u is Bot: u.set_physics_process(false)
	m.world.box(Vector3(80, 0.2, 80), Vector3(0, 58, 0), Color.WHITE, "madeira"); p.global_position = Vector3(0, 58.3, 0); p.pitch = 0.0; p.active = true; await w(40)
	if OS.get_environment("STAMINA_IMG") != "": await images(p); get_tree().quit(); return
	# pessoa
	key(KEY_W, true); await w(60); ok(st.left == 1.0, "andar não gasta")
	key(KEY_SHIFT, true); await w(40); var v = p.speed; ok(near(v, 6.5), "correndo: %.1f m/s" % v); st.fill()
	var t = await until(func(): return st.left <= 0.0); ok(near(t, 10.0), "a barra acaba em %.2f s de corrida" % t)
	await w(30); ok(near(p.speed, 3.84), "sem fôlego, com Shift apertado, anda: %.1f m/s" % p.speed)
	t = 0.5 + await until(func(): return st.left > 0.0); ok(near(t, 3.0), "começa a voltar em %.2f s" % t)
	t = await until(func(): return p.speed > 5.0); ok(near(t, 1.1, 0.25), "com Shift ainda apertado, corre de novo %.2f s depois (10%%)" % t)
	key(KEY_SHIFT, false); st.left = 0.0; st.tired = true; st.wait = 3.0
	t = await until(func(): return st.left >= 1.0); ok(near(t, 13.0), "de vazia a cheia: %.2f s (3 de espera e 10 para voltar)" % t)
	# só para a frente
	key(KEY_W, false); key(KEY_SHIFT, true); var wk = 3.84
	for c2 in [["S", [KEY_S]], ["A", [KEY_A]], ["D", [KEY_D]], ["W + A", [KEY_W, KEY_A]], ["W + D", [KEY_W, KEY_D]], ["S + D", [KEY_S, KEY_D]]]:
		p.global_position = Vector3(0, 58.2, 0); st.fill(); for k in c2[1]: key(k, true)
		await w(40); ok(near(p.speed, wk) and st.left == 1.0, "Shift + %s anda: %.1f m/s, sem gastar" % [c2[0], p.speed]); for k in c2[1]: key(k, false)
	p.global_position = Vector3(0, 58.2, 0); key(KEY_W, true); await w(40); ok(near(p.speed, 6.5), "Shift + W corre: %.1f m/s" % p.speed)
	key(KEY_D, true); await w(30); ok(near(p.speed, wk), "apertar D no meio da corrida: passa a andar, %.1f m/s" % p.speed); key(KEY_D, false); await w(30); ok(near(p.speed, 6.5), "soltou D: volta a correr"); key(KEY_W, false); key(KEY_SHIFT, false)
	for q in [[0, true], [20, true], [35, false], [90, false], [180, false]]:
		p.global_position = Vector3(0, 58.2, 0); p.t_move = Vector2(0, -1).rotated(deg_to_rad(q[0])); await w(40); ok(near(p.speed, 6.5 if q[1] else wk), "toque a %d graus do reto: %.1f m/s" % [q[0], p.speed])
	p.t_move = Vector2.ZERO; p.global_position = Vector3(0, 58.2, 0); await w(20); key(KEY_W, true)
	# supressão
	st.left = 0.3; st.wait = 0.0; await w(60); var a = st.left; ok(near(a, 0.4, 0.01), "1 s de volta: +%.2f" % (a - 0.3))
	p.suppress(0.2, foe, p.global_position); await w(170); ok(near(st.left, a, 0.005), "raspão: parada por quase 3 s"); await w(70); ok(st.left > a + 0.08, "e volta depois")
	a = st.left
	for i in 4: p.suppress(0.2, foe, p.global_position); await w(120)
	ok(near(st.left, a, 0.005), "raspões seguidos: parada o tempo todo"); await w(70); ok(st.left > a, "volta 3 s depois do último")
	# pulo: 1/4
	key(KEY_SHIFT, false); key(KEY_W, false); p.global_position = Vector3(0, 58.2, 0); await w(40); st.fill(); st.wait = 0.0
	for k in [0.75, 0.5, 0.25, 0.0]:
		p.jump(); await w(2); ok(near(st.left, k, 0.001) and p.airborne(), "pulo: sobra %.2f" % st.left); await w(80)
	p.jump(); await w(2); ok(not p.airborne() and st.lack > 0.0, "sem stamina não pula, e a barra avisa"); await w(70); st.fill(0.2); p.jump(); await w(2); ok(not p.airborne() and near(st.left, 0.2, 0.01), "com menos de 1/4 também não")
	st.fill(0.0); var bx = m.world.box(Vector3(3, 0.8, 0.4), p.global_position - Basis(Vector3.UP, p.yaw).z * 0.8 + Vector3.UP * 0.4, Color.WHITE, "madeira"); bx.rotation.y = p.yaw; await w(3)
	p.jump(); await w(2); ok(not p._vault.is_empty(), "passar por cima de um obstáculo não custa"); await w(80); bx.free(); p.global_position = Vector3(0, 58.2, 0); await w(20); key(KEY_W, true)
	# ofegante: de 25% para baixo até voltar a 30%
	key(KEY_W, false); await w(30); var amp = func(): 
		var lo = 9.0; var hi = -9.0
		for i in 200: p._recoil = 0.0; st.wait = 99.0; await get_tree().process_frame; lo = minf(lo, p.cam.rotation.x - p.pitch); hi = maxf(hi, p.cam.rotation.x - p.pitch)
		return rad_to_deg(hi - lo) * 0.5
	st.fill(0.26); ok(not st.winded, "26%: normal"); st.fill(0.25); ok(st.winded, "25%: ofegante")
	st.left = 0.29; st.tick(1.0 / 60, false); ok(st.winded, "29% na volta: ainda ofegante"); st.left = 0.3; st.tick(1.0 / 60, false); ok(not st.winded, "30%: passou")
	st.left = 0.29; st.tick(1.0 / 60, false); ok(not st.winded, "29% de novo, sem ter chegado a 25%: normal")
	p.calm_down(); p.scoped = false; st.fill(0.0); await w(30); var idle = await amp.call(); p.scoped = true; var am = {}
	for s in ["em pé", "agachado", "deitado"]:
		if p.stance != s: p.set_stance(s)
		st.fill(1.0); await w(60); var c0 = await amp.call(); st.fill(0.0); await w(60); am[s] = [snappedf(c0, .01), snappedf(await amp.call(), .01)]
		ok(am[s][1] > am[s][0] + 0.2, "mirando %s, oscila ±%.2f grau com fôlego e ±%.2f ofegante" % [s, am[s][0], am[s][1]])
	ok(am["em pé"][1] > idle + 0.4, "sem mirar não oscila: ±%.2f" % idle); key(KEY_SHIFT, true); await w(5); ok(not p.holding, "ofegante não prende o ar"); st.fill(); await w(5); ok(p.holding, "com fôlego prende"); key(KEY_SHIFT, false)
	await w(60); ok(p._gasp == 0.0, "recuperado, a mira firma"); p.set_stance("em pé"); p.scoped = false; await w(5); key(KEY_W, true)
	# maleta, mira, agachado: não correm, não gastam
	st.fill(); key(KEY_SHIFT, true); p.scoped = true; await w(60); ok(st.left == 1.0, "Shift na mira só prende o ar"); p.scoped = false
	p.set_stance("agachado"); await w(60); ok(st.left == 1.0, "agachado não gasta"); p.set_stance("agachado"); await w(5)
	key(KEY_W, false); await w(60); st.fill(); await w(60); ok(st.left == 1.0, "Shift parado não gasta")
	key(KEY_SHIFT, false); p.t_move = Vector2(0, -1); await w(60); ok(near(st.left, 0.9, 0.02), "toque até o fim corre e gasta"); p.t_move = Vector2.ZERO
	st.fill(0.2); p.hit(null); p.revive(Vector2.ZERO); ok(st.left == 1.0, "volta com a barra cheia")
	st.fill(0.2); p.fall(null); await w(120); ok(near(st.left, 0.4, 0.02), "abatido descansa: %.2f" % st.left); p.stand()
	# assumir um bot leva o fôlego dele
	var b = g.squads[0].units.filter(func(u): return u is Bot)[0]; b.stam.fill(0.37); var s = b.state(); ok(near(s.stam, 0.37, 0.001), "bot passa o fôlego: %s" % s.stam); p.take_over(s); ok(near(st.left, 0.37, 0.001), "quem assume recebe")
	# bot
	for urgent in [false, true]:
		b.stam.fill(); b._rest = false; b.alive = true; b.act = 0; b.stance = "em pé"; b.run = true; b.supp = 0.5 if urgent else 0.0; b.seen = false; b.rescue = null
		b.global_position = Vector3(-60, 0, -60); var n = 0
		while n < 3000:
			b.path = PackedVector2Array([b.p2() + Vector2(4, 0).rotated(n * 0.02)]); b._pi = 0; b.dest = b.path[0]; b._move(1.0 / 60); n += 1
			if not b._dash: break
		ok(near(n / 60.0, 10.0 if urgent else 6.0), "bot %s: corre %.1f s seguidos" % ["em contato" if urgent else "em marcha", n / 60.0])
	b.puppet = false; b.stam.left = 0.5; b.stam.wait = 0.0; b.suppress(0.3, foe); ok(b.stam.wait == 3.0, "raspão também trava a volta do bot")
	print("FIM"); get_tree().quit()

func images(p):
	p.place(m.world.flags[1].pos if not m.world.flags.is_empty() else Vector2.ZERO); await w(30)
	for k in [["cheia", 1.0, 0.0], ["gasta", 0.55, 3.0], ["espera", 0.3, 1.5], ["vazia", 0.0, 2.0]]:
		p.stam.fill(k[1]); p.stam.wait = k[2]; await RenderingServer.frame_post_draw
		p.stam.fill(k[1]); p.stam.wait = k[2]; await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/stamina_%s.png" % k[0])
