class_name Track
extends RefCounted
## Trajetória calculada, com todas as grandezas em cada passo.

const VARS := {
	"altura": ["Altura", "m"], "vel": ["Velocidade", "m/s"], "energia": ["Energia cinética", "J"],
	"rpm": ["Rotação", "rpm"], "deriva": ["Desvio lateral", "cm"], "acel": ["Aceleração", "m/s²"],
	"arrasto": ["Força de arrasto", "mN"], "sust": ["Força de sustentação", "mN"], "dist": ["Distância", "m"],
	"tempo": ["Tempo", "s"], "re": ["Reynolds", ""], "alfa": ["Parâmetro de rotação w·r/U", ""],
	"cd": ["Coeficiente Cd", ""], "cl": ["Coeficiente Cl", ""], "vento": ["Vento lateral no ponto", "m/s"]}

var t := PackedFloat32Array()
var pos := PackedVector3Array()
var vel := PackedVector3Array()
var omega := PackedVector3Array()
var acc := PackedVector3Array()
var drag := PackedVector3Array()
var lift := PackedVector3Array()
var wind := PackedVector3Array()
var re := PackedFloat32Array()
var alfa := PackedFloat32Array()
var cl := PackedFloat32Array()
var cd := PackedFloat32Array()
var mass := 0.0
var weight := 0.0
var grounded := false

static func compute(s: Scenario, dt := Scenario.DT, t_max := 15.0) -> Track:
	var o := Track.new()
	var b := s.fire()
	o.mass = b.m
	o.weight = b.m * s.air.gravity
	b.extra_wind = s.air.fluct(b.pos, 0.0)
	o._add(b)
	while b.time < t_max and b.pos.length_squared() < 90000.0:
		b.extra_wind = s.air.fluct(b.pos, b.time)
		var p0 := b.pos
		var t0 := b.time
		b.step(dt)
		if b.pos.y <= 0.0 and p0.y > 0.0:
			var f := p0.y / (p0.y - b.pos.y)       # chegada ao solo
			b.pos = p0.lerp(b.pos, f)
			b.time = lerpf(t0, b.time, f)
			o._add(b)
			o.grounded = true
			break
		o._add(b)
	return o

func _add(b: BB) -> void:
	acc.append(b.probe())
	t.append(b.time)
	pos.append(b.pos)
	vel.append(b.vel)
	omega.append(b.omega)
	drag.append(b.o_drag)
	lift.append(b.o_lift)
	wind.append(b.o_wind)
	re.append(b.o_re)
	alfa.append(b.o_a)
	cl.append(b.o_cl)
	cd.append(b.o_cd)

func duration() -> float:
	return t[-1]

func value(k: String, i: int) -> float:
	match k:
		"altura": return pos[i].y
		"vel": return vel[i].length()
		"energia": return 0.5 * mass * vel[i].length_squared()
		"rpm": return omega[i].length() * 60.0 / TAU
		"deriva": return pos[i].x * 100.0
		"acel": return acc[i].length()
		"arrasto": return drag[i].length() * 1000.0
		"sust": return lift[i].length() * 1000.0
		"dist": return -pos[i].z
		"tempo": return t[i]
		"re": return re[i]
		"alfa": return alfa[i]
		"cd": return cd[i]
		"cl": return cl[i]
		"vento": return wind[i].x
	return 0.0

## Índice fracionário no instante `time`.
func find(time: float) -> float:
	var i := t.bsearch(time)
	if i <= 0:
		return 0.0
	if i >= t.size():
		return t.size() - 1.0
	return i - 1 + (time - t[i - 1]) / maxf(t[i] - t[i - 1], 1e-9)

## Índice fracionário ao cruzar a distância d (-1 se não chega).
func find_dist(d: float) -> float:
	for i in range(1, pos.size()):
		if -pos[i].z >= d:
			return i - 1 + (d + pos[i - 1].z) / maxf(pos[i - 1].z - pos[i].z, 1e-9)
	return -1.0

func at(k: String, f: float) -> float:
	var i := clampi(int(f), 0, t.size() - 1)
	var j := mini(i + 1, t.size() - 1)
	return lerpf(value(k, i), value(k, j), f - i)

func vec(a: PackedVector3Array, f: float) -> Vector3:
	var i := clampi(int(f), 0, a.size() - 1)
	return a[i].lerp(a[mini(i + 1, a.size() - 1)], f - i)

func peak(k: String) -> float:
	var m := -INF
	for i in t.size():
		m = maxf(m, value(k, i))
	return m

func to_csv() -> String:
	var keys := VARS.keys()
	keys.erase("tempo")
	keys.push_front("tempo")
	var s := PackedStringArray()
	var h := PackedStringArray()
	for k in keys:
		h.append("%s (%s)" % [VARS[k][0], VARS[k][1]] if VARS[k][1] != "" else VARS[k][0])
	s.append(";".join(h))
	for i in t.size():
		var r := PackedStringArray()
		for k in keys:
			r.append(("%.6f" % value(k, i)).replace(".", ","))
		s.append(";".join(r))
	return "\ufeff" + "\r\n".join(s) + "\r\n"
