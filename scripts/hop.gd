class_name HopPanel
extends PanelContainer
## Ajuste do hop-up em jogo (F3). Energia, BB e cadência são da classe e não mudam.

signal closed

var p: Player
var _t := Label.new()
var _s := HSlider.new()
var _v := Label.new()
var _fix := Label.new()
var _quiet := false

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM, PRESET_MODE_MINSIZE, 24)
	grow_horizontal = GROW_DIRECTION_BOTH
	grow_vertical = GROW_DIRECTION_BEGIN
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.106, 0.125, 0.145, 0.94)
	sb.set_content_margin_all(20)
	sb.set_corner_radius_all(6)
	add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 520
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	_t.add_theme_font_size_override("font_size", 20)
	_t.add_theme_color_override("font_color", Color("ff8a2a"))
	v.add_child(_t)
	var h := HBoxContainer.new()
	v.add_child(h)
	_s.min_value = 0.0
	_s.max_value = 1.0
	_s.step = 0.005
	_s.focus_mode = FOCUS_NONE
	_s.custom_minimum_size.y = 28
	_s.size_flags_horizontal = SIZE_EXPAND_FILL
	_s.size_flags_vertical = SIZE_SHRINK_CENTER
	h.add_child(_s)
	_v.custom_minimum_size.x = 86
	_v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(_v)
	_s.value_changed.connect(func(x: float) -> void:
		if not _quiet:
			p.load_.set_hop(x)
			p.keep_hop()
		_show())
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", 10)
	v.add_child(b)
	for q in [["Hop de fábrica", func() -> void: _s.value = Solver.auto_hop(p.load_, p.bbs.air.calm())], ["Zerar a mira com este hop", _zero], ["Fechar (F3)", func() -> void: closed.emit()]]:
		var x := Button.new()
		x.text = q[0]
		x.focus_mode = FOCUS_NONE
		x.custom_minimum_size.y = 38
		x.size_flags_horizontal = SIZE_EXPAND_FILL
		x.pressed.connect(q[1])
		b.add_child(x)
	_fix.add_theme_color_override("font_color", Color("9aa7b2"))
	v.add_child(_fix)
	visible = false

func _zero() -> void:
	p.zero(p.load_)
	p.click_e = 0.0
	p.click_w = 0.0

func open(pl: Player) -> void:
	p = pl
	visible = true
	_quiet = true
	_s.value = p.load_.hop
	_quiet = false
	_show()

func _show() -> void:
	var l := p.load_
	_t.text = "Hop-up: %s" % Roster.info(p.wep).gun
	_v.text = "%.1f %%" % (l.hop * 100.0)
	_fix.text = "Fixos da classe: %.1f J, BB de %.2f g, cadência. Mais hop levanta o tiro; menos hop faz cair antes." % [l.energy, l.mass_g]
