extends Node
## IA: qualidade dos abrigos (construção, objeto firme, palete e natureza) e avanço por lances.
## Conferência: godot --headless --path . --fixed-fps 60 tests/zi.tscn
var m
var bad := 0
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)
func open(sd, place, n):
	var c = m.setup.cfg.duplicate(); c.skill = "Veterano"; c.merge({"place": place, "allies": n, "foes": n, "cls": "assault", "map": "medio", "seed": sd, "mode": "dominio", "watch": true}, true)
	m.start("mata", c); await w(3)
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	for place in (["mata", "cidade", "fabrica"] if OS.get_environment("Z_MAPA") == "" else [OS.get_environment("Z_MAPA")]):
		print(place); var n = [0, 0, 0]; var wall = 0; var open_ = 0; var by = [0, 0, 0, 0]
		for sd in [3, 4, 5]:
			await open(sd, place, 1); var g = m.game; var b = g.units.filter(func(u): return u is Bot)[0]; var sp = b.get_world_3d().direct_space_state
			for k in g.nav.covers:
				by[k.tier] += 1
				if not k.has("corner"): continue
				var t = k.c - k.u * 30.0 + k.v * 20.0; var s = Nav.spot(k, t); n[0] += 1
				var q = PhysicsShapeQueryParameters3D.new(); q.shape = SphereShape3D.new(); q.shape.radius = 0.15; q.collision_mask = 1
				for p in [s.hide, s.peeks[0]]:
					q.transform.origin = Vector3(p.x, m.world.height(p.x, p.y) + 0.9, p.y); wall += int(not sp.intersect_shape(q, 1).is_empty())
				# a 3 m do canto, para não contar carros e casas vizinhas: a quina tapa quem se esconde e libera quem espia
				var eye = b._w3(k.c - k.u * 2.4 + k.v * 1.6, 1.4)
				n[1] += int(not sp.intersect_ray(PhysicsRayQueryParameters3D.create(eye, b._w3(s.hide, 0.9), 1)).is_empty()); open_ += int(sp.intersect_ray(PhysicsRayQueryParameters3D.create(eye, b._w3(s.peeks[0], 1.5), 1)).is_empty())
		ok(n[0] > 20 and wall == 0, "  %d quinas de construção; lugares dentro de parede: %d" % [n[0], wall])
		ok(n[1] >= n[0] * 0.95 and open_ >= n[0] * 0.9, "  escondido atrás da quina: %d de %d; espiando se vê o adversário: %d" % [n[1], n[0], open_])
		ok(by[1] > 0 and by[2] > 0 and by[3] > 0, "  abrigos por nível: %d em construções, %d objetos firmes, %d paletes e natureza" % by.slice(1))
		await pick(); await rushes(place)
	print("FIM, falhas: ", bad); get_tree().quit()

## Com uma construção um pouco mais longe que um palete ou uma árvore, o bot escolhe a construção; sob fogo, o que está ao lado.
func pick():
	var g = m.game; var b = g.units.filter(func(u): return u is Bot)[0]; var tot = 0; var good = 0
	for u in g.units: if u is Bot: u.set_physics_process(false)
	for k in g.nav.covers:
		if not k.has("corner") or tot >= 40: continue
		var t = k.c - k.u * 30.0 + k.v * 20.0; var h = Nav.spot(k, t).hide
		if g.squads[b.team].legal(h) != h or not b.shields(Nav.spot(k, t), t): continue
		for z in g.nav.near(h, 9.0):
			if z.tier != 3: continue
			var s = Nav.spot(z, t)
			if s.is_empty() or s.hide.distance_to(h) < 4.0 or g.nav.is_shut(s.hide) or g.squads[b.team].legal(s.hide) != s.hide: continue
			var at = s.hide; b.global_position = b._w3(at, 0.0); b.cell.anchor = at; b._leave_cover(); b.supp = 0.0
			if b._seek(at, t, 8.0, false): tot += 1; good += int(b.cov_k.tier < 3)
			b._leave_cover(); break
	ok(tot == 0 or good >= tot * 0.8, "  junto de um palete ou árvore, com construção ou objeto firme por perto: escolheu o melhor em %d de %d" % [good, tot])

## Partida de bots: perto do adversário só corre uma dupla de cada vez, para um abrigo, e chega nele.
func rushes(place):
	await open(3, place, 8); var g = m.game; var both = 0; var tot = 0; var far = []; var last = {}
	for i in 60 * 260:      # mapas grandes: o primeiro contato demora mais
		await w(1)
		if i % 15 or g.over: continue
		for q in g.squads:
			for c in q.cells:
				if not c.hopping or not c.close: continue
				var run = c.crew.filter(func(u): return is_instance_valid(u) and u.alive and u.task == "lance" and not u.settled())
				if run.is_empty(): continue
				tot += 1; both += int(run.size() > 2)
				for u in run: if last.get(u) != c.hop_t: last[u] = c.hop_t; far.append(u.p2().distance_to(u.post))
	var st = [g.squads[0].stats, g.squads[1].stats]; var l = st[0].lances + st[1].lances; var a = st[0].abrigados + st[1].abrigados; far.sort()
	ok(l > 20 and both <= tot * 0.02,      # raro: a dupla anterior passou dos 8 s do lance e ainda corre
		 "  %d lances; mais de dois do esquadrão correndo juntos perto do adversário: %d de %d amostras" % [l, both, tot])
	ok(a > l * 0.4, "  terminaram num abrigo: %d de %d (os outros caíram, pararam para responder ou não havia abrigo)" % [a, l])
	if far.size() > 5: ok(far[far.size() / 2] < 22.0, "  corrida mediana perto do adversário: %.0f m; 90%% até %.0f m" % [far[far.size() / 2], far[int(far.size() * 0.9)]])
