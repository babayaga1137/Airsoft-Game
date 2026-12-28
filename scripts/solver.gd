class_name Solver
extends RefCounted
## Trajetórias previstas (sem rajada nem dispersão): gráfico, tabela, zero e hop automático.

class Traj:
	var y := PackedFloat32Array()     ## altura em relação à linha de visada (m), a cada 1 m
	var x := PackedFloat32Array()     ## deriva lateral (m), + = direita
	var v := PackedFloat32Array()
	var t := PackedFloat32Array()
	var spin := PackedFloat32Array()  ## rad/s
	var peak := 0.0                   ## subida máxima em relação ao eixo do cano na saída (m)

static func make(l: Loadout, air: Air, elev_mrad: float, wind_mrad := 0.0, hop := -1.0) -> BB:
	var b := BB.new()
	b.setup(l.mass(), l.diameter_mm * 1e-3, air)
	var el := elev_mrad * 1e-3
	var az := wind_mrad * 1e-3
	b.vel = Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el)) * l.muzzle_speed()
	b.omega = Vector3(l.spin(hop), 0, 0)      # +X = backspin para quem atira em -Z
	return b

## Simula com o olho a `eye` m do chão, até `dist` m ou até tocar o solo.
static func run(l: Loadout, air: Air, elev: float, dist := 120.0, eye := 1.6, wind := 0.0, hop := -1.0, dt := 1.0 / 240.0) -> Traj:
	var b := make(l, air, elev, wind, hop)
	b.ground_ref = l.sight_height - eye
	var o := Traj.new()
	var next := 0.0
	var axis := b.vel.normalized()
	while b.time < 8.0:
		var p := b.pos; var v0 := b.vel; var t0 := b.time
		b.step(dt)
		var d0 := -p.z
		var d1 := -b.pos.z
		if d1 <= d0:
			break
		while next <= d1 and next <= dist:
			var f := (next - d0) / (d1 - d0)
			var q := p.lerp(b.pos, f)
			o.y.append(q.y - l.sight_height)
			o.x.append(q.x)
			o.v.append(v0.lerp(b.vel, f).length())
			o.t.append(lerpf(t0, b.time, f))
			o.spin.append(b.omega.length())
			next += 1.0
		o.peak = maxf(o.peak, b.pos.y + b.pos.z * axis.y / -axis.z * 1.0)
		if next > dist or b.pos.y < b.ground_ref:
			break
	return o

## Elevação (mrad) para acertar `drop` m em relação à visada, na distância `d`.
static func elevation_for(l: Loadout, air: Air, d: float, drop := 0.0) -> float:
	var e0 := 0.0
	var e1 := 5.0
	var i := int(d)
	var h0 := _height(l, air, e0, d) - drop
	for k in 8:
		var h1 := _height(l, air, e1, d) - drop
		if absf(h1) < 1e-4 or absf(h1 - h0) < 1e-9:
			break
		var e2 := clampf(e1 - h1 * (e1 - e0) / (h1 - h0), -100.0, 300.0)
		e0 = e1; h0 = h1; e1 = e2
	return e1

static func _height(l: Loadout, air: Air, e: float, d: float) -> float:
	var tr := run(l, air, e, ceilf(d) + 1.0, 60.0)     # olho alto: não bate no chão
	var i := int(d)
	if tr.y.size() < i + 2:
		return -50.0
	return lerpf(tr.y[i], tr.y[i + 1], d - i)

## Hop que faz a BB subir no máximo `rise` m acima do eixo do cano (voo o mais reto possível).
static func auto_hop(l: Loadout, air: Air, rise := 0.20) -> float:
	var a := 0.0
	var b := 1.0
	for k in 14:
		var c := (a + b) * 0.5
		if run(l, air, 0.0, 90.0, 30.0, 0.0, c).peak > rise:
			b = c
		else:
			a = c
	return (a + b) * 0.5
