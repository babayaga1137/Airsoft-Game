class_name Validation
extends RefCounted
## Testes de validação física e convergência. Usados pela linha de comando e pelo Laboratório.

var rows: Array = []        ## [ok, nome, detalhe]

func check(name: String, ok: bool, detail := "") -> void:
	rows.append([ok, name, detail])

func fails() -> int:
	return rows.filter(func(r: Array) -> bool: return not r[0]).size()

func run() -> Validation:
	var air := Air.new()
	air.wind_speed = 2.0
	air.gust = 0.0
	air.refresh()
	# Referência: SciPy DOP853, dupla precisão, tolerância 1e-10, escrita à parte.
	for c in [
		[2.0, 0.40, 0.5, Vector3(-0.80078, 0.02984, -58.57500), 1520.631],
		[1.2, 0.25, 0.3, Vector3(-1.00519, 0.95377, -48.02917), 1376.393],
		[3.0, 0.48, 0.6, Vector3(-0.76509, -0.49000, -67.05428), 1390.129],
		[1.0, 0.20, 0.0, Vector3(-0.96316, -3.18057, -44.31389), 0.0]]:
		var l := Loadout.new()
		l.energy = c[0]; l.mass_g = c[1]; l.hop = c[2]
		var b := Solver.make(l, air, 3.0)
		b.ground_ref = -1.545
		for k in 240:
			b.step(1.0 / 240.0)
		var e: float = b.pos.distance_to(c[3])
		check("Solver independente, %.1f J e %.2f g" % [c[0], c[1]], e < 5e-4 and absf(b.omega.length() - c[4]) < 0.1, "diferença de %.2f mm em %.1f m" % [e * 1000, -b.pos.z])
	_convergence()
	# Vácuo
	var va := air.copy()
	va.auto_rho = false; va.rho = 1e-12; va.refresh(); va.mu = 1e-12
	var v := Solver.make(Loadout.new(), va, 100.0)
	var v0 := v.vel
	for k in 240:
		v.step(1.0 / 240.0)
	check("Vácuo: parábola exata", v.pos.distance_to(v0 + Vector3(0, -va.gravity * 0.5, 0)) < 1e-3)
	va.rho = 0.0
	var vz := Solver.make(Loadout.new(), va, 100.0)
	vz.step(0.5)
	check("Densidade zero não gera valores inválidos", vz.pos.is_finite() and vz.omega.is_finite())
	# Velocidade terminal
	var calm := air.calm()
	var f := BB.new()
	f.setup(2.5e-4, 5.95e-3, calm)
	for k in 240 * 8:
		f.step(1.0 / 240.0)
	var vt := f.vel.length()
	f.probe()
	check("Queda livre: arrasto iguala o peso", absf(f.o_drag.length() / (2.5e-4 * calm.gravity) - 1.0) < 0.01, "%.1f m/s para 0.25 g" % vt)
	# Quique
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var worst := 1e9
	for k in 4000:
		f.vel = Vector3(rng.randfn(0, 40), -absf(rng.randfn(0, 40)) - 0.1, rng.randfn(0, 40))
		f.omega = Vector3(rng.randfn(0, 2000), rng.randfn(0, 2000), rng.randfn(0, 2000))
		worst = minf(worst, f.bounce(Vector3.UP, rng.randf(), rng.randf()))
	check("Quique nunca cria energia", worst > -1e-7, "4000 casos")
	_directions()
	_coherence()
	_noise()
	_dispersion()
	_calibration()
	return self

func _convergence() -> void:
	var s := Scenario.new()
	s.air.gust = 0.0
	s.height = 30.0
	var at := func(dt: float) -> Vector3:
		var b := s.fire()
		for k in roundi(1.0 / dt):
			b.step(dt)
		return b.pos
	var best: Vector3 = at.call(1.0 / 1920.0)
	var e1: float = best.distance_to(at.call(1.0 / 15.0))
	var e2: float = best.distance_to(at.call(1.0 / 30.0))
	var e3: float = best.distance_to(at.call(1.0 / 240.0))
	check("Convergência: reduzir o passo reduz o erro", e2 < e1 * 0.4 and e3 < 1e-3, "1/15 s: %.1f mm; 1/30 s: %.1f mm; 1/240 s (em uso): %.3f mm, no limite da precisão simples" % [e1 * 1000, e2 * 1000, e3 * 1000])

func _directions() -> void:
	var s := Scenario.new()
	s.air.wind_speed = 0.0; s.air.gust = 0.0; s.air.refresh()
	var end := func(tilt: float, rpm: float) -> Vector3:
		s.l.axis_tilt = tilt; s.l.spin_mode = "rpm"; s.l.rpm = rpm; s.height = 30.0
		var tr := Track.compute(s, 1.0 / 240.0, 0.8)
		return tr.pos[-1]
	var z: Vector3 = end.call(0.0, 0.0)
	check("Backspin sobe, topspin desce", end.call(0.0, 15000.0).y > z.y + 0.3 and end.call(180.0, 15000.0).y < z.y - 0.3)
	check("Sidespin desvia para o lado certo", end.call(90.0, 15000.0).x > 0.3 and end.call(-90.0, 15000.0).x < -0.3)
	s.air.wind_speed = 3.0; s.air.wind_from = 90.0; s.air.refresh()
	check("Vento da direita empurra para a esquerda", end.call(0.0, 0.0).x < -0.3)

func _coherence() -> void:
	var s := Scenario.new()
	s.sp("energy", 1.5)
	s.sp("mass_g", 0.25)
	var a := is_equal_approx(s.l.energy, 1.5)
	var v0: float = s.gp("speed")
	s.sp("hold", "velocidade")
	s.sp("mass_g", 0.45)
	var b := absf(s.gp("speed") - v0) < 1e-3 and absf(s.l.energy - 0.5 * 0.00045 * v0 * v0) < 1e-6
	s.sp("fps", 400.0)
	var c := absf(s.l.energy - 0.5 * 0.00045 * pow(121.92, 2)) < 1e-3
	s.sp("density", 2.0)
	check("Massa, velocidade, energia e densidade coerentes", a and b and c and absf(s.l.mass() / s.l.volume() - 2000.0) < 0.1)
	var j: Variant = JSON.parse_string(JSON.stringify(s.to_dict()))
	var r := Scenario.from_dict(j)
	check("JSON: exportar e importar preserva o cenário", r != null and JSON.stringify(r.to_dict()) == JSON.stringify(s.to_dict()))

func _noise() -> void:
	var a := Air.new()
	a.gust = 0.0; a.turb = 1.0; a.wind_speed = 0.0; a.refresh()
	var q := 0.0
	for i in 6000:
		q += pow(a.fluct(Vector3(i * 7.31, i * 3.7, i * 1.93), 0.0).x, 2)
	check("Turbulência: desvio-padrão igual ao pedido", absf(sqrt(q / 6000.0) - 1.0) < 0.12, "%.2f m/s para 1.00" % sqrt(q / 6000.0))

func _dispersion() -> void:
	# Só com erro angular do cano, o desvio lateral tem de ser ângulo x distância.
	var s := Scenario.new()
	for k in ["sd_speed", "sd_hop", "sd_axis_deg", "sd_mass", "tol_d", "oval", "cg", "wake"]:
		s.l.set(k, 0.0)
	s.l.sd_bore = 1.0
	s.air.wind_speed = 0.0; s.air.gust = 0.0; s.air.refresh()
	var r := MonteCarlo.run(s, 400, 40.0)
	check("Monte Carlo: desvio = ângulo x distância", absf(r.sd.x / 0.04 - 1.0) < 0.12, "%.1f cm; esperado 4.0 cm" % (r.sd.x * 100))

func _calibration() -> void:
	var s := Scenario.new()
	s.air = s.air.calm()
	s.height = 30.0
	s.l.k_cd = 1.12; s.l.k_cl = 0.85
	var tr := Track.compute(s)
	var data := []
	for d in [30.0, 50.0, 65.0]:
		var f := tr.find_dist(d)
		data.append([d, (tr.at("altura", f) - 30.0) * 100.0, 0.0])
	s.l.k_cd = 1.0; s.l.k_cl = 1.0
	var r := Fit.run(s, data)
	check("Calibração recupera coeficientes conhecidos", r.ok and absf(r.k_cd - 1.12) < 0.01 and absf(r.k_cl - 0.85) < 0.01, "Cd x%.3f (1.12) e Cl x%.3f (0.85)" % [r.get("k_cd", 0), r.get("k_cl", 0)])
