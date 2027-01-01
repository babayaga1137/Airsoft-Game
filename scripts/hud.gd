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
var game: Match
var _lead := -1                  ## de quem é a posse, como já avisado
var _note := ""
var _shut := 0                   ## camadas excluídas da minha Hot Zone, como já avisado
var feed: Array = []             ## [texto, time, segundos restantes]
var top := Label.new()
var perf := Label.new()
var touch := false               ## tela de toque: mapa no alto, embaixo ficam os botões
var covered := false             ## painel do hop-up aberto por cima: esconde a ajuda
var _help_t := 0.0
var _wind_v := Vector2.ZERO
var mic := -1.0                  ## nível do microfone aberto na sala; -1 = sem sala ou sem microfone
var talking := {}                ## unidade -> nível da voz
var board := RichTextLabel.new()
var killcam := {}                ## {who, title, how}: quem acertou, para a câmera de eliminado

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for l: Label in [info, tele, center, help, top]:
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
	top.set_anchors_and_offsets_preset(PRESET_CENTER_TOP, PRESET_MODE_MINSIZE, 14)
	top.grow_horizontal = GROW_DIRECTION_BOTH
	top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_theme_font_size_override("font_size", 20)
	perf.position = Vector2(18, 130)
	perf.visible = false
	add_child(perf)
	board.bbcode_enabled = true
	board.fit_content = true
	board.scroll_active = false
	board.custom_minimum_size = Vector2(860, 0)
	board.set_anchors_and_offsets_preset(PRESET_CENTER)
	board.grow_horizontal = GROW_DIRECTION_BOTH
	board.grow_vertical = GROW_DIRECTION_BOTH
	board.mouse_filter = MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.11, 0.12, 0.93)
	sb.set_content_margin_all(20)
	board.add_theme_stylebox_override("normal", sb)
	board.visible = false
	add_child(board)
	help.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT, PRESET_MODE_MINSIZE, 18)
	help.grow_horizontal = GROW_DIRECTION_BEGIN
	set_help(false)

func set_help(in_match: bool) -> void:
	help.visible = not touch
	_help_t = 14.0 if in_match else 1e9
	help.text = """WASD mover   Shift + W correr, só para a frente (10 s de stamina)
C agachar   Z deitar   Espaço pular (1/4 da stamina)
%s
Roda zoom da luneta
Shift (na luneta) prender o ar
Setas torre 0.1 mrad   0 zera torre
R recarregar   F3 hop-up
""" % ("Esquerdo mira (menos Support)   Direito atira" if Player.swap_buttons else "Direito mira (menos Support)   Esquerdo atira") + ("""1 arma principal   2 pistola (menos Support)
Q e E inclinam o corpo
G granada (Assault) ou fumaça (Support)
B soltar a maleta
No companheiro abatido, segure:
T torniquete   X puxar
Eliminado: 1 a 4 classe da volta, B base, F FOB
Na Eliminação: A e D escolhem um bot, Espaço assume
F tag no adversário   Botão do meio: indicar local
M mapa, caixa de suprimentos e FOB
Tab placar
F1 ajuda   F4 desempenho   Esc menu""" if in_match else """1 a 5 trocar de arma
Tab escolher arma, hop e ar
V câmera lenta   T rastro   G seguir BB
B telêmetro   PgUp/PgDn alvo de papel   X limpar alvo
F1 ocultar ajuda   Esc menu""")

func add_feed(t: String, team: int) -> void:
	feed.append([t, team, 7.0])
	if feed.size() > 6:
		feed.pop_front()

func say(t: String, dur := 3.0) -> void:
	center.text = t
	msg_t = dur

func _process(dt: float) -> void:
	msg_t -= dt
	if _help_t > 0.0 and player and player.active:
		_help_t -= dt
		if _help_t <= 0.0:
			help.visible = false      # some sozinha na partida; F1 mostra de novo
	if perf.visible:
		perf.text = "%d quadros/s   física %.1f ms   desenho %.1f ms   BBs %d" % [Engine.get_frames_per_second(),
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, bbs.shots.size()]
	if msg_t <= 0.0:
		center.text = ""
	if game and game.hot:
		_layers()
	help.modulate.a = 0.0 if covered else 1.0
	if player == null or not is_instance_valid(player):
		return
	var l := player.load_
	var s := ""
	if game:
		# na partida o jogador não sabe quantas BBs restam nem a que distância está
		s = "%s   %s%s" % [Roster.info(player.wep).gun, player.stance, "   recarregando..." if player.reload_t > 0 else ""]
		if Nade.count(player.cls) > 0:
			s += "   %s %d%s" % ["Fumaça" if Nade.is_smoke(player.cls) else "Granadas", player.nades, " (G)" if not touch and player.nades > 0 else ""]
		s += "   Torniquetes %d" % player.tqs
		if game.holds(player):
			s += "   COM A MALETA%s" % ("" if touch else " (B solta)")
		if player.click_e != 0.0 or player.click_w != 0.0:
			s += "   Torre %+.1f / %+.1f mrad" % [player.click_e, player.click_w]
	else:
		s = "%s   BB %.2f g   %.2f J   %s\n" % [l.name, l.mass_g, l.energy, player.stance]
		s += "Munição %d/%d%s" % [player.ammo, l.mag, "   recarregando..." if player.reload_t > 0 else ("   ciclando ferrolho" if player.cooldown > 0.05 and l.fire_mode == "ferrolho" else "")]
		s += "   Torre %+.1f / %+.1f mrad   Zero %d m" % [player.click_e, player.click_w, l.zero_dist]
		if range_m > 0:
			s += "   Telêmetro %.1f m" % range_m
	if player.scoped and player.optic == "scope":
		s += "\nZoom %.1fx   Fôlego %s" % [player.zoom, "ofegante" if player.stam.winded else "|".repeat(int(player.breath * 4))]
	if player.no_room() and player.act == 0:
		s += "\nSem espaço para apontar: arma erguida"
	info.text = s if player.alive else ""
	for i in range(feed.size() - 1, -1, -1):
		feed[i][2] -= dt
		if feed[i][2] <= 0.0:
			feed.remove_at(i)
	top.text = ""
	if game:
		_match_text()
	else:
		board.visible = false
	queue_redraw()

func _match_text() -> void:
	var t := maxf(0.0, game.left)
	var a := game.squads[0].alive().size()
	var b := game.squads[1].alive().size()
	if game.mode == "dominio":
		top.text = "Azul %d   |   %d:%02d   |   %d Amarelo\n\n" % [game.points[0], int(t) / 60, int(t) % 60, game.points[1]]
	elif game.mode == "sequencia":
		top.text = "Azul %d   |   %d:%02d   |   %d Amarelo\n\n\n\n" % [game.points[0], int(t) / 60, int(t) % 60, game.points[1]]
	elif game.maleta:
		var h := game.maleta.holder
		var who := "Maleta no chão" if h == null else ("Você está com a maleta" if h == player else "Maleta com %s (%s)" % [h.nick, Match.TEAMS[h.team]])
		if h:
			who += ", pontuando" if game.scoring() else ", fora da zona"
		top.text = "Azul %d   |   %d:%02d   |   %d Amarelo\npiso %d   |   %s   |   piso %d" % [game.points[0], int(t) / 60, int(t) % 60, game.points[1], game.floors[0], who, game.floors[1]]
	elif game.mode == "zona":
		var o := game.zone_team()
		var who := "%s pontuando" % Match.TEAMS[o] if o >= 0 else ("Zona vazia" if game.inside[0] == 0 else "Empate na zona")
		top.text = "Azul %d   |   %d:%02d   |   %d Amarelo\n%d na zona   |   %s   |   %d na zona" % [game.points[0], int(t) / 60, int(t) % 60, game.points[1], game.inside[0], who, game.inside[1]]
	else:
		top.text = "Azul %d   |   %d:%02d   |   %d Amarelo" % [a, int(t) / 60, int(t) % 60, b]
	if game.player and not game.player.alive and game.respawn.has(game.player):
		top.text += "\nVocê volta em %d s%s" % [ceili(game.respawn[game.player]), ", na FOB" if game.to_fob(game.player) else ""]
	if board.visible:
		var hold := game.maleta != null
		var s := "[table=%d]" % (7 if hold else 6)
		for h in ["Jogador", "Esquadrão", "Classe", "Hits dados", "Hits levados"] + (["Posse"] if hold else []) + ["Situação"]:
			s += "[cell padding=6,3,26,3][color=#9aa7b2]%s[/color][/cell]" % h
		for q in game.squads:
			for u in q.units:
				var c := "#" + Match.COLORS[q.id].to_html(false)
				for x in ["[color=%s]%s[/color]" % [c, u.nick], q.cell_of(u).name if q.cell_of(u) else "", Roster.CLASSES[u.cls].title, str(u.kills), str(u.deaths)] + (["%d s" % game.held.get(u, 0.0)] if hold else []) + ["saiu" if u.gone else ("em jogo" if u.alive else ("abatido" if u.down else ("%s assumiu" % game.replaced[u] if game.replaced.has(u) else "eliminado")))]:
					s += "[cell padding=6,2,26,2]%s[/cell]" % x
		board.text = s + "[/table]"

func _draw() -> void:
	if player == null or not is_instance_valid(player):
		return
	if game:
		_match_draw()
	if not player.active or not player.alive:
		return
	_stamina()
	var c := player.aim_px()             # a arma tem peso: no giro, a mira sai do centro da tela
	if not player.scoped:                # sem cruz na tela: quem quer precisão usa a mira da arma
		return
	if player.optic == "holo":
		# retículo colimado: fica no eixo da mira. Anel de 65 MOA e ponto central, em tamanho real
		if player.reload_t <= 0.0 and player.gun.position.distance_to(player.aim_pos()) < 0.012:
			var m := size.y * 0.5 / tan(deg_to_rad(player.cam.fov) * 0.5) * 1e-3
			Reticle.holo(self, c, m, player.parts)
		return
	var l := _lens()
	if l.z <= 0.0:
		return                       # mira de ferro: quem manda é a arma na tela
	# retículo gravado na lente, em miliradianos reais
	c = Vector2(l.x, l.y)
	var r := l.z
	var px := r / 0.97 / tan(deg_to_rad(player.lens_cam.fov) * 0.5) * 1e-3
	Reticle.scope(self, c, r, px, player.parts, get_theme_default_font())

## Onde a lente da luneta está na tela: centro e raio, em px. Raio 0 = não se vê através dela.
func _lens() -> Vector3:
	if not player.scope_on() or player.reload_t > 0.0 or player.cam.is_position_behind(player.lens.global_position):
		return Vector3.ZERO
	var c := player.cam.unproject_position(player.lens.global_position)
	if c.distance_to(player.aim_px()) > size.y * 0.1:
		return Vector3.ZERO
	var away := -player.cam.to_local(player.lens.global_position).z
	return Vector3(c.x, c.y, size.y * 0.5 * player.lens_r / away / tan(deg_to_rad(player.cam.fov) * 0.5) * 0.97)

## Fôlego para correr: cinza enquanto espera para voltar, vermelho quando acabou, apagado quando está cheio.
func _stamina() -> void:
	var k := player.stam
	var w := 220.0
	var r := Rect2(size.x * 0.5 - w * 0.5, size.y - 80.0, w, 8.0)
	var a := 0.35 if k.left >= 1.0 else 0.95
	var col := RED if k.tired or k.lack > 0.0 else (Color("aab4bc") if k.wait > 0.0 and k.wait < Stamina.WAIT - 0.05 else Color("e9c46a"))
	draw_rect(r.grow(2.0), Color(0, 0, 0, 0.6 * a))
	draw_rect(Rect2(r.position, Vector2(w * k.left, r.size.y)), Color(col, a))
	var font := get_theme_default_font()
	var t := "Sem fôlego" if k.tired or k.lack > 0.0 else ("Ofegante" if k.winded else "Stamina")
	draw_string_outline(font, r.position + Vector2(0, -7), t, HORIZONTAL_ALIGNMENT_CENTER, w, 13, 4, Color(0, 0, 0, 0.8 * a))
	draw_string(font, r.position + Vector2(0, -7), t, HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color(Color.WHITE if t != "Sem fôlego" else RED.lightened(0.4), a))

# ---------- partida ----------
func _match_draw() -> void:
	var font := get_theme_default_font()
	var cam := get_viewport().get_camera_3d()
	# distância mínima: avisa quando a mira está num adversário perto demais
	if player.active and player.alive and player.load_.med > 0.0:
		var a := player.cam.global_position
		var h := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + player.aim_dir() * player.load_.med, 3, [player.get_rid()]))
		if not h.is_empty() and h.collider is Bot and h.collider.team != player.team:
			var t := "Perto demais. Use a pistola (botão ARMA)" if touch else "Perto demais. Pistola na tecla 2"
			draw_string_outline(font, Vector2(0, size.y * 0.5 + 46), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, 6, Color(0, 0, 0, 0.85))
			draw_string(font, Vector2(0, size.y * 0.5 + 46), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, Color("ff8a2a"))
	if player.alive:
		_nade_marks(font, cam)
	elif player.down:
		_down(font)
	elif not killcam.is_empty() and is_instance_valid(killcam.who):
		_killcam(font, cam)
	# bandeiras: estado no alto e direção no terreno
	_wind(font)
	if player.alive and game.zone.has(player):
		var s := "Área do spawn adversário. Saia em %d" % ceili(Match.ZONE_TIME - game.zone[player])
		draw_rect(Rect2(0, size.y * 0.30, size.x, 62), Color(0.55, 0.05, 0.03, 0.78))
		draw_string(font, Vector2(0, size.y * 0.30 + 41), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, 28, Color.WHITE)
	if game.maleta:
		_case(font, cam)
	elif game.hot:
		_hot(font, cam)
	if game.mode == "sequencia":
		_chain(font, cam)
	for i in (0 if game.mode == "sequencia" else game.flags.size()):
		var f: Dictionary = game.flags[i]
		_flag_box(font, Vector2(size.x * 0.5 + (i - (game.flags.size() - 1) * 0.5) * 44.0, 62.0), f, 15.0)
		if player.alive and player.p2().distance_to(f.pos) < game.world.flag_r:
			var s := "%s, %s" % [f.id, f.name]
			draw_string_outline(font, Vector2(0, 142), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, 6, Color(0, 0, 0, 0.8))
			draw_string(font, Vector2(0, 142), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, Color.WHITE)
		if cam and not player.scoped:
			var p := Vector3(f.pos.x, game.world.height(f.pos.x, f.pos.y) + 7.3, f.pos.y)
			if not cam.is_position_behind(p):
				var s := cam.unproject_position(p)
				if Rect2(Vector2.ZERO, size).grow(-20.0).has_point(s) and s.y > 150.0:
					_flag_box(font, s, f, 11.0)
	_supply(font, cam)
	_fobs(font, cam)
	if cam:
		_wounded(font, cam)
		_pings(font, cam)
	if player.alive:
		_care(font)
	# companheiros
	if cam and not player.scope_on():
		for u in game.squads[game.my_team()].units:
			if u == player or not u.alive:
				continue
			var p: Vector3 = u.global_position + Vector3.UP * (u.eye + 0.45)
			if cam.is_position_behind(p):
				continue
			var s := cam.unproject_position(p)
			if not Rect2(Vector2.ZERO, size).has_point(s):
				continue
			var col := MATE if u in _mates() else Match.COLORS[game.my_team()]
			draw_colored_polygon(PackedVector2Array([s, s + Vector2(-5, -8), s + Vector2(5, -8)]), col)
			if talking.get(u, 0.0) > 0.03:
				draw_arc(s + Vector2(0, -4), 11.0, 0, TAU, 20, Color("7ee081"), 2.0, true)
			if cam.global_position.distance_to(p) < 45.0:
				draw_string_outline(font, s + Vector2(-60, -12), u.nick, HORIZONTAL_ALIGNMENT_CENTER, 120, 12, 4, Color(0, 0, 0, 0.7))
				draw_string(font, s + Vector2(-60, -12), u.nick, HORIZONTAL_ALIGNMENT_CENTER, 120, 12, col.lightened(0.45))
	# avisos de hit
	var y := size.y - 250.0
	if touch:
		y = 330.0
	for f in feed:
		var c := Match.COLORS[f[1]].lightened(0.35)
		c.a = minf(1.0, f[2])
		var w := font.get_string_size(f[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_string_outline(font, Vector2(size.x - w - 20, y - 20), f[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0, 0, 0, c.a * 0.8))
		draw_string(font, Vector2(size.x - w - 20, y - 20), f[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, c)
		y -= 21.0
	_minimap(font)
	_squad(font)
	if mic >= 0.0:
		var c := Vector2(size.x - 24, 212) if touch else Vector2(size.x - 234, size.y - 30)
		draw_circle(c, 6.0 + minf(mic, 0.5) * 16.0, Color(0.9, 0.2, 0.15, 0.35))
		draw_circle(c, 6.0, Color("e8402f"))
		draw_string_outline(font, c + Vector2(-140, 5), "Microfone aberto", HORIZONTAL_ALIGNMENT_RIGHT, 126, 14, 4, Color(0, 0, 0, 0.8))
		draw_string(font, c + Vector2(-140, 5), "Microfone aberto", HORIZONTAL_ALIGNMENT_RIGHT, 126, 14, Color.WHITE)

func _text(font: Font, at: Vector2, s: String, fs: int, col: Color, w: float) -> void:
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 6, Color(0, 0, 0, 0.85))
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, w, fs, col)

const RED := Color("ff4a32")
const MATE := Color("6fdc8c")            ## o seu esquadrão

func _mates() -> Array:
	var q := game.squads[game.my_team()].cell_of(player)
	return q.men if q else []

## O seu esquadrão: quem é, classe, situação e a que lado está.
func _squad(font: Font) -> void:
	var q := game.squads[game.my_team()].cell_of(player)
	if q == null or q.men.size() < 2:
		return
	var o := Vector2(18, 262 if touch else size.y - 74.0 - 22.0 * q.men.size())
	if not touch and perf.visible:
		o.y = maxf(o.y, 180.0)
	draw_rect(Rect2(o - Vector2(6, 18), Vector2(206, 24 + 22.0 * (q.men.size() - 1))), Color(0.05, 0.06, 0.07, 0.5))
	_left(font, o, "Esquadrão %s" % q.name, 14, MATE)
	for u in q.men:
		if u == player:
			continue
		o.y += 22.0
		var col := Color.WHITE
		var t := ""
		if u.gone:
			col = Color("7d868d")
			t = "saiu"
		elif u.down:
			col = RED
			t = "abatido %d" % ceili(game.downed[u].left) if game.downed.has(u) and sees_bleed(u) else "abatido"
		elif not u.alive:
			col = Color("9aa7b2")
			t = "fora"
		_left(font, o, "%s  %s" % [Roster.CLASSES[u.cls].letter, u.nick], 14, col)
		if t != "":
			_left(font, o + Vector2(112, 0), t, 13, col)
		elif player.alive:
			var v: Vector2 = (u.p2() - player.p2()).rotated(player.yaw)
			if v.length() > 0.3:
				v = v.normalized()
				var c := o + Vector2(172, -5)
				draw_colored_polygon(PackedVector2Array([c + v * 7.0, c - v * 5.0 + v.orthogonal() * 4.5, c - v * 5.0 - v.orthogonal() * 4.5]), MATE)

func _left(font: Font, at: Vector2, s: String, fs: int, col: Color) -> void:
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8))
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

const GREEN := Color("7ee081")

## Cruz de socorro.
func _cross(c: Vector2, r: float, col: Color) -> void:
	draw_circle(c, r, Color(0, 0, 0, 0.62))
	draw_rect(Rect2(c - Vector2(r * 0.62, r * 0.2), Vector2(r * 1.24, r * 0.4)), col)
	draw_rect(Rect2(c - Vector2(r * 0.2, r * 0.62), Vector2(r * 0.4, r * 1.24)), col)

## Visão do abatido: contagem até a eliminação e quem o acertou.
func _down(font: Font) -> void:
	var k: Dictionary = game.downed.get(player, {})
	if k.is_empty():
		return
	for i in 6:
		draw_rect(Rect2(Vector2.ZERO, size).grow(-11.0 * i), Color(0.55, 0.03, 0.02, 0.30 - 0.05 * i), false, 22.0)
	var c := Vector2(size.x * 0.5, size.y * 0.66)
	var helped: bool = k.prog > 0.0
	draw_circle(c, 46.0, Color(0.05, 0.05, 0.06, 0.78))
	draw_arc(c, 46.0, -PI / 2, -PI / 2 + TAU * (k.prog if helped else k.left / k.total), 60, GREEN if helped else RED, 7.0, true)
	_text(font, c + Vector2(-60, 14), str(ceili(k.left)), 40, Color.WHITE, 120.0)
	_text(font, Vector2(0, c.y - 62), "Colocando o torniquete" if helped else ("Você foi atingido. Arraste-se até um companheiro" if player.falls < 2 else "%dª queda: só %d s para o socorro" % [player.falls, roundi(k.total)]), 22, GREEN if helped else Color.WHITE, size.x)
	if is_instance_valid(k.by) and k.by != player:
		_text(font, Vector2(0, c.y + 76), "%s, %s a %d m" % [k.by.nick, "granada" if k.weapon == "granada" else Roster.info(k.weapon if k.weapon in Roster.WEAPONS else k.by.cls).gun, roundi(k.dist)], 15, Color("d8dde1"), size.x)

## Abatidos do time: cruz sobre cada um; a contagem só aparece a até 20 m.
func _wounded(font: Font, cam: Camera3D) -> void:
	for u in game.squads[game.my_team()].units:
		if u == player or not u.down or not game.downed.has(u):
			continue
		var p: Vector3 = u.global_position + Vector3.UP * 1.95
		if cam.is_position_behind(p):
			continue
		var s := cam.unproject_position(p)
		if s.y < 190.0 and s.y > -size.y:    # de perto, a cruz ficaria sobre o placar
			s.y = 190.0
		if not Rect2(Vector2.ZERO, size).has_point(s):
			continue
		if not sees_bleed(u):
			_cross(s, 9.0, RED)
			continue
		var k: Dictionary = game.downed[u]
		var helped: bool = k.prog > 0.0
		draw_circle(s, 21.0, Color(0.05, 0.05, 0.06, 0.78))
		draw_arc(s, 21.0, -PI / 2, -PI / 2 + TAU * (k.prog if helped else k.left / k.total), 40, GREEN if helped else RED, 4.0, true)
		_text(font, s + Vector2(-30, 7), str(ceili(k.left)), 20, Color.WHITE, 60.0)
		_text(font, s + Vector2(-80, -27), u.nick, 13, Color.WHITE, 160.0)

func sees_bleed(u: Node3D) -> bool:
	return u.global_position.distance_to(player.global_position) <= Match.SEE_BLEED

## Ao alcance de um abatido: o que dá para fazer.
func _care(font: Font) -> void:
	var u: Node3D = player.act_on if player.act != 0 else player.care_target()
	if u == null or not game.downed.has(u):
		return
	var y := size.y * 0.5 + 74.0
	if player.act == 1:
		var r := Rect2(size.x * 0.5 - 110, y, 220, 12)
		draw_rect(r, Color(0, 0, 0, 0.7))
		draw_rect(Rect2(r.position, Vector2(220.0 * game.downed[u].prog, 12)), GREEN)
		_text(font, Vector2(0, y - 10), "Torniquete em %s" % u.nick, 18, Color.WHITE, size.x)
	elif player.act == 2:
		_text(font, Vector2(0, y), "Puxando %s" % u.nick, 18, Color.WHITE, size.x)
	else:
		var a := "Sem torniquetes" if player.tqs <= 0 else ("Segure TORNIQ." if touch else "Segure T: torniquete (%d)" % player.tqs)
		_text(font, Vector2(0, y), "%s     %s" % [a, "Segure PUXAR" if touch else "Segure X: puxar"], 18, Color.WHITE, size.x)

## Quem acertou: faixa com nome, classe e réplica, e um marcador sobre a pessoa.
func _killcam(font: Font, cam: Camera3D) -> void:
	var u: Node3D = killcam.who
	var col: Color = Match.COLORS[u.team]
	var r := Rect2(size.x * 0.5 - 240, size.y - 130.0, 480, 84)
	draw_rect(r, Color(0.06, 0.07, 0.08, 0.80))
	draw_rect(Rect2(r.position, Vector2(6, r.size.y)), col)
	_text(font, r.position + Vector2(0, 22), "ELIMINADO POR", 13, Color("b9c3cb"), r.size.x)
	_text(font, r.position + Vector2(0, 50), u.nick, 25, col.lightened(0.35), r.size.x)
	_text(font, r.position + Vector2(0, 73), "%s   %s%s" % [killcam.title, killcam.how, "" if u.alive else "   (já eliminado)"], 14, Color.WHITE, r.size.x)
	if cam == null or not u.visible:
		return
	var p: Vector3 = u.global_position + Vector3.UP * (u.eye + 0.4)
	if cam.is_position_behind(p):
		return
	var s := cam.unproject_position(p)
	draw_colored_polygon(PackedVector2Array([s, s + Vector2(-9, -14), s + Vector2(9, -14)]), Color(1.0, 0.25, 0.18))
	_text(font, s + Vector2(-90, -20), u.nick, 15, Color.WHITE, 180.0)

## Granada a menos de 8 m: aviso no lugar dela, ou na borda se estiver fora da vista.
func _nade_marks(font: Font, cam: Camera3D) -> void:
	if cam == null:
		return
	for n: Nade in game.nades.values():
		var d := n.at().distance_to(player.global_position)
		if n.smoke or d > 8.0 or n.from == player and n.time < 0.5:
			continue
		var v := cam.global_basis.inverse() * (n.at() - cam.global_position)
		var s := cam.unproject_position(n.at()) if v.z < -0.1 else Vector2(-999, -999)
		if not Rect2(Vector2.ZERO, size).grow(-60.0).has_point(s):
			var o := Vector2(v.x, -v.y if v.z < 0.0 else absf(v.z) + absf(v.y)).normalized()
			s = size * 0.5 + o * minf(size.x, size.y) * 0.34
		draw_circle(s, 17.0, Color(0.75, 0.10, 0.05, 0.75))
		draw_arc(s, 17.0, 0, TAU, 28, Color.WHITE, 2.0, true)
		_text(font, s + Vector2(-17, 7), "!", 20, Color.WHITE, 34.0)
		_text(font, s + Vector2(-60, 36), "Granada %d m" % roundi(d), 14, Color("ffb08a"), 120.0)

const PING := Color("ffb02e")

## Onde `p` aparece na tela: [posição, true], ou [borda, false] se está fora da vista. Pela luneta, vale a imagem ampliada.
func ping_px(cam: Camera3D, p: Vector3) -> Array:
	var v := cam.to_local(p)
	var s := cam.unproject_position(p) if v.z < -0.1 else Vector2(-9999, -9999)
	var l := _lens() if cam == player.cam else Vector3.ZERO
	if l.z > 0.0 and v.z < -0.1:
		var k := player.lens_cam.to_local(p)
		var o := Vector2(k.x, -k.y) / maxf(-k.z, 0.1) / tan(deg_to_rad(player.lens_cam.fov) * 0.5) * l.z / 0.97
		var c := Vector2(l.x, l.y)
		if o.length() < l.z * 0.92:
			return [c + o, true]
		if s.distance_to(c) < l.z:         # atrás do tubo, fora da imagem: na beira da lente, do lado certo
			return [c + o.normalized() * l.z * 0.92, true]
	# as bordas têm o placar em cima e os painéis embaixo
	var room := Rect2(40.0, 150.0, size.x - 80.0, size.y - 260.0)
	if room.has_point(s):
		return [s, true]
	var d := Vector2(v.x, -v.y if v.z < 0.0 else absf(v.z) + absf(v.y)).normalized()
	return [size * 0.5 + d * minf(size.x, size.y) * 0.34, false]

## Locais indicados pelo esquadrão (botão do meio): a ponta toca o lugar; através de paredes também.
func _pings(font: Font, cam: Camera3D) -> void:
	for k: Dictionary in player.squad.pinged(_mates()):
		var age: float = game.clock - k.t
		var a := clampf((Squad.PING_TIME - age) / 1.5, 0.0, 1.0)
		var at := ping_px(cam, k.pos)
		var s: Vector2 = at[0]
		var col := Color(PING, a)
		var dark := Color(0, 0, 0, 0.7 * a)
		if age < 0.9:                      # recém-indicado: um anel que se abre chama a atenção
			draw_arc(s, 10.0 + age * 45.0, 0, TAU, 40, Color(PING, 1.0 - age / 0.9), 3.0, true)
		var y := 20.0
		if at[1]:
			var h := s + Vector2(0, -19)
			draw_colored_polygon(PackedVector2Array([s + Vector2(0, 2), h + Vector2(-12, 0), h + Vector2(0, -12), h + Vector2(12, 0)]), dark)
			draw_colored_polygon(PackedVector2Array([s, h + Vector2(-9, 0), h + Vector2(0, -9), h + Vector2(9, 0)]), col)
		else:
			var d := (s - size * 0.5).normalized()
			var n := d.orthogonal()
			draw_colored_polygon(PackedVector2Array([s + d * 19.0, s - d * 9.0 + n * 14.0, s - d * 9.0 - n * 14.0]), dark)
			draw_colored_polygon(PackedVector2Array([s + d * 15.0, s - d * 6.0 + n * 10.0, s - d * 6.0 - n * 10.0]), col)
			y = 34.0
		var t := "%d m" % roundi(player.global_position.distance_to(k.pos))
		if k.by != player:
			t = "%s, %s" % [k.by.nick, t]
		draw_string_outline(font, s + Vector2(-110, y), t, HORIZONTAL_ALIGNMENT_CENTER, 220, 14, 5, dark)
		draw_string(font, s + Vector2(-110, y), t, HORIZONTAL_ALIGNMENT_CENTER, 220, 14, Color(1, 1, 1, a))

## Vento em relação a quem joga: a seta aponta para onde ele sopra (cima = em frente).
func _wind(font: Font) -> void:
	var c := Vector2(64, 74)
	var w := bbs.air.mean(player.global_position, 2.0) + bbs.air.fluct(player.global_position, bbs.clock)
	var v := Vector2(w.x, w.z)
	_wind_v = _wind_v.lerp(v, 0.06)
	draw_circle(c, 40.0, Color(0.08, 0.10, 0.09, 0.72))
	draw_arc(c, 40.0, 0, TAU, 48, Color(1, 1, 1, 0.25), 1.5, true)
	draw_line(c + Vector2(0, -40), c + Vector2(0, -34), Color.WHITE, 2.0)
	var d := _wind_v.rotated(player.yaw)
	if d.length() > 0.02:
		d = d.normalized()
		var o := d.orthogonal()
		var k := Color("22c3e6")
		draw_line(c - d * 24.0, c + d * 12.0, k, 4.0, true)
		draw_colored_polygon(PackedVector2Array([c + d * 28.0, c + d * 10.0 + o * 10.0, c + d * 10.0 - o * 10.0]), k)
	var t := "Vento %.1f m/s" % _wind_v.length()
	draw_string_outline(font, c + Vector2(-60, 62), t, HORIZONTAL_ALIGNMENT_CENTER, 120, 15, 5, Color(0, 0, 0, 0.8))
	draw_string(font, c + Vector2(-60, 62), t, HORIZONTAL_ALIGNMENT_CENTER, 120, 15, Color.WHITE)

## Letra da bandeira na cor do dono, com a captura em andamento na barra de baixo.
func _flag_box(font: Font, at: Vector2, f: Dictionary, h: float) -> void:
	var c: Color = Match.COLORS[f.owner] if f.owner >= 0 else Color("5b6168")
	c.a = 0.88
	var r := Rect2(at - Vector2(h, h), Vector2(h, h) * 2.0)
	draw_rect(r, c)
	if absf(f.prog) > 0.01 and absf(f.prog) < 0.995:
		draw_rect(Rect2(r.position + Vector2(0, h * 2.0 - 4.0), Vector2(h * 2.0 * absf(f.prog), 4.0)), Match.COLORS[0 if f.prog > 0.0 else 1].lightened(0.35))
	draw_rect(r, Color(0, 0, 0, 0.6), false, 1.5)
	draw_string(font, at + Vector2(-h, h * 0.45), f.id, HORIZONTAL_ALIGNMENT_CENTER, h * 2.0, int(h * 1.25), Color("15181b") if f.owner == 1 else Color.WHITE)

const CASE := Color("ff8a2a")

## Dominação em sequência: as cinco zonas em ordem, com destaque para a que o time ataca e a que pode perder, no alto e no terreno.
func _chain(font: Font, cam: Camera3D) -> void:
	var me := game.my_team()
	var atk := game.front(me)
	var dfd := game.front(1 - me)
	if dfd >= 0 and game.flags[dfd].owner != me:      # nada nosso pode ser tomado agora
		dfd = -1
	var x0 := size.x * 0.5 - (game.flags.size() - 1) * 26.0
	draw_line(Vector2(x0, 62.0), Vector2(size.x - x0, 62.0), Color(1, 1, 1, 0.55), 3.0)
	for i in game.flags.size():
		var f: Dictionary = game.flags[i]
		var at := Vector2(x0 + i * 52.0, 62.0)
		_flag_box(font, at, f, 15.0 if i in [atk, dfd] else 11.0)
		if i in [atk, dfd]:
			draw_rect(Rect2(at - Vector2.ONE * 19.0, Vector2.ONE * 38.0), CASE if i == atk else Color.WHITE, false, 2.5)
		if cam and not player.scoped:
			var p := Vector3(f.pos.x, game.world.height(f.pos.x, f.pos.y) + 7.3, f.pos.y)
			if cam.is_position_behind(p):
				continue
			var s := cam.unproject_position(p)
			if not Rect2(Vector2.ZERO, size).grow(-20.0).has_point(s) or s.y < 160.0:
				continue
			_flag_box(font, s, f, 11.0 if i in [atk, dfd] else 7.0)
			if i in [atk, dfd]:
				_text(font, s + Vector2(-80, 27), "%s %d m" % ["Ataque" if i == atk else "Defenda", roundi(player.p2().distance_to(f.pos))], 13, CASE if i == atk else Color.WHITE, 160.0)
	var t := ""
	if atk >= 0:
		t = "Ataque %s, %s" % [game.flags[atk].id, game.flags[atk].name]
	if dfd >= 0:
		t += "      Defenda %s, %s" % [game.flags[dfd].id, game.flags[dfd].name]
	_text(font, Vector2(0, 104), t, 16, Color.WHITE, size.x)
	if atk >= 0 and player.alive and player.p2().distance_to(game.flags[atk].pos) < game.world.flag_r:
		var f: Dictionary = game.flags[atk]
		var n := game.at_flag(f.pos)
		var s := "Há adversário dentro: a captura parou" if n[1 - me] > 0 else "Tomando %s: %d s" % [f.id, ceili(game.chain_left(atk, me, n[me]))]
		_text(font, Vector2(0, 148), s, 17, CASE if n[1 - me] == 0 else RED.lightened(0.4), size.x)
	# o que os outros esquadrões do time estão fazendo
	var who := []
	for q in game.squads[me].cells:
		if not player in q.men and q.role > 0 and not q.standing().is_empty():
			who.append("%s %s" % [q.name, Sequencia.ROLES[q.role]])
	_text(font, Vector2(0, 124), "      ".join(who), 14, Color("b9c4cc"), size.x)

## Maleta no terreno: onde ela estava no último bip, para os dois times. Quem a carrega é avisado perto dos spawns.
func _case(font: Font, cam: Camera3D) -> void:
	_hot(font, cam)
	if game.holds(player):
		if range(2).any(func(t: int) -> bool: return player.p2().distance_to(game.base(t)) < World.ZONE_R + 8.0):
			_text(font, Vector2(0, size.y * 0.36), "A maleta não entra no spawn: ela voltaria ao centro", 20, CASE, size.x)
		return
	if cam == null or player.scoped or game.bip_at == Vector2.INF:
		return
	var y := game.maleta.global_position.y if game.maleta.p2().distance_to(game.bip_at) < 1.0 else game.world.height(game.bip_at.x, game.bip_at.y)
	var p := Vector3(game.bip_at.x, y + 2.6, game.bip_at.y)
	if cam.is_position_behind(p):
		return
	var s := cam.unproject_position(p)
	s.y = maxf(s.y, 150.0)
	if Rect2(Vector2.ZERO, size).grow(-20.0).has_point(s):
		_case_mark(s, 9.0)
		_text(font, s + Vector2(-60, 28), "%d m" % roundi(player.p2().distance_to(game.bip_at)), 13, Color.WHITE, 120.0)

## Caixa de suprimentos do time: lugar no terreno e, junto dela, o andamento.
func _supply(font: Font, cam: Camera3D) -> void:
	for c: Caixa in game.crates:
		if c.team != game.my_team() or not player.alive:
			continue
		if c.prog.has(player):
			var r := Rect2(size.x * 0.5 - 110, size.y * 0.5 + 118.0, 220, 12)
			draw_rect(r, Color(0, 0, 0, 0.7))
			draw_rect(Rect2(r.position, Vector2(220.0 * minf(1.0, c.prog[player] / Caixa.LOAD), 12)), GREEN)
			_text(font, r.position - Vector2(r.position.x, 10), "Enchendo a munição", 18, Color.WHITE, size.x)
			continue
		if cam == null or player.scoped:
			continue
		var p := c.global_position + Vector3.UP * 1.7
		if cam.is_position_behind(p):
			continue
		var s := cam.unproject_position(p)
		s.y = maxf(s.y, 170.0)
		if Rect2(Vector2.ZERO, size).grow(-20.0).has_point(s):
			MapPanel.icon(self, s, 7.0, Match.COLORS[c.team], c.landed)
			_text(font, s + Vector2(-60, 24), "%d m" % roundi(player.p2().distance_to(c.p2())), 13, Color.WHITE, 120.0)

## FOB do time: lugar no terreno e quanto resta. A do adversário só mostra quanto resta a quem a tem na mira, à vista.
func _fobs(font: Font, cam: Camera3D) -> void:
	if cam == null or not player.alive:
		return
	for f: Variant in game.fobs:
		if f == null:
			continue
		var own: bool = f.team == game.my_team()
		if (own or f.known) and not player.scoped:
			var p: Vector3 = f.spot + Vector3.UP * 5.0
			if not cam.is_position_behind(p):
				var s := cam.unproject_position(p)
				s.y = maxf(s.y, 170.0)
				if Rect2(Vector2.ZERO, size).grow(-20.0).has_point(s):
					Fob.icon(self, s, 7.0, Match.COLORS[f.team])
					_text(font, s + Vector2(-60, 24), "%s %d m" % ["FOB" if own else "FOB deles", roundi(player.p2().distance_to(f.p2()))], 13, Color.WHITE, 120.0)
		var eye := player.cam.global_position
		var to: Vector3 = f.heart() - eye
		if to.length() > 110.0 or player.aim_dir().angle_to(to) > maxf(atan(1.6 / maxf(to.length(), 0.1)), 0.02):
			continue
		var h := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, f.heart(), 1))
		if h.is_empty() or h.collider != f.body:
			continue
		var r := Rect2(size.x * 0.5 - 90, size.y * 0.5 - 92.0, 180, 8)
		draw_rect(r.grow(2.0), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(r.position, Vector2(180.0 * f.hp / Fob.HITS, 8)), GREEN if own else RED)
		_text(font, r.position + Vector2(0, -8), "%s %d de %d" % ["Sua FOB" if own else "FOB adversária", f.hp, Fob.HITS], 14, Color.WHITE, 180.0)

## Avisa quando a minha zona inverte o rumo e quando perde uma camada.
func _layers() -> void:
	var me := game.my_team()
	var e := game.hot.shut(me)
	if game.hot.lead != _lead:
		_lead = game.hot.lead
		if game.hot.single:
			_note = "Seu time domina a zona: ela se afasta do seu spawn" if _lead == me else "Eles dominam a zona: ela vem para o lado do seu spawn"
		else:
			_note = "Seu time está com a maleta: sua Hot Zone se afasta do spawn" if _lead == me else "A maleta é deles: sua Hot Zone volta para perto do spawn"
	elif absi(e) > absi(_shut):
		_note = "Zona: camada mais próxima do spawn %s excluída" % Match.TEAMS[game.hot.lead] if game.hot.single else "Hot Zone: camada mais %s do spawn excluída" % ("próxima" if e > 0 else "distante")
	_shut = e
	if _note != "" and msg_t <= 0.0 and not game.over:
		say(_note, 3.0)
		_note = ""

## Hot Zones: marca e distância no terreno. Quem carrega a maleta vê se está pontuando.
func _hot(font: Font, cam: Camera3D) -> void:
	var me := game.my_team()
	if game.holds(player):
		var off := player.p2().distance_to(game.hot.at[me]) - game.hot.radius
		_text(font, Vector2(0, size.y * 0.5 + 100), "Na Hot Zone: pontuando" if off < 0.0 else "Fora da Hot Zone, faltam %d m" % ceili(off), 18, GREEN if off < 0.0 else CASE, size.x)
	elif game.hot.single and player.alive and game.in_zone(player):
		var o := game.zone_team()
		_text(font, Vector2(0, size.y * 0.5 + 100), "Na zona: %s" % ("empate, ninguém pontua" if o < 0 else ("pontuando" if o == me else "eles são maioria")), 18, GREEN if o == me else CASE, size.x)
	if cam == null or player.scoped:
		return
	for t in game.hot.count():
		if game.hot.has(t, player.p2()):
			continue
		var p2 := game.hot.at[t]
		var p := Vector3(p2.x, game.world.height(p2.x, p2.y) + 3.4, p2.y)
		if cam.is_position_behind(p):
			continue
		var s := cam.unproject_position(p)
		s.y = maxf(s.y, 170.0)
		if not Rect2(Vector2.ZERO, size).grow(-30.0).has_point(s):
			continue
		var col := game.hot.tint(t)
		draw_arc(s, 11.0, 0, TAU, 28, Color(0, 0, 0, 0.6), 6.0, true)
		draw_arc(s, 11.0, 0, TAU, 28, col, 3.0, true)
		draw_circle(s, 3.5, col)
		if game.hot.single:
			_text(font, s + Vector2(-120, 30), "Zona %d m" % roundi(player.p2().distance_to(p2)), 13, col.lightened(0.45), 240.0)
			continue
		_text(font, s + Vector2(-120, 30), "%s %d m%s" % ["Sua zona" if t == me else "Zona adversária", roundi(player.p2().distance_to(p2)), "" if game.hot.lead < 0 or absi(game.hot.shut(t)) == game.hot.layers - 1 and game.hot.excess(t, p2) <= 0.0 else ", afastando-se" if game.hot.lead == t else ", voltando"], 13, col.lightened(0.45), 240.0)

## Símbolo da maleta na cor de quem está com ela; o anel se abre a cada bip.
func _case_mark(s: Vector2, r: float) -> void:
	var since := game.clock - game.bip_t
	var t := game.case_team()
	var col := Match.COLORS[t] if t >= 0 else Color.WHITE
	if since < 0.9:
		draw_arc(s, r + 26.0 * since, 0, TAU, 32, Color(CASE, 1.0 - since / 0.9), 3.0, true)
	var on := clampf(1.3 - since * 0.35, 0.45, 1.0)      # apaga aos poucos até o próximo bip
	draw_rect(Rect2(s - Vector2(r, r * 0.6), Vector2(r * 2.0, r * 1.4)), Color(CASE, on))
	draw_rect(Rect2(s - Vector2(r, r * 0.6), Vector2(r * 2.0, r * 1.4)), Color(col, on), false, 2.0)
	draw_rect(Rect2(s - Vector2(r * 0.4, r), Vector2(r * 0.8, r * 0.4)), Color(col, on), false, 2.0)

## Mapa girado com o jogador: companheiros e adversários com tag.
func _minimap(font: Font) -> void:
	var r := 104.0
	var c := size - Vector2(r + 18, r + 18)
	if touch:
		r = 88.0
		c = Vector2(size.x - r - 14, r + 14)
	var me := player.p2()
	var span := 75.0
	# UAV: por 1 s o mapa pisca e se afasta até caberem todos os adversários
	var uav := game.uav_until - game.clock
	var seen: Array = game.enemies_of(game.my_team()).filter(func(u: Node3D) -> bool: return u.alive) if uav > 0.0 else []
	for u in seen:
		span = maxf(span, u.p2().distance_to(me) * 1.07)
	var k := r / span
	draw_circle(c, r, Color(0.08, 0.10, 0.09, 0.72))
	draw_arc(c, r, 0, TAU, 60, Color(1, 1, 1, 0.25), 1.5, true)
	if uav > 0.0:
		var on := 0.5 + 0.5 * cos((Match.UAV_SHOW - uav) * TAU * 3.0)
		draw_circle(c, r, Color(0.13, 0.76, 0.90, 0.08 + 0.30 * on))
		draw_arc(c, r, 0, TAU, 60, Color(0.13, 0.76, 0.90, 0.5 + 0.5 * on), 4.0, true)
	var to := func(p: Vector2) -> Vector2:
		var v := (p - me).rotated(player.yaw) * k
		return c + v.limit_length(r - 6.0)
	for o in game.nav.covers:
		if o.has("half") and o.c.distance_to(me) < 70.0:
			var e: Vector2 = o.n.orthogonal() * o.half.x
			draw_line(to.call(o.c + e), to.call(o.c - e), Color(1, 1, 1, 0.28), 2.0)
	for o in game.nav.walls:
		if o.c.distance_to(me) < 70.0:
			if minf(o.half.x, o.half.y) > 0.6:       # casa fechada
				var x: Vector2 = o.n.orthogonal() * o.half.x
				var y: Vector2 = o.n * o.half.y
				if o.c.distance_to(me) < span * 0.85:
					draw_colored_polygon(PackedVector2Array([to.call(o.c + x + y), to.call(o.c + x - y), to.call(o.c - x - y), to.call(o.c - x + y)]), Color(1, 1, 1, 0.3))
				continue
			var v: Vector2 = o.n.orthogonal() * o.half.x if o.half.x > o.half.y else o.n * o.half.y
			draw_line(to.call(o.c + v), to.call(o.c - v), Color(1, 1, 1, 0.5), 2.0)
	for b: Build in game.world.builds:
		if b.c.distance_to(me) < 70.0:
			for i in b.path.size() - 1:
				draw_line(to.call(b.to_world(b.path[i])), to.call(b.to_world(b.path[i + 1])), Color(0.78, 0.6, 0.38, 0.6), 4.0)
	if game.mode == "dominio":
		for f in game.flags:
			_flag_box(font, to.call(f.pos), f, 8.0)
	elif game.mode == "sequencia":       # as que estão em jogo ficam na borda quando longe; as outras, só se cabem no mapa
		var on := [game.front(game.my_team()), game.front(1 - game.my_team())]
		for i in game.flags.size():
			if i in on or game.flags[i].pos.distance_to(me) * k < r - 6.0:
				_flag_box(font, to.call(game.flags[i].pos), game.flags[i], 8.0 if i in on else 5.5)
	if game.hot:
		for e: Array in game.hot.rims(game.my_team()):      # até onde vão as camadas excluídas da minha zona
			for i in 120:
				var a: Vector2 = c + (e[0] + Vector2.from_angle(i * TAU / 120.0) * e[1] - me).rotated(player.yaw) * k
				var b: Vector2 = c + (e[0] + Vector2.from_angle((i + 0.55) * TAU / 120.0) * e[1] - me).rotated(player.yaw) * k
				if a.distance_to(c) < r and b.distance_to(c) < r:
					draw_line(a, b, Color(1, 1, 1, 0.75), 2.0, true)
		for t in game.hot.count():
			var z := game.hot.at[t]
			var zr := game.hot.radius * k
			var col := game.hot.tint(t)
			var zc := c + (z - me).rotated(player.yaw) * k
			var off := zc.distance_to(c)
			if off < r + zr - 4.0:               # a parte dela que cabe no mapa
				var ring := PackedVector2Array()
				var rim := PackedVector2Array()
				for i in 72:
					ring.append(zc + Vector2.from_angle(i * TAU / 72.0) * zr)
					rim.append(c + Vector2.from_angle(i * TAU / 72.0) * r)
				for part in Geometry2D.intersect_polygons(ring, rim):
					if part.size() > 2:
						draw_colored_polygon(part, Color(col, 0.2))
				for i in 72:
					var a := ring[i]
					var b := ring[(i + 1) % 72]
					if a.distance_to(c) < r and b.distance_to(c) < r:
						draw_line(a, b, col, 2.0, true)
			if off < r - 12.0:
				draw_circle(zc, 3.0, col)
				var h := game.hot.heading[t].rotated(player.yaw)
				if h != Vector2.ZERO:            # para onde ela anda
					var tip := zc + h * 14.0
					draw_colored_polygon(PackedVector2Array([tip, tip - h * 7.0 + h.orthogonal() * 5.0, tip - h * 7.0 - h.orthogonal() * 5.0]), col)
			else:                                # centro longe: um anel na borda, do lado em que ele está
				zc = to.call(z)
				draw_circle(zc, 6.0, Color(col, 0.35))
				draw_arc(zc, 6.0, 0, TAU, 20, col, 2.0, true)
	if game.maleta and game.bip_at != Vector2.INF:
		_case_mark(to.call(game.bip_at), 7.0)
	for q: Caixa in game.crates:
		if q.team == game.my_team():
			MapPanel.icon(self, to.call(q.p2()), 5.5, Match.COLORS[q.team], q.landed)
	var camp: Fob = game.fobs[game.my_team()]
	if camp:
		Fob.icon(self, to.call(camp.p2()), 6.0, Match.COLORS[camp.team])
	camp = game.fobs[1 - game.my_team()]
	if camp and camp.known:
		Fob.icon(self, to.call(camp.p2()), 6.0, Match.COLORS[camp.team])
	for u in game.squads[game.my_team()].units:
		if u != player and u.alive:
			var p: Vector2 = to.call(u.p2())
			draw_circle(p, 6.5, MATE.darkened(0.35) if u in _mates() else Match.COLORS[game.my_team()])
			draw_string(font, p + Vector2(-4, 4), Roster.CLASSES[u.cls].letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	for u in game.squads[game.my_team()].units:
		if u != player and u.down:
			_cross(to.call(u.p2()), 7.5, RED)
	for u in seen:
		var p: Vector2 = to.call(u.p2())
		draw_circle(p, 7.0, Color(0, 0, 0, 0.6))
		draw_circle(p, 5.5, Color(1.0, 0.25, 0.18))
	# fora do UAV, adversário só aparece depois de um tag, por 5 s; no fim, a marca apaga
	for w in game.squads[game.my_team()].tagged():
		var left: float = game.squads[game.my_team()].tags[w] - game.clock
		var p: Vector2 = to.call(w.p2())
		var col := Color(1.0, 0.25, 0.18, clampf(left, 0.25, 1.0))
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, 0), p + Vector2(0, 8), p + Vector2(-7, 0)]), col)
		draw_arc(p, 11.0, -PI / 2, -PI / 2 + TAU * clampf(left / Squad.TAG_TIME, 0.0, 1.0), 24, col, 1.5, true)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(-5, 6), c + Vector2(5, 6)]), Color.WHITE)
