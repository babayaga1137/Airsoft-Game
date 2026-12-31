extends Node
## IA: fogo de supressão. O bot atira onde acha que o adversário está ou vai aparecer, só com o que o time viu ou ouviu.
## Conferência: godot --headless --path . --fixed-fps 60 tests/za.tscn
var m
var bad := 0
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)

func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	for place in (["mata", "cidade", "fabrica"] if OS.get_environment("Z_MAPA") == "" else [OS.get_environment("Z_MAPA")]):
		print(place)
		var c = m.setup.cfg.duplicate(); c.skill = "Veterano"; c.merge({"place": place, "allies": 1, "foes": 1, "cls": "assault", "map": "medio", "seed": 4, "mode": "dominio", "watch": true}, true)
		m.start("mata", c); await w(3)
		var g = m.game; var b = g.squads[0].units.filter(func(u): return u is Bot)[0]; var e = g.squads[1].units[0]
		for u in g.units: u.set_physics_process(false)
		b.cls = "assault"
		var tot = 0; var has = 0; var far = 0; var seen_ = 0; var shots = 0; var late = 0; var fired = 0; var real = 0
		for i4 in g.nav.covers.size() * 6:
			var k = g.nav.covers[i4 / 6]
			if tot >= 40 or k.has("post"): continue
			var a = Vector2.from_angle(i4 * TAU / 6.0); var at = g.nav.free_near(k.c + a * 28.0)
			var s = Nav.spot(k, at)
			if s.is_empty() or g.squads[0].legal(at) != at or g.nav.is_shut(s.hide) or at.distance_to(k.c) < 22.0: continue
			# só conta quem tem o abrigo à vista: com uma casa inteira no meio, não há onde atirar
			var front = k.c + (at - k.c).normalized() * 2.0
			if not b.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(b._w3(at, 1.6), b._w3(front, 1.2), 1)).is_empty(): continue
			tot += 1
			# o adversário sumiu atrás do abrigo k; na verdade está longe dali, do outro lado do bot
			e.global_position = b._w3(g.nav.free_near(at + a * 25.0), 0.0); e.velocity = Vector3.ZERO
			b.global_position = b._w3(at, 0.0); b._leave_cover(); b.dest = Vector2.INF; b.stance = "em pé"; b.eye = 1.6; b.supp = 0.0; b.speed = 0.0; b.seen = false; b.target = null
			b.ammo = b.gun.mag; b.spare = 16; b.reload_t = 0.0; b.pist = false; b._guess_t = 0.0; b._cool = 0.0; b.cov_k = null
			b.task = "suprimir"; b.post = at; b.face = s.hide; b.cell.focus = s.hide
			g.squads[0].contacts = {e: {"pos": s.hide, "t": g.clock - 2.0, "err": 0.0, "y": g.world.height(s.hide.x, s.hide.y), "v": Vector2.ZERO}}
			b.guess = Vector3.INF; b._guess(0.2)
			if b.guess == Vector3.INF: continue
			has += 1; var p = Vector2(b.guess.x, b.guess.z)
			far += int(p.distance_to(s.hide) > 9.0); real += int(p.distance_to(e.p2()) < 9.0)
			b._friend_line(Vector2.INF); var n = b.ammo
			for i in 150: b._aim(1.0 / 60.0)
			fired += int(b.ammo < n); shots += n - b.ammo
			g.squads[0].contacts[e].t = g.clock - 16.0; b._guess_c = g.squads[0].contacts[e]; n = b.ammo
			for i in 60: b._aim(1.0 / 60.0)
			late += n - b.ammo
		ok(tot > 15 and has >= tot * 0.8, "  adversário sumiu atrás de um abrigo: o bot escolheu onde mirar em %d de %d" % [has, tot])
		ok(far == 0 and real == 0, "  palpites a mais de 9 m de onde ele sumiu: %d; perto de onde ele realmente está: %d" % [far, real])
		ok(fired >= has * 0.7, "  atirou em 2,5 s em %d de %d, em média %.0f tiros" % [fired, has, float(shots) / maxi(fired, 1)])
		ok(late == 0, "  tiros 16 s depois do último contato: %d" % late)
		g.squads[0].contacts = {}; b._guess_t = 0.0; b._guess_c = {"t": -99.0, "pos": Vector2.ZERO}; b._guess(0.2)
		ok(b.guess == Vector3.INF, "  sem contato nenhum, não inventa alvo")
	print("FIM, falhas: ", bad); get_tree().quit()
