extends Node
## Sensibilidade do mouse: controle do menu, giro com e sem luneta, toque e valor guardado.
## xvfb-run -a godot --rendering-driver opengl3 --path . tests/sensibilidade.tscn (SENS_IMG=1 grava /tmp/sensibilidade.png)
const CFG := "user://controles.cfg"

func ok(c, t):
	print("OK     " if c else "FALHA  ", t)

func bar(m):
	return m.menu.get_child(0).get_node("Sensibilidade").get_child(1)

func turn(p):
	p.yaw = 0.0
	p.pitch = 0.0
	var e = InputEventMouseMotion.new()
	e.relative = Vector2(100, 50)
	p._unhandled_input(e)
	return Vector2(-p.yaw, -p.pitch)

func open():
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	for i in 5:
		await get_tree().process_frame
	return m

func _ready():
	var keep = FileAccess.get_file_as_bytes(CFG) if FileAccess.file_exists(CFG) else null
	var c0 = ConfigFile.new()
	c0.set_value("som", "efeitos", 0.4)
	c0.save(CFG)
	var m = await open()
	var p = m.player
	ok(bar(m).value == 100 and Player.mouse_sens == 1.0, "sem nada guardado, 100%")
	p.active = true
	p.free_look = true
	var a = turn(p)
	ok(a.is_equal_approx(Vector2(0.22, 0.11)), "100%% é o giro de antes: %s" % a)
	for x in [10, 50, 200, 300]:
		bar(m).value = x
		ok(turn(p).is_equal_approx(a * x / 100.0), "%d%%: %s" % [x, turn(p)])
	p.scoped = true
	p.zoom = 4.0
	ok(turn(p).is_equal_approx(a * 3.0 / 4.0), "luneta 4x a 300%%: %s" % turn(p))
	p.zoom = 1.0
	p.scoped = false
	p.yaw = 0.0
	p.look(Vector2(100, 0))
	ok(is_equal_approx(-p.yaw, 0.22), "toque não muda")
	bar(m).value = 45
	if OS.get_environment("SENS_IMG") != "":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/sensibilidade.png")
	var r = m.menu.get_global_rect()
	ok(get_viewport().get_visible_rect().encloses(r), "menu cabe na tela: %s em %s" % [r, get_viewport().get_visible_rect().size])
	m.queue_free()
	await get_tree().process_frame
	Player.mouse_sens = 1.0
	m = await open()
	ok(bar(m).value == 45 and is_equal_approx(Player.mouse_sens, 0.45), "reabriu com 45%")
	ok(is_equal_approx(m.sfx.volume, 0.4), "volume guardado não se perde")
	if keep == null:
		DirAccess.remove_absolute(CFG)
	else:
		FileAccess.open(CFG, FileAccess.WRITE).store_buffer(keep)
	print("FIM")
	get_tree().quit()
