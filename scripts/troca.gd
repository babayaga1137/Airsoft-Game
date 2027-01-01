class_name ClassPick
extends Control
## Eliminado: escolhe a classe com que volta. Teclas 1 a 4, toque ou clique. Quem não mexe volta com a mesma.

signal pick(cls: String)

const CARD := Vector2(150, 72)
const GAP := 8.0
var game: Match
var player: Player
var touch := false

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false

func _process(_dt: float) -> void:
	if visible:
		queue_redraw()

func card(i: int) -> Rect2:
	var n := Roster.ORDER.size()
	var w := CARD.x * n + GAP * (n - 1)
	return Rect2(Vector2((size.x - w) * 0.5 + i * (CARD.x + GAP), size.y - 142.0 - CARD.y), CARD)      # logo acima da faixa da killcam

func _input(ev: InputEvent) -> void:
	if not visible:
		return
	var tap: bool = ev is InputEventScreenTouch and ev.pressed
	var click: bool = ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	if not tap and not click:
		return
	var at: Vector2 = make_input_local(ev).position
	for i in Roster.ORDER.size():
		if card(i).grow(GAP * 0.5).has_point(at):
			get_viewport().set_input_as_handled()
			pick.emit(Roster.ORDER[i])
			return

func _draw() -> void:
	if not is_instance_valid(game) or not is_instance_valid(player):
		return
	var font := get_theme_default_font()
	var now := game.next_class(player)
	var a := card(0)
	var all := Rect2(a.position - Vector2(10, 30), Vector2(card(Roster.ORDER.size() - 1).end.x - a.position.x + 20, CARD.y + 40))
	draw_rect(all, Color(0.06, 0.07, 0.08, 0.80))
	draw_string(font, all.position + Vector2(0, 21), "Voltar com a classe: %s" % ("toque para trocar" if touch else "teclas 1 a 4"), HORIZONTAL_ALIGNMENT_CENTER, all.size.x, 15, Color.WHITE)
	for i in Roster.ORDER.size():
		var c: String = Roster.ORDER[i]
		var inf: Dictionary = Roster.CLASSES[c]
		var r := card(i)
		var on := c == now
		var free := game.class_free(player, c)
		draw_rect(r, Color("17414d") if on else Color("262d34"))
		draw_rect(r, Color("22c3e6") if on else Color("4a5a66"), false, 2.0)
		var ink := Color.WHITE if free else Color("7d868d")
		draw_string(font, r.position + Vector2(0, 27), inf.title if touch else "%d  %s" % [i + 1, inf.title], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, ink)
		draw_string(font, r.position + Vector2(0, 46), Roster.info(Parts.primary(c)).gun, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, ink)
		draw_string(font, r.position + Vector2(0, 64), "volta com esta" if on else ("" if free else "já tem no time"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, Color("22c3e6") if on else ink)
