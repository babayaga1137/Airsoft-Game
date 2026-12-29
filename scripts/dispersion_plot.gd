class_name DispersionPlot
extends Control
## Impactos do Monte Carlo no plano do alvo, vistos pelo atirador.

var lab: Lab

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("15191d"))
	var font := get_theme_default_font()
	var sets := lab.scenarios.filter(func(s: Scenario) -> bool: return s.mc != null and (s.shown or s == lab.cur) and not s.mc.hits.is_empty())
	if sets.is_empty():
		draw_string(font, Vector2(0, size.y * 0.5), "Rode uma série para ver os impactos", HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, Color(1, 1, 1, 0.5))
		return
	var ref: MonteCarlo.Result = lab.cur.mc if lab.cur.mc and not lab.cur.mc.hits.is_empty() else sets[0].mc
	var half := lab.target_cm * 0.0075
	for s: Scenario in sets:
		half = maxf(half, (s.mc.mean - ref.mean).length() + s.mc.r50 * 3.2)
	var c := size * 0.5
	var k := minf(size.x, size.y) * 0.5 / half
	var st := LabChart.nice(half / 2.5)
	var g := st
	while g < half * 1.5:
		for q in [g, -g]:
			draw_line(Vector2(c.x + q * k, 0), Vector2(c.x + q * k, size.y), Color(1, 1, 1, 0.05))
			draw_line(Vector2(0, c.y + q * k), Vector2(size.x, c.y + q * k), Color(1, 1, 1, 0.05))
		g += st
	draw_line(Vector2(c.x, 0), Vector2(c.x, size.y), Color(1, 1, 1, 0.14))
	draw_line(Vector2(0, c.y), Vector2(size.x, c.y), Color(1, 1, 1, 0.14))
	for s: Scenario in sets:
		for h in s.mc.hits:
			var p := (h - ref.mean) * k
			draw_circle(c + Vector2(p.x, -p.y), 2.2, Color(s.color, 0.65))
		var m := (s.mc.mean - ref.mean) * k
		draw_arc(c + Vector2(m.x, -m.y), s.mc.r50 * k, 0, TAU, 48, s.color, 1.6, true)
	draw_arc(c, lab.target_cm * 0.005 * k, 0, TAU, 64, Color.WHITE, 1.2, true)
	draw_string(font, Vector2(6, size.y - 6), "grade de %s cm; branco: alvo; círculo colorido: R50" % LabChart.fmt(st * 100, 1.0 if st >= 0.01 else 0.1), HORIZONTAL_ALIGNMENT_LEFT, size.x - 8, 12, Color(1, 1, 1, 0.55))
