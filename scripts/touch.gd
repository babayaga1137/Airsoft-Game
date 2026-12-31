class_name TouchPad
extends Control
## Controles de toque: esquerda anda (empurrar até o fim corre), direita olha, botões por cima.

signal act(id: String)

var player: Player
var game: Match
var _own := {}                   ## dedo -> "andar", "olhar" ou o botão
var _from := Vector2.ZERO
var _at := Vector2.ZERO
var _down := {}
const STICK := 78.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

## id -> [centro, raio, texto]
func _buttons() -> Dictionary:
	var w := size.x
	var h := size.y
	var o := {"fogo": [Vector2(w - 125, h - 175), 64.0, "ATIRAR"], "mira": [Vector2(w - 262, h - 118), 46.0, "MIRA"],
		"recarga": [Vector2(w - 62, h - 312), 36.0, "RECAR."], "pula": [Vector2(w - 56, h - 56), 36.0, "PULAR"], "agacha": [Vector2(w - 372, h - 62), 34.0, "AGACHA"], "deita": [Vector2(w - 450, h - 62), 34.0, "DEITA"],
		"esq": [Vector2(64, h - 330), 36.0, "< Q"], "dir": [Vector2(150, h - 330), 36.0, "E >"],
		"menu": [Vector2(w - 262, 42), 30.0, "MENU"]}
	if game:                             # o próprio minimapa abre o mapa
		o.mapa = [Vector2(w - 102, 102), 78.0, "MAPA"]
	if player.optic == "none":
		o.erase("mira")
	if player.down:
		return {"menu": o.menu, "placar": [Vector2(w - 332, 42), 30.0, "PLACAR"]}
	if game and (player.act != 0 or player.care_target() != null):
		if player.tqs > 0:
			o.socorre = [Vector2(w * 0.5 + 62, h - 165), 48.0, "TORNIQ. %d" % player.tqs]
		o.puxa = [Vector2(w * 0.5 - 62, h - 165), 48.0, "PUXAR"]
	if game:
		o.tag = [Vector2(w - 152, h - 302), 36.0, "TAG"]
		if Nade.count(player.cls) > 0:
			o.granada = [Vector2(w - 332, h - 312), 34.0, ("FUM. %d" if Nade.is_smoke(player.cls) else "GRAN. %d") % player.nades]
		if game.holds(player):
			o.solta = [Vector2(w - 420, h - 312), 38.0, "SOLTAR"]
		o.placar = [Vector2(w - 332, 42), 30.0, "PLACAR"]
		o.hop = [Vector2(w - 402, 42), 30.0, "HOP"]
	if player.slots.size() > 1:
		o.arma = [Vector2(w - 242, h - 232), 36.0, "ARMA"]
	if player.scope_on():
		o.mais = [Vector2(w - 345, h - 235), 30.0, "+"]
		o.menos = [Vector2(w - 345, h - 160), 30.0, "-"]
		o.folego = [Vector2(w - 430, h - 160), 34.0, "FÔLEGO"]
	return o

func on() -> bool:
	return player != null and is_instance_valid(player) and player.active and (player.alive or player.down)

func _process(_dt: float) -> void:
	visible = on()
	if not visible:
		release()
	queue_redraw()

func release() -> void:
	if not _own.is_empty() and player and is_instance_valid(player):
		player.t_move = Vector2.ZERO
		player.t_fire = false
		player.t_breath = false
		player.t_care = 0
	_own.clear()
	_down.clear()

func _input(ev: InputEvent) -> void:
	if not on() or not (ev is InputEventScreenTouch or ev is InputEventScreenDrag):
		return
	ev = make_input_local(ev)
	if ev is InputEventScreenTouch:
		if ev.pressed:
			_press(ev.index, ev.position)
		else:
			_lift(ev.index)
	else:
		_drag(ev)
	get_viewport().set_input_as_handled()

func _press(i: int, p: Vector2) -> void:
	var b := _buttons()
	for id in b:
		if p.distance_to(b[id][0]) < b[id][1] * 1.12:
			_own[i] = id
			_down[id] = true
			match id:
				"fogo":
					player.t_fire = true
					player._clicked = true
				"mira": player.scoped = not player.scoped
				"recarga": player._reload()
				"agacha": player.set_stance("agachado")
				"pula": player.jump()
				"deita": player.set_stance("deitado")
				"esq": player.t_lean = 0.0 if player.t_lean < 0.0 else -1.0
				"dir": player.t_lean = 0.0 if player.t_lean > 0.0 else 1.0
				"arma": player.swap(1 - player.slot)
				"granada": player.throw_nade()
				"mais": player._zoom(1.2)
				"menos": player._zoom(1.0 / 1.2)
				"folego": player.t_breath = true
				"socorre": player.t_care = 1
				"puxa": player.t_care = 2
				_: act.emit(id)
			return
	if p.x < size.x * 0.42 and not _own.values().has("andar"):
		_own[i] = "andar"
		_from = p
		_at = p
	else:
		_own[i] = "olhar"

func _lift(i: int) -> void:
	var id: String = _own.get(i, "")
	_own.erase(i)
	_down.erase(id)
	match id:
		"fogo": player.t_fire = false
		"folego": player.t_breath = false
		"socorre", "puxa": player.t_care = 0
		"andar": player.t_move = Vector2.ZERO

func _drag(ev: InputEventScreenDrag) -> void:
	match _own.get(ev.index, ""):
		"andar":
			_at = ev.position
			player.t_move = ((_at - _from) / STICK).limit_length(1.0)
			if (_at - _from).length() > STICK * 1.5:       # o centro acompanha o dedo
				_from = _at - (_at - _from).normalized() * STICK * 1.5
		"olhar", "fogo", "socorre", "puxa":                                   # dá para atirar e corrigir a mira com o mesmo dedo
			player.look(ev.relative * 1.9)

func _draw() -> void:
	if not on():
		return
	var font := get_theme_default_font()
	if _own.values().has("andar"):
		draw_circle(_from, STICK, Color(0, 0, 0, 0.25))
		draw_arc(_from, STICK, 0, TAU, 40, Color(1, 1, 1, 0.35), 2.0, true)
		draw_circle(_from + (_at - _from).limit_length(STICK), 30.0, Color(1, 1, 1, 0.45))
	else:
		var c := Vector2(135, size.y - 150)
		draw_arc(c, STICK, 0, TAU, 40, Color(1, 1, 1, 0.22), 2.0, true)
		draw_circle(c, 28.0, Color(1, 1, 1, 0.16))
	var b := _buttons()
	for id in b:
		if id == "mapa":
			draw_string_outline(font, b[id][0] + Vector2(-60, 80), "MAPA", HORIZONTAL_ALIGNMENT_CENTER, 120, 12, 4, Color(0, 0, 0, 0.8))
			draw_string(font, b[id][0] + Vector2(-60, 80), "MAPA", HORIZONTAL_ALIGNMENT_CENTER, 120, 12, Color.WHITE)
			continue
		var lit: bool = _down.has(id) or id == "mira" and player.scoped or id == "agacha" and player.stance == "agachado" or id == "deita" and player.stance == "deitado" or id == "esq" and player.t_lean < 0.0 or id == "dir" and player.t_lean > 0.0
		draw_circle(b[id][0], b[id][1], Color(0.77, 0.38, 0.10, 0.62) if lit else Color(0.05, 0.07, 0.08, 0.42))
		draw_arc(b[id][0], b[id][1], 0, TAU, 36, Color(1, 1, 1, 0.45), 1.5, true)
		var fs := 17 if id == "fogo" else (24 if b[id][2].length() == 1 else 12)
		draw_string(font, b[id][0] + Vector2(-60, fs * 0.36), b[id][2], HORIZONTAL_ALIGNMENT_CENTER, 120, fs, Color(1, 1, 1, 0.95))
