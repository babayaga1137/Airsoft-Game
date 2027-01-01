extends SceneTree
## Mede o agrupamento de cada classe (mediana da dispersão extrema em séries de 10 tiros,
## sem vento) e o fator que leva ao alvo de projeto.
## Rodar: godot --headless --path . -s tools/calibrate.gd
const GOAL := {"assault": [30.0, 0.40], "dmr": [60.0, 0.45], "support": [30.0, 1.50], "sniper": [60.0, 0.27], "pistol": [20.0, 0.50], "smg": [30.0, 0.40], "svd": [60.0, 0.45], "pkm": [30.0, 1.50], "srs": [60.0, 0.27]}
func es(cls: String, dist: float, k: float) -> float:
	var s := Scenario.new()
	s.air.wind_speed = 0.0; s.air.gust = 0.0; s.air.refresh()
	s.l = Roster.make(cls, s.air)
	s.height = 30.0
	for q in ["sd_speed", "sd_hop", "sd_axis_deg", "sd_bore"]:
		s.l.set(q, s.l.get(q) * k)
	var r := MonteCarlo.run(s, 400, dist)
	var g := PackedFloat32Array()
	for i in range(0, r.hits.size() - 9, 10):
		var m := 0.0
		for a in 10:
			for b in a:
				m = maxf(m, r.hits[i + a].distance_to(r.hits[i + b]))
		g.append(m)
	g.sort()
	return g[g.size() / 2]
func _init() -> void:
	for c in Roster.WEAPONS:
		var d: float = GOAL[c][0]
		var lo := 0.1
		var hi := 5.0
		for i in 12:
			var k := (lo + hi) * 0.5
			if es(c, d, k) < GOAL[c][1]: lo = k
			else: hi = k
		var l := Roster.make(c, Air.new())
		print("%s fator %.2f  agora %.0f cm a %d m (alvo %.0f)  a30=%.0f a50=%.0f a60=%.0f  hop=%.2f rpm=%d alcance em pe=%d m" % [c, lo, es(c, d, 1.0) * 100, d, GOAL[c][1] * 100, es(c, 30, 1) * 100, es(c, 50, 1) * 100, es(c, 60, 1) * 100, l.hop, l.spin() * 9.549,
			Solver.run(l, Air.new().calm(), l.zero_elev).t.size() - 1])
	quit()
