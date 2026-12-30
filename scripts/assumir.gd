class_name TakeBot
extends Control
## Eliminação: quem foi eliminado escolhe um bot de pé do próprio time e passa a jogar no lugar dele.
## A e D (ou setas) escolhem, Espaço assume; no toque, os três quadros.

signal turn(step: int)
signal take

const H := 62.0
const SIDE := 74.0
const MID := 400.0
const GAP := 8.0
var game: Match
var player: Player
var bot: Node3D                  ## o escolhido
var touch := false

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false

func _process(_dt: float) -> void:
	if visible:
		queue_redraw()

## 0: anterior; 1: assumir; 2: próximo.
func card(i: int) -> Rect2:
	var x := (size.x - MID) * 0.5
	var y := size.y - 142.0 - H          # logo acima da faixa da killcam
	return [Rect2(x - GAP - SIDE, y, SIDE, H), Rect2(x, y, MID, H), Rect2(x + MID + GAP, y, SIDE, H)][i]

func _input(ev: InputEvent) -> void:
	if not visible:
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.physical_keycode:
			KEY_A, KEY_LEFT: _do(0)
			KEY_D, KEY_RIGHT: _do(2)
			KEY_SPACE: _do(1)
		return
	var tap: bool = ev is InputEventScreenTouch and ev.pressed
	var click: bool = ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	if not tap and not click:
		return
	var at: Vector2 = make_input_local(ev).position
	for i in 3:
		if card(i).grow(GAP * 0.5).has_point(at):
			_do(i)
			return

func _do(i: int) -> void:
	get_viewport().set_input_as_handled()      # senão o mesmo Espaço já faria a pessoa pular
	if i == 1:
		take.emit()
	else:
		turn.emit(i - 1)

func _draw() -> void:
	if not is_instance_valid(game) or not is_instance_valid(bot):
		return
	var font := get_theme_default_font()
	for i in 3:
		var r := card(i)
		draw_rect(r, Color(0.09, 0.25, 0.30, 0.92) if i == 1 else Color(0.06, 0.07, 0.08, 0.80))
		draw_rect(r, Color("22c3e6") if i == 1 else Color("4a5a66"), false, 2.0)
	var many := game.takeable(player).size()
	for i: int in [0, 2]:
		var r := card(i)
		var ink := Color.WHITE if many > 1 else Color("7d868d")
		var c := r.get_center() - Vector2(0, 0 if touch else 8)
		var d := -9.0 if i == 0 else 9.0
		draw_colored_polygon(PackedVector2Array([c + Vector2(d, 0), c + Vector2(-d * 0.6, -10), c + Vector2(-d * 0.6, 10)]), ink)
		if not touch:
			draw_string(font, r.position + Vector2(0, 53), "A" if i == 0 else "D", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, ink)
	var m := card(1)
	var q := game.squads[bot.team].cell_of(bot)
	draw_string(font, m.position + Vector2(0, 28), ("Toque para assumir %s" if touch else "Espaço: assumir %s") % bot.nick, HORIZONTAL_ALIGNMENT_CENTER, m.size.x, 20, Color.WHITE)
	draw_string(font, m.position + Vector2(0, 50), "%s, %s%s" % [Roster.CLASSES[bot.cls].title, Roster.CLASSES[bot.cls].gun, ", esquadrão %s" % q.name if q else ""], HORIZONTAL_ALIGNMENT_CENTER, m.size.x, 14, Color("b9c3cb"))
