class_name TunePanel
extends PanelContainer
## Ajuste de réplica, BB e atmosfera, com trajetória recalculada em tempo real.

signal changed
signal closed

var l: Loadout
var air: Air
var graph := TrajGraph.new()
var table := RichTextLabel.new()
var summary := Label.new()
var auto_zero := CheckBox.new()
var _rows := {}
var _quiet := false
var pick := OptionButton.new()

const PRESETS := {
	"Sniper de ferrolho": {"type": "Spring", "fire_mode": "ferrolho", "cycle": 1.25, "mag": 30, "energy": 2.0, "mass_g": 0.40, "zero_dist": 50.0,
		"sd_speed": 0.6, "sd_hop": 0.015, "sd_axis_deg": 0.8, "sd_bore": 0.20},
	"DMR semi": {"type": "AEG", "fire_mode": "semi", "cycle": 0.18, "mag": 120, "energy": 1.6, "mass_g": 0.36, "zero_dist": 45.0,
		"sd_speed": 1.0, "sd_hop": 0.03, "sd_axis_deg": 1.5, "sd_bore": 0.4},
	"AEG automática": {"type": "AEG", "fire_mode": "auto", "cycle": 0.065, "mag": 120, "energy": 1.2, "mass_g": 0.28, "zero_dist": 40.0,
		"sd_speed": 1.2, "sd_hop": 0.045, "sd_axis_deg": 2.5, "sd_bore": 0.7},
}
const WEIGHTS: Array[float] = [0.20, 0.23, 0.25, 0.28, 0.30, 0.32, 0.36, 0.40, 0.43, 0.45, 0.46, 0.48, 0.50]

func setup(loadout: Loadout, a: Air) -> void:
	l = loadout
	air = a
	set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 24)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.145, 0.125, 0.97)
	sb.set_content_margin_all(18)
	sb.set_corner_radius_all(6)
	add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 26)
	add_child(h)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 500
	left.add_theme_constant_override("separation", 5)
	h.add_child(left)
	for k in PRESETS:
		pick.add_item(k)
		if k == l.name:
			pick.select(pick.item_count - 1)
	pick.item_selected.connect(func(i: int) -> void: apply_preset(pick.get_item_text(i)))
	_head(left, "Réplica")
	left.add_child(pick)
	_slider(left, "energy", "Energia na boca", 0.3, 4.0, 0.05, func(v: float) -> String: return "%.2f J" % v)
	_slider(left, "weight", "Peso da BB", 0, WEIGHTS.size() - 1, 1, func(v: float) -> String: return "%.2f g" % WEIGHTS[int(v)])
	_slider(left, "hop", "Hop-up", 0, 1, 0.005, func(v: float) -> String: return "%.1f %%" % (v * 100))
	_slider(left, "zero_dist", "Distância do zero", 20, 80, 1, func(v: float) -> String: return "%d m" % v)
	_slider(left, "disp", "Dispersão da réplica", 0, 3, 0.1, func(v: float) -> String: return "%.1fx" % v)
	_head(left, "Ar")
	_slider(left, "wind_speed", "Vento (a 2 m do solo)", 0, 10, 0.1, func(v: float) -> String: return "%.1f m/s" % v)
	_slider(left, "wind_from", "Vento vem de", 0, 345, 15, _wind_text)
	_slider(left, "gust", "Rajadas", 0, 1, 0.05, func(v: float) -> String: return "%d %%" % (v * 100))
	_slider(left, "temp_c", "Temperatura", -5, 40, 1, func(v: float) -> String: return "%d °C" % v)
	_slider(left, "altitude", "Altitude", 0, 2500, 10, func(v: float) -> String: return "%d m" % v)
	_slider(left, "humidity", "Umidade", 0, 100, 5, func(v: float) -> String: return "%d %%" % v)
	auto_zero.text = "Rezerar a luneta a cada mudança"
	auto_zero.button_pressed = true
	auto_zero.toggled.connect(func(_b: bool) -> void: refresh())
	left.add_child(auto_zero)
	var bt := HBoxContainer.new()
	left.add_child(bt)
	_button(bt, "Hop automático", func() -> void: l.set_hop(Solver.auto_hop(l, air.calm())); sync(); refresh())
	_button(bt, "Zerar agora", func() -> void: _zero(); refresh())
	_button(bt, "Fixar curva", func() -> void:
		graph.pinned = graph.cur
		graph.pinned_name = "%.2f J, %.2f g, hop %.0f%%" % [l.energy, l.mass_g, l.hop * 100])
	_button(bt, "Jogar (Tab)", func() -> void: closed.emit())
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	h.add_child(right)
	_head(right, "Trajetória prevista (sem rajada nem dispersão)")
	graph.custom_minimum_size.y = 290
	right.add_child(graph)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(summary)
	table.bbcode_enabled = true
	table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(table)
	sync()

func _head(p: Node, t: String) -> void:
	var x := Label.new()
	x.text = t
	x.add_theme_font_size_override("font_size", 20)
	x.add_theme_color_override("font_color", Color(1.0, 0.78, 0.35))
	p.add_child(x)

func _button(p: Node, t: String, f: Callable) -> void:
	var b := Button.new()
	b.text = t
	b.pressed.connect(f)
	p.add_child(b)

func _wind_text(v: float) -> String:
	var n := "da frente"
	if v > 30 and v < 150: n = "da direita"
	elif v >= 150 and v <= 210: n = "de trás"
	elif v > 210 and v < 330: n = "da esquerda"
	return "%d° %s" % [v, n]

func _slider(p: Node, key: String, title: String, a: float, b: float, st: float, fmt: Callable) -> void:
	var r := HBoxContainer.new()
	var t := Label.new()
	t.text = title
	t.custom_minimum_size.x = 185
	var s := HSlider.new()
	s.min_value = a
	s.max_value = b
	s.step = st
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	var v := Label.new()
	v.custom_minimum_size.x = 122
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.add_child(t); r.add_child(s); r.add_child(v)
	p.add_child(r)
	_rows[key] = [s, v, fmt]
	s.value_changed.connect(func(x: float) -> void:
		v.text = fmt.call(x)
		if _quiet:
			return
		if key == "weight":
			l.mass_g = WEIGHTS[int(x)]
		elif key in ["energy", "hop", "zero_dist", "disp"]:
			l.set(key, x)
			if key == "hop":
				l.spin_mode = "hop"
		else:
			air.set(key, x)
			air.refresh()
		refresh())

func apply_preset(n: String) -> void:
	l.name = n
	for k in PRESETS[n]:
		l.set(k, PRESETS[n][k])
	l.axis_tilt = 0.0
	l.set_hop(Solver.auto_hop(l, air.calm()))
	sync()
	refresh()

func sync() -> void:
	_quiet = true
	for i in pick.item_count:
		if pick.get_item_text(i) == l.name:
			pick.select(i)
	for k in _rows:
		var v: float
		if k == "weight":
			v = 0
			for i in WEIGHTS.size():
				if absf(WEIGHTS[i] - l.mass_g) < absf(WEIGHTS[int(v)] - l.mass_g):
					v = i
		else:
			v = l.get(k) if k in l else air.get(k)
		_rows[k][0].value = v
		_rows[k][1].text = _rows[k][2].call(v)
	_quiet = false

func _zero() -> void:
	l.zero_elev = Solver.elevation_for(l, air.calm(), l.zero_dist)

func refresh() -> void:
	if auto_zero.button_pressed:
		_zero()
	var t := Solver.run(l, air, l.zero_elev)
	graph.cur = t
	graph.queue_redraw()
	var v := l.muzzle_speed()
	summary.text = "Saída: %.1f m/s (%d fps; %d fps se fosse 0,20 g pela mesma energia)   Rotação: %d rpm (w·r/v = %.3f)   Alcance até o chão, em pé: %d m   Ar: %.3f kg/m³   Reynolds na boca: %d" % [
		v, v * 3.28084, sqrt(2.0 * l.energy / 2e-4) * 3.28084, l.spin() * 9.5493, l.spin() * l.diameter_mm * 5e-4 / v, t.y.size() - 1, air.rho, air.rho * v * l.diameter_mm * 1e-3 / air.mu]
	var z := func(v2: float, dec: float) -> float: return snappedf(v2, dec) + 0.0     # evita "-0"
	var s := "[table=7]"
	for x in ["Dist.", "Altura", "Correção", "Deriva", "Velocidade", "Energia", "Tempo"]:
		s += "[cell padding=0,0,22,2][color=#ffc759]%s[/color][/cell]" % x
	for d in range(10, 101, 10):
		if d >= t.y.size():
			break
		for x in ["%d m" % d, "%+.0f cm" % z.call(t.y[d] * 100, 1.0), "%+.1f mrad" % z.call(-t.y[d] / d * 1000, 0.1), "%+.0f cm" % z.call(t.x[d] * 100, 1.0),
				"%.0f m/s" % t.v[d], "%.2f J" % (0.5 * l.mass() * t.v[d] * t.v[d]), "%.2f s" % t.t[d]]:
			s += "[cell padding=0,0,22,2]%s[/cell]" % x
	table.text = s + "[/table]"
	changed.emit()
