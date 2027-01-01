class_name Armory
extends PanelContainer
## Tela de peças: mira, posição dela, zero, retículo, punho e cor de cada arma, com a vista de fora e a vista pela mira.

signal changed(w: String)
signal closed

const TABS := ["assault", "dmr", "support", "sniper", "pistol"]      ## a arma da classe se escolhe dentro da aba
const PLUS := {"smg": "MP5 em relação à M4: 30% mais stamina e 30% menos energia.", "svd": "Dragunov em relação à SR-25: 15% mais longe em linha reta, com a mesma energia, e um tiro a cada 0,8 s.",
	"pkm": "PKM em relação à M249: caixa 50% maior e cadência 30% menor.", "srs": "SRS em relação à M24: 30% menos inércia, 20% mais stamina e ferrolho 30% mais demorado."}
const TARGET := 30.0             ## m: adversário na prévia
var wep := "assault"
var look := {}
var _tabs := {}
var _rows := {}                  ## nome -> [linha, controle, rótulo do valor]
var _note := Label.new()
var _facts := Label.new()
var _cap := Label.new()
var _vp := SubViewport.new()
var _cam := Camera3D.new()
var _pivot := Node3D.new()
var _eye_vp := SubViewport.new()
var _eye := Camera3D.new()
var _hold := Node3D.new()
var _lens_vp := SubViewport.new()
var _lens_cam := Camera3D.new()
var _ink := Control.new()
var _sight := []
var _lens := 0.0
var _zoom := 1.0
var _turn := -PI / 2 + 0.5
var _tilt := 0.12
var _drag := 0.0                 ## s sem girar sozinha, depois que a pessoa mexeu
var _quiet := false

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
	var t := Label.new()
	t.text = "Customizar armas"
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", Color("ff8a2a"))
	v.add_child(t)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	v.add_child(tabs)
	for w: String in TABS:
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size.y = 58
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.focus_mode = FOCUS_NONE
		for st in [["pressed", "17414d", "22c3e6"], ["normal", "262d34", "323a42"], ["hover", "303942", "4a5a66"], ["hover_pressed", "1c4e5c", "22c3e6"]]:
			var x := StyleBoxFlat.new()
			x.bg_color = Color(st[1])
			x.border_color = Color(st[2])
			x.set_border_width_all(2)
			x.set_corner_radius_all(4)
			b.add_theme_stylebox_override(st[0], x)
		b.pressed.connect(func() -> void: show_gun(Parts.primary(w)))
		tabs.add_child(b)
		_tabs[w] = b
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 24)
	h.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(h)
	var views := VBoxContainer.new()
	views.add_theme_constant_override("separation", 8)
	views.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(views)
	var box := _view(views, _vp, _cam)
	box.gui_input.connect(_spin)
	_vp.add_child(_pivot)
	_cam.fov = 24.0
	_cam.position = Vector3(0, 0.02, 2.05)
	_cap.add_theme_color_override("font_color", Color("9aa7b2"))
	views.add_child(_cap)
	box = _view(views, _eye_vp, _eye)
	box.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_set_zoom(_zoom * (1.15 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15)))
	_eye.near = 0.02
	_eye_vp.add_child(_hold)
	_scene()
	_lens_vp.size = Vector2i(320, 320) if World.light else Vector2i(512, 512)
	_lens_vp.add_child(_lens_cam)
	_lens_cam.cull_mask = 1
	_lens_cam.near = 0.3
	add_child(_lens_vp)
	_lens_vp.world_3d = _eye_vp.world_3d
	_ink.mouse_filter = MOUSE_FILTER_IGNORE
	_ink.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_ink.draw.connect(_draw_ink)
	_eye_vp.add_child(_ink)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 460
	side.add_theme_constant_override("separation", 10)
	h.add_child(side)
	var roll := ScrollContainer.new()
	roll.size_flags_vertical = SIZE_EXPAND_FILL
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(roll)
	var r := VBoxContainer.new()
	r.size_flags_horizontal = SIZE_EXPAND_FILL
	r.add_theme_constant_override("separation", 10)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 14)
	roll.add_child(pad)
	pad.add_child(r)
	_pick(r, "primaria", "Arma")
	_pick(r, "pente", "Carregador", Parts.MAGS.values(), Parts.MAGS.keys())
	_pick(r, "mira", "Mira")
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_color_override("font_color", Color("9aa7b2"))
	r.add_child(_note)
	_bar(r, "aumento", "Aumento na prévia", "%.1fx")
	_bar(r, "dist", "Distância até o olho", "%d cm")
	_pick(r, "alt", "Suporte da mira", Parts.RISE.map(func(q: Array) -> String: return q[0]))
	_bar(r, "zero", "Distância do zero", "%d m")
	_pick(r, "ret", "Retículo", Parts.RETS.values(), Parts.RETS.keys())
	_pick(r, "ponto", "Tamanho do ponto", Parts.DOTS)
	_pick(r, "cor", "Cor do ponto", Parts.INKS.values().map(func(q: Array) -> String: return q[0]), Parts.INKS.keys())
	_pick(r, "punho", "Punho frontal", Parts.GRIPS.values(), Parts.GRIPS.keys())
	_pick(r, "tinta", "Cor da arma", Parts.PAINTS.values(), Parts.PAINTS.keys())
	_facts.add_theme_font_size_override("font_size", 14)
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_facts.add_theme_color_override("font_color", Color("9aa7b2"))
	r.add_child(_facts)
	var bt := HBoxContainer.new()
	bt.add_theme_constant_override("separation", 10)
	side.add_child(bt)
	for q in [["De fábrica", func() -> void: _keep(Parts.stock(wep))], ["Pronto", func() -> void: closed.emit()]]:
		var b := Button.new()
		b.text = q[0]
		b.custom_minimum_size.y = 50
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.focus_mode = FOCUS_NONE
		b.pressed.connect(q[1])
		bt.add_child(b)
		if q[0] == "Pronto":
			var x := StyleBoxFlat.new()
			x.bg_color = Color("c4601a")
			x.set_corner_radius_all(4)
			b.add_theme_stylebox_override("normal", x)
			b.add_theme_stylebox_override("hover", x)
			b.add_theme_font_size_override("font_size", 20)

func _view(p: Node, vp: SubViewport, cam: Camera3D) -> SubViewportContainer:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.size_flags_vertical = SIZE_EXPAND_FILL
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.custom_minimum_size = Vector2(300, 150)
	p.add_child(box)
	vp.world_3d = World3D.new()
	vp.msaa_3d = Viewport.MSAA_DISABLED if World.light else Viewport.MSAA_4X
	box.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("39434b") if vp == _vp else Color("9fb4c4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 50, 0)
	sun.light_energy = 1.4
	vp.add_child(sun)
	vp.add_child(cam)
	return box

## Campo da prévia: chão, muretas e um adversário de pé, com o olho a 1,6 m.
func _scene() -> void:
	var k := Kit.new()
	k.box(Vector3(160, 0.1, 160), Vector3(0, -1.65, -60), Color("6d7a4a"))
	k.box(Vector3(3.0, 1.0, 0.3), Vector3(-3.2, -1.1, -TARGET + 1.0), Color("8a8375"))
	k.box(Vector3(2.0, 2.4, 2.0), Vector3(5.0, -0.4, -TARGET - 8.0), Color("7b6a52"))
	k.box(Vector3(120, 5.0, 1.0), Vector3(0, 0.5, -90), Color("4c5c3c"))
	_eye_vp.add_child(k.node())
	var n := Node3D.new()
	n.position = Vector3(0, -1.6, -TARGET)
	n.rotation.y = PI
	_eye_vp.add_child(n)
	var q := Kit.soldier(n, "assault", Match.COLORS[1], "coyote")
	(q.body as Node3D).position.y = 0.84

func _row(p: Node, k: String, t: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = t
	l.custom_minimum_size.x = 175
	h.add_child(l)
	p.add_child(h)
	_rows[k] = [h, null, null]
	return h

func _pick(p: Node, k: String, t: String, names := [], ids := []) -> void:
	var h := _row(p, k, t)
	var o := OptionButton.new()
	o.focus_mode = FOCUS_NONE
	o.size_flags_horizontal = SIZE_EXPAND_FILL
	for i in names.size():
		o.add_item(names[i])
		o.set_item_metadata(i, ids[i] if not ids.is_empty() else i)
	o.item_selected.connect(func(i: int) -> void: _change(k, o.get_item_metadata(i)))
	h.add_child(o)
	_rows[k][1] = o

func _bar(p: Node, k: String, t: String, fmt: String) -> void:
	var h := _row(p, k, t)
	var s := HSlider.new()
	s.focus_mode = FOCUS_NONE
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	s.size_flags_vertical = SIZE_SHRINK_CENTER
	s.step = 0.1 if k == "aumento" else 1.0
	h.add_child(s)
	var n := Label.new()
	n.custom_minimum_size.x = 60
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(n)
	_rows[k][1] = s
	_rows[k][2] = n
	s.value_changed.connect(func(x: float) -> void:
		n.text = fmt % x
		if _quiet:
			return
		if k == "aumento":
			_set_zoom(x)
		else:
			_change(k, int(x)))

func open(w: String) -> void:
	visible = true
	show_gun(w)

func show_gun(w: String) -> void:
	wep = w
	for k: String in _tabs:
		_tabs[k].set_pressed_no_signal(k == Roster.class_of(w))
		_tabs[k].text = "%s\n%s" % [Roster.info(k).title, Roster.info(Parts.primary(k)).gun]
	look = Parts.chosen(w)
	_sync()

func _change(k: String, v: Variant) -> void:
	if k == "primaria":
		Parts.take(v)
		show_gun(v)
		changed.emit(wep)
		return
	var d := look.duplicate()
	d[k] = v
	_keep(d)

func _keep(d: Dictionary) -> void:
	Parts.keep(wep, d)
	look = Parts.chosen(wep)
	_sync()
	changed.emit(wep)

func _slide(k: String, a: float, b: float, v: float) -> void:
	var s: HSlider = _rows[k][1]
	s.min_value = a
	s.max_value = b
	s.value = v
	s.value_changed.emit(v)

func _sync() -> void:
	_quiet = true
	var g: Dictionary = Parts.GUNS[wep]
	var kind := Parts.kind(look)
	var m: OptionButton = _rows.mira[1]
	m.clear()
	for q: String in g.sights:
		m.add_item(Parts.SIGHTS[q].title)
		m.set_item_metadata(m.item_count - 1, q)
	var c := Roster.class_of(wep)
	var main: OptionButton = _rows.primaria[1]
	main.clear()
	for q: String in Roster.primaries(c):
		main.add_item(Roster.gun_title(q))
		main.set_item_metadata(main.item_count - 1, q)
		if Parts.primary(c) == q:
			main.select(main.item_count - 1)
	for k in ["pente", "mira", "alt", "ret", "ponto", "cor", "punho", "tinta"]:
		var o: OptionButton = _rows[k][1]
		for i in o.item_count:
			if o.get_item_metadata(i) == look[k]:
				o.select(i)
	var show := {"primaria": Roster.primaries(c).size() > 1, "pente": g.has("drum"), "mira": kind != "none", "aumento": kind == "scope", "dist": Parts.slides(wep, look), "alt": Parts.mounts(wep, look), "zero": g.has("zero"),
		"ret": kind == "holo", "ponto": kind in ["holo", "scope"], "cor": kind in ["holo", "scope"], "punho": g.has("grips"), "tinta": true}
	for k: String in show:
		_rows[k][0].visible = show[k]
	if show.dist:
		_slide("dist", g.far[0], g.far[1], look.dist)
	if show.zero:
		_slide("zero", g.zero[0], g.zero[1], look.zero)
	_note.text = Parts.SIGHTS[look.mira].text if kind != "none" else "O Support não mira pela arma: aponta com o corpo. Aqui dá para mudar a cor."
	if Roster.class_of(wep) == "sniper":
		_note.text += " Enquanto você mira, quem está à sua frente e longe vê a lente brilhar."
	if show.dist:
		_note.text += " Mais longe do olho, a janela fica menor e tapa menos; mais perto, fica maior e é mais fácil achar o ponto."
	_cap.text = "Na mão, sem mirar" if kind == "none" else "Vista pela mira: adversário a %d m%s" % [int(TARGET), ". A roda do mouse muda o aumento" if kind == "scope" else ""]
	var l := Loadout.new()
	Parts.apply(l, wep, look)
	_facts.text = "Mira %.1f cm acima do cano. " % (l.sight_height * 100.0) if kind != "none" else ""
	if show.zero:
		_facts.text += "No zero, a BB passa pelo centro do retículo; antes e depois dele, passa acima ou abaixo. "
	_facts.text += "Punho e cor são só visuais. " if show.punho else "A cor é só visual. "
	if g.has("drum"):
		_facts.text += "O drum mag leva %d BBs em vez de %d, com 30%% mais inércia e 30%% mais dispersão; o total de BBs por vida não muda. " % [Roster.pack(wep, true).mag, Roster.pack(wep).mag]
	if PLUS.has(wep):
		_facts.text += PLUS[wep] + " "
	_facts.text += "As outras peças não mudam energia, BB, cadência nem dispersão."
	_models()
	var z: Array = Parts.SIGHTS[look.mira].zoom if kind != "none" else [1.0, 1.0]
	if kind == "scope":
		_slide("aumento", z[0], z[1], z[0] if look.mira == "lpvo" else lerpf(z[0], z[1], 0.35))
	_quiet = false
	_set_zoom(_rows.aumento[1].value if kind == "scope" else z[1])

func _models() -> void:
	for n in _pivot.get_children() + _hold.get_children():
		n.queue_free()
	var a := Kit.gun(wep, false, look)
	a.position = Vector3(0, -0.01, -(Kit.muzzle_z(wep) + (0.06 if wep == "pistol" else 0.36)) * 0.5)
	_pivot.add_child(a)
	_cam.position.z = 0.62 if wep == "pistol" else 1.3
	_sight = Parts.sight(wep, look)
	_lens = Parts.SIGHTS[look.mira].get("lens", 0.0) if look.mira != "" else 0.0
	var b := Kit.gun(wep, false, look)
	b.position = Vector3(0, -_sight[0], -_sight[1] - _sight[2]) if look.mira != "" else Player.HIP
	_hold.add_child(b)
	Kit.arms(b, wep, "coyote")
	if _lens > 0.0:
		var o := Player.lens_node(_lens_vp, _sight, _lens)
		(o.material_override as ShaderMaterial).set_shader_parameter("on", 1.0)
		b.add_child(o)
	for q in b.find_children("*", "MeshInstance3D", true, false):
		q.layers = 2

func _set_zoom(z: float) -> void:
	var kind := Parts.kind(look)
	if kind == "scope":
		var r: Array = Parts.SIGHTS[look.mira].zoom
		_zoom = clampf(z, r[0], r[1])
		_quiet = true
		_rows.aumento[1].value = _zoom
		_quiet = false
		_lens_cam.fov = rad_to_deg(2.0 * atan(_lens / _sight[2] / _zoom))
	else:
		_zoom = z
	_eye.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(Player.BASE_FOV) * 0.5) / (1.1 * 1.5 if kind == "scope" else _zoom * 2.0)))      # só o centro da tela, para caber no quadro
	_ink.queue_redraw()

func _draw_ink() -> void:
	if look.is_empty():
		return
	var c := _ink.size * 0.5
	var f := c.y / tan(deg_to_rad(_eye.fov) * 0.5)      # pixels por unidade de tangente
	match Parts.kind(look):
		"holo": Reticle.holo(_ink, c, f * 1e-3, look)
		"scope":
			var r: float = f * _lens / _sight[2]
			Reticle.scope(_ink, c, r * 0.97, f * _zoom * 1e-3, look, get_theme_default_font())

func _spin(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_turn += ev.relative.x * 0.01
		_tilt = clampf(_tilt + ev.relative.y * 0.01, -1.2, 1.2)
		_drag = 4.0

func _process(dt: float) -> void:
	var on := is_visible_in_tree()
	for vp: SubViewport in [_vp, _eye_vp, _lens_vp]:
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on and (vp != _lens_vp or _lens > 0.0) else SubViewport.UPDATE_DISABLED
	if not on:
		return
	_drag -= dt
	if _drag <= 0.0:
		_turn += dt * 0.25
	_pivot.rotation = Vector3(_tilt, _turn, 0)
