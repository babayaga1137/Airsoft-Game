class_name RoomPanel
extends PanelContainer
## Entrada da sala com código.

signal create(nick: String)
signal enter(code: String, nick: String)
signal back

var _nick := LineEdit.new()
var _code := LineEdit.new()
var _msg := Label.new()
var _btns: Array[Button] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_CENTER)
	grow_horizontal = GROW_DIRECTION_BOTH
	grow_vertical = GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("1b2025")
	sb.set_content_margin_all(28)
	sb.set_corner_radius_all(6)
	add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 460
	v.add_theme_constant_override("separation", 12)
	add_child(v)
	_label(v, "Jogar com amigos", 28, Color("ff8a2a"))
	_label(v, "Seu nome")
	_nick.max_length = 16
	_nick.placeholder_text = "Como você aparece no jogo"
	v.add_child(_nick)
	_button(v, "Criar sala", func() -> void:
		_keep()
		create.emit(_nick.text))
	_label(v, "Ou entre com o código")
	var h := HBoxContainer.new()
	v.add_child(h)
	_code.max_length = 5
	_code.placeholder_text = "ABC23"
	_code.size_flags_horizontal = SIZE_EXPAND_FILL
	_code.text_changed.connect(func(t: String) -> void:
		var p := _code.caret_column
		_code.text = t.to_upper()
		_code.caret_column = p)
	_code.text_submitted.connect(func(_t: String) -> void: _join())
	h.add_child(_code)
	_button(h, "Entrar", _join)
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg.custom_minimum_size = Vector2(440, 66)
	v.add_child(_msg)
	_label(v, "O microfone é opcional: sem ele, você joga e ouve os outros. Com ele, fica aberto o tempo todo, no saguão e na partida. Na partida, quem está perto ouve, dos dois times; a voz some a 45 m.", 15, Color("ffb37a")).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(v, "Todos precisam do mesmo arquivo do jogo. Quem cria a sala deve manter a janela visível. A conexão é direta entre os computadores.", 13, Color("9aa7b2")).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button(v, "Voltar", func() -> void: back.emit())
	var c := ConfigFile.new()
	if c.load("user://sala.cfg") == OK:
		_nick.text = str(c.get_value("sala", "nome", ""))
	if not Net.available():
		for i in 2:
			_btns[i].disabled = true
		say("A sala com código funciona na versão de navegador (AirsoftSim.html).")

func _keep() -> void:
	var c := ConfigFile.new()
	c.set_value("sala", "nome", _nick.text)
	c.save("user://sala.cfg")

func _join() -> void:
	if _code.text.strip_edges().length() != 5:
		say("O código tem 5 letras ou números.")
		return
	_keep()
	enter.emit(_code.text.strip_edges(), _nick.text)

func _label(p: Node, t: String, fs := 16, c := Color("d5dde4")) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", c)
	p.add_child(l)
	return l

func _button(p: Node, t: String, f: Callable) -> void:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size.y = 44
	b.pressed.connect(f)
	p.add_child(b)
	_btns.append(b)

func say(t: String) -> void:
	_msg.text = t

func busy(t: String) -> void:
	if Net.available():
		for i in 2:
			_btns[i].disabled = t != ""
		say(t)
