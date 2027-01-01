extends Node
## Campo de visão: padrão, controle do menu, mira, lente e valor guardado.
## xvfb-run -a -s "-screen 0 1440x810x24" godot --rendering-driver opengl3 --path . tests/fov.tscn (FOV_IMG=1 grava /tmp/fov-*.png)
const CFG := "user://controles.cfg"
var m

func ok(c, t):
	print("OK     " if c else "FALHA  ", t)

func bar():
	return m.menu.get_child(0).get_node("CampoDeVisao").get_child(1)

func open():
	m = load("res://main.tscn").instantiate()
	add_child(m)
	for i in 5:
		await get_tree().process_frame

## Campo horizontal da câmera, em graus, como ficaria numa tela 16:9.
func wide(p):
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(p.cam.fov) * 0.5) * 16.0 / 9.0))

func settle(p):
	for i in 120:
		p._aim(1.0 / 60)

func snap(n):
	if OS.get_environment("FOV_IMG") != "":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/fov-%s.png" % n)

func _ready():
	var keep = FileAccess.get_file_as_bytes(CFG) if FileAccess.file_exists(CFG) else null
	var c0 = ConfigFile.new()
	c0.set_value("mouse", "sensibilidade", 0.6)
	c0.save(CFG)
	await open()
	ok(bar().value == 95 and absf(wide(m.player) - 95.0) < 0.1, "sem nada guardado: 95 graus (%.1f na vertical; antes 70)" % m.player.cam.fov)
	bar().value = 104
	for full in [false, true]:
		var box = m.menu.get_child(0)
		var was = box.get_children().map(func(c): return c.visible)
		for f in [1.0, 1.36] if full else [1.0]:
			get_window().content_scale_factor = f      # 1,36: a maior escala no celular
			for c in box.get_children():
				if full: c.visible = true
			for i in 3:
				await get_tree().process_frame
			var r = m.menu.get_global_transform() * Rect2(Vector2.ZERO, m.menu.size)
			ok(get_viewport().get_visible_rect().encloses(r), "menu cabe na tela (%s, escala %.2f): %.0f de %.0f, reduzido a %.0f%%" % ["todos os botões" if full else "normal", f, r.size.y, get_viewport().get_visible_rect().size.y, m.menu.scale.y * 100.0])
			await snap("menu-%s-%.2f" % [full, f])
		for i in was.size():
			box.get_child(i).visible = was[i]
	get_window().content_scale_factor = 1.0
	for w in ["assault", "sniper"]:
		var cc = m.setup.cfg.duplicate()
		cc.merge({"allies": 1, "foes": 1, "cls": w, "seed": 7, "mode": "dominio"}, true)
		m.start("mata", cc)
		for i in 5:
			await get_tree().physics_frame
		m.menu.visible = false
		for u in m.game.units:
			if u is Bot:
				u.set_physics_process(false)
		var p = m.player
		p.set_process(false)
		p.set_physics_process(false)
		p.raised = false
		p._raise = 0.0
		for x in [80, 95, 102, 110]:
			bar().value = x
			p.scoped = false
			settle(p)
			ok(absf(wide(p) - x) < 0.1, "%s, %d graus: câmera acompanha no meio da partida" % [w, x])
			await snap("%s-%d" % [w, x])
			p.scoped = true
			settle(p)
			var k = tan(deg_to_rad(x) * 0.5) / tan(deg_to_rad(wide(p)) * 0.5)
			ok(is_equal_approx(snappedf(k, 0.001), snappedf(1.1 if p.optic == "scope" else p.zoom, 0.001)), "%s, %d graus: mirar aproxima %.2f vez, igual em todo campo" % [w, x, k])
			if p.lens:
				var away = -p.cam.to_local(p.lens.global_position).z
				var size = p.lens_r / away / tan(deg_to_rad(p.cam.fov) * 0.5)
				ok(size < 0.95 and absf(p.lens_tan() / tan(deg_to_rad(p.lens_cam.fov) * 0.5) - p.zoom) < 0.01, "%s, %d graus: lente ocupa %.0f%% da altura e mantém %.0fx" % [w, x, size * 100.0, p.zoom])
			await snap("%s-%d-mira" % [w, x])
	bar().value = 88
	m.queue_free()
	await get_tree().process_frame
	Player.fov = Player.FOV
	await open()
	ok(bar().value == 88 and absf(wide(m.player) - 88.0) < 0.1, "reabriu com 88 graus")
	ok(is_equal_approx(Player.mouse_sens, 0.6), "sensibilidade guardada não se perde")
	if keep == null:
		DirAccess.remove_absolute(CFG)
	else:
		FileAccess.open(CFG, FileAccess.WRITE).store_buffer(keep)
	print("FIM")
	get_tree().quit()
