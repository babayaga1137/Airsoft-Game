class_name SetupPanel
extends PanelContainer
## Configuração da partida: classe, tamanho dos times, IA, modo.

signal play(cfg: Dictionary)
signal back
signal repeat                    ## a mesma partida de novo
signal pick_changed(cls: String, team: int)   ## no saguão
signal squad_changed(i: int)      ## no saguão, índice em Squad.NAMES
signal cfg_changed(cfg: Dictionary)
signal customize(cls: String)     ## abre a tela de peças (Armory)

var _arms := HBoxContainer.new()  ## primária e carregador, para a classe que tem escolha
var _main := OptionButton.new()
var _mag := OptionButton.new()
var _mag_t := Label.new()
var cfg := {"cls": "assault", "allies": 7, "foes": 8, "skill": "Realista", "mode": "dominio", "ff": false, "minutes": 15, "place": "mata", "map": "", "wood": "", "weather": ""}
var _cards := {}
var _name := Label.new()
var _text := Label.new()
var _stats := RichTextLabel.new()
var _vp := SubViewport.new()
var _pivot := Node3D.new()
var _vp2 := SubViewport.new()
var _man := Node3D.new()
var _fit := OptionButton.new()
var _man_team := 0
var _comp := Label.new()
var room := false                ## saguão de uma sala
var host := true
var team := 0
var _title := Label.new()
var _ctl := {}
var _rules: Array[Control] = []
var _go: Button
var _again := Button.new()       ## só no saguão de quem hospeda, depois de uma partida
var _wood: Control               ## densidade da mata: só vale nesse cenário
var _box := VBoxContainer.new()
var _code := Label.new()
var _people := RichTextLabel.new()
var _quiet := false
var _count := {0: [], 1: []}
var _crew := {}                  ## quem está na sala, para mostrar os esquadrões
var _me := ""
var _wait := false               ## há uma partida em andamento, sem esta pessoa
var _squads: Array[Button] = []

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
	_title.text = "Partida"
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
	var views := HBoxContainer.new()
	views.add_theme_constant_override("separation", 10)
	views.size_flags_vertical = SIZE_EXPAND_FILL
	l.add_child(views)
	var man := VBoxContainer.new()
	man.custom_minimum_size.x = 270
	views.add_child(man)
	_view(man, _vp2, Vector3(0, 0.90, 4.6), 27.0)
	_vp2.add_child(_man)
	_fit.focus_mode = FOCUS_NONE
	_fit.item_selected.connect(func(i: int) -> void:
		Wear.choose(cfg.cls, _fit.get_item_metadata(i))
		_dress()
		if room:
			pick_changed.emit(cfg.cls, team))
	man.add_child(_fit)
	var rack := VBoxContainer.new()
	rack.size_flags_horizontal = SIZE_EXPAND_FILL
	views.add_child(rack)
	_view(rack, _vp, Vector3(0, 0.0, 2.05), 24.0)
	var cz := Button.new()
	cz.text = "Customizar arma"
	cz.focus_mode = FOCUS_NONE
	cz.pressed.connect(func() -> void: customize.emit(Parts.primary(cfg.cls)))
	rack.add_child(cz)
	_vp.add_child(_pivot)
	_name.add_theme_font_size_override("font_size", 22)
	_name.add_theme_color_override("font_color", Color("22c3e6"))
	l.add_child(_name)
	_arms.add_theme_constant_override("separation", 10)
	l.add_child(_arms)
	for q in [[_main, "Arma"], [_mag, "Carregador"]]:
		var t: Label = _mag_t if q[0] == _mag else Label.new()
		t.text = q[1]
		_arms.add_child(t)
		q[0].focus_mode = FOCUS_NONE
		q[0].custom_minimum_size.x = 150
		_arms.add_child(q[0])
	for k: String in Parts.MAGS:
		_mag.add_item(Parts.MAGS[k])
		_mag.set_item_metadata(_mag.item_count - 1, k)
	_main.item_selected.connect(func(i: int) -> void:
		Parts.take(_main.get_item_metadata(i))
		_rearm())
	_mag.item_selected.connect(func(i: int) -> void:
		var w := Parts.primary(cfg.cls)
		var d := Parts.chosen(w)
		d.pente = _mag.get_item_metadata(i)
		Parts.keep(w, d)
		_rearm())
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_child(_text)
	_stats.bbcode_enabled = true
	_stats.fit_content = true
	_stats.scroll_active = false
	l.add_child(_stats)
	# opções
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 10)
	h.add_child(side)
	var roll := ScrollContainer.new()          # com sala cheia a lista não cabe: rola, e os botões ficam sempre à vista
	roll.custom_minimum_size.x = 442
	roll.size_flags_vertical = SIZE_EXPAND_FILL
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(roll)
	var r := VBoxContainer.new()
	r.size_flags_horizontal = SIZE_EXPAND_FILL
	r.add_theme_constant_override("separation", 10)
	roll.add_child(r)
	r.add_child(_box)
	_build_room()
	_head(r, "Regras", 20)
	_opts(r, "Modo", "mode", [["dominio", "Domínio (3 pontos)"], ["sequencia", "Dominação em sequência (5 zonas)"], ["posse", "Posse da maleta (Hot Zone)"], ["zona", "Zona única (maioria pontua)"], ["eliminacao", "Eliminação"]])
	_num(r, "Bots no time azul", "allies", 0, 11, 1)
	_num(r, "Bots no time amarelo", "foes", 0, 12, 1)
	_opts(r, "Cenário", "place", World.PLACES.keys().map(func(k: String) -> Array: return [k, World.PLACES[k]]))
	_opts(r, "Clima", "weather", [["", "Sorteado"]] + Clima.KINDS.keys().map(func(k: String) -> Array: return [k, Clima.KINDS[k]]))
	_opts(r, "Tamanho do mapa", "map", [["", "Sorteado"], ["pequeno", "Pequeno"], ["medio", "Médio"], ["grande", "Grande"], ["enorme", "Enorme"]])
	_wood = _opts(r, "Mata", "wood", [["", "Sorteada"], ["aberta", "Aberta"], ["media", "Média"], ["fechada", "Fechada"]])
	_num(r, "Tempo (min)", "minutes", 3, 40, 1)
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
	_again.text = "Repetir a partida"
	_again.tooltip_text = AGAIN
	_again.custom_minimum_size.y = 44
	_again.focus_mode = FOCUS_NONE
	_again.visible = false
	_again.pressed.connect(func() -> void: repeat.emit())
	side.add_child(_again)
	var bt := HBoxContainer.new()
	bt.add_theme_constant_override("separation", 10)
	side.add_child(bt)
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

## Quadro 3D com luz e câmera próprias.
func _view(parent: Node, vp: SubViewport, at: Vector3, fov: float) -> void:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.size_flags_vertical = SIZE_EXPAND_FILL
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.custom_minimum_size.y = 200
	parent.add_child(box)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED if World.light else Viewport.MSAA_4X
	box.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("39434b")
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
	var cam := Camera3D.new()
	cam.fov = fov
	cam.position = at
	vp.add_child(cam)

func _dress() -> void:
	for n in _man.get_children():
		n.queue_free()
	var n := Node3D.new()
	_man.add_child(n)
	var q := Kit.soldier(n, cfg.cls, Match.COLORS[team], Wear.chosen(cfg.cls), Parts.looks())
	(q.body as Node3D).position.y = 0.84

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

func _opts(p: Node, t: String, k: String, list: Array) -> Control:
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
		_wood.visible = cfg.place == "mata"
		_teams()
		_cfg())
	_rules.append(o)
	_ctl[k] = func(x: Variant) -> void:
		for i in o.item_count:
			if o.get_item_metadata(i) == x:
				o.select(i)
		_wood.visible = cfg.place == "mata"
	h.add_child(o)
	return h

## Arma ou carregador trocado aqui: mostra e, na sala, avisa os outros.
func _rearm() -> void:
	pick(cfg.cls)
	if room:
		pick_changed.emit(cfg.cls, team)

func pick(c: String) -> void:
	cfg.cls = c
	for k in _cards:
		_cards[k].set_pressed_no_signal(k == c)
	for n in _pivot.get_children():
		n.queue_free()
	_fit.clear()
	var on := Wear.chosen(c)
	for q in Wear.options(c):
		_fit.add_item(Wear.title(q))
		_fit.set_item_metadata(_fit.item_count - 1, q)
		if q == on:
			_fit.select(_fit.item_count - 1)
	_dress()
	var w := Parts.primary(c)
	var look := Parts.chosen(w)
	_arms.visible = Roster.primaries(c).size() > 1
	_main.clear()
	for q: String in Roster.primaries(c):
		_main.add_item(Roster.gun_title(q))
		_main.set_item_metadata(_main.item_count - 1, q)
		if q == w:
			_main.select(_main.item_count - 1)
	_mag.visible = Parts.GUNS[w].has("drum")
	_mag_t.visible = _mag.visible
	_mag.select(1 if Parts.has_drum(look) else 0)
	for q: String in _cards:
		_cards[q].text = "%s\n%s" % [Roster.CLASSES[q].title, Roster.info(Parts.primary(q)).gun]
	var pack := Roster.pack(w, Parts.has_drum(look))
	var g := Kit.gun(w, false, look)
	var mid: float = (Kit.muzzle_z(w) + 0.36) * 0.5
	g.position = Vector3(0, 0.03, -mid)
	_pivot.add_child(g)
	var i: Dictionary = Roster.CLASSES[c]
	var a := Roster.info(w)
	var p: Dictionary = Roster.PRESETS[a.preset]
	_name.text = "%s com %s%s" % [i.title, a.gun, " e drum mag" if Parts.has_drum(look) else ""]
	_text.text = a.text
	var v := sqrt(2.0 * p.energy / (p.mass_g * 1e-3))
	var rate := "bursts de %d (%d/s), pausa de %.1f s" % [p.burst, roundi(1.0 / p.cycle), p.burst_gap] if p.fire_mode == "burst" else "%d BBs por segundo" % roundi(1.0 / p.cycle) if p.fire_mode == "auto" else ("semi, até %.0f por segundo" % (1.0 / p.cycle) if p.fire_mode == "semi" else "ferrolho, %.1f s por tiro" % p.cycle)
	_stats.text = "[table=4]" + "".join([["Energia", "%s J" % String.num(p.energy, 2)], ["Cadência", rate], ["BB", "%.2f g a %d m/s" % [p.mass_g, v]],
		["Carregador", "%d BBs (%d no total)" % [pack.mag, Roster.total(w)]], ["Velocidade", "%.1f m/s andando, %.1f correndo" % [Player.SPEED["em pé"] * i.speed, Player.SPEED["em pé"] * 1.7 * i.speed]], ["Distância de uso", "%d a %d m" % [a.range[0], a.range[1]]], ["Distância mínima", "%d m" % i.med if i.has("med") else "não tem"], ["Grupo (10 tiros)", a.get("group", "") + (" (+30% com o drum)" if Parts.has_drum(look) else "")],
		["Secundária", "pistola de 1.0 J, %d BBs" % Roster.PRESETS[Roster.PISTOL.preset].mag if Roster.has_pistol(c) else "não tem"], ["Granadas", "não tem" if Nade.count(c) == 0 else "%d de %s" % [Nade.count(c), "fumaça" if Nade.is_smoke(c) else "BBs"]]].map(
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
	var e := HBoxContainer.new()
	e.add_theme_constant_override("separation", 6)
	_box.add_child(e)
	var l := Label.new()
	l.text = "Esquadrão"
	e.add_child(l)
	for i in Squad.NAMES.size():
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = FOCUS_NONE
		b.custom_minimum_size.y = 40
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.tooltip_text = "Mesmo esquadrão: jogam juntos. Esquadrões diferentes: cada um conduz os seus bots."
		for st in [["pressed", "17414d", "22c3e6"], ["hover_pressed", "1c4e5c", "22c3e6"]]:
			var x := StyleBoxFlat.new()
			x.bg_color = Color(st[1])
			x.border_color = Color(st[2])
			x.set_border_width_all(2)
			x.set_corner_radius_all(4)
			b.add_theme_stylebox_override(st[0], x)
		b.pressed.connect(func() -> void:
			_show_squads()               # só muda quando quem hospeda confirma
			squad_changed.emit(i))
		e.add_child(b)
		_squads.append(b)
	_people.bbcode_enabled = true
	_people.fit_content = true
	_people.scroll_active = false
	_box.add_child(_people)

func set_room(on: bool, is_host := true, code := "") -> void:
	room = on
	host = is_host
	_again.visible = false
	_box.visible = on
	_code.text = code
	_title.text = "Sala com amigos" if on else "Partida"
	for c in _rules:
		if c is HSlider:
			c.editable = not on or is_host
		else:
			c.set("disabled", on and not is_host)
	_go.text = "Jogar" if not on else ("Começar" if is_host else "Aguardando quem criou")
	_go.disabled = on and not is_host
	_teams()

func offer_repeat() -> void:
	_again.visible = true

## Volta os controles para as regras de uma partida já jogada.
func restore(c: Dictionary) -> void:
	_quiet = true
	for k in _ctl:
		if c.has(k):
			cfg[k] = c[k]
			_ctl[k].call(c[k])
	_quiet = false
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
	for p in people:
		_count[int(people[p].team)].append(people[p].cls)
	_crew = people
	_me = me
	_wait = running and not host
	if people.has(me):
		team = int(people[me].team)
		if people[me].cls != cfg.cls or team != _man_team:
			_man_team = team
			pick(people[me].cls)
	_teams()

## Quem está em cada esquadrão dos dois times, com os bots que o completam, e as vagas do time de quem joga aqui.
func _show_squads() -> void:
	if not room:
		return
	var head := ""
	var body := ""
	for t in 2:
		head += "[cell expand=1 padding=0,2,14,2][color=#%s][b]Time %s[/b][/color][/cell]" % [Match.COLORS[t].to_html(false), Match.TEAMS[t]]
		var side := []
		for p in _crew:
			var q: Dictionary = _crew[p]
			if int(q.team) == t:
				side.append({"peer": p, "cls": q.cls, "squad": int(q.get("squad", 0))})
		for c in Roster.squad(mini(cfg.allies if t == 0 else cfg.foes, 12 - side.size()), _count[t]):
			side.append({"peer": "", "cls": c})
		var on := Squad.used(side)
		var which := Squad.assign(side)
		var s := ""
		for k in on.size():
			var bots := 0
			s += "[color=#6fdc8c]%s[/color]\n" % Squad.NAMES[on[k]]
			for i in side.size():
				if which[i] != k:
					continue
				if side[i].peer == "":
					bots += 1
				else:
					s += "  %s (%s)%s\n" % [_crew[side[i].peer].nick, Roster.CLASSES[side[i].cls].title, "  você" if side[i].peer == _me else ""]
			if bots > 0:
				s += "  [color=#9aa7b2]%d bot%s[/color]\n" % [bots, "s" if bots > 1 else ""]
		body += "[cell expand=1 padding=0,2,14,2]%s[/cell]" % (s.strip_edges(false) if s != "" else "ninguém")
	_people.text = "[table=2]" + head + body + "[/table]" + ("\n[color=#9aa7b2]Partida em andamento. Você entra na próxima.[/color]" if _wait else "")
	if not _crew.has(_me):
		return
	var n := [0, 0, 0]
	for p in _crew:
		if int(_crew[p].team) == int(_crew[_me].team):
			n[int(_crew[p].get("squad", 0))] += 1
	for i in _squads.size():
		var mine: bool = int(_crew[_me].get("squad", 0)) == i
		_squads[i].text = "%s %d/%d" % [Squad.NAMES[i], n[i], Squad.SIZE]
		_squads[i].set_pressed_no_signal(mine)
		_squads[i].disabled = n[i] >= Squad.SIZE and not mine

const AGAIN := "Mesmo mapa e mesmas regras. Os bots são sorteados de novo."
const REAL := "\nCada bot tem a sua habilidade, de fraco a muito bom. Um ou dois por time são highlanders: gritam \"não pegou, hein!\" e só caem com 3 tiros em 2 s."

func _teams() -> void:
	_fill_teams()
	_comp.text += REAL
	_show_squads()

func _fill_teams() -> void:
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
	_vp2.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	if is_visible_in_tree():
		_man.rotation.y = PI + 0.45 + sin(Time.get_ticks_msec() * 0.0004) * 1.1
		_pivot.rotation.y = -PI / 2 + sin(Time.get_ticks_msec() * 0.0005) * 0.7
