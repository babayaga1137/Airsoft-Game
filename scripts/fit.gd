class_name Fit
extends RefCounted
## Calibração: ajusta k_cd e k_cl a medidas reais (Gauss-Newton amortecido).

## data: [[distância m, altura da BB em relação à boca do cano em cm, velocidade m/s ou 0]]
## Devolve {ok, k_cd, k_cl, rms_cm, msg}. O cenário recebido não é alterado.
static func run(sc: Scenario, data: Array) -> Dictionary:
	var s := sc.copy()
	s.air = s.air.calm()
	s.height = maxf(s.height, 30.0)      # evita o chão durante a busca
	var nres := 0
	for d in data:
		nres += 1 + int(d[2] > 0.0)
	if nres < 2:
		return {"ok": false, "msg": "Preencha pelo menos duas medidas."}
	var has_spin := s.l.spin() > 1.0
	var p := Vector2(s.l.k_cd, s.l.k_cl)
	var r := _res(s, data, p)
	var lam := 1e-2
	for it in 25:
		var h := 1e-3
		var ja := _sub(_res(s, data, p + Vector2(h, 0)), r, h)
		var jb := _sub(_res(s, data, p + Vector2(0, h)), r, h)
		var a := _dot(ja, ja) * (1.0 + lam) + 1e-9
		var b := _dot(ja, jb)
		var c := _dot(jb, jb) * (1.0 + lam) + 1e-9
		var g := Vector2(_dot(ja, r), _dot(jb, r))
		var det := a * c - b * b
		var dp := Vector2(c * g.x - b * g.y, a * g.y - b * g.x) / -det if has_spin and absf(det) > 1e-12 else Vector2(-g.x / a, 0)
		var q := (p + dp).clamp(Vector2(0.3, 0.1), Vector2(3.0, 5.0))
		var r2 := _res(s, data, q)
		if _dot(r2, r2) < _dot(r, r):
			var small := q.distance_to(p) < 1e-5
			p = q
			r = r2
			lam = maxf(lam * 0.3, 1e-6)
			if small:
				break
		else:
			lam *= 8.0
			if lam > 1e6:
				break
	return {"ok": true, "k_cd": p.x, "k_cl": p.y, "rms_cm": sqrt(_dot(r, r) / r.size()),
		"msg": "" if nres > 2 else "Com só 2 medidas o ajuste passa exato pelos pontos: o resíduo não informa a qualidade."}

static func _res(s: Scenario, data: Array, p: Vector2) -> PackedFloat64Array:
	s.l.k_cd = p.x
	s.l.k_cl = p.y
	var tr := Track.compute(s, 1.0 / 120.0, 6.0)
	var o := PackedFloat64Array()
	for d in data:
		var f := tr.find_dist(d[0])
		o.append((tr.at("altura", f) - s.height) * 100.0 - d[1] if f >= 0.0 else 1000.0)
		if d[2] > 0.0:
			o.append((tr.at("vel", f) - d[2]) * 2.0 if f >= 0.0 else 100.0)      # 0,5 m/s pesa como 1 cm
	return o

static func _sub(a: PackedFloat64Array, b: PackedFloat64Array, h: float) -> PackedFloat64Array:
	var o := PackedFloat64Array()
	for i in a.size():
		o.append((a[i] - b[i]) / h)
	return o

static func _dot(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	var s := 0.0
	for i in a.size():
		s += a[i] * b[i]
	return s
