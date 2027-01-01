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
var last := {}                   ## a última partida (regras e semente do mapa), para repetir
var again: Button                ## "Repetir a partida", no menu do fim
var game: Match
var setup := SetupPanel.new()
var net := Net.new()
var room := RoomPanel.new()
var hop := HopPanel.new()
var mapa := MapPanel.new()       ## mapa inteiro (M), de onde se chama a caixa de suprimentos
var armory := Armory.new()       ## peças de cada arma
var _rack_rev := 0
var _rack_back := "menu"        ## de onde a tela de peças foi aberta
var troca := ClassPick.new()     ## eliminado escolhe a classe da volta
var assumir := TakeBot.new()    ## Eliminação: eliminado assume um bot do time
var _look := false               ## a câmera já deixou quem o eliminou e mostra o bot
var pad: TouchPad               ## só em tela de toque
var _air_keep: Air               ## ar do estande, devolvido depois da partida
var fired := 0
var t0 := 0.0
var holes: Array[Vector2] = []
var _spect := Vector3.ZERO
var _killer: Node3D             ## quem acertou, seguido pela câmera até a volta
var _out_t := 0.0                ## s desde o hit
var _aim_at := Vector3.ZERO
var follow := false
var chase := Camera3D.new()
var chrono := ""
var last_hit := ""
var _was_locked := false
var _web_active := false
var _unlocked := 0.0
var group := ""
var glare: Glare                ## brilho do sol e ofuscamento

func _ready() -> void:
	_device()
	add_child(bbs)
	add_child(sfx)
	add_child(chase)
	chase.fov = 60
	chase.near = 0.01
	bbs.air = air
	bbs.impact.connect(_on_impact)
	add_child(ui)
	glare = Glare.new(self)
	ui.add_child(glare)
	ui.add_child(Haze.new(self))          # borra só o jogo: o que está no HUD continua legível
	ui.add_child(hud)
	hud.bbs = bbs
	ui.add_child(panel)
	panel.setup(gun, air)
	ui.add_child(troca)
	troca.touch = pad != null
	troca.pick.connect(_pick_class)
	troca.home.connect(_pick_home)
	ui.add_child(assumir)
	assumir.touch = pad != null
	assumir.turn.connect(_turn_bot)
	assumir.take.connect(_take_bot)
	net.class_denied.connect(func() -> void: hud.say(CLASS_TAKEN, 2.5))
	if not _load():
		Roster.apply(gun, "sniper")
		Parts.apply(gun, "sniper", Parts.chosen("sniper"))
		gun.set_hop(Solver.auto_hop(gun, air.calm()))
	panel.sync()
	panel.refresh()
	panel.visible = false
	panel.closed.connect(_toggle_panel)
	ui.add_child(hop)
	hop.closed.connect(_toggle_hop)
	ui.add_child(mapa)
	mapa.touch = pad != null
	mapa.closed.connect(_toggle_map)
	mapa.call_at.connect(_call_crate)
	mapa.fob_at.connect(_call_fob)
	net.crate_denied.connect(mapa.say)
	add_child(net)
	setup.visible = false
	ui.add_child(setup)
	armory.visible = false
	ui.add_child(armory)
	armory.changed.connect(_refit)
	armory.closed.connect(_close_armory)
	setup.customize.connect(func(c: String) -> void: _open_armory(c, "setup"))
	if pad:
		ui.add_child(pad)
		ui.move_child(pad, hud.get_index() + 1)
		setup._ctl.allies.call(5)
		setup._ctl.foes.call(6)
	setup.play.connect(func(c: Dictionary) -> void:
		if net.role == "host":
			_begin_net(net.launch(c, air))
		else:
			_begin(c))
	_wire_room()
	setup.repeat.connect(_repeat)
	setup.back.connect(func() -> void:
		net.leave()
		setup.set_room(false)
		setup.visible = false
		hud.visible = true
		_show_menu(true))
	_build_menu()
	start("estande")
	_show_menu(true)
	if OS.has_feature("web") and ResourceLoader.exists("res://tests/webhook.gd"):      # só na compilação de teste
		var h: Node = load("res://tests/webhook.gd").new()
		h.set("m", self)
		add_child(h)

## Celular e tablet: modo leve e controles de toque. No computador, qualidade normal.
func _device() -> void:
	var touch := false
	if OS.has_feature("web"):
		var w: Variant = JavaScriptBridge.get_interface("window")
		touch = w.airsoftTouch == true
		World.light = w.airsoftLight == true
		if not World.light:
			get_viewport().msaa_3d = Viewport.MSAA_2X
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
	if touch:
		pad = TouchPad.new()
		pad.act.connect(_pad_act)
		get_window().size_changed.connect(_scale_ui)

func _pad_act(id: String) -> void:
	match id:
		"menu":
			menu_title.text = "AirsoftSim"
			_show_menu(true)
		"tag": _tag()
		"solta": _drop_case()
		"hop": _toggle_hop()
		"mapa": _toggle_map()
		"placar": hud.board.visible = not hud.board.visible

## Em tela pequena a interface cresce; as telas cheias (configuração, laboratório) ficam no tamanho em que cabem.
func _scale_ui() -> void:
	if pad == null:
		return
	var w: Variant = JavaScriptBridge.get_interface("window")
	var k := float(w.innerHeight) / 810.0
	var full := setup.visible or armory.visible or panel.visible or lab and lab.visible
	get_window().content_scale_factor = 1.0 if full else clampf(0.64 / maxf(k, 0.1), 1.0, 1.36)

## Com todos os botões, o menu pode passar da altura da tela: encolhe só o que falta.
func _fit_menu() -> void:
	menu.pivot_offset = menu.size * 0.5
	menu.scale = Vector2.ONE * minf(1.0, (menu.get_viewport_rect().size.y - 12.0) / maxf(menu.size.y, 1.0))

func _build_menu() -> void:
	menu.item_rect_changed.connect(_fit_menu)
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
	for d in [["Repetir a partida", _repeat],
			["Continuar", func() -> void: _show_menu(false)],
			["Estande de tiro", func() -> void: start("estande"); _show_menu(false)],
			["Partida", _open_setup],
			["Jogar com amigos (sala com código)", _open_room],
			["Laboratório de balística", _open_lab],
			[CUSTOM, func() -> void: _open_armory(Parts.primary(player.cls) if game else player.wep, "menu")],
			["Escolher arma, hop e ar do estande", func() -> void: _show_menu(false); _toggle_panel()],
			["Sair da sala", func() -> void: net.leave(); setup.set_room(false); start("estande"); _show_menu(true)],
			["Sair", func() -> void: _save(); get_tree().quit()]]:
		if d[0] == "Sair" and OS.has_feature("web"):
			continue
		var b := Button.new()
		b.text = d[0]
		b.custom_minimum_size = Vector2(400, 44)
		b.pressed.connect(d[1])
		v.add_child(b)
		if d[0] == "Repetir a partida":
			again = b
			var hot := StyleBoxFlat.new()
			hot.bg_color = Color("c4601a")
			hot.set_corner_radius_all(4)
			for st in ["normal", "hover"]:
				b.add_theme_stylebox_override(st, hot)
			b.tooltip_text = SetupPanel.AGAIN
	var sw := CheckButton.new()
	sw.text = "Mirar com o botão esquerdo, atirar com o direito"
	sw.focus_mode = Control.FOCUS_NONE
	var cf := ConfigFile.new()
	if cf.load("user://controles.cfg") == OK:
		Player.swap_buttons = cf.get_value("mouse", "invertido", false) == true
	sw.button_pressed = Player.swap_buttons
	sw.toggled.connect(func(o: bool) -> void:
		Player.swap_buttons = o
		cf.set_value("mouse", "invertido", o)
		cf.save("user://controles.cfg")
		hud.set_help(game != null))
	v.add_child(sw)
	sw.visible = pad == null
	Player.mouse_sens = clampf(float(cf.get_value("mouse", "sensibilidade", 1.0)), 0.1, 3.0)
	var ms := HBoxContainer.new()
	ms.name = "Sensibilidade"
	ms.alignment = BoxContainer.ALIGNMENT_CENTER
	ms.add_theme_constant_override("separation", 14)
	ms.visible = pad == null
	var mt := Label.new()
	mt.text = "Sensibilidade do mouse"
	var mv := Label.new()
	mv.text = "%d%%" % roundi(Player.mouse_sens * 100.0)
	mv.custom_minimum_size.x = 48
	mv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var mb := HSlider.new()
	mb.min_value = 10
	mb.max_value = 300
	mb.step = 5
	mb.value = Player.mouse_sens * 100.0
	mb.custom_minimum_size = Vector2(190, 28)
	mb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mb.focus_mode = Control.FOCUS_NONE
	mb.value_changed.connect(func(x: float) -> void:
		Player.mouse_sens = x / 100.0
		mv.text = "%d%%" % roundi(x)
		cf.set_value("mouse", "sensibilidade", Player.mouse_sens)
		cf.save("user://controles.cfg"))
	for c: Control in [mt, mb, mv]:
		ms.add_child(c)
	v.add_child(ms)
	Player.fov = clampf(float(cf.get_value("video", "fov", Player.FOV)), Player.FOV_LIM[0], Player.FOV_LIM[1])
	var fs := HBoxContainer.new()
	fs.name = "CampoDeVisao"
	fs.alignment = BoxContainer.ALIGNMENT_CENTER
	fs.add_theme_constant_override("separation", 14)
	var ft := Label.new()
	ft.text = "Campo de visão (FOV)"
	var fv := Label.new()
	fv.text = "%d°" % roundi(Player.fov)
	fv.custom_minimum_size.x = 48
	fv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var fb := HSlider.new()
	fb.min_value = Player.FOV_LIM[0]
	fb.max_value = Player.FOV_LIM[1]
	fb.step = 1
	fb.value = Player.fov
	fb.tooltip_text = "Graus na horizontal, em tela 16:9. Padrão: %d°" % roundi(Player.FOV)
	fb.custom_minimum_size = Vector2(190, 28)
	fb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fb.focus_mode = Control.FOCUS_NONE
	fb.value_changed.connect(func(x: float) -> void:
		Player.fov = x
		fv.text = "%d°" % roundi(x)
		cf.set_value("video", "fov", x)
		cf.save("user://controles.cfg"))
	for c: Control in [ft, fb, fv]:
		fs.add_child(c)
	v.add_child(fs)
	sfx.set_volume(clampf(float(cf.get_value("som", "efeitos", 0.7)), 0.0, 1.0), clampf(float(cf.get_value("som", "vozes", 0.7)), 0.0, 1.0))
	var vols := HBoxContainer.new()
	vols.alignment = BoxContainer.ALIGNMENT_CENTER
	vols.add_theme_constant_override("separation", 14)
	for k: String in ["efeitos", "vozes"]:
		if k == "vozes" and not OS.has_feature("web"):
			continue
		var tx := Label.new()
		tx.text = "Volume dos sons" if k == "efeitos" else "das vozes"
		vols.add_child(tx)
		var sl := HSlider.new()
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = sfx.volume if k == "efeitos" else sfx.voice
		sl.custom_minimum_size = Vector2(130, 28)
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.focus_mode = Control.FOCUS_NONE
		sl.value_changed.connect(func(x: float) -> void:
			sfx.set_volume(x if k == "efeitos" else sfx.volume, x if k == "vozes" else sfx.voice)
			cf.set_value("som", k, x))
		sl.drag_ended.connect(func(_c: bool) -> void:
			cf.save("user://controles.cfg")
			if k == "efeitos":
				sfx.shot("assault", player.muzzle()))      # amostra do volume escolhido
		vols.add_child(sl)
	v.add_child(vols)
	var cr := Label.new()               # atribuição exigida pela licença CC BY
	cr.text = "Sons de réplica: Wrim e Cloud-10 (CC0), CosmicEmbers (CC BY 3.0). Passos e folhagem: Mito551 (CC BY-SA 3.0), Erdie (CC BY 3.0),\nmypantsfelldown, Ryding e blukotek (CC0). Todos editados; detalhes em CREDITOS.md"
	cr.add_theme_font_size_override("font_size", 11)
	cr.add_theme_color_override("font_color", Color("7f8b94"))
	cr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cr)
	ui.add_child(menu)

func _show_menu(on: bool) -> void:
	menu.visible = on
	mapa.visible = false
	var v := menu.get_child(0)
	for i in range(1, v.get_child_count()):
		if not v.get_child(i) is Button:
			continue
		var b: Button = v.get_child(i)
		if b is CheckButton:
			continue
		var leave := b.text == "Sair da sala"
		b.visible = (leave or b.text in ["Continuar", CUSTOM]) if net.role != "" else not leave
		if b.text == "Continuar":
			b.visible = not over
	again.visible = over and game != null and net.role == ""
	_update_active()

const CUSTOM := "Customizar armas"

func _open_armory(w: String, from: String) -> void:
	_rack_back = from
	_rack_rev = Parts.rev
	menu.visible = false
	setup.visible = false
	hud.visible = false
	armory.open(w)
	_update_active()

func _close_armory() -> void:
	armory.visible = false
	if _rack_back == "setup" and game == null:
		setup.visible = true
		if setup.room:                   # os outros da sala veem as peças
			setup.pick_changed.emit(setup.cfg.cls, setup.team)
		setup.pick(setup.cfg.cls)
		_update_active()
		return
	if mode == "estande" and armory.wep != player.wep:      # sai com a arma mexida na mão, pronta para testar
		panel.apply_preset(Roster.info(armory.wep).preset)
		player.refit()
	hud.visible = true
	_show_menu(not over or net.role == "")
	if game and not over and Parts.rev != _rack_rev:
		net.send_looks()
		hud.say("As peças novas valem na sua próxima vida ou partida", 4)

## Peça trocada: no estande vale na hora.
func _refit(w: String) -> void:
	if Roster.of(gun.name) != w:
		return
	Parts.apply(gun, w, Parts.chosen(w))
	gun.zero_elev = Solver.elevation_for(gun, air.calm(), gun.zero_dist)
	panel.sync()
	panel.refresh()
	if game == null:
		player.refit()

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
	gun.set_hop(s.l.hop)                 # energia, BB e cadência continuam as da classe
	for k in Air.KEYS:
		var v: Variant = s.air.get(k)
		air.set(k, v.duplicate(true) if v is Array else v)
	air.refresh()
	gun.zero_elev = Solver.elevation_for(gun, air.calm(), gun.zero_dist)
	panel.sync()
	_save()
	if game == null:
		player.refit()
	_close_lab()
	hud.say("Hop e ar do cenário \"%s\" em uso. Energia e cadência são as da classe." % s.name, 5)

func _toggle_hop() -> void:
	if hop.visible:
		hop.visible = false
	elif player.alive and not over and not menu.visible:
		hop.open(player)
	_update_active()

## M: mapa inteiro. Só de pé: abatido ou eliminado, ele fecha.
func _toggle_map() -> void:
	if mapa.visible:
		mapa.visible = false
	elif game and player.active and player.alive:
		mapa.open(game, player)
	_update_active()

## Lugar escolhido no mapa. Na sala, quem hospeda confirma.
func _call_crate(p: Vector2) -> void:
	if game == null or not player.alive:
		return
	if net.role == "client":
		net.call_crate(p)
		return
	var no := game.call_crate(player, p)
	if no != "":
		mapa.say(no)

func _call_fob(p: Vector2) -> void:
	if game == null or not player.alive:
		return
	if net.role == "client":
		net.call_fob(p)
		return
	var no := game.call_fob(player, p)
	if no != "":
		mapa.say(no)

func _toggle_panel() -> void:
	if game and not panel.visible:
		hud.say("Na partida só o hop-up é ajustável: F3", 3)
		return
	panel.visible = not panel.visible
	if panel.visible:
		panel.refresh()
	else:
		if game == null:
			player.refit()
		_save()
	_update_active()

func _update_active() -> void:
	var free := not menu.visible and not panel.visible and not (lab and lab.visible) and not setup.visible and not armory.visible and not room.visible and not hop.visible and not mapa.visible
	player.active = free and not over and (player.alive or player.down)
	hud.covered = hop.visible or mapa.visible
	if pad == null:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if free else Input.MOUSE_MODE_VISIBLE
	else:
		_scale_ui()
	get_tree().paused = not free and not hop.visible and not mapa.visible and mode == "mata" and not over and net.role == ""      # em rede o jogo não para
	for n: Node in [ui, self]:
		n.process_mode = Node.PROCESS_MODE_ALWAYS
	for n: Node in [bbs, world, player]:
		n.process_mode = Node.PROCESS_MODE_PAUSABLE

func start(m: String, cfg := {}) -> void:
	if m == "mata" and _air_keep == null:
		_air_keep = air.copy()
	elif m != "mata" and _air_keep:
		for k in Air.KEYS:
			air.set(k, _air_keep.get(k))
		_air_keep = null
		air.refresh()
	hop.visible = false
	mapa.visible = false
	armory.visible = false
	mode = m
	over = false
	if m == "mata":
		cfg = cfg.duplicate()
		if not cfg.has("seed"):
			cfg.seed = randi()
		last = cfg.duplicate()
		for k in ["plan", "me", "client"]:      # os bots e as pessoas são de cada partida
			last.erase(k)
	get_tree().paused = false
	Engine.time_scale = 1.0
	if game:
		if net.role != "":
			net.game = null
		game.free()
		game = null
	hud.game = null
	hud.killcam = {}
	_killer = null
	troca.visible = false
	assumir.visible = false
	assumir.bot = null
	hud.board.visible = false
	hud.feed.clear()
	hud.set_help(m == "mata")
	bbs.clear()
	if player:
		player.free()
	if world:
		world.free()
	holes.clear()
	fired = 0
	t0 = bbs.clock
	chrono = ""
	last_hit = ""
	group = ""
	hud.range_m = -1
	air.shelter = 1.0 if m == "estande" else 0.5
	bbs.hide_trail = m == "mata"
	air.origin_z = 75.0 if m == "estande" else 70.0
	world = World.new()
	add_child(world)
	world.build(m, bbs, cfg.seed if m == "mata" else 1, cfg)
	world.clima.air = air
	world.clima.sfx = sfx
	glare.reset()
	player = Player.new()
	player.load_ = gun
	player.ammo = player.load_.mag
	player.bbs = bbs
	bbs.viewer = player
	player.world = world
	player.sfx = sfx
	add_child(player)
	player.global_position = Vector3(0, world.height(0, 70 if m == "mata" else 75) + 0.3, 70 if m == "mata" else 75)
	player.cam.make_current()
	player.fired.connect(_on_fired)
	hud.player = player
	hud.touch = pad != null
	player.touch = pad != null
	hud.world = world
	if pad:
		pad.release()
		pad.player = player
		pad.game = null
		hud.help.visible = false
	if m == "mata":
		game = Match.new()
		game.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(game)
		game.setup(world, bbs, sfx, air, player, cfg)
		if game.flagged():
			world.add_flags()
		bbs.units = game.units
		hud.game = game
		if pad:
			pad.game = game
		game.feed.connect(hud.add_feed)
		game.player_out.connect(_player_out)
		game.player_down.connect(_player_down)
		game.ended.connect(_end)
		game.uav_called.connect(func() -> void: sfx.play("uav", get_viewport().get_camera_3d().global_position))
		game.restocked.connect(func(u: Node3D) -> void:
			if u == player:
				hud.say("Munição completa", 2.0))
		game.wind_changed.connect(func() -> void: hud.say("O vento está mudando", 4))
		game.too_close.connect(func(by: Node3D, _med: float) -> void:
			if by == player:
				hud.say("Não valeu: perto demais. Use a pistola (2)", 2.5))
		game.case_moved.connect(_case_moved)
		hud.say({"dominio": "Tome e segure os três pontos", "sequencia": "Tome as zonas em ordem, de %s" % ("A a E" if game.my_team() == 0 else "E a A"), "posse": "Leve a maleta para a Hot Zone do seu time", "zona": "Tenha mais gente que eles dentro da zona"}.get(game.mode, "Elimine o time %s" % Match.TEAMS[1 - game.my_team()].to_lower()), 5)
		Nade.warm(player.cam)
	_update_active()

# ---------- sala com código ----------
func _wire_room() -> void:
	room.visible = false
	ui.add_child(room)
	room.visibility_changed.connect(func() -> void: net.want_paste(room.visible))
	net.pasted.connect(room.paste)
	room.back.connect(func() -> void:
		net.leave()
		room.visible = false
		hud.visible = true
		_show_menu(true))
	room.create.connect(func(n: String) -> void:
		net.create(n, setup.cfg.duplicate())
		room.busy("Criando a sala..."))
	room.enter.connect(func(c: String, n: String) -> void:
		net.cfg = setup.cfg.duplicate()
		net.enter(c, n)
		room.busy("Entrando na sala %s..." % c))
	setup.pick_changed.connect(func(c: String, t: int) -> void:
		if not net.choose(c, t):
			setup.pick(setup.cfg.cls)
			setup._comp.text = "Já há um Support nesse time.")
	setup.squad_changed.connect(func(i: int) -> void:
		if not net.choose_squad(i):
			setup._comp.text = Net.FULL)
	setup.cfg_changed.connect(net.set_cfg)
	net.lobby_changed.connect(func() -> void:
		if game:
			return
		if not setup.visible or not setup.room:
			_open_lobby()
		setup.show_room(net.people, net.me, net.cfg, net.running))
	net.starting.connect(_begin_net)
	net.finished.connect(_open_lobby)
	net.closed.connect(func(why: String) -> void:
		if why.begins_with("!"):
			setup._comp.text = why.substr(1)
			return
		if game:
			start("estande")
		setup.set_room(false)
		setup.visible = false
		menu.visible = false
		armory.visible = false
		hud.visible = false
		room.visible = true
		room.busy("")
		room.say(why)
		_update_active())

func _open_room() -> void:
	menu.visible = false
	hud.visible = false
	room.visible = true
	room.busy("")
	_update_active()

func _open_lobby() -> void:
	if game:
		start("estande")
	menu.visible = false
	room.visible = false
	hud.visible = false
	setup.visible = true
	setup.set_room(true, net.role == "host", net.code)
	setup.show_room(net.people, net.me, net.cfg, net.running)
	_update_active()

func _begin_net(info: Dictionary) -> void:
	for k in Air.KEYS:
		if info.air.has(k):
			air.set(k, info.air[k])
	air.refresh()
	var c: Dictionary = info.cfg.duplicate()
	c.seed = int(info.seed)
	c.plan = info.plan
	c.me = net.me
	c.client = net.role == "client"
	for p in info.plan:
		if p.peer == net.me:
			c.cls = p.cls
	setup.visible = false
	room.visible = false
	hud.visible = true
	start("mata", c)
	net.attach(game, bbs)
	_show_menu(false)

func _begin(cfg: Dictionary) -> void:
	hud.visible = true
	setup.visible = false
	start("mata", cfg)
	_show_menu(false)

## Mesmo mapa e mesmas regras, com placar zerado e bots sorteados de novo. Na sala, só quem hospeda.
func _repeat() -> void:
	var c := last.duplicate()
	setup.restore(c)
	if net.role == "host":
		_begin_net(net.launch(c, air))
	elif net.role == "":
		_begin(c)

func _open_setup() -> void:
	menu.visible = false
	setup.visible = true
	hud.visible = false
	_update_active()

func _on_fired(s: BBManager.Shot) -> void:
	fired += 1
	chrono = "Cronógrafo  %.1f m/s  (%d fps)  %.2f J   %d rpm" % [s.v0, s.v0 * 3.28084, s.e0, s.spin0 * 9.5493]
	last_hit = "em voo..."
	if game:
		game.shot_fired(player, s.muzzle)

func _on_impact(i: Dictionary) -> void:
	var s: BBManager.Shot = i.shot
	var d := s.muzzle.distance_to(i.pos)
	if i.kind == "folhagem":
		sfx.leaf(i.pos)
		if s.is_player:
			last_hit = "BB tocou folhagem a %.1f m e desviou" % d
		return
	sfx.play({"aco": "aco", "papel": "papel", "corpo": "corpo", "madeira": "madeira", "metal": "aco"}.get(i.kind, "papel"), i.pos, {"chao": -14.0, "metal": -8.0}.get(i.kind, 0.0))
	if i.kind == "aco":
		world.swing(i.node, i.energy)
	if game and s.bounces == 0 and i.node.has_meta("fob"):
		game.fob_shot(i.node.get_meta("fob"), s.from if is_instance_valid(s.from) else null, s.weapon)
	if i.kind == "corpo":
		if game and s.bounces == 0:           # ricochete não conta como hit
			game.body_hit(i.node, s.from if is_instance_valid(s.from) else null, d, i.energy, s.med, s.weapon)
	if not s.is_player:
		return
	if s.bounces > 0:
		return
	var what: String = {"aco": i.node.get_meta("nome", "aço"), "papel": "papel", "corpo": "HIT", "madeira": "madeira", "chao": "solo", "parede": "parede", "metal": "metal"}.get(i.kind, i.kind)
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

func _case_moved(kind: String, who: Node3D, _p: Vector3) -> void:
	if who == player and kind == "pega":
		hud.say("Leve a maleta para a sua Hot Zone. %s solta" % ("O botão SOLTAR" if pad else "B"), 3.5)
	elif who == player and kind == "volta":
		hud.say("A maleta não entra no spawn: voltou ao centro", 3.5)

const CLASS_TAKEN := "Essa classe já está com outra pessoa do time"

## Eliminado: classe com que volta. Na sala, quem hospeda confirma.
func _pick_class(c: String) -> void:
	if game == null or not game.can_pick(player) or c == game.next_class(player):
		return
	if not game.class_free(player, c):
		hud.say(CLASS_TAKEN, 2.5)
	elif net.role == "client":
		net.pick_class(c, Wear.chosen(c))
	else:
		game.pick_class(player, c, Wear.chosen(c))

## Eliminado: volta na FOB ou na base. A escolha vale até ser mudada.
func _pick_home(fob: bool) -> void:
	if game == null or not game.can_pick(player) or game.fobs[player.team] == null:
		return
	game.at_fob[player] = fob
	if net.role == "client":
		net.pick_home(fob)

## Eliminação: anterior ou próximo bot. A primeira tecla só leva a câmera ao que já está na tela.
func _turn_bot(step: int) -> void:
	var l := game.takeable(player)
	if l.is_empty():
		return
	if _look:
		assumir.bot = l[posmod(l.find(assumir.bot) + step, l.size())]
	_look = true

## Na sala, quem hospeda confirma.
func _take_bot() -> void:
	if net.role == "client":
		net.take_bot(assumir.bot)
	else:
		game.take_bot(player, assumir.bot)

## Mantém um bot escolhido enquanto houver algum de pé; de início, um do próprio esquadrão.
func _pick_bot() -> void:
	var l := game.takeable(player) if game and is_instance_valid(player) else []
	if not assumir.bot in l:
		var q := game.squads[player.team].cell_of(player) if not l.is_empty() else null
		var near := l.filter(func(b: Bot) -> bool: return b.cell == q)
		assumir.bot = null if l.is_empty() else (l[0] if near.is_empty() else near[0])
	assumir.game = game
	assumir.player = player
	assumir.visible = assumir.bot != null and _out_t > TURN and hud.visible and not menu.visible

## B: solta a maleta. Na sala, quem hospeda confirma.
func _drop_case() -> void:
	if game and game.holds(player) and player.alive and not player.airborne():
		if net.role == "client":
			net.drop_case()
		else:
			game.drop_case(player)

## Abatido: continua vendo pelos próprios olhos até ser socorrido ou eliminado.
func _player_down(_by: Node3D, _dist: float, _weapon: String) -> void:
	hop.visible = false
	mapa.visible = false
	hud.killcam = {}
	_update_active()

func _player_out(by: Node3D, dist: float, weapon: String) -> void:
	_killer = by if is_instance_valid(by) and by != player else null
	_out_t = 0.0
	_look = false
	hop.visible = false
	mapa.visible = false
	_spect = player.cam.global_position
	_aim_at = _spect - player.cam.global_basis.z * 10.0
	chase.fov = player.cam.fov
	hud.killcam = {}
	if _killer:
		var how := "granada" if weapon == "granada" else str(Roster.info(weapon if weapon in Roster.WEAPONS else by.cls).gun)
		hud.killcam = {"who": by, "title": Roster.CLASSES[by.cls].title, "how": "%s, a %d m" % [how, roundi(dist)]}
	else:
		hud.say("Você caiu na própria granada" if by else "Eliminado: você ficou 3 s no spawn adversário", 5)
	_update_active()

func _end(w: int, why: String) -> void:
	over = true
	mapa.visible = false
	var t := "Empate" if w < 0 else ("Vitória" if w == game.my_team() else "Derrota")
	menu_title.text = t
	hud.say("%s: %s" % [t, why], 10)
	hud.board.visible = true
	_update_active()
	var g := game
	await get_tree().create_timer(7.0 if net.role != "" else 5.0).timeout
	if g != game or not over:
		return
	if net.role == "host":
		net.to_lobby()
		_open_lobby()
		setup.offer_repeat()
	elif net.role == "":
		hud.board.visible = false
		_show_menu(true)

const TURN := 1.3                ## s olhando para quem acertou, do ponto do hit
const KILLER_TIME := 4.0         ## s com quem acertou, na Eliminação, se há bot para assumir
const BACK := 3.4                ## m: câmera atrás de quem é seguido

## Eliminado: primeiro a visão vira para quem acertou; depois a câmera acompanha essa pessoa até a volta.
## Se ela cair, espera por ela no lugar. Sem ninguém para mostrar, segue um companheiro.
func _spectate(dt: float) -> void:
	_out_t += dt
	var u: Node3D = _killer if is_instance_valid(_killer) and not _killer.gone else null
	if u and not u.alive and not game.comes_back():
		u = null                         # na Eliminação ninguém volta: passa para um companheiro
	if assumir.bot and (u == null or _look or _out_t >= KILLER_TIME):
		_look = true
		hud.killcam = {}
		_follow_cam(assumir.bot, dt)
		return
	if u == null:
		hud.killcam = {}
	elif not u.visible:
		return
	elif _out_t < TURN:
		var c: Vector3 = u.global_position + Vector3.UP * u.eye * 0.75
		_aim_at = _aim_at.lerp(c, minf(1.0, dt * 6.0))
		chase.fov = lerpf(chase.fov, clampf(rad_to_deg(2.0 * atan(3.5 / maxf(_spect.distance_to(c), 1.0))), 14.0, 60.0), minf(1.0, dt * 4.0))
		chase.global_position = _spect
		if _aim_at.distance_to(_spect) > 0.2 and absf((_aim_at - _spect).normalized().y) < 0.99:
			chase.look_at(_aim_at)
		chase.make_current()
		return
	else:
		_follow_cam(u, dt)
		return
	for q in game.squads[game.my_team()].alive():
		if q != player:
			u = q
			break
	if u == null:
		u = _killer if is_instance_valid(_killer) else null
	if u == null:
		return
	_follow_cam(u, dt)

## Câmera por cima do ombro. Parede, tronco ou laje no caminho a aproximam da pessoa.
func _follow_cam(u: Node3D, dt: float) -> void:
	var b := Basis(Vector3.UP, u.yaw)
	var head: Vector3 = u.global_position + Vector3.UP * (u.eye + 0.1)
	var to: Vector3 = head + Vector3.UP * 0.7 + b.z * BACK + b.x * 0.7
	_spect = _spect.lerp(to, minf(1.0, dt * 5.0)) if _spect.distance_to(to) < 12.0 else to
	var p := _spect
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(head, p + (p - head).normalized() * 0.25, 1))
	if not h.is_empty():
		p = head + (p - head).normalized() * maxf(0.3, head.distance_to(h.position) - 0.25)
	chase.fov = 60.0
	chase.global_position = p
	chase.look_at(head - b.z * 6.0 - Vector3.UP * 0.3)
	chase.make_current()

func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_MIDDLE and game and player.active:
		_ping()
		return
	if armory.visible and ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_ESCAPE:
		_close_armory()
		get_viewport().set_input_as_handled()
		return
	if (lab and lab.visible) or setup.visible or armory.visible or room.visible or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if mapa.visible:
		if ev.physical_keycode in [KEY_M, KEY_ESCAPE]:
			_toggle_map()
			get_viewport().set_input_as_handled()
		return
	match ev.physical_keycode:
		KEY_M: _toggle_map()
		KEY_TAB:
			if not menu.visible and not over:
				if game:
					hud.board.visible = not hud.board.visible
				else:
					_toggle_panel()
				get_viewport().set_input_as_handled()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			if mode == "estande" and player.active:
				panel.apply_preset(Roster.info("pistol" if ev.physical_keycode == KEY_5 else Parts.primary(Roster.ORDER[ev.physical_keycode - KEY_1])).preset)
				player.refit()
				_new_paper(world.paper_dist)
			elif troca.visible and ev.physical_keycode != KEY_5:
				_pick_class(Roster.ORDER[ev.physical_keycode - KEY_1])
		KEY_F:
			if game and player.active and player.alive and not ev.is_echo():
				_tag()
			elif troca.visible:
				_pick_home(true)
		KEY_ESCAPE:
			if panel.visible:
				_toggle_panel()
			elif not over:
				menu_title.text = "AirsoftSim"
				_show_menu(not menu.visible)
		KEY_F1:
			hud.help.visible = not hud.help.visible
			hud._help_t = 0.0
		KEY_F3: _toggle_hop()
		KEY_F4: hud.perf.visible = not hud.perf.visible
		KEY_V when game == null: Engine.time_scale = 0.15 if Engine.time_scale > 0.5 else 1.0
		KEY_T when game == null: bbs.show_trail = not bbs.show_trail
		KEY_G when game == null: follow = not follow
		KEY_B when game == null: _rangefinder()
		KEY_B when player.active: _drop_case()
		KEY_B when troca.visible: _pick_home(false)
		KEY_X: _new_paper(world.paper_dist)
		KEY_PAGEUP: _new_paper(minf(world.paper_dist + 5, 110))
		KEY_PAGEDOWN: _new_paper(maxf(world.paper_dist - 5, 10))

func _new_paper(d: float) -> void:
	if mode != "estande":
		return
	holes.clear()
	group = "Alvo de papel a %d m" % d
	world.set_paper(d)

## Tag: marca o adversário que está na mira e à vista. Tronco, parede ou mato fechado impedem.
func _tag() -> void:
	var a := player.cam.global_position
	var f := player.aim_dir() if player.scoped else -player.cam.global_basis.z
	var best: Node3D = null
	var by := INF
	for u in game.enemies_of(game.my_team()):
		if not is_instance_valid(u) or not u.alive:
			continue
		var c: Vector3 = u.global_position + Vector3.UP * u.eye * 0.6 + u.side(u.eye * 0.6)
		var d := a.distance_to(c)
		var off := f.angle_to(c - a)
		if off > atan(0.55 / d) + deg_to_rad(0.6 if player.scope_on() else 1.8) or off > by:
			continue
		for h: float in [u.eye - 0.02, u.eye * 0.62]:
			var b: Vector3 = u.global_position + Vector3.UP * h + u.side(h)
			if get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty() and bbs.view(a, b) * world.clima.clear(d) * game.veil(a, b) > 0.12:
				best = u
				by = off
				break
	if best == null:
		hud.say("Nenhum adversário à vista na mira", 1.0)
		return
	if net.role != "":
		net.tag(best)
	else:
		player.squad.tag(best)
	hud.say("Adversário marcado", 1.0)

func _ping() -> void:
	if not player.alive and not player.down:
		return
	var a := player.cam.global_position
	var f := player.aim_dir() if player.scoped else -player.cam.global_basis.z
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + f * 300.0, 3, [player.get_rid()]))
	if h.is_empty():
		hud.say("Nada para indicar aí", 1.0)
		return
	if net.role != "":
		net.mark(h.position)
	else:
		player.squad.ping(player, h.position)
	hud.say("Local indicado ao esquadrão", 1.2)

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
	troca.game = game
	troca.player = player
	troca.visible = game != null and hud.visible and not menu.visible and game.can_pick(player)
	_pick_bot()
	if game and (player.alive or player.down) and not player.active and not over and not menu.visible and not setup.visible and not armory.visible and not room.visible and not mapa.visible and not (lab and lab.visible):
		_update_active()
	if OS.has_feature("web") and pad == null:
		_web_mouse(_dt)
	var w := air.mean(player.global_position, 2.0) + air.fluct(player.global_position, bbs.clock)
	if mode == "estande":
		world.update_flag(w)
	hud.mic = net.mic if net.role != "" else -1.0
	hud.talking.clear()
	if game:
		for q in net.levels:
			if game.peers.has(q):
				hud.talking[game.peers[q]] = net.levels[q]
	var s := chrono + "\n" + last_hit
	if group != "":
		s += "\n" + group
	if mode == "mata":
		s = ""
	else:
		s += "\nVento agora %.1f m/s" % w.length()
	if Engine.time_scale < 0.5:
		s += "\nCÂMERA LENTA 0,15x"
	hud.tele.text = s.strip_edges()
	var shot := bbs.last_player_shot() if follow else null
	if game and not player.alive and not player.down:
		_spectate(_dt)
	elif shot and shot.bounces == 0 and shot.bb.time > 0.02:
		var p: Vector3 = shot.draw_pos
		var d := shot.bb.vel.normalized()
		chase.global_position = p - d * 0.7 + Vector3.UP * 0.12
		chase.look_at(p + d * 6.0)
		chase.make_current()
	elif not player.cam.current:
		player.cam.make_current()
		chase.fov = 60.0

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
	var w := Roster.of(str(c.get_value("replica", "name", "")))
	Roster.apply(gun, w)
	Parts.apply(gun, w, Parts.chosen(w))
	gun.set_hop(clampf(float(c.get_value("replica", "hop", 0.5)), 0.0, 1.0))
	gun.zero_elev = Solver.elevation_for(gun, air.calm(), gun.zero_dist)
	for k in Air.KEYS:
		air.set(k, c.get_value("ar", k, air.get(k)))
	air.refresh()
	return true
