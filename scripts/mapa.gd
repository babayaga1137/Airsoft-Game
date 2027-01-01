class_name MapPanel
extends Control
## Mapa inteiro da partida (M). Parado, com o seu spawn embaixo. Aqui se chama a caixa de suprimentos (Caixa)
## e se monta a FOB (Fob).
## A partida segue enquanto ele está aberto.

signal closed
signal call_at(p: Vector2)
signal fob_at(p: Vector2)

const SIDE := 262.0              ## largura da coluna da direita
const INK := Color("d5dde4")
const DIM := Color("9aa7b2")
const HOT := Color("ff8a2a")
const KIND := {"folhas": Color("4a4027"), "grama": Color("3f5229"), "terra": Color("54452f"), "brita": Color("5b5850"), "madeira": Color("6b5638"), "metal": Color("5c646a"), "concreto": Color("66665f")}

var game: Match
var player: Player
var touch := false
var mark := Vector3.INF          ## onde a caixa pousaria
var camp := Vector3.INF          ## onde a FOB ficaria
var _ask := Button.new()
var _build := Button.new()
var _far := ""                   ## por que a FOB não cabe no lugar apontado
var _exit := Button.new()
var _land := Control.new()       ## o que não muda na partida: desenhado uma vez
var _tex: ImageTexture
var _of: Match                   ## partida do terreno já pintado
var _note := ""
var _note_t := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false
	_land.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_land.mouse_filter = MOUSE_FILTER_IGNORE
	_land.show_behind_parent = true
	_land.draw.connect(_draw_land)
	add_child(_land)
	for b: Button in [_ask, _build, _exit]:
		b.focus_mode = FOCUS_NONE
		add_child(b)
	var on := StyleBoxFlat.new()
	on.bg_color = Color("c4601a")
	on.set_corner_radius_all(4)
	for st in ["normal", "hover"]:
		_ask.add_theme_stylebox_override(st, on)
		_build.add_theme_stylebox_override(st, on)
	_ask.text = "Chamar a caixa aqui"
	_ask.pressed.connect(func() -> void:
		if mark != Vector3.INF:
			call_at.emit(Vector2(mark.x, mark.z)))
	_build.text = "Montar a FOB aqui"
	_build.pressed.connect(func() -> void:
		if camp != Vector3.INF:
			fob_at.emit(Vector2(camp.x, camp.z)))
	_exit.pressed.connect(func() -> void: closed.emit())
	resized.connect(_land.queue_redraw)

func open(g: Match, p: Player) -> void:
	game = g
	player = p
	mark = Vector3.INF
	camp = Vector3.INF
	_far = ""
	_note = ""
	_exit.text = "Fechar" if touch else "Fechar (M)"
	if _of != g:
		_of = g
		_paint()
	_land.queue_redraw()
	visible = true

func say(t: String) -> void:
	_note = t
	_note_t = 4.0

# ---------- medidas ----------
func area() -> Rect2:
	var s := minf(size.y - 36.0, size.x - SIDE - 56.0)
	return Rect2(Vector2((size.x - s - SIDE - 20.0) * 0.5, (size.y - s) * 0.5), Vector2(s, s))

func _k() -> float:
	return area().size.x * 0.5 / game.world.half

## O spawn do próprio time fica embaixo.
func _sg() -> float:
	return -1.0 if game.base(player.team).y < 0.0 else 1.0

func at(p: Vector2) -> Vector2:
	return area().get_center() + p * _sg() * _k()

func from(s: Vector2) -> Vector2:
	return (s - area().get_center()) * _sg() / _k()

func _process(dt: float) -> void:
	if not visible or not is_instance_valid(game) or not is_instance_valid(player):
		return
	_note_t -= dt
	if game.crate_wait(player.team) > 0.0:
		mark = Vector3.INF
	if game.fob_wait(player.team) > 0.0:
		camp = Vector3.INF
		_far = ""
	var a := area()
	var x := a.end.x + 20.0
	_ask.visible = mark != Vector3.INF and game.crate_wait(player.team) <= 0.0
	_ask.position = Vector2(x, a.position.y + 142.0)
	_ask.size = Vector2(SIDE, 42)
	_build.visible = camp != Vector3.INF
	_build.position = Vector2(x, a.position.y + 296.0)
	_build.size = Vector2(SIDE, 42)
	_exit.position = Vector2(x, a.end.y - 46.0)
	_exit.size = Vector2(SIDE, 46)
	queue_redraw()

func _gui_input(ev: InputEvent) -> void:
	accept_event()
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or not area().has_point(ev.position):
		return
	pick(from(ev.position))

## Escolhe o lugar: mostra onde a caixa pousa e a FOB fica de fato, a céu aberto e no chão.
func pick(p: Vector2) -> void:
	if game.comes_back() and game.fob_wait(player.team) <= 0.0:
		var f := game.fob_spot(player.team, p)
		camp = f.get("p", Vector3.INF)
		_far = f.get("why", "")
	if game.crate_wait(player.team) > 0.0:
		return
	var q := game.crate_spot(player.team, p)
	mark = q.get("p", Vector3.INF)
	_note = ""
	if q.has("why"):
		say(q.why)

# ---------- terreno ----------
func _paint() -> void:
	const N := 220
	var w := game.world
	var img := Image.create(N, N, false, Image.FORMAT_RGB8)
	var st := w.half * 2.0 / N
	var hs := PackedFloat32Array()
	hs.resize(N * N)
	for j in N:
		for i in N:
			hs[j * N + i] = w.height(-w.half + (i + 0.5) * st, -w.half + (j + 0.5) * st)
	for j in N:
		for i in N:
			var h := hs[j * N + i]
			var dx := hs[j * N + mini(i + 1, N - 1)] - h
			var dy := hs[mini(j + 1, N - 1) * N + i] - h
			var c: Color = KIND.get(w.ground_kind(Vector2(-w.half + (i + 0.5) * st, -w.half + (j + 0.5) * st)), KIND.terra)
			var l := clampf((dx + dy) / st * 0.35, -0.28, 0.28)      # relevo: luz de um lado só
			img.set_pixel(i, j, c.lightened(l) if l > 0.0 else c.darkened(-l))
	_tex = ImageTexture.create_from_image(img)

func _draw_land() -> void:
	if not is_instance_valid(game) or _tex == null:
		return
	var d := _land
	d.draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.04, 0.05, 0.72))
	var a := area()
	d.draw_rect(Rect2(a.position - Vector2.ONE * 8, a.size + Vector2(SIDE + 36, 16)), Color(0.075, 0.09, 0.10, 0.97))
	d.draw_set_transform(a.get_center(), PI if _sg() < 0.0 else 0.0)
	d.draw_texture_rect(_tex, Rect2(-a.size * 0.5, a.size), false)
	d.draw_set_transform(Vector2.ZERO)
	var k := _k()
	for b: Build in game.world.builds:       # trincheiras
		for i in b.path.size() - 1:
			d.draw_line(at(b.to_world(b.path[i])), at(b.to_world(b.path[i + 1])), Color(0.86, 0.68, 0.44, 0.8), maxf(2.0, 1.8 * k))
	for o in game.nav.covers:
		if o.has("half"):
			var e: Vector2 = o.n.orthogonal() * o.half.x
			d.draw_line(at(o.c + e), at(o.c - e), Color(1, 1, 1, 0.45), maxf(1.5, o.half.y * 2.0 * k))
		elif o.r > 0.0:                      # tronco
			d.draw_circle(at(o.c), maxf(1.3, 1.1 * k), Color(0.12, 0.2, 0.08, 0.75))
	for o in game.nav.walls:
		var x: Vector2 = o.n.orthogonal() * o.half.x
		var y: Vector2 = o.n * o.half.y
		if minf(o.half.x, o.half.y) > 0.6:
			d.draw_colored_polygon(PackedVector2Array([at(o.c + x + y), at(o.c + x - y), at(o.c - x - y), at(o.c - x + y)]), Color(0.82, 0.82, 0.8, 0.55))
		else:
			var v := x if o.half.x > o.half.y else y
			d.draw_line(at(o.c + v), at(o.c - v), Color(1, 1, 1, 0.8), 2.0)
	for t in 2:
		var c := Match.COLORS[t]
		var ring := PackedVector2Array()
		for i in 48:
			ring.append(at(game.base(t)) + Vector2.from_angle(i * TAU / 48.0) * World.ZONE_R * k)
		for part in Geometry2D.intersect_polygons(ring, PackedVector2Array([a.position, Vector2(a.end.x, a.position.y), a.end, Vector2(a.position.x, a.end.y)])):
			d.draw_colored_polygon(part, Color(c, 0.16))
			d.draw_polyline(part + PackedVector2Array([part[0]]), Color(c, 0.8), 2.0, true)
	d.draw_rect(a, Color(1, 1, 1, 0.3), false, 2.0)

# ---------- o que muda ----------
func _text(p: Vector2, s: String, fs: int, col := INK, w := -1.0, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var f := get_theme_default_font()
	draw_string_outline(f, p, s, al, w, fs, 5, Color(0, 0, 0, 0.8))
	draw_string(f, p, s, al, w, fs, col)

func _center(p: Vector2, s: String, fs: int, col := Color.WHITE) -> void:
	_text(p - Vector2(80, 0), s, fs, col, 160.0, HORIZONTAL_ALIGNMENT_CENTER)

static func clock_text(s: float) -> String:
	var n := ceili(s)
	return "%d:%02d" % [n / 60, n % 60]

## Caixa no mapa e no minimapa, com paraquedas enquanto desce.
static func icon(c: CanvasItem, s: Vector2, r: float, col: Color, down: bool) -> void:
	c.draw_rect(Rect2(s - Vector2(r, r * 0.75), Vector2(r * 2.0, r * 1.5)).grow(1.5), Color(0, 0, 0, 0.7))
	c.draw_rect(Rect2(s - Vector2(r, r * 0.75), Vector2(r * 2.0, r * 1.5)), Color("c79a5b"))
	c.draw_rect(Rect2(s - Vector2(r * 0.25, r * 0.75), Vector2(r * 0.5, r * 1.5)), col)
	if not down:
		var top := s - Vector2(0, r * 2.0)
		c.draw_line(s - Vector2(r, r * 0.75), top - Vector2(r * 1.5, 0), Color.WHITE, 1.0)
		c.draw_line(s - Vector2(-r, r * 0.75), top + Vector2(r * 1.5, 0), Color.WHITE, 1.0)
		c.draw_arc(top, r * 1.5, PI, TAU, 14, Color(0, 0, 0, 0.6), 5.0, true)
		c.draw_arc(top, r * 1.5, PI, TAU, 14, Color.WHITE, 3.0, true)

func _draw() -> void:
	if not is_instance_valid(game) or not is_instance_valid(player):
		return
	var k := _k()
	var me := player.team
	var team := Match.COLORS[me]
	for t in 2:
		_center(at(game.base(t) * (1.0 - World.ZONE_R * 0.7 / game.base(t).length())) + Vector2(0, 5), "Seu spawn" if t == me else "Spawn adversário", 13)
	if game.hot:
		for t in game.hot.count():
			var col := game.hot.tint(t)
			draw_circle(at(game.hot.at[t]), game.hot.radius * k, Color(col, 0.14))
			draw_arc(at(game.hot.at[t]), game.hot.radius * k, 0, TAU, 60, col, 2.0, true)
			_center(at(game.hot.at[t]), "Zona" if game.hot.single else ("Sua Hot Zone" if t == me else "Hot Zone deles"), 12)
	var atk := game.front(me) if game.mode == "sequencia" else -1
	var dfd := game.front(1 - me) if game.mode == "sequencia" else -1
	if game.mode == "sequencia":
		for i in game.flags.size() - 1:
			draw_dashed_line(at(game.flags[i].pos), at(game.flags[i + 1].pos), Color(1, 1, 1, 0.7), 2.0, 8.0)
	for f in game.flags:
		var s := at(f.pos)
		if atk >= 0 and f == game.flags[atk]:
			_center(s - Vector2(0, 25), "Ataque", 13, HOT)
		elif dfd >= 0 and f == game.flags[dfd] and f.owner == me:
			_center(s - Vector2(0, 25), "Defenda", 13)
		var c: Color = Match.COLORS[f.owner] if f.owner >= 0 else Color("5b6168")
		draw_arc(s, game.world.flag_r * k, 0, TAU, 40, Color(c.lightened(0.3), 0.9), 2.0, true)
		draw_rect(Rect2(s - Vector2(11, 11), Vector2(22, 22)), c)
		draw_rect(Rect2(s - Vector2(11, 11), Vector2(22, 22)), Color(0, 0, 0, 0.6), false, 1.5)
		_center(s + Vector2(0, 6), f.id, 16)
		_center(s + Vector2(0, 28), f.name, 12)
	if game.maleta and game.bip_at != Vector2.INF:
		var s := at(game.bip_at)
		draw_rect(Rect2(s - Vector2(8, 5), Vector2(16, 11)), HOT)
		draw_rect(Rect2(s - Vector2(8, 5), Vector2(16, 11)), Color.BLACK, false, 1.5)
		_center(s + Vector2(0, 22), "Maleta", 12)
	var q := game.squads[me]
	var cell := q.cell_of(player)
	for u in q.units:
		if u == player or u.gone or not (u.alive or u.down):
			continue
		var s := at(u.p2())
		var c := Hud.RED if u.down else (Hud.MATE.darkened(0.35) if cell and u in cell.men else team)
		draw_circle(s, 9.0, Color(0, 0, 0, 0.6))
		draw_circle(s, 7.5, c)
		_center(s + Vector2(0, 4), "+" if u.down else Roster.CLASSES[u.cls].letter, 11)
	for e in game.enemies_of(me):            # como no minimapa: só com tag ou durante o UAV
		if e.alive and (game.uav_until > game.clock or q.tags.get(e, -1.0) > game.clock):
			var s := at(e.p2())
			draw_colored_polygon(PackedVector2Array([s + Vector2(0, -8), s + Vector2(7, 0), s + Vector2(0, 8), s + Vector2(-7, 0)]), Color(1.0, 0.25, 0.18))
	var own: Caixa = null
	for c: Caixa in game.crates:
		if c.team == me:
			own = c
			icon(self, at(c.p2()), 8.0, team, c.landed)
	if game.comes_back():
		if game.fob_wait(me) <= 0.0:         # até onde dá para montar
			var c := game.fob_anchor(me)
			var ring := PackedVector2Array()
			for i in 97:
				ring.append(at(c.pos + Vector2.from_angle(i * TAU / 96.0) * Fob.RANGE))
			for i in 48:
				if area().has_point(ring[i * 2]) and area().has_point(ring[i * 2 + 1]):
					draw_line(ring[i * 2], ring[i * 2 + 1], Color(team.lightened(0.45), 0.9), 2.0, true)
		if game.fobs[me]:
			Fob.icon(self, at(game.fobs[me].p2()), 9.0, team)
			_center(at(game.fobs[me].p2()) + Vector2(0, 23), "FOB", 12)
		var foe: Fob = game.fobs[1 - me]
		if foe and foe.known:
			Fob.icon(self, at(foe.p2()), 9.0, Match.COLORS[1 - me])
			_center(at(foe.p2()) + Vector2(0, 23), "FOB deles", 12)
	var s0 := at(player.p2())
	var f0 := Vector2(0, -1).rotated(-player.yaw + (PI if _sg() < 0.0 else 0.0))
	draw_circle(s0, 11.0, Color(0, 0, 0, 0.45))
	draw_colored_polygon(PackedVector2Array([s0 + f0 * 11.0, s0 - f0 * 7.0 + f0.orthogonal() * 7.0, s0 - f0 * 7.0 - f0.orthogonal() * 7.0]), Color.WHITE)
	if mark != Vector3.INF:
		var s := at(Vector2(mark.x, mark.z))
		draw_arc(s, 13.0 + 2.0 * sin(Time.get_ticks_msec() * 0.006), 0, TAU, 30, HOT, 3.0, true)
		draw_line(s - Vector2(6, 0), s + Vector2(6, 0), HOT, 2.0)
		draw_line(s - Vector2(0, 6), s + Vector2(0, 6), HOT, 2.0)
	if camp != Vector3.INF:
		var s := at(Vector2(camp.x, camp.z))
		Fob.icon(self, s, 7.0, Color(HOT, 0.9))
		if mark == Vector3.INF:
			draw_arc(s, 13.0 + 2.0 * sin(Time.get_ticks_msec() * 0.006), 0, TAU, 30, HOT, 3.0, true)
	# coluna
	var a := area()
	var x := a.end.x + 20.0
	var y := a.position.y
	_text(Vector2(x, y + 28), "Mapa", 26)
	_text(Vector2(x, y + 62), "Caixa de suprimentos", 18, HOT)
	var wait := game.crate_wait(me)
	var lines := []
	if own and not own.landed:
		lines = ["Descendo. Pousa em %d s" % ceili(own.due() - game.clock), "a %d m de você" % roundi(player.p2().distance_to(own.p2()))]
	elif own:
		lines = ["No chão por mais %s," % clock_text(own.left(game.clock)), "a %d m de você" % roundi(player.p2().distance_to(own.p2()))]
	elif wait <= 0.0:
		lines = ["Pronta para chamar"]
	if wait > 0.0:
		lines.append("Próxima em %s" % clock_text(wait))
	elif mark == Vector3.INF:
		lines += ["%s no lugar onde" % ("Toque" if touch else "Clique"), "ela deve cair"]
	else:
		lines += ["Cai a %d m de você," % roundi(player.p2().distance_to(Vector2(mark.x, mark.z))), "em %d s" % roundi(Caixa.HIGH / Caixa.FALL)]
	for i in lines.size():
		_text(Vector2(x, y + 86 + i * 22), lines[i], 16)
	if game.comes_back():
		_fob_text(x, y + 214.0)
	if _note_t > 0.0:
		draw_multiline_string(get_theme_default_font(), Vector2(x, y + 360), _note, HORIZONTAL_ALIGNMENT_LEFT, SIDE, 15, 3, Color("ffb08a"))
	if size.y > 640.0:
		var z := y + 424.0
		for t in ["Caixa: fique %d s junto dela, sem atirar." % roundi(Caixa.LOAD), "Serve ao time por %d min; uma a cada %d." % [roundi(Caixa.STAY / 60.0), roundi(Caixa.EVERY / 60.0)]] + (["FOB: eliminado, escolha renascer nela.", "Uma por time a cada %d min; a nova" % roundi(Fob.EVERY / 60.0), "substitui a anterior."] if game.comes_back() else []) + ["A partida não para."]:
			_text(Vector2(x, z), t, 13, DIM)
			z += 21.0

func _fob_text(x: float, y: float) -> void:
	var me := player.team
	var f: Fob = game.fobs[me]
	var wait := game.fob_wait(me)
	var a := game.fob_anchor(me)
	var lines := []
	_text(Vector2(x, y), "FOB (base avançada)", 18, HOT)
	if f:
		lines.append("No campo, a %d m: %d de %d" % [roundi(player.p2().distance_to(f.p2())), f.hp, Fob.HITS])
	if wait > 0.0:
		lines.append("Próxima em %s" % clock_text(wait))
	elif camp != Vector3.INF:
		lines.append("A %d m de %s" % [roundi(Vector2(camp.x, camp.z).distance_to(a.pos)), a.name])
	else:
		lines += ["Pronta: a até %d m de %s," % [roundi(Fob.RANGE), a.name], "dentro do círculo tracejado"]
	for i in lines.size():
		_text(Vector2(x, y + 24 + i * 22), lines[i], 16)
	if _far != "" and camp == Vector3.INF:
		draw_multiline_string(get_theme_default_font(), Vector2(x, y + 94), _far, HORIZONTAL_ALIGNMENT_LEFT, SIDE, 15, 2, Color("ffb08a"))
