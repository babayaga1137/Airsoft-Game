class_name Reticle
extends RefCounted
## Retículos, em miliradianos reais. Servem ao jogo (Hud) e à prévia da tela de peças (Armory).

const RING := 9.45               ## raio do anel, mrad: 65 MOA de diâmetro

static func ink(d: Dictionary) -> Color:
	return Color(Parts.INKS[d.cor][1], 0.95)

static func _dot(d: Dictionary) -> float:
	return [1.7, 2.6, 3.8][d.ponto]

## Colimado: fica no eixo da mira. m: pixels por mrad.
static func holo(to: CanvasItem, c: Vector2, m: float, d: Dictionary) -> void:
	var col := ink(d)
	var q := RING * m
	var r := _dot(d)
	match d.ret:
		"anel":
			to.draw_arc(c, q, 0, TAU, 40, Color(col, 0.25), 4.0, true)
			to.draw_arc(c, q, 0, TAU, 40, col, 1.6, true)
			for e: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				to.draw_line(c + e * q, c + e * q * 1.35, col, 1.6)
			to.draw_circle(c, r, col)
		"cruz":
			for e: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				to.draw_line(c + e * q * 0.35, c + e * q, col, r)
			to.draw_circle(c, r * 0.7, col)
		"seta":                       # a ponta é o ponto de impacto
			for s: float in [-1.0, 1.0]:
				to.draw_line(c, c + Vector2(s * 0.45, 0.6) * q, col, r + 0.4, true)
		_:
			to.draw_circle(c, r + 2.0, Color(col, 0.25))
			to.draw_circle(c, r, col)

## Gravado na lente. r: raio da lente na tela; px: pixels por mrad, já com o aumento.
static func scope(to: CanvasItem, c: Vector2, r: float, px: float, d: Dictionary, font: Font) -> void:
	var k := Color(0, 0, 0, 0.9)
	var low: bool = d.mira == "lpvo" and px < 2.4      # LPVO em aumento baixo: a escala ficaria ilegível, sobra o anel
	var gap := r * 0.11 if low else 0.3 * px
	for e: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		to.draw_line(c + e * r, c + e * gap, k, 1.2)
	if low:
		to.draw_arc(c, gap, 0, TAU, 40, ink(d), 1.8, true)
	to.draw_circle(c, maxf(_dot(d) - 0.3, 0.05 * px), ink(d))
	if low:
		return
	var every := 1 if px > 9 else (5 if px > 2.4 else 10)
	for i in range(every, int(r / px), every):
		var big := i % (5 * every) == 0
		var t := 9.0 if big else 5.0
		for e: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var p := c + e * i * px
			var o := Vector2(e.y, e.x) * t
			to.draw_line(p - o, p + o, k, 1.2)
			if big and e.y >= 0:
				to.draw_string(font, p + (Vector2(12, 5) if e.y > 0 else Vector2(-5, 24)), str(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, k)
