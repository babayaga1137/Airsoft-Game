class_name LabChart
extends Control
## Gráfico sincronizado com a linha do tempo. Clique ou arraste para mover o tempo.

signal seek(time: float)

var lab: Lab
var pick := OptionButton.new()
var xpick := OptionButton.new()
var _hover := -1.0
const M := Rect2(54, 46, 14, 22)      # margens: esq, topo, dir, base

func setup(l: Lab, key: String) -> void:
	lab = l
	for o: OptionButton in [pick, xpick]:
		o.add_theme_font_size_override("font_size", 13)
		o.focus_mode = FOCUS_NONE
		o.fit_to_longest_item = false
		o.clip_text = true
		o.custom_minimum_size.x = 120
		add_child(o)
		o.item_selected.connect(func(_i: int) -> void: queue_redraw())
	for k in Track.VARS:
		if k in ["dist", "tempo"]:
			continue
		var u: String = Track.VARS[k][1]
		pick.add_item(Track.VARS[k][0] + (" (%s)" % u if u != "" else ""))
		pick.set_item_metadata(pick.item_count - 1, k)
		if k == key:
			pick.select(pick.item_count - 1)
	for k in ["dist", "tempo"]:
		xpick.add_item("x distância (m)" if k == "dist" else "x tempo (s)")
		xpick.set_item_metadata(xpick.item_count - 1, k)
	pick.position = Vector2(6, 3)
	custom_minimum_size = Vector2(260, 130)
	mouse_exited.connect(func() -> void: _hover = -1.0; queue_redraw())
	resized.connect(queue_redraw)
	clip_contents = true

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		_hover = ev.position.x
		queue_redraw()
		if ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_seek(ev.position.x)
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_seek(ev.position.x)

var _x0 := 0.0
var _x1 := 1.0

func _x_to_f(px: float) -> float:
	var tr := lab.cur.track
	var x := lerpf(_x0, _x1, clampf((px - M.position.x) / (size.x - M.position.x - M.size.x), 0, 1))
	if xpick.get_selected_metadata() == "tempo":
		return tr.find(x)
	var f := tr.find_dist(x)
	return f if f >= 0.0 else tr.t.size() - 1.0

func _seek(px: float) -> void:
	if lab.cur.track:
		seek.emit(lab.cur.track.at("tempo", _x_to_f(px)))

static func nice(r: float) -> float:
	if r <= 0.0:
		return 1.0
	var e := pow(10.0, floorf(log(r) / log(10.0)))
	var f := r / e
	return e * (1.0 if f < 1.5 else (2.0 if f < 3.5 else (5.0 if f < 7.5 else 10.0)))

static func fmt(v: float, step := 0.0) -> String:
	if step > 0.0:
		return String.num(v + 0.0, maxi(0, ceili(-log(step) / log(10.0) - 1e-6)))
	var a := absf(v)
	return String.num(v, 0 if a >= 1000 else (1 if a >= 100 else (2 if a >= 1 else 3)))

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("15191d"))
	xpick.size.x = 135
	xpick.position = Vector2(size.x - 141, 3)
	pick.size.x = maxf(100, size.x - 156)
	if lab == null:
		return
	var key: String = pick.get_selected_metadata()
	var xk: String = xpick.get_selected_metadata()
	var sets: Array[Scenario] = []
	for s in lab.scenarios:
		if s.track and (s.shown or s == lab.cur):
			sets.append(s)
	if sets.is_empty():
		return
	var y0 := INF
	var y1 := -INF
	_x0 = 0.0
	_x1 = 0.01
	for s in sets:
		var tr := s.track
		_x1 = maxf(_x1, tr.value(xk, tr.t.size() - 1))
		for i in range(0, tr.t.size(), 3):
			var v := tr.value(key, i)
			y0 = minf(y0, v)
			y1 = maxf(y1, v)
	if key != "altura" and y0 > 0.0 and y0 < y1 * 0.6:
		y0 = 0.0
	var pad := maxf((y1 - y0) * 0.06, maxf(absf(y1), 1e-3) * 0.01)
	y1 += pad
	y0 -= 0.0 if y0 == 0.0 else pad
	var r := Rect2(M.position, size - M.position - M.size)
	var X := func(v: float) -> float: return r.position.x + (v - _x0) / (_x1 - _x0) * r.size.x
	var Y := func(v: float) -> float: return r.end.y - (v - y0) / (y1 - y0) * r.size.y
	var font := get_theme_default_font()
	var dim := Color(1, 1, 1, 0.55)
	var sy := nice((y1 - y0) / maxf(2.0, r.size.y / 34.0))
	var v := ceilf(y0 / sy) * sy
	while v <= y1:
		draw_line(Vector2(r.position.x, Y.call(v)), Vector2(r.end.x, Y.call(v)), Color(1, 1, 1, 0.16 if absf(v) < sy * 0.01 else 0.06))
		draw_string(font, Vector2(2, Y.call(v) + 4), fmt(v, sy), HORIZONTAL_ALIGNMENT_RIGHT, M.position.x - 8, 12, dim)
		v += sy
	var sx := nice(_x1 / maxf(3.0, r.size.x / 70.0))
	v = 0.0
	while v <= _x1:
		draw_line(Vector2(X.call(v), r.position.y), Vector2(X.call(v), r.end.y), Color(1, 1, 1, 0.06))
		draw_string(font, Vector2(X.call(v) - 20, size.y - 6), fmt(v, sx), HORIZONTAL_ALIGNMENT_CENTER, 40, 12, dim)
		v += sx
	for s in sets:
		var tr := s.track
		var pts := PackedVector2Array()
		var st := maxi(1, tr.t.size() / 400)
		for i in range(0, tr.t.size(), st):
			pts.append(Vector2(X.call(tr.value(xk, i)), Y.call(tr.value(key, i))))
		pts.append(Vector2(X.call(tr.value(xk, tr.t.size() - 1)), Y.call(tr.value(key, tr.t.size() - 1))))
		draw_polyline(pts, s.color, 2.4 if s == lab.cur else 1.4, true)
	# cursor da reprodução
	var tr := lab.cur.track
	var f := tr.find(lab.time)
	var cx: float = X.call(tr.at(xk, f))
	draw_line(Vector2(cx, r.position.y), Vector2(cx, r.end.y), Color("22c3e6"), 1.0)
	draw_circle(Vector2(cx, Y.call(tr.at(key, f))), 4.0, Color("22c3e6"))
	if _hover >= r.position.x and _hover <= r.end.x:
		var g := _x_to_f(_hover)
		var p := Vector2(X.call(tr.at(xk, g)), Y.call(tr.at(key, g)))
		draw_line(Vector2(p.x, r.position.y), Vector2(p.x, r.end.y), Color(1, 1, 1, 0.25))
		draw_circle(p, 3.0, Color.WHITE)
		var tx := "%s em %.1f m, %.2f s" % [fmt(tr.at(key, g)), tr.at("dist", g), tr.at("tempo", g)]
		var w := font.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12
		var q := Vector2(clampf(p.x + 10, r.position.x, r.end.x - w), clampf(p.y - 26, r.position.y, r.end.y - 22))
		draw_rect(Rect2(q, Vector2(w, 20)), Color("2a3138"))
		draw_string(font, q + Vector2(6, 15), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
