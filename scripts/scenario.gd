class_name Scenario
extends RefCounted
## Um cenário do laboratório: réplica + BB + ar + geometria do disparo.

const PALETTE: Array[Color] = [Color("ff8a2a"), Color("22c3e6"), Color("7ddc6a"), Color("e86bb8"), Color("f2d24b"), Color("a08bff"), Color("ff6b5e"), Color("9fb4c4")]
const DT := 1.0 / 240.0

var name := "Cenário 1"
var color := PALETTE[0]
var shown := true
var l := Loadout.new()
var air := Air.new()
var height := 1.5            ## m
var angle := 0.0             ## graus acima da horizontal
var track: Track
var mc: MonteCarlo.Result

func copy() -> Scenario:
	var s := Scenario.new()
	s.name = name
	s.color = color
	s.shown = shown
	s.l = l.copy()
	s.air = air.copy()
	s.height = height
	s.angle = angle
	return s

func fire(rng: RandomNumberGenerator = null) -> BB:
	return l.launch(air, Vector3(0, height, 0), Basis(Vector3.RIGHT, deg_to_rad(angle)), rng)

## Lê um parâmetro da interface (inclui os derivados).
func gp(k: String) -> Variant:
	match k:
		"speed": return l.muzzle_speed()
		"fps": return l.muzzle_speed() * 3.28084
		"rpm": return l.spin() * 60.0 / TAU
		"density": return l.mass() / l.volume() * 1e-3
		"hop": return l.hop * 100.0
		"gust": return air.gust * 100.0
		"sd_hop": return l.sd_hop * 100.0
		"sd_mass": return l.sd_mass * 100.0
		"height": return height
		"angle": return angle
	return l.get(k) if k in l else air.get(k)

## Escreve mantendo a coerência entre massa, velocidade, energia, densidade e rotação.
func sp(k: String, v: Variant) -> void:
	match k:
		"speed": l.energy = 0.5 * l.mass() * v * v
		"fps": l.energy = 0.5 * l.mass() * pow(v / 3.28084, 2)
		"mass_g": _set_mass(v)
		"density": _set_mass(v * 1e3 * l.volume() * 1e3)
		"rpm":
			l.rpm = v
			l.spin_mode = "rpm"
		"hop": l.set_hop(v / 100.0)
		"gust": air.gust = v / 100.0
		"sd_hop": l.sd_hop = v / 100.0
		"sd_mass": l.sd_mass = v / 100.0
		"height": height = v
		"angle": angle = v
		"pressure":
			air.auto_p = false
			air.pressure = v
		"rho":
			air.auto_rho = false
			air.rho = v
		"altitude":
			air.auto_p = true
			air.altitude = v
		"spin_mode":
			if v == "rpm":
				l.rpm = l.spin() * 60.0 / TAU      # troca de modo sem mudar o disparo
			l.spin_mode = v
		_:
			if k in l:
				l.set(k, v)
			else:
				air.set(k, v)
	air.refresh()

func _set_mass(g: float) -> void:
	var v0 := l.muzzle_speed()
	l.mass_g = g
	if l.hold == "velocidade":
		l.energy = 0.5 * l.mass() * v0 * v0

func to_dict() -> Dictionary:
	var d := {"nome": name, "cor": color.to_html(false), "visivel": shown, "altura_m": height, "angulo_graus": angle, "lancador_e_bb": {}, "ambiente": {}}
	for k in Loadout.KEYS:
		d.lancador_e_bb[k] = l.get(k)
	for k in Air.KEYS:
		d.ambiente[k] = air.get(k)
	return d

static func _num(v: Variant, lo: float, hi: float, def: float) -> float:
	return clampf(float(v), lo, hi) if (v is float or v is int) and is_finite(float(v)) else def

## Devolve null se o dicionário não for um cenário. Tipos errados são ignorados.
static func from_dict(d: Variant) -> Scenario:
	if not (d is Dictionary) or not (d.get("lancador_e_bb") is Dictionary) or not (d.get("ambiente") is Dictionary):
		return null
	var s := Scenario.new()
	s.name = str(d.get("nome", "Importado")).left(60)
	s.color = Color.from_string(str(d.get("cor", "")), PALETTE[0])
	s.shown = d.get("visivel", true) == true
	s.height = _num(d.get("altura_m"), 0.05, 50.0, 1.5)
	s.angle = _num(d.get("angulo_graus"), -89.0, 89.0, 0.0)
	_fill(s.l, d.lancador_e_bb, Loadout.KEYS)
	_fill(s.air, d.ambiente, Air.KEYS)
	s.l.energy = clampf(s.l.energy, 0.01, 50.0)
	s.l.mass_g = clampf(s.l.mass_g, 0.05, 5.0)
	s.l.diameter_mm = clampf(s.l.diameter_mm, 1.0, 20.0)
	s.air.rho = clampf(s.air.rho, 1e-4, 10.0)
	s.air.refresh()
	return s

static func _fill(o: Object, d: Dictionary, keys: Array) -> void:
	for k: String in keys:
		if not d.has(k):
			continue
		var cur: Variant = o.get(k)
		var v: Variant = d[k]
		if cur is int and (v is float or v is int):
			o.set(k, int(v))
		elif cur is float and (v is float or v is int):
			o.set(k, float(v))
		elif typeof(v) == typeof(cur) and not (v is Array):
			o.set(k, v)
		elif k == "zones" and v is Array:
			var z := []
			for r: Variant in v:
				if r is Array and r.size() == 3 and r.all(func(x: Variant) -> bool: return x is float or x is int):
					z.append([float(r[0]), float(r[1]), float(r[2])])
			if not z.is_empty():
				o.set(k, z)
