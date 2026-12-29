class_name HopSim
extends Control
## Simulação do voo na tela do hop-up: perfil (altura) em cima, desvio lateral embaixo,
## com a mesma escala de distância. Uma BB percorre a curva em tempo real.

const NOW := Color("ff8a2a")
const REF := Color("9aa7b2")
const INK := Color(1, 1, 1, 0.72)
const GRID := Color(1, 1, 1, 0.08)
const BAND := 0.20               ## m acima ou abaixo da mira que ainda acerta o tronco
const L := 58.0                  ## margens
const R := 14.0
const SIDE_H := 78.0             ## altura do gráfico de desvio

var cur: Solver.Traj
var ref: Solver.Traj
var eye := 1.6
var mass := 2.5e-4
var _t := 0.0
var _xm := 80.0
var _ym := 2.4
var _dm := 0.5

func show_traj(a: Solver.Traj, b: Solver.Traj, e: float, m: float) -> void:
	cur = a
	ref = b
	eye = e
	mass = m
	var far := maxf(maxf(a.land, b.land), 40.0)
	_xm = ceilf((far + 2.0) / 10.0) * 10.0
	var top := 0.4
	for t: Solver.Traj in [a, b]:
		for y in t.y:
			top = maxf(top, y + 0.15)
	_ym = eye + top
	var d := 0.0
	for x in a.x:
		d = maxf(d, absf(x))
	_dm = maxf(0.5, ceilf(d * 1.1 * 2.0) / 2.0)
	queue_redraw()

func _process(dt: float) -> void:
	if not is_visible_in_tree() or cur == null or cur.t.is_empty():
		return
	_t += dt
	if _t > cur.t[-1] + 0.8:       # pausa curta no chão e sai outra
		_t = 0.0
	queue_redraw()

func _x(d: float) -> float:
	return L + (size.x - L - R) * d / _xm

func _y(h: float) -> float:
	var top := 8.0
	var bot := size.y - SIDE_H - 48.0
	return bot - (bot - top) * h / _ym

func _s(d: float) -> float:
	return size.y - 22.0 - SIDE_H * 0.5 + SIDE_H * 0.5 * d / _dm

func _text(p: Vector2, t: String, c := INK, fs := 13, al := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string(get_theme_default_font(), p, t, al, w, fs, c)

func _profile(t: Solver.Traj) -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in t.y.size():
		o.append(Vector2(_x(i), _y(t.y[i] + eye)))
	if t.land > t.y.size() - 1:
		o.append(Vector2(_x(t.land), _y(0.0)))
	return o

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("14181c"))
	if cur == null or cur.y.size() < 2:
		return
	# grade e eixos
	for d in range(0, int(_xm) + 1, 10):
		draw_line(Vector2(_x(d), _y(_ym)), Vector2(_x(d), _y(0)), GRID)
		draw_line(Vector2(_x(d), _s(-_dm)), Vector2(_x(d), _s(_dm)), GRID)
		_text(Vector2(_x(d) - 20, size.y - 5), "%d m" % d if d else "0", INK, 13, HORIZONTAL_ALIGNMENT_CENTER, 40)
	for i in int(_ym * 2.0) + 1:
		var h := i * 0.5
		draw_line(Vector2(_x(0), _y(h)), Vector2(_x(_xm), _y(h)), GRID)
		_text(Vector2(0, _y(h) + 5), "%.1f m" % h, INK, 13, HORIZONTAL_ALIGNMENT_RIGHT, L - 8)
	draw_line(Vector2(_x(0), _y(0)), Vector2(_x(_xm), _y(0)), Color("8a7a5c"), 2.0)
	_text(Vector2(_x(0) + 6, _y(0) - 6), "solo plano")
	# faixa em que mirar no centro acerta
	draw_rect(Rect2(Vector2(_x(0), _y(eye + BAND)), Vector2(_x(_xm) - _x(0), _y(eye - BAND) - _y(eye + BAND))), Color(1, 1, 1, 0.07))
	draw_dashed_line(Vector2(_x(0), _y(eye)), Vector2(_x(_xm), _y(eye)), Color(1, 1, 1, 0.5), 1.0, 6.0)
	_text(Vector2(_x(_xm) - 206, _y(eye + BAND) - 5), "linha da mira, faixa de ±20 cm", INK, 13, HORIZONTAL_ALIGNMENT_RIGHT, 200)
	# curvas
	var g := _profile(ref)
	for i in range(0, g.size() - 1, 2):
		draw_line(g[i], g[i + 1], REF, 2.0, true)
	draw_polyline(_profile(cur), NOW, 2.5, true)
	var land := Vector2(_x(cur.land), _y(0))
	if cur.land > 0.0:
		draw_circle(land, 5.0, NOW)
	# desvio lateral
	draw_line(Vector2(_x(0), _s(0)), Vector2(_x(_xm), _s(0)), Color(1, 1, 1, 0.35))
	var p := PackedVector2Array()
	for i in cur.x.size():
		p.append(Vector2(_x(i), _s(cur.x[i])))
	draw_polyline(p, NOW, 2.5, true)
	_text(Vector2(_x(0) + 6, _s(-_dm) - 5), "Desvio lateral, visto de cima")
	for q in [[-_dm, "esq."], [_dm, "dir."]]:
		_text(Vector2(0, _s(q[0]) + (12 if q[0] < 0 else 2)), "%.1f %s" % [_dm, q[1]], INK, 12, HORIZONTAL_ALIGNMENT_RIGHT, L - 8)
	# legenda
	var y := _y(0) + 17.0
	draw_line(Vector2(size.x - 330, y - 4), Vector2(size.x - 308, y - 4), NOW, 2.5)
	_text(Vector2(size.x - 302, y), "ajuste atual")
	for k in 3:
		draw_line(Vector2(size.x - 200 + k * 9, y - 4), Vector2(size.x - 195 + k * 9, y - 4), REF, 2.0)
	_text(Vector2(size.x - 168, y), "hop de fábrica")
	# BB em voo
	var n := cur.t.size() - 1
	var i := 0
	while i < n and cur.t[i + 1] < _t:
		i += 1
	var f := 0.0 if i >= n else clampf((_t - cur.t[i]) / maxf(cur.t[i + 1] - cur.t[i], 1e-6), 0.0, 1.0)
	var j := mini(i + 1, n)
	var a := Vector2(_x(lerpf(i, j, f)), _y(lerpf(cur.y[i], cur.y[j], f) + eye))
	if i >= n and cur.land > 0.0:
		a = land
	for q: Vector2 in [a, Vector2(a.x, _s(lerpf(cur.x[i], cur.x[j], f)))]:
		draw_circle(q, 7.0, Color("14181c"))
		draw_circle(q, 5.0, Color.WHITE)
	_hover()

## Valores na distância apontada pelo cursor (ou pelo dedo).
func _hover() -> void:
	var m := get_local_mouse_position()
	if not Rect2(Vector2.ZERO, size).has_point(m):
		return
	var d := clampi(roundi((m.x - L) / (size.x - L - R) * _xm), 0, cur.y.size() - 1)
	draw_line(Vector2(_x(d), _y(_ym)), Vector2(_x(d), _s(_dm)), Color(1, 1, 1, 0.45))
	draw_circle(Vector2(_x(d), _y(cur.y[d] + eye)), 4.0, NOW)
	var s := ["%d m, %.2f s" % [d, cur.t[d]], "%s da mira" % side(cur.y[d], "acima", "abaixo"),
		"%s" % side(cur.x[d], "à direita", "à esquerda"), "%.0f m/s, %.2f J" % [cur.v[d], 0.5 * mass * cur.v[d] * cur.v[d]]]
	# embaixo e atrás do cursor: ali a curva já passou, mais alta
	var box := Rect2(_x(d) - 174, _y(0) - 90, 162, 82)
	if box.position.x < L:
		box.position.x = _x(d) + 12
	draw_rect(box, Color(0.17, 0.20, 0.23, 0.96))
	for i in s.size():
		_text(box.position + Vector2(10, 19 + i * 18), s[i], Color.WHITE if i == 0 else Color("d5dde4"))

static func side(v: float, pos: String, neg: String) -> String:
	var c := roundi(v * 100.0)
	return "0 cm" if c == 0 else "%d cm %s" % [absi(c), pos if c > 0 else neg]

## Até que distância a BB fica dentro da faixa de ±20 cm da mira, sem sair dela antes.
static func flat(t: Solver.Traj) -> int:
	var n := 0
	for i in t.y.size():
		if absf(t.y[i]) > BAND:
			break
		n = i
	return n
