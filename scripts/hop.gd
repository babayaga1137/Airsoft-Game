class_name HopPanel
extends PanelContainer
## Ajuste do hop-up em jogo (F3), com a simulação do voo ao vivo. Energia, BB e cadência são da classe e não mudam.

signal closed

var p: Player
var _t := Label.new()
var _s := HSlider.new()
var _v := Label.new()
var _fix := Label.new()
var _sim := HopSim.new()
var _num := {}
var _key := []                   ## situação já calculada
var _ref: Loadout
var _hop0 := 0.0                 ## hop de fábrica desta arma
var _quiet := false

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM, PRESET_MODE_MINSIZE, 24)
	grow_horizontal = GROW_DIRECTION_BOTH
	grow_vertical = GROW_DIRECTION_BEGIN
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.106, 0.125, 0.145, 0.98)
	sb.set_content_margin_all(16)
	sb.set_corner_radius_all(6)
	add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 860
	v.add_theme_constant_override("separation", 8)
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
	v.add_child(_sim)
	var g := HBoxContainer.new()
	v.add_child(g)
	for q in [["land", "Alcance até o chão"], ["flat", "Na mira (±20 cm) até"], ["peak", "Ponto mais alto"], ["wind", "Vento"], ["drift", "Desvio a 50 m"]]:
		var c := VBoxContainer.new()
		c.add_theme_constant_override("separation", 0)
		c.size_flags_horizontal = SIZE_EXPAND_FILL
		var t := Label.new()
		t.text = q[1]
		t.add_theme_font_size_override("font_size", 13)
		t.add_theme_color_override("font_color", Color("9aa7b2"))
		var n := Label.new()
		n.add_theme_font_size_override("font_size", 17)
		c.add_child(t)
		c.add_child(n)
		g.add_child(c)
		_num[q[0]] = n
		_num[q[0] + "_t"] = t
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", 10)
	v.add_child(b)
	for q in [["Hop de fábrica", func() -> void: _s.value = _hop0], ["Zerar a mira com este hop", _zero], ["Fechar (F3)", func() -> void: closed.emit()]]:
		var x := Button.new()
		x.text = q[0]
		x.focus_mode = FOCUS_NONE
		x.custom_minimum_size.y = 38
		x.size_flags_horizontal = SIZE_EXPAND_FILL
		x.pressed.connect(q[1])
		b.add_child(x)
	_fix.add_theme_color_override("font_color", Color("9aa7b2"))
	_fix.add_theme_font_size_override("font_size", 13)
	v.add_child(_fix)
	visible = false

func _zero() -> void:
	p.zero(p.load_)
	p.click_e = 0.0
	p.click_w = 0.0

func open(pl: Player) -> void:
	p = pl
	visible = true
	_hop0 = Solver.auto_hop(p.load_, p.bbs.air.calm())
	_ref = p.load_.copy()            # referência: a arma como sai de fábrica, hop e zero originais
	_ref.set_hop(_hop0)
	_ref.zero_elev = Solver.elevation_for(_ref, p.bbs.air.calm(), _ref.zero_dist)
	_sim.custom_minimum_size.y = clampf(get_viewport_rect().size.y - 300.0, 230.0, 350.0)
	_key = []
	reset_size()
	_quiet = true
	_s.value = p.load_.hop
	_quiet = false
	_show()

func _show() -> void:
	var l := p.load_
	_t.text = "Hop-up: %s" % Roster.info(p.wep).gun
	_v.text = "%.1f %%" % (l.hop * 100.0)
	_fix.text = "Mira nivelada em solo plano, com o vento médio de agora, sem rajada nem dispersão. Fixos da classe: %.1f J e BB de %.2f g." % [l.energy, l.mass_g]

## Recalcula quando algo muda (hop, zero, torre, postura, direção ou vento), no máximo uma vez por quadro.
func _process(_dt: float) -> void:
	if not visible or p == null or not is_instance_valid(p):
		return
	var l := p.load_
	var a := p.bbs.air
	var k := [l, l.hop, l.spin_mode, l.zero_elev, p.click_e, p.click_w, snappedf(p.eye, 0.01), snappedf(p.yaw, 0.01), snappedf(a.wind_from, 1.0), snappedf(a.wind_speed, 0.05), a.shelter]
	if k != _key:
		_key = k
		_simulate()

func _simulate() -> void:
	var l := p.load_
	var a := p.bbs.air.facing(p.yaw)
	var t := Solver.run(l, a, l.zero_elev + p.click_e, 200.0, p.eye, p.click_w, -1.0, 1.0 / 120.0)
	_sim.show_traj(t, Solver.run(_ref, a, _ref.zero_elev, 200.0, p.eye, 0.0, -1.0, 1.0 / 120.0), p.eye, l.mass())
	var top := 0
	for i in t.y.size():
		if t.y[i] > t.y[top]:
			top = i
	_num.land.text = "%.0f m" % t.land if t.land > 0.0 else "mais de 200 m"
	_num.flat.text = "%d m" % HopSim.flat(t)
	_num.peak.text = "%s, a %d m" % [HopSim.side(t.y[top], "acima", "abaixo"), top] if top > 0 else "na saída do cano"
	var w := a.mean(Vector3(0, 0, a.origin_z), 2.0)
	_num.wind_t.text = "Vento " + _from(w)
	_num.wind.text = "%.1f m/s" % w.length()
	var d := mini(50, t.x.size() - 1)
	_num.drift_t.text = "Desvio a %d m" % d
	_num.drift.text = HopSim.side(t.x[d], "à direita", "à esquerda")

## De onde vem o vento, para quem está mirando (-Z à frente, +X à direita).
static func _from(w: Vector3) -> String:
	if w.length() < 0.05:
		return ""
	var a := fposmod(rad_to_deg(atan2(-w.x, w.z)), 360.0)
	return ["de frente", "da frente, à direita", "da direita", "de trás, à direita", "de trás", "de trás, à esquerda", "da esquerda", "da frente, à esquerda"][int(fposmod(a + 22.5, 360.0) / 45.0)]
