class_name SetupPanel
extends PanelContainer
## Configuração da partida: classe, tamanho dos times, IA, modo.

signal play(cfg: Dictionary)
signal back
signal pick_changed(cls: String, team: int)   ## no saguão
signal cfg_changed(cfg: Dictionary)

var cfg := {"cls": "assault", "allies": 5, "foes": 6, "skill": "Veterano", "mode": "dominio", "ff": false, "minutes": 8}
var _cards := {}
var _name := Label.new()
var _text := Label.new()
var _stats := RichTextLabel.new()
var _vp := SubViewport.new()
var _pivot := Node3D.new()
var _comp := Label.new()
var room := false                ## saguão de uma sala
var host := true
var team := 0
var _title := Label.new()
var _ctl := {}
var _rules: Array[Control] = []
var _go: Button
var _box := VBoxContainer.new()
var _code := Label.new()
var _people := RichTextLabel.new()
var _quiet := false
var _count := {0: [], 1: []}

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 28)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("1b2025")
	sb.set_content_margin_all(24)
	sb.set_corner_radius_all(6)
	add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	add_child(v)
	_title.text = "Partida na mata"
	_title.add_theme_font_size_override("font_size", 28)
	_title.add_theme_color_override("font_color", Color("ff8a2a"))
	v.add_child(_title)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 10)
	v.add_child(cards)
	for c in Roster.ORDER:
		var b := Button.new()
		b.toggle_mode = true
		b.text = "%s\n%s" % [Roster.CLASSES[c].title, Roster.CLASSES[c].gun]
		b.custom_minimum_size.y = 62
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.focus_mode = FOCUS_NONE
		for st in [["pressed", "17414d", "22c3e6"], ["normal", "262d34", "323a42"], ["hover", "303942", "4a5a66"], ["hover_pressed", "1c4e5c", "22c3e6"]]:
			var x := StyleBoxFlat.new()
			x.bg_color = Color(st[1])
			x.border_color = Color(st[2])
			x.set_border_width_all(2)
			x.set_corner_radius_all(4)
			b.add_theme_stylebox_override(st[0], x)
		b.pressed.connect(func() -> void:
			if room:
				pick_changed.emit(c, team)
			else:
				pick(c))
		cards.add_child(b)
		_cards[c] = b
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 28)
	h.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(h)
	# arma girando
	var l := VBoxContainer.new()
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.size_flags_stretch_ratio = 1.3
	h.add_child(l)
	var box := SubViewportContainer.new()
	box.stretch = true
	box.size_flags_vertical = SIZE_EXPAND_FILL
	box.custom_minimum_size.y = 200
	l.add_child(box)
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	box.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("39434b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 50, 0)
	sun.light_energy = 1.6
	_vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 24
	cam.position = Vector3(0, 0.0, 1.75)
	_vp.add_child(cam)
	_vp.add_child(_pivot)
	_name.add_theme_font_size_override("font_size", 22)
	_name.add_theme_color_override("font_color", Color("22c3e6"))
	l.add_child(_name)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_child(_text)
	_stats.bbcode_enabled = true
	_stats.fit_content = true
	_stats.scroll_active = false
	l.add_child(_stats)
	# opções
	var r := VBoxContainer.new()
	r.custom_minimum_size.x = 430
	r.add_theme_constant_override("separation", 10)
	h.add_child(r)
	r.add_child(_box)
	_build_room()
	_head(r, "Regras", 20)
	_opts(r, "Modo", "mode", [["dominio", "Domínio (bandeira)"], ["eliminacao", "Eliminação"]])
	_num(r, "Bots no time azul", "allies", 0, 11, 1)
	_num(r, "Bots no time amarelo", "foes", 0, 12, 1)
	_opts(r, "Nível da IA", "skill", [["Recruta", "Recruta"], ["Veterano", "Veterano"], ["Elite", "Elite"]])
	_num(r, "Tempo (min)", "minutes", 2, 30, 1)
	var ff := CheckButton.new()
	ff.text = "Fogo amigo elimina"
	ff.focus_mode = FOCUS_NONE
	ff.toggled.connect(func(o: bool) -> void:
		cfg.ff = o
		_cfg())
	r.add_child(ff)
	_rules.append(ff)
	_ctl.ff = func(x: Variant) -> void: ff.set_pressed_no_signal(x == true)
	_comp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_comp.add_theme_color_override("font_color", Color("9aa7b2"))
	r.add_child(_comp)
	var sp := Control.new()
	sp.size_flags_vertical = SIZE_EXPAND_FILL
	r.add_child(sp)
	var bt := HBoxContainer.new()
	bt.add_theme_constant_override("separation", 10)
	r.add_child(bt)
	for q in [["Voltar", func() -> void: back.emit()], ["Jogar", func() -> void: play.emit(cfg.duplicate())]]:
		var b := Button.new()
		b.text = q[0]
		b.custom_minimum_size.y = 50
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.focus_mode = FOCUS_NONE
		b.pressed.connect(q[1])
		bt.add_child(b)
		if q[0] == "Jogar":
			_go = b
			var x := StyleBoxFlat.new()
			x.bg_color = Color("c4601a")
			x.set_corner_radius_all(4)
			b.add_theme_stylebox_override("normal", x)
			b.add_theme_stylebox_override("hover", x)
			b.add_theme_font_size_override("font_size", 20)
	pick(cfg.cls)

func _head(p: Node, t: String, fs: int) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", Color("ff8a2a"))
	p.add_child(l)

func _row(p: Node, t: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = t
	l.custom_minimum_size.x = 160
	h.add_child(l)
	p.add_child(h)
	return h

func _num(p: Node, t: String, k: String, a: int, b: int, st: int) -> void:
	var h := _row(p, t)
	var s := HSlider.new()
	s.min_value = a
	s.max_value = b
	s.step = st
	s.value = cfg[k]
	s.focus_mode = FOCUS_NONE
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	s.size_flags_vertical = SIZE_SHRINK_CENTER
	h.add_child(s)
	var n := Label.new()
	n.text = str(cfg[k])
	n.custom_minimum_size.x = 40
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(n)
	s.value_changed.connect(func(x: float) -> void:
		cfg[k] = int(x)
		n.text = str(int(x))
		_teams()
		_cfg())
	_rules.append(s)
	_ctl[k] = func(x: Variant) -> void: s.value = float(x)

func _opts(p: Node, t: String, k: String, list: Array) -> void:
	var h := _row(p, t)
	var o := OptionButton.new()
	o.focus_mode = FOCUS_NONE
	o.size_flags_horizontal = SIZE_EXPAND_FILL
	for x in list:
		o.add_item(x[1])
		o.set_item_metadata(o.item_count - 1, x[0])
		if x[0] == cfg[k]:
			o.select(o.item_count - 1)
	o.item_selected.connect(func(i: int) -> void:
		cfg[k] = o.get_item_metadata(i)
		_cfg())
	_rules.append(o)
	_ctl[k] = func(x: Variant) -> void:
		for i in o.item_count:
			if o.get_item_metadata(i) == x:
				o.select(i)
	h.add_child(o)

func pick(c: String) -> void:
	cfg.cls = c
	for k in _cards:
		_cards[k].set_pressed_no_signal(k == c)
	for n in _pivot.get_children():
		n.queue_free()
	var g := Kit.gun(c, false)
	var mid: float = (Kit.muzzle_z(c) + 0.36) * 0.5
	g.position = Vector3(0, 0.03, -mid)
	_pivot.add_child(g)
	var i: Dictionary = Roster.CLASSES[c]
	var p: Dictionary = Roster.PRESETS[i.preset]
	_name.text = "%s com %s" % [i.title, i.gun]
	_text.text = i.text
	var v := sqrt(2.0 * p.energy / (p.mass_g * 1e-3))
	var rate := "bursts de %d (%d/s), pausa de %.1f s" % [p.burst, roundi(1.0 / p.cycle), p.burst_gap] if p.fire_mode == "burst" else "%d BBs por segundo" % roundi(1.0 / p.cycle) if p.fire_mode == "auto" else ("semi, até %.1f tiros por segundo" % (1.0 / p.cycle) if p.fire_mode == "semi" else "ferrolho, %.1f s por tiro" % p.cycle)
	_stats.text = "[table=4]" + "".join([["Energia", "%.1f J" % p.energy], ["Cadência", rate], ["BB", "%.2f g a %d m/s" % [p.mass_g, v]],
		["Carregador", "%d + %d extras" % [p.mag, i.spare]], ["Distância de uso", "%d a %d m" % [i.range[0], i.range[1]]], ["Distância mínima", "%d m; perto, pistola de 1.0 J" % i.med if i.has("med") else "não tem"], ["Grupo (10 tiros)", i.get("group", "")]].map(
		func(r: Array) -> String: return "[cell padding=0,2,12,2][color=#9aa7b2]%s[/color][/cell][cell padding=0,2,26,2]%s[/cell]" % r)) + "[/table]"
	_teams()

func _cfg() -> void:
	if room and host and not _quiet:
		cfg_changed.emit(cfg)

func _build_room() -> void:
	_box.add_theme_constant_override("separation", 6)
	_box.visible = false
	var h := HBoxContainer.new()
	_box.add_child(h)
	_code.add_theme_font_size_override("font_size", 34)
	_code.add_theme_color_override("font_color", Color("22c3e6"))
	_code.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(_code)
	for q in [["Copiar código", func() -> void: DisplayServer.clipboard_set(_code.text)],
			["Trocar de time", func() -> void: pick_changed.emit(cfg.cls, 1 - team)]]:
		var b := Button.new()
		b.text = q[0]
		b.focus_mode = FOCUS_NONE
		b.pressed.connect(q[1])
		h.add_child(b)
	_people.bbcode_enabled = true
	_people.fit_content = true
	_people.scroll_active = false
	_box.add_child(_people)

func set_room(on: bool, is_host := true, code := "") -> void:
	room = on
	host = is_host
	_box.visible = on
	_code.text = code
	_title.text = "Sala com amigos" if on else "Partida na mata"
	for c in _rules:
		if c is HSlider:
			c.editable = not on or is_host
		else:
			c.set("disabled", on and not is_host)
	_go.text = "Jogar" if not on else ("Começar" if is_host else "Aguardando quem criou")
	_go.disabled = on and not is_host
	_teams()

## Atualiza o saguão com o que veio da rede.
func show_room(people: Dictionary, me: String, c: Dictionary, running: bool) -> void:
	_quiet = true
	if not host:
		for k in _ctl:
			if c.has(k):
				cfg[k] = int(c[k]) if c[k] is float else c[k]
				_ctl[k].call(c[k])
	_quiet = false
	_count = {0: [], 1: []}
	var s := "[table=2]"
	for t in 2:
		s += "[cell padding=0,2,30,2][color=#%s][b]Time %s[/b][/color][/cell]" % [Match.COLORS[t].to_html(false), Match.TEAMS[t]]
	var col := ["", ""]
	for p in people:
		var q: Dictionary = people[p]
		_count[int(q.team)].append(q.cls)
		col[int(q.team)] += "%s (%s)%s\n" % [q.nick, Roster.CLASSES[q.cls].title, "  você" if p == me else ""]
	for t in 2:
		s += "[cell padding=0,2,30,2]%s[/cell]" % (col[t] if col[t] != "" else "só bots")
	_people.text = s + "[/table]" + ("\n[color=#9aa7b2]Partida em andamento. Você entra na próxima.[/color]" if running and not host else "")
	if people.has(me):
		team = int(people[me].team)
		if people[me].cls != cfg.cls:
			pick(people[me].cls)
	_teams()

func _teams() -> void:
	var f := func(a: Array) -> String:
		var n := {}
		for c in a:
			n[c] = n.get(c, 0) + 1
		return ", ".join(Roster.ORDER.filter(func(c: String) -> bool: return n.has(c)).map(func(c: String) -> String: return "%d %s" % [n[c], Roster.CLASSES[c].title]))
	if room:
		var o := []
		for t in 2:
			o.append("Bots do time %s: %s" % [Match.TEAMS[t], f.call(Roster.squad(mini(cfg.allies if t == 0 else cfg.foes, 12 - _count[t].size()), _count[t]))])
		_comp.text = "\n".join(o)
		return
	_comp.text = "Seu time: você (%s)%s\nAdversários: %s" % [Roster.CLASSES[cfg.cls].title, ", " + f.call(Roster.squad(cfg.allies, [cfg.cls])) if cfg.allies > 0 else "", f.call(Roster.squad(cfg.foes, []))]

func _process(dt: float) -> void:
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	if is_visible_in_tree():
		_pivot.rotation.y = -PI / 2 + sin(Time.get_ticks_msec() * 0.0005) * 0.7
