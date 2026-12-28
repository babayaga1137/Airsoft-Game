extends SceneTree
## Verificação da física. Rodar:  godot --headless --path . -s tests/test_ballistics.gd
var fails := 0

func check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s  %s" % ["OK   " if ok else "FALHA", name, detail])
	if not ok:
		fails += 1

func _init() -> void:
	var air := Air.new()
	air.wind_speed = 2.0
	air.refresh()
	# 1) Estado após 1 s, com vento lateral de 2 m/s, contra solução de referência
	#    (SciPy DOP853, dupla precisão, tolerância 1e-10), implementada à parte.
	var ref := [
		[2.0, 0.40, 0.5, Vector3(-0.80078, 0.02984, -58.57500), 37.58277, 1520.631],
		[1.2, 0.25, 0.3, Vector3(-1.00519, 0.95377, -48.02917), 27.44917, 1376.393],
		[3.0, 0.48, 0.6, Vector3(-0.76509, -0.49000, -67.05428), 43.74900, 1390.129],
		[1.0, 0.20, 0.0, Vector3(-0.96316, -3.18057, -44.31389), 24.70826, 0.0]]
	for c in ref:
		var l := Loadout.new()
		l.energy = c[0]; l.mass_g = c[1]; l.hop = c[2]
		var b := Solver.make(l, air, 3.0)
		b.ground_ref = -1.545
		for k in 240:
			b.step(1.0 / 240.0)
		var err: float = b.pos.distance_to(c[3])
		check("referência %.1f J %.2f g" % [c[0], c[1]], err < 0.0005 and absf(b.omega.length() - c[5]) < 0.1, "erro %.2f mm em %.1f m" % [err * 1000, -b.pos.z])
	# 2) No vácuo: parábola exata e rotação constante
	air.rho = 1e-12
	air.mu = 1e-12
	var v := Solver.make(Loadout.new(), air, 100.0)
	var v0 := v.vel
	var w0 := v.omega
	for k in 240:
		v.step(1.0 / 240.0)
	check("vácuo = parábola", v.pos.distance_to(v0 + Vector3(0, -BB.G * 0.5, 0)) < 1e-3 and v.omega.distance_to(w0) < 0.01)
	# 3) Velocidade terminal: arrasto = peso
	air.wind_speed = 0.0
	air.refresh()
	var f := BB.new()
	f.setup(2.5e-4, 5.95e-3, air)
	for k in 240 * 8:
		f.step(1.0 / 240.0)
	var vt := f.vel.length()
	var drag := 0.5 * air.rho * f.area * vt * vt * BB.cd_static(air.rho * vt * 5.95e-3 / air.mu)
	check("velocidade terminal", absf(drag / (2.5e-4 * BB.G) - 1.0) < 0.01, "%.1f m/s para 0,25 g" % vt)
	# 4) Quiques nunca criam energia
	seed(3)
	var worst := 1e9
	for k in 20000:
		f.vel = Vector3(randfn(0, 40), -absf(randfn(0, 40)) - 0.1, randfn(0, 40))
		f.omega = Vector3(randfn(0, 2000), randfn(0, 2000), randfn(0, 2000))
		worst = minf(worst, f.bounce(Vector3.UP, randf(), randf()))
	check("quique não cria energia", worst > -1e-7, "20000 casos")
	# 5) Mais pesada, mesma energia: conserva mais energia longe
	var l2 := Loadout.new()
	l2.mass_g = 0.25
	l2.hop = Solver.auto_hop(l2, air)
	var a := Solver.run(l2, air, 0.0).v[40]
	l2.mass_g = 0.45
	l2.hop = Solver.auto_hop(l2, air)
	var b2 := Solver.run(l2, air, 0.0).v[40]
	check("0,45 g retém mais energia a 40 m que 0,25 g", 0.45 * b2 * b2 > 0.25 * a * a, "%.2f x %.2f J" % [0.000225 * b2 * b2, 0.000125 * a * a])
	# 6) Zero: a BB passa pela visada na distância escolhida
	l2.zero_elev = Solver.elevation_for(l2, air, 50.0)
	check("zero a 50 m", absf(Solver.run(l2, air, l2.zero_elev).y[50]) < 0.002)
	print("RESULTADO: ", "tudo certo" if fails == 0 else "%d falha(s)" % fails)
	quit(fails)
