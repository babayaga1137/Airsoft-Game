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
	m.start("mata", m.setup.cfg.duplicate()) if m.has_method("start") else null
	await w(10)
	var p = m.player; p.active = true; p.free_look = true
	var g = m.game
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
	p.place(Vector2(20, 104)); p.yaw = 0; p.pitch = 0; await w(30)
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
	var o = g.world._forts.filter(func(q): return not q.low and q.half.x > 1.2 and absf(q.n.y) > 0.9)[0]
	var e = o.n.orthogonal() * (o.half.x + 0.5)
	p.place(o.c + e); await w(20)
	for k in [KEY_E, KEY_Q]:
		key(k, true); await w(40); print("ao lado de barricada: lean %.2f" % p.lean); key(k, false); await w(30)
	get_tree().quit()
