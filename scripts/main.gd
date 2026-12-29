extends Node3D

var air := Air.new()
var gun := Loadout.new()
var world: World
var player: Player
var bbs := BBManager.new()
var sfx := Sfx.new()
var hud := Hud.new()
var panel := TunePanel.new()
var ui := CanvasLayer.new()
var lab: Lab
var menu := PanelContainer.new()
var menu_title := Label.new()
var mode := ""
var over := false
var bots: Array[Bot] = []
var kills := 0
var fired := 0
var t0 := 0.0
var holes: Array[Vector2] = []
var bot_gun := Loadout.new()
var bot_table: Array = []
var follow := false
var chase := Camera3D.new()
var chrono := ""
var last_hit := ""
var _was_locked := false
var _web_active := false
var _unlocked := 0.0
var group := ""

func _ready() -> void:
	add_child(bbs)
	add_child(sfx)
	add_child(chase)
	chase.fov = 60
	chase.near = 0.01
	bbs.air = air
	bbs.impact.connect(_on_impact)
	add_child(ui)
	ui.add_child(hud)
	hud.bbs = bbs
	ui.add_child(panel)
	panel.setup(gun, air)
	if not _load():
		gun.hop = Solver.auto_hop(gun, air.calm())
	panel.sync()
	panel.refresh()
	panel.visible = false
	panel.closed.connect(_toggle_panel)
	_build_menu()
	start("estande")
	_show_menu(true)

func _build_menu() -> void:
	menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.145, 0.125, 0.96)
	sb.set_content_margin_all(28)
	sb.set_corner_radius_all(6)
	menu.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	menu.add_child(v)
	menu_title.text = "AirsoftSim"
	menu_title.add_theme_font_size_override("font_size", 34)
	menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(menu_title)
	for d in [["Continuar", func() -> void: _show_menu(false)],
			["Estande de tiro", func() -> void: start("estande"); _show_menu(false)],
			["Mata: 8 adversários, um hit elimina", func() -> void: start("mata"); _show_menu(false)],
			["Laboratório de balística", _open_lab],
			["Ajustar réplica, BB e ar", func() -> void: _show_menu(false); _toggle_panel()],
			["Sair", func() -> void: _save(); get_tree().quit()]]:
		if d[0] == "Sair" and OS.has_feature("web"):
			continue
		var b := Button.new()
		b.text = d[0]
		b.custom_minimum_size = Vector2(400, 44)
		b.pressed.connect(d[1])
		v.add_child(b)
	ui.add_child(menu)

func _show_menu(on: bool) -> void:
	menu.visible = on
	menu.get_child(0).get_child(1).visible = not over
	_update_active()

func _open_lab() -> void:
	if lab == null:
		lab = Lab.new()
		ui.add_child(lab)
		lab.closed.connect(_close_lab)
		lab.use_in_game.connect(_from_lab)
	lab.visible = true
	menu.visible = false
	hud.visible = false
	get_viewport().disable_3d = true      # o cenário do jogo não precisa ser desenhado por baixo
	Engine.time_scale = 1.0
	_update_active()

func _close_lab() -> void:
	lab.visible = false
	hud.visible = true
	get_viewport().disable_3d = false
	_show_menu(true)

func _from_lab(s: Scenario) -> void:
	for k in Loadout.KEYS:
		if not k in ["name", "fire_mode", "cycle", "mag", "sight_height", "zero_dist", "zero_elev"]:
			gun.set(k, s.l.get(k))
	for k in Air.KEYS:
		var v: Variant = s.air.get(k)
		air.set(k, v.duplicate(true) if v is Array else v)
	air.refresh()
	gun.zero_elev = Solver.elevation_for(gun, air.calm(), gun.zero_dist)
	panel.sync()
	_save()
	_close_lab()
	hud.say("Cenário \"%s\" em uso. Luneta zerada a %d m." % [s.name, gun.zero_dist], 5)

func _toggle_panel() -> void:
	panel.visible = not panel.visible
	if panel.visible:
		panel.refresh()
	else:
		player.ammo = mini(player.ammo, gun.mag) if player.ammo > 0 else gun.mag
		_save()
	_update_active()

func _update_active() -> void:
	var free := not menu.visible and not panel.visible and not (lab and lab.visible)
	player.active = free and not over
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if free else Input.MOUSE_MODE_VISIBLE
	get_tree().paused = not free and mode == "mata" and not over
	for n: Node in [ui, self]:
		n.process_mode = Node.PROCESS_MODE_ALWAYS
	for n: Node in [bbs, world, player]:
		n.process_mode = Node.PROCESS_MODE_PAUSABLE

func start(m: String) -> void:
	mode = m
	over = false
	get_tree().paused = false
	Engine.time_scale = 1.0
	for b in bots:
		if is_instance_valid(b):
			b.free()          # antes do cenário: eles se apoiam nele
	bots.clear()
	bbs.clear()
	if player:
		player.free()
	if world:
		world.free()
	holes.clear()
	kills = 0
	fired = 0
	t0 = bbs.clock
	chrono = ""
	last_hit = ""
	group = ""
	hud.range_m = -1
	air.shelter = 1.0 if m == "estande" else 0.35
	air.origin_z = 75.0 if m == "estande" else 70.0
	world = World.new()
	add_child(world)
	world.build(m, bbs, randi() if m == "mata" else 1)
	player = Player.new()
	player.load_ = gun
	player.ammo = gun.mag
	player.bbs = bbs
	player.world = world
	player.sfx = sfx
	add_child(player)
	player.global_position = Vector3(0, world.height(0, 70 if m == "mata" else 75) + 0.3, 70 if m == "mata" else 75)
	player.cam.make_current()
	player.fired.connect(_on_fired)
	hud.player = player
	hud.world = world
	if m == "mata":
		_spawn_bots()
		hud.say("Elimine os 8 adversários sem ser atingido", 5)
	_update_active()

func _spawn_bots() -> void:
	bot_gun.energy = 1.2
	bot_gun.mass_g = 0.28
	bot_gun.sd_speed = 1.2
	bot_gun.sd_hop = 0.045
	bot_gun.sd_axis_deg = 2.5
	bot_gun.sd_bore = 0.7
	var calm := air.calm()
	bot_gun.hop = Solver.auto_hop(bot_gun, calm)
	bot_table.clear()
	for d in [10, 20, 30, 40, 50, 60]:
		var e := Solver.elevation_for(bot_gun, calm, d, -bot_gun.sight_height)
		var tr := Solver.run(bot_gun, calm, e, d + 1.0, 60.0)
		bot_table.append([float(d), e, tr.t[d] if d < tr.t.size() else 1.5])
	for i in 8:
		var b := Bot.new()
		b.world = world
		b.bbs = bbs
		b.player = player
		b.sfx = sfx
		b.gun = bot_gun
		b.table = bot_table
		var x := -62.0 + i * 17.5 + randf_range(-5, 5)
		var z := randf_range(-70, 12)
		b.position = Vector3(x, world.height(x, z) + 0.4, z)
		b.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(b)
		b.eliminated.connect(_on_eliminated)
		bots.append(b)

func _on_fired(s: BBManager.Shot) -> void:
	fired += 1
	chrono = "Cronógrafo  %.1f m/s  (%d fps)  %.2f J   %d rpm" % [s.v0, s.v0 * 3.28084, s.e0, s.spin0 * 9.5493]
	last_hit = "em voo..."
	for b in bots:
		if is_instance_valid(b):
			b.hear(player.global_position, 42.0 if gun.fire_mode == "ferrolho" else 60.0)

func _on_impact(i: Dictionary) -> void:
	var s: BBManager.Shot = i.shot
	var d := s.muzzle.distance_to(i.pos)
	if i.kind == "folhagem":
		last_hit = "BB tocou folhagem a %.1f m e desviou" % d
		return
	sfx.play({"aco": "aco", "papel": "papel", "corpo": "corpo", "madeira": "madeira"}.get(i.kind, "papel"), i.pos, -14.0 if i.kind == "chao" else 0.0)
	if i.kind == "aco":
		world.swing(i.node, i.energy)
	if i.kind == "corpo":
		if i.node is Bot and s.is_player:
			i.node.hit()
		elif i.node == player and not s.is_player and not over:
			_end(false, "Você foi atingido a %.0f m (%.2f J)" % [d, i.energy])
	if not s.is_player:
		return
	for b in bots:
		if is_instance_valid(b) and b.global_position.distance_to(i.pos) < 4.0:
			b.near_miss(s.muzzle)
	if s.bounces > 0:
		return
	var what: String = {"aco": i.node.get_meta("nome", "aço"), "papel": "papel", "corpo": "HIT", "madeira": "madeira", "chao": "solo"}.get(i.kind, i.kind)
	last_hit = "Impacto: %s   %.1f m   %.2f s   %.0f m/s   %.2f J" % [what, d, i.time, i.speed, i.energy]
	if i.kind == "papel":
		world.hole(i.pos)
		var q: Vector3 = world.paper.to_local(i.pos)
		holes.append(Vector2(q.x, q.y))
		_stats()

func _stats() -> void:
	var c := Vector2.ZERO
	for h in holes:
		c += h
	c /= holes.size()
	var es := 0.0
	var mr := 0.0
	for a in holes:
		mr += a.distance_to(c) / holes.size()
		for b in holes:
			es = maxf(es, a.distance_to(b))
	group = "Grupo a %d m   %d tiros   dispersão extrema %.1f cm (%.1f MOA)   raio médio %.1f cm   centro %+.1f / %+.1f cm" % [
		world.paper_dist, holes.size(), es * 100, es / world.paper_dist * 3437.75, mr * 100, c.x * 100, c.y * 100]

func _on_eliminated(_b: Bot) -> void:
	kills += 1
	hud.say("HIT!  %d de 8" % kills, 2.5)
	if kills >= 8 and not over:
		_end(true, "Campo limpo em %d s com %d BBs" % [bbs.clock - t0, fired])

func _end(win: bool, t: String) -> void:
	over = true
	menu_title.text = "Vitória" if win else "Eliminado"
	hud.say(t, 12)
	_update_active()
	await get_tree().create_timer(2.5).timeout
	if over:
		_show_menu(true)

func _input(ev: InputEvent) -> void:
	if (lab and lab.visible) or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	match ev.physical_keycode:
		KEY_TAB:
			if not menu.visible and not over:
				_toggle_panel()
				get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			if panel.visible:
				_toggle_panel()
			elif not over:
				menu_title.text = "AirsoftSim"
				_show_menu(not menu.visible)
		KEY_F1: hud.help.visible = not hud.help.visible
		KEY_V: Engine.time_scale = 0.15 if Engine.time_scale > 0.5 else 1.0
		KEY_T: bbs.show_trail = not bbs.show_trail
		KEY_G: follow = not follow
		KEY_B: _rangefinder()
		KEY_X: _new_paper(world.paper_dist)
		KEY_PAGEUP: _new_paper(minf(world.paper_dist + 5, 110))
		KEY_PAGEDOWN: _new_paper(maxf(world.paper_dist - 5, 10))

func _new_paper(d: float) -> void:
	if mode != "estande":
		return
	holes.clear()
	group = "Alvo de papel a %d m" % d
	world.set_paper(d)

func _rangefinder() -> void:
	var c := player.cam
	var q := PhysicsRayQueryParameters3D.create(c.global_position, c.global_position - c.global_basis.z * 250.0)
	q.exclude = [player.get_rid()]
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	hud.range_m = c.global_position.distance_to(h.position) if not h.is_empty() else -1.0

## No navegador a captura do mouse pode ser negada (visualizador embutido, Safari) ou
## desfeita com Esc. Sem ela, a mira segue o cursor; a página tenta capturar a cada clique.
func _web_mouse(dt: float) -> void:
	var locked := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _was_locked and not locked and player.active:
		menu_title.text = "AirsoftSim"
		_show_menu(true)
	_was_locked = locked
	if player.active != _web_active:
		_web_active = player.active
		_unlocked = 0.0
		JavaScriptBridge.get_interface("window").airsoftActive = _web_active
	if not player.active or locked:
		_unlocked = 0.0
		player.free_look = false
	elif not player.free_look:
		_unlocked += dt / Engine.time_scale
		if _unlocked > 0.4:
			player.free_look = true
			Input.mouse_mode = Input.MOUSE_MODE_HIDDEN

func _process(_dt: float) -> void:
	if OS.has_feature("web"):
		_web_mouse(_dt)
	var w := air.mean(player.global_position, 2.0) + air.fluct(player.global_position, bbs.clock)
	if mode == "estande":
		world.update_flag(w)
	var s := chrono + "\n" + last_hit
	if group != "":
		s += "\n" + group
	if mode == "mata":
		s += "\nEliminados %d de 8" % kills
	else:
		s += "\nVento agora %.1f m/s" % w.length()
	if Engine.time_scale < 0.5:
		s += "\nCÂMERA LENTA 0,15x"
	hud.tele.text = s.strip_edges()
	var shot := bbs.last_player_shot() if follow else null
	if shot and shot.bounces == 0 and shot.bb.time > 0.02:
		var p: Vector3 = shot.node.global_position
		var d := shot.bb.vel.normalized()
		chase.global_position = p - d * 0.7 + Vector3.UP * 0.12
		chase.look_at(p + d * 6.0)
		chase.make_current()
	elif not player.cam.current:
		player.cam.make_current()

func _save() -> void:
	var c := ConfigFile.new()
	for k in Loadout.KEYS:
		c.set_value("replica", k, gun.get(k))
	for k in Air.KEYS:
		c.set_value("ar", k, air.get(k))
	c.save("user://ajustes.cfg")

func _load() -> bool:
	var c := ConfigFile.new()
	if c.load("user://ajustes.cfg") != OK:
		return false
	for k in Loadout.KEYS:
		gun.set(k, c.get_value("replica", k, gun.get(k)))
	for k in Air.KEYS:
		air.set(k, c.get_value("ar", k, air.get(k)))
	air.refresh()
	return true
