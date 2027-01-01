extends Node
## Domínio: pontos sorteados em triângulo e equilibrados, nos três cenários; nos outros modos, em linha como antes.
## Conferência: godot --headless --path . --fixed-fps 60 tests/pontos.tscn   (PONTOS_N=sementes por cenário e tamanho)
## Vista de cima em /tmp/pontos_*.png: PONTOS_IMG=1 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . tests/pontos.tscn
var m
var bad := 0
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)
func open(place, size, s, mode := "dominio"):
	var c = m.setup.cfg.duplicate(); c.merge({"place": place, "allies": 1, "foes": 1, "cls": "assault", "map": size, "seed": s, "mode": mode, "weather": "nublado"}, true); m.start("mata", c); await w(2)
func walk(a, b):
	var r = m.game.nav.path(a, b); var d = 0.0; var p = a
	if r.is_empty() or r[-1].distance_to(b) > 4.0: return INF
	for q in r: d += p.distance_to(q); p = q
	return d
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	if OS.get_environment("PONTOS_IMG") != "": await images(); get_tree().quit(); return
	var n = int(OS.get_environment("PONTOS_N")) if OS.get_environment("PONTOS_N") != "" else 6
	for place in ["mata", "cidade", "fabrica"]:
		var line = 0; var air = 0.0; var foot = []; var shut = 0; var asym = 0; var seen = {}; var near = 0; var safe = INF; var gap = INF; var mid = []; var few = 99
		for size in ["pequeno", "medio", "grande", "enorme"]: for s in range(1, n + 1):
			await open(place, size, s); var wd = m.world; var f = wd.flags.map(func(q): return q.pos); var b = wd.bases; var nav = m.game.nav; few = mini(few, wd.builds.size())
			seen[str(f)] = true
			var h = absf((f[1] - f[0]).cross((f[2] - f[0]).normalized())); if h < 8.0: line += 1; print("  em linha: ", place, " ", size, " ", s, " ", f)
			for q in [[f[0].distance_to(b[0]), f[2].distance_to(b[1])], [f[1].distance_to(b[0]), f[1].distance_to(b[1])], [f[0].distance_to(b[1]), f[2].distance_to(b[0])], [f[0].distance_to(f[1]), f[2].distance_to(f[1])]]: air = maxf(air, absf(q[0] - q[1]))
			if f[0].distance_to(b[0]) < f[1].distance_to(b[0]) and f[0].distance_to(b[0]) < 0.81 * f[0].distance_to(b[1]) and f[2].distance_to(b[1]) < 0.81 * f[2].distance_to(b[0]): near += 1
			else: print("  A ou C longe da base: ", place, " ", size, " ", s, " ", f, " ", b[0])
			safe = minf(safe, f[0].distance_to(b[0]) - World.ZONE_R - Match.FLAG_R); gap = minf(gap, minf(f[0].distance_to(f[1]), f[0].distance_to(f[2]))); mid.append(f[1].length())
			for q in [[f[0], f[2]], [f[1], f[1]]]:
				var x = walk(b[0], q[0]); var y = walk(b[1], q[1])
				if x == INF or y == INF: shut += 1; print("  sem caminho: ", place, " ", size, " ", s)
				else: foot.append(100.0 * absf(x - y) / minf(x, y))
			for i in range(-Nav.LIM + 2, Nav.LIM - 1): for j in range(0, Nav.LIM - 1): if nav.grid.is_point_solid(Vector2i(i, j)) != nav.grid.is_point_solid(Vector2i(-i, -j)): asym += 1
		foot.sort(); var k = n * 4
		ok(line == 0, "%s: %d mapas, nenhum com os três pontos em linha" % [place, k]); ok(seen.size() > k * 0.8, "  %d disposições diferentes" % seen.size())
		ok(air <= 2.5, "  em linha reta, a diferença entre os times é de até %.1f m" % air); ok(near == k, "  A mais perto do Azul e C do Amarelo; B a até %.0f m do centro do mapa" % mid.max())
		ok(safe > 0 and gap >= 32, "  círculo a pelo menos %.0f m da área do spawn; pontos a pelo menos %.0f m um do outro" % [safe, gap])
		ok(shut == 0 and foot[foot.size() / 2] < 8.0, "  a pé, diferença mediana de %.1f%%, 90%% até %.1f%%, máxima de %.1f%%" % [foot[foot.size() / 2], foot[int(foot.size() * 0.9)], foot[-1]])
		ok(asym == 0, "  malha espelhada (%d diferenças); no mínimo %d construções" % [asym, few])
		for mode in ["posse", "eliminacao"]:
			await open(place, "medio", 3, mode); var f = m.world.flags; ok(f[1].pos == Vector2.ZERO and f[2].pos == -f[0].pos and m.world.sites.filter(func(q): return not q.has("lone")).size() == 3, "  %s: lugares como antes" % mode)
	print("FIM, falhas: ", bad); get_tree().quit()
func images():
	for place in ["mata", "cidade", "fabrica"]: for s in [1, 2]:
		await open(place, "medio", s); var cam = Camera3D.new(); add_child(cam); cam.projection = 1; cam.size = m.world.half * 2.05; cam.far = 600; cam.position = Vector3(0, 250, 0); cam.rotation.x = -PI / 2; m.hud.visible = false; m.game.process_mode = 4; m.player.process_mode = 4; m.set_process(false); m.set_physics_process(false); m.world.clima.set_process(false)
		for q in m.world.find_children("*", "WorldEnvironment", true, false): q.environment.fog_enabled = false
		if m.player.get_viewport().get_camera_3d(): m.player.get_viewport().get_camera_3d().clear_current(false)
		cam.make_current()
		for f in m.world.flags:
			var c = MeshInstance3D.new(); c.mesh = CylinderMesh.new(); c.mesh.height = 0.5; c.mesh.top_radius = 9; c.mesh.bottom_radius = 9; c.mesh.material = StandardMaterial3D.new(); c.mesh.material.albedo_color = Color.YELLOW if f.id == "C" else (Color.CYAN if f.id == "A" else Color.WHITE); c.mesh.material.shading_mode = 0; m.world.add_child(c); c.position = Vector3(f.pos.x, 60, f.pos.y)
			var l = Label3D.new(); l.text = f.id; l.font_size = 512; l.pixel_size = 0.03; l.modulate = Color.BLACK; l.outline_size = 0; m.world.add_child(l); l.position = Vector3(f.pos.x, 62, f.pos.y); l.rotation.x = -PI / 2
		for i in 2:
			var c = MeshInstance3D.new(); c.mesh = BoxMesh.new(); c.mesh.size = Vector3(16, 1, 8); c.mesh.material = StandardMaterial3D.new(); c.mesh.material.shading_mode = 0; c.mesh.material.albedo_color = [Color("2f6fff"), Color("ffcc00")][i]; m.world.add_child(c); c.position = Vector3(m.world.bases[i].x, 60, m.world.bases[i].y)
		await w(4); cam.make_current(); await w(2); await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png("/tmp/pontos_%s_%d.png" % [place, s]); cam.free()
