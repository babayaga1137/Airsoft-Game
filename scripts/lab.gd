class_name Lab
extends Control
## Laboratório de balística: parâmetros, vista 3D, telemetria, gráficos e cenários.

signal closed
signal use_in_game(s: Scenario)

const CYAN := Color("22c3e6")
const ORANGE := Color("ff8a2a")
const AUTOSAVE := "user://laboratorio.json"
const PROFILES := "user://perfis.json"

var scenarios: Array[Scenario] = []
var cur: Scenario
var time := 0.0
var playing := false
var speed := 1.0
var advanced := false
var target_cm := 30.0
var target_dist := 50.0
var status := Label.new()

var view := LabView.new()
var charts: Array[LabChart] = []
var plot := DispersionPlot.new()
var left := PanelContainer.new()
var right := TabContainer.new()
var bottom := VBoxContainer.new()
var _rows := {}              ## chave -> {box, set, adv}
var _adv_nodes: Array[Control] = []
var _quiet := false
var _dirty := {}
var _thread: Thread
var _mc_thread: Thread
var _mc_seed := 0
var _mc_busy := false
var _web := OS.has_feature("web")      ## no navegador não há threads nem diálogo de arquivo
var _js_file: Variant
var _slider := HSlider.new()
var _tlabel := Label.new()
var _play := Button.new()
var _tele := {}
var _sum := RichTextLabel.new()
var _list := VBoxContainer.new()
var _cmp := RichTextLabel.new()
var _mc_text := RichTextLabel.new()
var _mc_btn := Button.new()
var _mc_n: SpinBox
var _mc_all := CheckBox.new()
var _name := LineEdit.new()
var _zones := VBoxContainer.new()
var _fit_rows: Array = []
var _fit_msg := Label.new()
var _prof := {"lancador": {}, "municao": {}}
var _prof_pick := {}
var _save_in := -1.0
var _valid := RichTextLabel.new()

# ---------- montagem ----------
func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = _theme()
	var bg := ColorRect.new()
	bg.color = Color("14181c")
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	if not _restore():
		_defaults()
	_load_profiles()
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 6)
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	v.add_child(_topbar())
	var sp := HSplitContainer.new()
	sp.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(sp)
	left.custom_minimum_size.x = 330
	sp.add_child(left)
	var sp2 := HSplitContainer.new()
	sp2.size_flags_horizontal = SIZE_EXPAND_FILL
	sp.add_child(sp2)
	var mid := VSplitContainer.new()
	mid.size_flags_horizontal = SIZE_EXPAND_FILL
	mid.size_flags_stretch_ratio = 3.0
	sp2.add_child(mid)
	right.custom_minimum_size.x = 390
	sp2.add_child(right)
	mid.add_child(_view_box())
	mid.add_child(bottom)
	_build_bottom()
	_build_left()
	_build_right()
	_set_mode(false)
	for s in scenarios:
		mark(s)
	select(cur)
	visibility_changed.connect(func() -> void:
		if not visible:
			playing = false
			save_state())

func _box(c: Color, m := 8, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_content_margin_all(m)
	s.set_corner_radius_all(3)
	if border.a > 0.0:
		s.set_border_width_all(1)
		s.border_color = border
	return s

func _theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 14
	var edge := Color("323a42")
	t.set_stylebox("panel", "PanelContainer", _box(Color("1b2025"), 8))
	for ty in ["Button", "OptionButton"]:
		t.set_stylebox("normal", ty, _box(Color("262d34"), 6, edge))
		t.set_stylebox("hover", ty, _box(Color("303942"), 6, CYAN.darkened(0.4)))
		t.set_stylebox("pressed", ty, _box(Color("17414d"), 6, CYAN))
		t.set_stylebox("hover_pressed", ty, _box(Color("1c4e5c"), 6, CYAN))
		t.set_stylebox("disabled", ty, _box(Color("1f252a"), 6, edge))
		t.set_stylebox("focus", ty, StyleBoxEmpty.new())
		t.set_color("font_color", ty, Color("dfe6ec"))
	for ty in ["CheckBox", "CheckButton"]:
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			t.set_stylebox(st, ty, StyleBoxEmpty.new())
	t.set_stylebox("normal", "LineEdit", _box(Color("12161a"), 5, edge))
	t.set_stylebox("focus", "LineEdit", _box(Color.TRANSPARENT, 5, CYAN))
	t.set_color("font_color", "LineEdit", Color("eef3f7"))
	t.set_color("font_color", "Label", Color("d5dde4"))
	var gr := _box(Color("2c343c"), 0)
	gr.content_margin_top = 3
	gr.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", gr)
	var fl := _box(CYAN.darkened(0.25), 0)
	t.set_stylebox("grabber_area", "HSlider", fl)
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(CYAN, 0))
	t.set_stylebox("panel", "TabContainer", _box(Color("1b2025"), 8))
	t.set_stylebox("tab_selected", "TabContainer", _box(Color("1b2025"), 7, CYAN.darkened(0.3)))
	t.set_stylebox("tab_unselected", "TabContainer", _box(Color("14181c"), 7))
	t.set_stylebox("tab_hovered", "TabContainer", _box(Color("262d34"), 7))
	t.set_color("font_selected_color", "TabContainer", CYAN)
	t.set_font_size("font_size", "TabContainer", 13)
	return t

func _btn(p: Node, text: String, f: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = FOCUS_NONE
	b.pressed.connect(f)
	p.add_child(b)
	return b

func _toggle(p: Node, text: String, on: bool, f: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.toggle_mode = true
	b.button_pressed = on
	b.focus_mode = FOCUS_NONE
	b.toggled.connect(f)
	p.add_child(b)
	return b

func _lab(p: Node, text: String, c := Color("d5dde4"), fs := 14) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", c)
	l.add_theme_font_size_override("font_size", fs)
	p.add_child(l)
	return l

func _wrap(p: Node, text: String, c := Color("9aa7b2"), fs := 13) -> Label:
	var l := _lab(p, text, c, fs)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 120
	return l

func _spin(p: Node, a: float, b: float, st: float, v: float, unit := "", f := Callable()) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = a
	s.max_value = b
	s.step = st
	s.value = v
	s.suffix = unit
	s.select_all_on_focus = true
	if f.is_valid():
		s.value_changed.connect(f)
	p.add_child(s)
	return s

func _hbox(p: Node, sep := 6) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	p.add_child(h)
	return h

func _topbar() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_lab(h, " Laboratório de balística", CYAN, 19)
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	status.clip_text = true
	status.add_theme_color_override("font_color", Color("9aa7b2"))
	h.add_child(status)
	_toggle(h, "Modo avançado", false, _set_mode, "Mostra variações entre disparos, calibração, zonas de vento e grandezas aerodinâmicas")
	_toggle(h, "Parâmetros", true, func(o: bool) -> void: left.visible = o)
	_toggle(h, "Gráficos", true, func(o: bool) -> void: bottom.get_child(1).visible = o)
	_toggle(h, "Telemetria", true, func(o: bool) -> void: right.visible = o)
	_btn(h, "Usar no jogo", func() -> void: use_in_game.emit(cur), "Leva o hop e o ar deste cenário para o estande. Energia, BB e cadência são fixas por classe")
	_btn(h, "Voltar ao menu", func() -> void: closed.emit())
	return h

func _view_box() -> Control:
	var p := PanelContainer.new()
	p.size_flags_vertical = SIZE_EXPAND_FILL
	p.size_flags_stretch_ratio = 1.7
	p.custom_minimum_size.y = 200
	var v := VBoxContainer.new()
	p.add_child(v)
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 5)
	v.add_child(f)
	for w in [["Livre", "livre"], ["Lateral", "lateral"], ["Superior", "superior"], ["Frontal", "frontal"]]:
		_btn(f, w[0], view.view.bind(w[1]), "Arraste para girar, botão direito para mover, roda para aproximar")
	_lab(f, "  Escala vertical")
	_spin(f, 1, 30, 1, view.vex, "x", func(x: float) -> void:
		view.vex = x
		view.rebuild_grid()
		view.rebuild_wind())
	_toggle(f, "Ampliar lateral", false, func(o: bool) -> void:
		view.lateral_too = o
		view.rebuild_tracks(), "Aplica a mesma ampliação ao desvio lateral")
	_toggle(f, "Forças", true, func(o: bool) -> void: view.show_vectors = o)
	_toggle(f, "Vento", true, func(o: bool) -> void:
		view.show_wind = o
		view.rebuild_wind())
	view.setup(self)
	view.picked.connect(seek)
	v.add_child(view)
	var leg := RichTextLabel.new()
	leg.bbcode_enabled = true
	leg.fit_content = true
	leg.scroll_active = false
	leg.add_theme_font_size_override("normal_font_size", 12)
	leg.text = "Traço ativo: [color=#ff5a2a]rápida[/color] [color=#f2d24b]>[/color] [color=#7ddc6a]>[/color] [color=#22c3e6]>[/color] [color=#5f8ff0]lenta[/color]    Setas (comprimento = √força): [color=#e8edf2]peso[/color], [color=#ff5a4d]arrasto[/color], [color=#7ddc6a]Magnus[/color], [color=#f2d24b]resultante[/color], [color=#a08bff]eixo de rotação[/color]    BB ampliada, girando 60x mais devagar"
	v.add_child(leg)
	return p

func _build_bottom() -> void:
	bottom.add_theme_constant_override("separation", 6)
	bottom.size_flags_vertical = SIZE_EXPAND_FILL
	var h := _hbox(bottom)
	_btn(h, "|<", func() -> void: seek(0.0), "Início")
	_btn(h, "<", func() -> void: seek(time - 0.02), "Voltar 0.02 s")
	_play.text = "Reproduzir"
	_play.custom_minimum_size.x = 96
	_play.focus_mode = FOCUS_NONE
	_play.pressed.connect(toggle_play)
	h.add_child(_play)
	_btn(h, ">", func() -> void: seek(time + 0.02), "Avançar 0.02 s")
	var o := OptionButton.new()
	o.focus_mode = FOCUS_NONE
	for x: float in [1.0, 0.5, 0.25, 0.1, 0.02]:
		o.add_item("%sx" % x)
		o.set_item_metadata(o.item_count - 1, x)
	o.item_selected.connect(func(i: int) -> void: speed = o.get_item_metadata(i))
	h.add_child(o)
	_slider.size_flags_horizontal = SIZE_EXPAND_FILL
	_slider.size_flags_vertical = SIZE_SHRINK_CENTER
	_slider.step = 0.001
	_slider.focus_mode = FOCUS_NONE
	_slider.value_changed.connect(func(x: float) -> void:
		if not _quiet:
			seek(x))
	h.add_child(_slider)
	_tlabel.custom_minimum_size.x = 150
	_tlabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(_tlabel)
	var c := HSplitContainer.new()
	c.size_flags_vertical = SIZE_EXPAND_FILL
	bottom.add_child(c)
	for k in ["altura", "vel"]:
		var g := LabChart.new()
		g.setup(self, k)
		g.size_flags_horizontal = SIZE_EXPAND_FILL
		g.seek.connect(seek)
		c.add_child(g)
		charts.append(g)

func _section(p: Node, title: String, open := true) -> VBoxContainer:
	var b := Button.new()
	b.focus_mode = FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_color_override("font_color", CYAN)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	v.visible = open
	b.text = ("–  " if open else "+  ") + title
	b.pressed.connect(func() -> void:
		v.visible = not v.visible
		b.text = ("–  " if v.visible else "+  ") + title)
	p.add_child(b)
	p.add_child(v)
	v.set_meta("head", b)
	return v

func _build_left() -> void:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(sc)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_right", 10)
	m.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	m.add_child(v)
	_lab(v, "Cenário em edição", Color("9aa7b2"), 12)
	_name.text_changed.connect(func(t: String) -> void:
		cur.name = t
		_refresh_compare()
		_save_in = 1.5)
	v.add_child(_name)
	for s in Params.SECTIONS:
		var b := _section(v, s[0])
		if s[0] == "Calibração":
			_adv_nodes.append(b.get_meta("head"))
			_adv_nodes.append(b)
		if s[0] == "Lançador":
			_profile_bar(b, "lancador", Params.LAUNCHER_KEYS)
		elif s[0] == "Projétil":
			_profile_bar(b, "municao", Params.AMMO_KEYS)
			_materials(b)
		for d in s[1]:
			_row(b, d)
			if d[0] == "axis_tilt":
				var h := _hbox(b, 4)
				for q in [["Backspin", 0.0], ["Topspin", 180.0], ["Side esq.", -90.0], ["Side dir.", 90.0]]:
					_btn(h, q[0], func() -> void: _change("axis_tilt", q[1])).add_theme_font_size_override("font_size", 12)
				_btn(b, "Hop automático (voo mais reto)", _auto_hop, "Procura a rotação em que a BB sobe no máximo 20 cm acima do eixo do cano, sem vento")
		if s[0] == "Ambiente":
			_adv_nodes.append(_zones)
			b.add_child(_zones)
		if s[0] == "Calibração":
			_calibration(b)

func _row(p: Node, d: Array) -> void:
	var key: String = d[0]
	var opt := d[2] is Array
	var chk: bool = d[2] == null
	var adv: bool = d[4] if opt or chk else d[6]
	var tag: String = d[5] if opt or chk else d[7]
	var help: String = d[6] if opt or chk else d[8]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	p.add_child(box)
	var h := _hbox(box, 5)
	var t := _lab(h, d[1])
	t.size_flags_horizontal = SIZE_EXPAND_FILL
	t.clip_text = true
	t.mouse_filter = MOUSE_FILTER_PASS
	t.tooltip_text = help
	_lab(h, Params.TAGS[tag][0], Color(Params.TAGS[tag][1]), 11)
	var ex := _wrap(box, help)
	ex.visible = false
	var q := _btn(h, "?", func() -> void: ex.visible = not ex.visible, "Explicação")
	q.add_theme_font_size_override("font_size", 11)
	q.add_theme_stylebox_override("normal", _box(Color("262d34"), 3))
	var setter: Callable
	if opt:
		var o := OptionButton.new()
		o.focus_mode = FOCUS_NONE
		for x in d[2]:
			o.add_item(x)
		o.item_selected.connect(func(i: int) -> void: _change(key, o.get_item_text(i)))
		box.add_child(o)
		setter = func(v: Variant) -> void:
			for i in o.item_count:
				if o.get_item_text(i) == str(v):
					o.select(i)
	elif d[2] == null:
		var c := CheckButton.new()
		c.focus_mode = FOCUS_NONE
		c.toggled.connect(func(on: bool) -> void: _change(key, on))
		h.add_child(c)
		h.move_child(c, 1)
		setter = func(v: Variant) -> void: c.set_pressed_no_signal(v == true)
	else:
		var r := _hbox(box, 8)
		var s := HSlider.new()
		s.min_value = d[2]
		s.max_value = d[3]
		s.step = d[4]
		s.scrollable = false
		s.focus_mode = FOCUS_NONE
		s.size_flags_horizontal = SIZE_EXPAND_FILL
		s.size_flags_vertical = SIZE_SHRINK_CENTER
		r.add_child(s)
		var n := _spin(r, d[2], d[3], d[4], d[2], d[5])
		n.custom_minimum_size.x = 118
		n.allow_greater = key in ["mass_g", "speed", "fps", "energy", "density", "rpm"]
		n.allow_lesser = false
		if key == "mass_g":
			n.min_value = 0.05
			n.step = 0.001
		s.value_changed.connect(func(x: float) -> void: _change(key, x))
		n.value_changed.connect(func(x: float) -> void: _change(key, x))
		setter = func(v: Variant) -> void:
			s.value = v
			n.value = v
	_rows[key] = {"set": setter, "box": box}
	if adv:
		_adv_nodes.append(box)

func _materials(p: Node) -> void:
	var o := OptionButton.new()
	o.focus_mode = FOCUS_NONE
	o.add_item("Material: escolher (define a densidade)")
	for k in Params.MATERIALS:
		o.add_item("%s, %.2f g/cm³" % [k, Params.MATERIALS[k]])
		o.set_item_metadata(o.item_count - 1, Params.MATERIALS[k])
	o.tooltip_text = "Densidades típicas aproximadas. O peso é recalculado pelo volume."
	o.item_selected.connect(func(i: int) -> void:
		if i > 0:
			_change("density", o.get_item_metadata(i))
		o.select(0))
	p.add_child(o)

func _set_mode(on: bool) -> void:
	advanced = on
	for n in _adv_nodes:
		n.visible = on
	for k in ["re", "alfa", "cd", "cl", "vento"]:
		if _tele.has(k):
			for n: Control in _tele[k]:
				n.visible = on

# ---------- perfis ----------
func _load_profiles() -> void:
	for n in TunePanel.PRESETS:
		var l := Loadout.new()
		for k in TunePanel.PRESETS[n]:
			l.set(k, TunePanel.PRESETS[n][k])
		_prof.lancador[n + " (modelo)"] = _pack(l, Params.LAUNCHER_KEYS)
	for g: float in [0.20, 0.25, 0.28, 0.32, 0.40, 0.45, 0.48]:
		var l := Loadout.new()
		l.mass_g = g
		_prof.municao["BB %.2f g (modelo)" % g] = _pack(l, Params.AMMO_KEYS)
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(PROFILES)) if FileAccess.file_exists(PROFILES) else null
	if j is Dictionary:
		for g in _prof:
			if j.get(g) is Dictionary:
				_prof[g].merge(j[g], true)

func _pack(l: Loadout, keys: Array) -> Dictionary:
	var d := {}
	for k in keys:
		d[k] = l.get(k)
	return d

func _fill_profiles(g: String) -> void:
	var o: OptionButton = _prof_pick[g]
	o.clear()
	o.add_item("Carregar perfil...")
	for k in _prof[g]:
		o.add_item(k)

func save_profile(g: String, n: String, keys: Array) -> void:
	n = n.strip_edges()
	if n == "" or n.ends_with("(modelo)"):
		say("Dê um nome próprio ao perfil.")
		return
	_prof[g][n] = _pack(cur.l, keys)
	var mine := {}
	for q in _prof:
		mine[q] = {}
		for k: String in _prof[q]:
			if not k.ends_with("(modelo)"):
				mine[q][k] = _prof[q][k]
	_write(PROFILES, JSON.stringify(mine, "\t"))
	_fill_profiles(g)
	say("Perfil salvo: " + n)

func load_profile(g: String, n: String) -> void:
	if not (_prof[g].get(n) is Dictionary):
		return
	var v0 := cur.l.muzzle_speed()
	Scenario._fill(cur.l, _prof[g][n], Params.LAUNCHER_KEYS if g == "lancador" else Params.AMMO_KEYS)
	if g == "municao" and cur.l.hold == "velocidade":
		cur.l.energy = 0.5 * cur.l.mass() * v0 * v0
	sync()
	mark(cur)

func _profile_bar(p: Node, g: String, keys: Array) -> void:
	var o := OptionButton.new()
	o.focus_mode = FOCUS_NONE
	_prof_pick[g] = o
	_fill_profiles(g)
	o.item_selected.connect(func(i: int) -> void:
		if i > 0:
			load_profile(g, o.get_item_text(i))
		o.select(0))
	p.add_child(o)
	var h := _hbox(p)
	var e := LineEdit.new()
	e.placeholder_text = "Nome do perfil"
	e.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(e)
	_btn(h, "Salvar", func() -> void: save_profile(g, e.text, keys))

# ---------- zonas e calibração ----------
func _refresh_zones() -> void:
	for c in _zones.get_children():
		_zones.remove_child(c)
		c.queue_free()
	_lab(_zones, "Zonas: a partir de (m), vento (m/s), vem de (°)", Color("9aa7b2"), 12)
	for i in cur.air.zones.size():
		var h := _hbox(_zones, 4)
		for j in 3:
			var s := _spin(h, 0, [150, 20, 359][j], [1, 0.1, 1][j], cur.air.zones[i][j], "", func(x: float) -> void:
				cur.air.zones[i][j] = x
				mark(cur))
			s.size_flags_horizontal = SIZE_EXPAND_FILL
			s.editable = not (i == 0 and j == 0)
		_btn(h, "x", func() -> void:
			if cur.air.zones.size() > 1:
				cur.air.zones.remove_at(i)
				cur.air.zones[0][0] = 0.0
				_refresh_zones.call_deferred()
				mark(cur), "Remover zona")
	_btn(_zones, "Adicionar zona", func() -> void:
		var z: Array = cur.air.zones[-1].duplicate()
		z[0] += 15.0
		cur.air.zones.append(z)
		_refresh_zones.call_deferred()
		mark(cur))

func _calibration(p: Node) -> void:
	_wrap(p, "Ajuste com medidas reais: cano no ângulo configurado, sem vento. Altura = quanto a BB bateu acima (+) ou abaixo (-) da boca do cano. Velocidade é opcional (0 = não medida). Distância 0 ignora a linha.")
	_lab(p, "Distância (m), altura (cm), velocidade (m/s)", Color("9aa7b2"), 12)
	for i in 3:
		var h := _hbox(p, 4)
		var r := []
		for j in 3:
			var s := _spin(h, [0, -500, 0][j], [120, 500, 250][j], [0.5, 0.5, 0.1][j], 0.0)
			s.size_flags_horizontal = SIZE_EXPAND_FILL
			r.append(s)
		_fit_rows.append(r)
	_btn(p, "Calcular multiplicadores de Cd e Cl", run_fit)
	_fit_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fit_msg.custom_minimum_size.x = 120
	p.add_child(_fit_msg)

func run_fit() -> void:
	var data := []
	for r in _fit_rows:
		if r[0].value > 0.0:
			data.append([r[0].value, r[1].value, r[2].value])
	var o := Fit.run(cur, data)
	if not o.ok:
		_fit_msg.text = o.msg
		return
	cur.l.k_cd = o.k_cd
	cur.l.k_cl = o.k_cl
	sync()
	mark(cur)
	_fit_msg.text = "Cd x%.3f, Cl x%.3f. Erro médio do ajuste: %.1f cm. %s" % [o.k_cd, o.k_cl, o.rms_cm, o.msg]
	if o.rms_cm > 5.0 or o.k_cd < 0.6 or o.k_cd > 1.6 or o.k_cl < 0.4 or o.k_cl > 2.5:
		_fit_msg.text += " Valor fora do esperado: confira medidas, ângulo do cano e rotação."

# ---------- painel direito ----------
func _tab(title: String) -> VBoxContainer:
	var s := ScrollContainer.new()
	s.name = title
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(s)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	s.add_child(v)
	return v

func _rich(p: Node, fs := 13) -> RichTextLabel:
	var r := RichTextLabel.new()
	return _rich_setup(r, p, fs)

func _rich_setup(r: RichTextLabel, p: Node, fs := 13) -> RichTextLabel:
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.selection_enabled = true
	r.add_theme_font_size_override("normal_font_size", fs)
	r.add_theme_font_size_override("bold_font_size", fs)
	p.add_child(r)
	return r

func _build_right() -> void:
	var a := _tab("Telemetria")
	_lab(a, "No instante selecionado", CYAN, 15)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 3)
	a.add_child(g)
	for k in ["tempo", "dist", "altura", "deriva", "vel", "energia", "rpm", "acel", "arrasto", "sust", "re", "alfa", "cd", "cl", "vento"]:
		var t := _lab(g, Track.VARS[k][0], Color("9aa7b2"))
		t.size_flags_horizontal = SIZE_EXPAND_FILL
		var n := _lab(g, "", Color("eef3f7"), 17)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.custom_minimum_size.x = 130
		_tele[k] = [t, n]
	_lab(a, "Voo completo", CYAN, 15)
	_rich_setup(_sum, a, 14)
	_btn(a, "Exportar telemetria em CSV", func() -> void: _ask_save("*.csv", "telemetria.csv", export_csv))

	var b := _tab("Cenários")
	b.add_child(_list)
	var h := _hbox(b)
	_btn(h, "Novo", new_scenario)
	_btn(h, "Duplicar", duplicate_scenario, "Copia o cenário em edição para mudar um parâmetro de cada vez")
	_btn(h, "Exportar JSON", func() -> void: _ask_save("*.json", "cenarios.json", export_json))
	_btn(h, "Importar JSON", _ask_open)
	_lab(b, "Comparação", CYAN, 15)
	_rich_setup(_cmp, b)

	var c := _tab("Dispersão")
	var q := GridContainer.new()
	q.columns = 2
	c.add_child(q)
	_lab(q, "Disparos na série").size_flags_horizontal = SIZE_EXPAND_FILL
	_mc_n = _spin(q, 10, 2000, 10, 200)
	_lab(q, "Distância do alvo")
	_spin(q, 5, 100, 1, target_dist, "m", func(x: float) -> void:
		target_dist = x
		_refresh_compare())
	_lab(q, "Diâmetro do alvo")
	_spin(q, 2, 200, 1, target_cm, "cm", func(x: float) -> void:
		target_cm = x
		_refresh_mc())
	_mc_all.text = "Rodar para todos os cenários visíveis"
	_mc_all.focus_mode = FOCUS_NONE
	c.add_child(_mc_all)
	_mc_btn.text = "Disparar série (Monte Carlo)"
	_mc_btn.focus_mode = FOCUS_NONE
	_mc_btn.pressed.connect(run_mc)
	c.add_child(_mc_btn)
	plot.lab = self
	plot.custom_minimum_size.y = 300
	c.add_child(plot)
	_rich_setup(_mc_text, c)
	_btn(c, "Exportar impactos em CSV", func() -> void: _ask_save("*.csv", "impactos.csv", export_mc_csv))

	var d := _tab("Método")
	_rich(d).text = Params.METHOD
	_btn(d, "Rodar validação física agora", run_validation)
	_rich_setup(_valid, d)

func run_validation() -> void:
	var v := Validation.new().run()
	var s := ""
	for r in v.rows:
		s += "[color=%s]%s[/color] %s [color=#9aa7b2]%s[/color]\n" % ["#7ddc6a" if r[0] else "#ff5a4d", "Passou" if r[0] else "Falhou", r[1], r[2]]
	_valid.text = s

# ---------- cenários ----------
func _defaults() -> void:
	var s := Scenario.new()
	s.name = "2.0 J, 0.40 g"
	s.air.wind_speed = 0.0
	s.air.gust = 0.0
	s.air.refresh()
	s.l.set_hop(Solver.auto_hop(s.l, s.air))
	scenarios = [s]
	cur = s

func _free_color() -> Color:
	for c in Scenario.PALETTE:
		if not scenarios.any(func(s: Scenario) -> bool: return s.color == c):
			return c
	return Scenario.PALETTE[scenarios.size() % Scenario.PALETTE.size()]

func _add(s: Scenario) -> void:
	s.color = _free_color()
	s.shown = true
	scenarios.append(s)
	mark(s)
	select(s)

func new_scenario() -> void:
	var s := Scenario.new()
	s.name = "Cenário %d" % (scenarios.size() + 1)
	_add(s)

func duplicate_scenario() -> void:
	var s := cur.copy()
	s.name = cur.name + " (cópia)"
	_add(s)

func remove_scenario(s: Scenario) -> void:
	if scenarios.size() < 2:
		say("Mantenha pelo menos um cenário.")
		return
	scenarios.erase(s)
	_dirty.erase(s)
	select(scenarios[0] if s == cur else cur)

func select(s: Scenario) -> void:
	cur = s
	_name.text = s.name
	sync()
	_refresh_zones()
	_refresh_all()
	_save_in = 1.5

func _refresh_list() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	for s in scenarios:
		var h := _hbox(_list)
		var cp := ColorPickerButton.new()
		cp.color = s.color
		cp.edit_alpha = false
		cp.custom_minimum_size = Vector2(26, 26)
		cp.tooltip_text = "Cor do traço"
		cp.color_changed.connect(func(c: Color) -> void:
			s.color = c
			view.rebuild_tracks()
			_redraw())
		h.add_child(cp)
		var b := _toggle(h, s.name, s == cur, func(_o: bool) -> void: select.call_deferred(s), "Editar este cenário")
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		_toggle(h, "Visível" if s.shown else "Oculto", s.shown, func(o: bool) -> void:
			s.shown = o
			_refresh_all.call_deferred())
		_btn(h, "x", func() -> void: remove_scenario.call_deferred(s), "Excluir")

func _cell(t: String, c := "") -> String:
	return "[cell padding=0,1,8,1]%s[/cell]" % (t if c == "" else "[color=%s]%s[/color]" % [c, t])

func _refresh_compare() -> void:
	if _list.get_child_count() == 0:
		return
	for i in mini(scenarios.size(), _list.get_child_count()):
		_list.get_child(i).get_child(1).text = scenarios[i].name
	var rows := scenarios.filter(func(s: Scenario) -> bool: return s.track != null and s.shown)
	var s := "[table=6]" + _cell("Cenário", "#9aa7b2") + _cell("Saída m/s", "#9aa7b2") + _cell("Rot. rpm", "#9aa7b2") + _cell("Dist. m", "#9aa7b2") + _cell("Alt. máx. m", "#9aa7b2") + _cell("Tempo s", "#9aa7b2")
	for x: Scenario in rows:
		var t := x.track
		s += _cell(_esc(x.name.left(16)), "#" + x.color.to_html(false)) + _cell("%.0f" % x.l.muzzle_speed()) + _cell("%.0f" % (x.l.spin() * 60 / TAU)) \
			+ _cell("%.1f" % t.value("dist", t.t.size() - 1)) + _cell("%.2f" % t.peak("altura")) + _cell("%.2f" % t.duration())
	s += "[/table]\n[color=#22c3e6]A %d m[/color]\n[table=6]" % target_dist
	for y in ["Cenário", "Altura* cm", "Desvio cm", "Vel. m/s", "Ener. J", "Tempo s"]:
		s += _cell(y, "#9aa7b2")
	for x: Scenario in rows:
		var f := x.track.find_dist(target_dist)
		s += _cell(_esc(x.name.left(16)), "#" + x.color.to_html(false))
		if f < 0.0:
			s += _cell("não chega") + _cell("") + _cell("") + _cell("") + _cell("")
		else:
			s += _cell("%+.0f" % ((x.track.at("altura", f) - x.height) * 100)) + _cell("%+.0f" % x.track.at("deriva", f)) \
				+ _cell("%.0f" % x.track.at("vel", f)) + _cell("%.2f" % x.track.at("energia", f)) + _cell("%.2f" % x.track.at("tempo", f))
	_cmp.text = s + "[/table]\n[color=#9aa7b2]* em relação à boca do cano. A distância muda na aba Dispersão.[/color]"

static func _esc(t: String) -> String:
	return t.replace("[", "[lb]")

# ---------- cálculo ----------
func _change(key: String, v: Variant) -> void:
	if _quiet:
		return
	cur.sp(key, v)
	if key == "type":
		for k in Params.TYPES[v]:
			cur.l.set(k, Params.TYPES[v][k])
	sync()
	mark(cur)

func sync() -> void:
	_quiet = true
	for k in _rows:
		_rows[k].set.call(cur.gp(k))
	_quiet = false

func _auto_hop() -> void:
	cur.l.axis_tilt = 0.0
	cur.l.set_hop(Solver.auto_hop(cur.l, cur.air.calm()))
	sync()
	mark(cur)

func mark(s: Scenario) -> void:
	_dirty[s] = true
	s.mc = null
	_save_in = 1.5

static func _compute(jobs: Array) -> Array:
	return jobs.map(func(j: Array) -> Array: return [j[0], Track.compute(j[1])])

func run_mc() -> void:
	if _mc_thread or _mc_busy:
		return
	_mc_seed += 1
	var jobs := []
	for s in scenarios:
		if s == cur or (_mc_all.button_pressed and s.shown):
			jobs.append([s, s.copy()])
	var n := int(_mc_n.value)
	var d := target_dist
	var sd := _mc_seed
	_mc_btn.disabled = true
	_mc_btn.text = "Calculando..."
	if _web:
		_mc_busy = true
		var res := []
		for j: Array in jobs:
			res.append([j[0], await MonteCarlo.run_sliced(j[1], n, d, sd, get_tree()), j[1]])
		_mc_busy = false
		_mc_done(res)
		return
	_mc_thread = Thread.new()
	_mc_thread.start(func() -> Array: return jobs.map(func(j: Array) -> Array: return [j[0], MonteCarlo.run(j[1], n, d, sd), j[1]]))

func _process(dt: float) -> void:
	if _thread and not _thread.is_alive():
		for r in _thread.wait_to_finish():
			r[0].track = r[1]
		_thread = null
		_refresh_all()
	var jobs := []
	if _thread == null and not _dirty.is_empty():
		for s: Scenario in _dirty:
			jobs.append([s, s.copy()])
		_dirty.clear()
		if _web:
			for r in _compute(jobs):
				r[0].track = r[1]
			_refresh_all()
			jobs.clear()
	if _thread == null and not jobs.is_empty():
		_thread = Thread.new()
		_thread.start(_compute.bind(jobs))
	if _mc_thread and not _mc_thread.is_alive():
		var res: Array = _mc_thread.wait_to_finish()
		_mc_thread = null
		_mc_done(res)
	if _save_in > 0.0:
		_save_in -= dt
		if _save_in <= 0.0:
			save_state()
	if visible and playing and cur.track:
		var t := time + dt * speed
		if t >= cur.track.duration():
			t = cur.track.duration()
			playing = false
			_play.text = "Reproduzir"
		seek(t, false)

func _mc_done(res: Array) -> void:
	for r in res:
		# descarta se o cenário mudou durante o cálculo
		if JSON.stringify(r[0].to_dict()) == JSON.stringify(r[2].to_dict()):
			r[0].mc = r[1]
		else:
			say("O cenário mudou durante a série; dispare de novo.")
	_mc_btn.disabled = false
	_mc_btn.text = "Disparar série (Monte Carlo)"
	_refresh_mc()

func _refresh_all() -> void:
	_refresh_list()
	_refresh_compare()
	_refresh_mc()
	view.rebuild_tracks()
	view.rebuild_wind()
	if cur.track == null:
		return
	time = minf(time, cur.track.duration())
	var t := cur.track
	var e0 := t.value("energia", 0)
	_sum.text = "[table=2]" + "".join([
		["Distância percorrida", "%.1f m%s" % [t.value("dist", t.t.size() - 1), "" if t.grounded else " (não tocou o solo)"]],
		["Altura máxima", "%.2f m" % t.peak("altura")],
		["Tempo de voo", "%.2f s" % t.duration()],
		["Desvio lateral final", "%+.0f cm" % t.value("deriva", t.t.size() - 1)],
		["Velocidade final", "%.1f m/s" % t.value("vel", t.t.size() - 1)],
		["Energia final", "%.2f J (%.0f%%)" % [t.value("energia", t.t.size() - 1), 100.0 * t.value("energia", t.t.size() - 1) / maxf(e0, 1e-9)]],
		["Rotação restante", "%.0f%%" % (100.0 * t.value("rpm", t.t.size() - 1) / maxf(t.value("rpm", 0), 1e-9))],
		["Densidade do ar", "%.3f kg/m³" % cur.air.rho]].map(func(r: Array) -> String: return "[cell padding=0,1,22,1][color=#9aa7b2]%s[/color][/cell][cell padding=0,1,0,1]%s[/cell]" % r)) + "[/table]"
	seek(time, false)

func _refresh_mc() -> void:
	plot.queue_redraw()
	view.rebuild_tracks()
	var s := ""
	for x in scenarios:
		if x.mc == null:
			continue
		var m := x.mc
		s += "[color=#%s]%s[/color]: %d disparos a %d m\n" % [x.color.to_html(false), _esc(x.name), m.n, m.dist]
		if m.hits.is_empty():
			s += "Nenhum chegou ao alvo.\n\n"
			continue
		var h := m.hit_rate(target_cm * 0.01)
		s += "Acerto no alvo de %d cm: [b]%.0f%%[/b] (IC 95%% %.0f a %.0f%%)\n" % [target_cm, h.x * 100, h.y * 100, h.z * 100]
		s += "R50 %.1f cm, raio médio %.1f cm, dispersão extrema %.1f cm\n" % [m.r50 * 100, m.mean_radius * 100, m.spread * 100]
		s += "Desvio-padrão: %.1f cm lateral, %.1f cm vertical\n" % [m.sd.x * 100, m.sd.y * 100]
		s += "Ponto médio: %+.1f cm lateral, %+.1f cm de altura\n" % [m.mean.x * 100, m.mean.y * 100]
		if m.short > 0:
			s += "%d caíram antes do alvo.\n" % m.short
		s += "\n"
	if s != "":
		s += "[color=#ff8a2a]Estimado:[/color] [color=#9aa7b2]o resultado depende das variações entre disparos, que são arbitradas até você medir as suas. O IC cobre só o acaso da amostra. O alvo é centrado no ponto médio dos impactos.[/color]"
	_mc_text.text = s

func seek(t: float, stop := true) -> void:
	if cur.track == null:
		return
	time = clampf(t, 0.0, cur.track.duration())
	if stop and playing:
		playing = false
		_play.text = "Reproduzir"
	_quiet = true
	_slider.max_value = cur.track.duration()
	_slider.value = time
	_quiet = false
	_tlabel.text = "%.3f / %.3f s" % [time, cur.track.duration()]
	var f := cur.track.find(time)
	for k in _tele:
		var u: String = Track.VARS[k][1]
		_tele[k][1].text = LabChart.fmt(cur.track.at(k, f)) + (" " + u if u != "" else "")
	_redraw()

func _redraw() -> void:
	for c in charts:
		c.queue_redraw()

func toggle_play() -> void:
	if cur.track == null:
		return
	if not playing and time >= cur.track.duration() - 1e-3:
		time = 0.0
	playing = not playing
	_play.text = "Pausar" if playing else "Reproduzir"

func _unhandled_key_input(ev: InputEvent) -> void:
	if not visible or not ev.pressed or ev.echo:
		return
	if ev.physical_keycode == KEY_SPACE:
		toggle_play()
		get_viewport().set_input_as_handled()
	elif ev.physical_keycode == KEY_ESCAPE:
		closed.emit()
		get_viewport().set_input_as_handled()

func say(t: String) -> void:
	status.text = t
	get_tree().create_timer(6.0).timeout.connect(func() -> void:
		if status.text == t:
			status.text = "")

# ---------- arquivos ----------
func _write(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		say("Não consegui gravar em " + path)
		return false
	f.store_string(text)
	return true

func _dump() -> String:
	return JSON.stringify({"formato": "airsoftsim-cenarios", "versao": 1, "cenarios": scenarios.map(func(s: Scenario) -> Dictionary: return s.to_dict())}, "\t")

func save_state() -> void:
	_write(AUTOSAVE, _dump())

func _parse(text: String) -> Array[Scenario]:
	var o: Array[Scenario] = []
	var j := JSON.new()
	if j.parse(text) != OK or not (j.data is Dictionary) or not (j.data.get("cenarios") is Array):
		return o
	for d in j.data.cenarios:
		var s := Scenario.from_dict(d)
		if s:
			o.append(s)
	return o

func _restore() -> bool:
	if not FileAccess.file_exists(AUTOSAVE):
		return false
	scenarios = _parse(FileAccess.get_file_as_string(AUTOSAVE))
	if scenarios.is_empty():
		return false
	cur = scenarios[0]
	return true

func export_json(path: String) -> void:
	if _write(path, _dump()):
		say("Cenários exportados: " + path.get_file())

func import_json(path: String) -> void:
	var o := _parse(FileAccess.get_file_as_string(path))
	if o.is_empty():
		say("O arquivo não contém cenários válidos.")
		return
	for s in o:
		var c := s.color
		_add(s)
		if not scenarios.any(func(x: Scenario) -> bool: return x != s and x.color == c):
			s.color = c
	_refresh_all()
	say("%d cenário(s) importado(s)" % o.size())

func export_csv(path: String) -> void:
	if cur.track and _write(path, cur.track.to_csv()):
		say("Telemetria exportada: " + path.get_file())

func export_mc_csv(path: String) -> void:
	var s := "\ufeffCenário;Distância (m);Lateral (cm);Altura rel. à boca (cm);Velocidade (m/s)\r\n"
	var n := 0
	for x in scenarios:
		if x.mc:
			for i in x.mc.hits.size():
				n += 1
				s += "\"%s\";" % x.name.replace("\"", "'") + ("%.1f;%.3f;%.3f;%.3f\r\n" % [x.mc.dist, x.mc.hits[i].x * 100, x.mc.hits[i].y * 100, x.mc.speeds[i]]).replace(".", ",")
	if n == 0:
		say("Dispare uma série antes de exportar.")
	elif _write(path, s):
		say("Impactos exportados: " + path.get_file())

func _dialog(mode: FileDialog.FileMode, filter: String, f: Callable) -> FileDialog:
	var d := FileDialog.new()
	d.file_mode = mode
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.use_native_dialog = true
	d.filters = [filter]
	d.file_selected.connect(func(p: String) -> void:
		f.call(p)
		d.queue_free())
	d.canceled.connect(d.queue_free)
	add_child(d)
	return d

func _ask_save(filter: String, file: String, f: Callable) -> void:
	if _web:
		var tmp := "user://" + file
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(tmp)
		f.call(tmp)
		if FileAccess.file_exists(tmp):
			JavaScriptBridge.download_buffer(FileAccess.get_file_as_bytes(tmp), file)
		return
	var d := _dialog(FileDialog.FILE_MODE_SAVE_FILE, filter, f)
	d.current_file = file
	d.popup_centered(Vector2i(800, 520))

func _ask_open() -> void:
	if _web:
		_js_file = JavaScriptBridge.create_callback(func(a: Array) -> void:
			_write("user://importado.json", str(a[0]))
			import_json("user://importado.json"))
		JavaScriptBridge.get_interface("window").airsoftFile = _js_file
		JavaScriptBridge.eval("(function(){var i=document.createElement('input');i.type='file';i.accept='.json';i.onchange=function(){i.files[0]&&i.files[0].text().then(function(t){window.airsoftFile(t)})};i.click()})()", true)
		return
	_dialog(FileDialog.FILE_MODE_OPEN_FILE, "*.json", import_json).popup_centered(Vector2i(800, 520))

func _exit_tree() -> void:
	for t: Thread in [_thread, _mc_thread]:
		if t:
			t.wait_to_finish()
	save_state()
