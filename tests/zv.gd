extends Node
## Verifica inclinação, cadência e tempo de volta com teclas simuladas.
var m
var f := 0
var shots := []
func key(k, on):
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = on; Input.parse_input_event(e)
func btn(on):
	var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = on; Input.parse_input_event(e)
func w(n): for i in n: await get_tree().physics_frame
func _ready():
	m = load("res://scripts/main.gd").new() if not ResourceLoader.exists("res://main.tscn") else load("res://main.tscn").instantiate()
	add_child(m); await w(5)
	m.setup.cfg.merge({"allies": 0, "foes": 1, "cls": "dmr"}, true)
	m.menu.visible = false
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.map = "medio"; cc.seed = 7; m.start("mata", cc)
	await w(10)
	var p = m.player; p.active = true; p.free_look = true
	var g = m.game; for u in g.squads[1].units: u.set_physics_process(false); u.global_position = Vector3(0, 90, 0)
	for t in 2:
		for q in [g.base(t), Vector2.ZERO, g.base(1 - t)]: print("volta time %d em %s: %.1f s" % [t, q, g.back_time(t, q)])
	for c in ["dmr", "assault"]:
		p.equip(c, g.guns); shots = []
		var cb = func(_s): shots.append(g.clock)
		p.fired.connect(cb)
		btn(true); await w(180); btn(false); await w(5)
		print(c, " segurando 3 s: ", shots.size(), " tiro(s)")
		shots = []; await w(60)
		for i in 60: btn(true); await w(1); btn(false); await w(2)
		var gap := 9.0
		for i in range(1, shots.size()): gap = minf(gap, shots[i] - shots[i - 1])
		print(c, " clicando 20x/s por 3 s: ", shots.size(), " tiros, menor intervalo %.3f s" % gap)
		p.fired.disconnect(cb)
	p.place(g.base(0) + g.base(0).normalized() * 6); p.yaw = 0; p.pitch = 0; await w(30)
	var x0 = p.cam.global_position.x
	var r0 = p.barrel()
	for k in [KEY_E, KEY_Q]:
		key(k, true); await w(40)
		var hit := []
		for s in [-0.38, 0.38]:
			var a = p.global_position + Vector3(s, 1.5, -5)
			var h = p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + Vector3(0, 0, 10), 2))
			hit.append(not h.is_empty() and h.collider == p)
		print("lean ", p.lean, " cabeça %+.2f m, roll %.1f°, cano nivelado y.x=%.4f, hit esq/dir na cabeça " % [p.cam.global_position.x - x0, rad_to_deg(p.cam.rotation.z), p.barrel().y.x], hit)
		key(k, false); await w(40)
	print("volta ao centro %.3f" % (p.cam.global_position.x - x0))
	# parede à direita
	var o = g.world.obstacles.filter(func(q): return q.has("half") and q.has("tier")).filter(func(q): return not q.low and q.half.x > 1.2 and absf(q.n.y) > 0.9)[0]
	var e = o.n.orthogonal() * (o.half.x + 0.5)
	p.place(o.c + e); await w(20)
	for k in [KEY_E, KEY_Q]:
		key(k, true); await w(40); print("ao lado de barricada: lean %.2f" % p.lean); key(k, false); await w(30)
	# carregador vazio, hop, vento, zona
	p.equip("dmr", g.guns); p.ammo = 0; var pl = []
	m.sfx._queue.clear(); await w(30); btn(true); await w(1); await w(1); print("vazio: som ", m.sfx._voices.any(func(v): return v.stream == m.sfx._s.vazio_aeg), " tocados; recarga ", p.reload_t); btn(false); await w(3)
	m._toggle_hop(); await w(2); print("F3: aberto ", m.hop.visible, " pausado ", get_tree().paused, " ativo ", p.active, " | ", m.hop._fix.text)
	var e0 = p.load_.energy; m.hop._s.value = 0.9; await w(2); print("hop ", p.load_.hop, " energia igual ", p.load_.energy == e0, " guns intacto ", g.guns.dmr.hop); m.hop._s.value = Solver.auto_hop(p.load_, m.air.calm()); m._toggle_hop()
	print("info: ", m.hud.info.text.c_escape(), " | tele: [", m.hud.tele.text, "] rastro escondido ", m.bbs.hide_trail)
	for t in [0, 60, 120, 299, 305, 310, 480, 610]: g.clock = t; g._wind(); print("vento em %d s: %.1f m/s de %d graus" % [t, m.air.wind_speed * m.air.shelter, m.air.wind_from])
	g.clock = 5.0
	for sp in ["assault", "dmr", "support", "sniper"]:
		p.equip(sp, g.guns); p.place(g.base(0) + g.base(0).normalized() * 5); p.yaw = g.facing(0); p.velocity = Vector3.ZERO; key(KEY_W, true); await w(60); print("andar ", sp, " %.2f m/s" % p.speed); key(KEY_W, false); await w(20)
	p.place(g.base(1) - g.base(1).normalized() * 20); var c0 = g.clock
	while p.alive and g.clock < c0 + 6: await w(1)
	print("spawn adversário: fora em %.2f s, volta em %.1f s, msg %s" % [g.clock - c0, g.respawn.get(p, -1), m.hud.center.text])
	get_tree().quit()
