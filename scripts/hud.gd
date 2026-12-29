class_name Hud
extends Control

var player: Player
var world: World
var bbs: BBManager
var info := Label.new()
var tele := Label.new()
var center := Label.new()
var help := Label.new()
var range_m := -1.0
var msg_t := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for l: Label in [info, tele, center, help]:
		l.add_theme_font_size_override("font_size", 17)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("outline_size", 6)
		l.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(l)
	info.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT, PRESET_MODE_MINSIZE, 18)
	info.grow_vertical = GROW_DIRECTION_BEGIN
	tele.set_anchors_and_offsets_preset(PRESET_TOP_LEFT, PRESET_MODE_MINSIZE, 18)
	center.set_anchors_and_offsets_preset(PRESET_CENTER_TOP, PRESET_MODE_MINSIZE, 150)
	center.grow_horizontal = GROW_DIRECTION_BOTH
	center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_theme_font_size_override("font_size", 26)
	help.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT, PRESET_MODE_MINSIZE, 18)
	help.grow_horizontal = GROW_DIRECTION_BEGIN
	help.text = """WASD mover   Shift correr
C agachar   Z deitar
Botão dir. luneta   Roda zoom
Shift (na luneta) prender o ar
Setas torre 0,1 mrad   0 zera torre
R recarregar   B telêmetro
Tab ajustar réplica, BB e ar
V câmera lenta   T rastro   G seguir BB
PgUp/PgDn alvo de papel   X limpar alvo
F1 ocultar ajuda   Esc menu"""

func say(t: String, dur := 3.0) -> void:
	center.text = t
	msg_t = dur

func _process(dt: float) -> void:
	msg_t -= dt
	if msg_t <= 0.0:
		center.text = ""
	if player == null or not is_instance_valid(player):
		return
	var l := player.load_
	var s := "%s   BB %.2f g   %.2f J   %s\n" % [l.name, l.mass_g, l.energy, player.stance]
	s += "Munição %d/%d%s" % [player.ammo, l.mag, "   recarregando..." if player.reload_t > 0 else ("   ciclando ferrolho" if player.cooldown > 0.05 and l.fire_mode == "ferrolho" else "")]
	s += "   Torre %+.1f / %+.1f mrad   Zero %d m" % [player.click_e, player.click_w, l.zero_dist]
	if range_m > 0:
		s += "   Telêmetro %.1f m" % range_m
	if player.scoped:
		s += "\nZoom %.1fx   Fôlego %s" % [player.zoom, "|".repeat(int(player.breath * 4))]
	info.text = s
	queue_redraw()

func _draw() -> void:
	if player == null or not is_instance_valid(player) or not player.active:
		return
	var c := size * 0.5
	if not player.scoped:
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * 6, c + d * 14, Color(1, 1, 1, 0.6), 1.5)
		return
	var r := size.y * 0.47
	var w := size.length()
	draw_arc(c, r + w * 0.5, 0, TAU, 128, Color.BLACK, w)
	draw_arc(c, r, 0, TAU, 128, Color(0.05, 0.05, 0.05), 5, true)
	# retículo em miliradianos reais (primeiro plano focal)
	var px := size.y * 0.5 / tan(deg_to_rad(player.cam.fov) * 0.5) * 1e-3
	var k := Color(0, 0, 0, 0.9)
	draw_line(c + Vector2(-r, 0), c + Vector2(-0.3 * px, 0), k, 1.2)
	draw_line(c + Vector2(r, 0), c + Vector2(0.3 * px, 0), k, 1.2)
	draw_line(c + Vector2(0, -r), c + Vector2(0, -0.3 * px), k, 1.2)
	draw_line(c + Vector2(0, r), c + Vector2(0, 0.3 * px), k, 1.2)
	draw_circle(c, maxf(1.4, 0.05 * px), Color(0.9, 0.1, 0.05))
	var every := 1 if px > 9 else (5 if px > 2.4 else 10)
	var n := int(r / px)
	var font := get_theme_default_font()
	for i in range(every, n, every):
		var big := i % (5 * every) == 0
		var t := 9.0 if big else 5.0
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var p := c + d * i * px
			var o := Vector2(d.y, d.x) * t
			draw_line(p - o, p + o, k, 1.2)
			if big and d.y >= 0:
				draw_string(font, p + (Vector2(12, 5) if d.y > 0 else Vector2(-5, 24)), str(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, k)
