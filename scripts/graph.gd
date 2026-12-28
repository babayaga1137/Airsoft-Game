class_name TrajGraph
extends Control
## Gráfico altura x distância, em relação à linha de visada.

var cur: Solver.Traj
var pinned: Solver.Traj
var pinned_name := ""
const X_MAX := 100.0
const Y_TOP := 0.6
const Y_BOT := -1.6

func _p(x: float, y: float) -> Vector2:
	return Vector2(44 + (size.x - 56) * x / X_MAX, 10 + (size.y - 38) * (Y_TOP - y) / (Y_TOP - Y_BOT))

func _curve(t: Solver.Traj, c: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in t.y.size():
		if i > X_MAX or t.y[i] < Y_BOT or t.y[i] > Y_TOP:
			if pts.size() > 1:
				break
			continue
		pts.append(_p(i, t.y[i]))
	if pts.size() > 1:
		draw_polyline(pts, c, w, true)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.09, 0.10, 0.09))
	var f := get_theme_default_font()
	for d in range(0, 101, 10):
		draw_line(_p(d, Y_TOP), _p(d, Y_BOT), Color(1, 1, 1, 0.07))
		draw_string(f, _p(d, Y_BOT) + Vector2(-8, 18), str(d), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.6))
	for i in range(-3, 2):
		var y := i * 0.5
		draw_line(_p(0, y), _p(X_MAX, y), Color(1, 1, 1, 0.45 if i == 0 else 0.07))
		draw_string(f, Vector2(4, _p(0, y).y + 5), "%+d" % (i * 50), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.6))
	if pinned:
		_curve(pinned, Color(0.55, 0.75, 0.95), 2.0)
		draw_string(f, Vector2(54, size.y - 56), "fixada: " + pinned_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.55, 0.75, 0.95))
	if cur:
		_curve(cur, Color(1.0, 0.72, 0.2), 3.0)
	draw_string(f, Vector2(54, size.y - 36), "altura em relação à visada (cm) x distância (m)", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.6))
