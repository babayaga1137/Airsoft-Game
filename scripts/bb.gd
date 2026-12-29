class_name BB
extends RefCounted
## Uma BB em voo: esfera rígida com translação e rotação, integrada por RK4.

const RE_LO := 1000.0
const RE_1 := 27500.0
const RE_2 := 41300.0
# Coeficientes de esfera LISA girando, em passos de 0,2 no parâmetro de rotação a = w·r/U.
# Digitalizados da Fig. 5 de Sareen, Hourigan & Thompson, Int. J. Heat Fluid Flow 109 (2024) 109501
# (Re 2,75e4 e 4,13e4: medidos; Re 1000: Poon et al., reproduzido na mesma figura).
const CL_LO: Array[float] = [0.0, 0.20, 0.355, 0.43, 0.48, 0.495, 0.50, 0.50, 0.50, 0.50, 0.50]
const CL_1: Array[float] = [0.0, 0.15, 0.26, 0.30, 0.26, 0.27, 0.35, 0.39, 0.415, 0.425, 0.425]
const CL_2: Array[float] = [0.0, 0.145, 0.25, 0.285, 0.195, 0.325, 0.39, 0.425, 0.44, 0.445, 0.445]
# Cd(a)/Cd(0): o arrasto parado vem da curva padrão (abaixo).
const KD_LO: Array[float] = [1.0, 1.13, 1.22, 1.33, 1.46, 1.59, 1.67, 1.67, 1.67, 1.67, 1.67]
const KD_1: Array[float] = [1.0, 1.028, 1.074, 1.130, 1.111, 0.963, 1.019, 1.093, 1.194, 1.222, 1.25]
const KD_2: Array[float] = [1.0, 1.01, 1.037, 1.075, 0.841, 0.879, 0.963, 1.047, 1.121, 1.168, 1.187]

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var omega := Vector3.ZERO
var m := 4e-4
var r := 2.975e-3
var area := 0.0
var inertia := 0.0
var wake := 0.0
var time := 0.0
var ground_ref := 0.0        ## altura do solo no ponto do disparo (perfil do vento)
var air: Air
var extra_wind := Vector3.ZERO
var rng: RandomNumberGenerator
# calibração (1 = valor da literatura)
var k_cd := 1.0
var k_cl := 1.0
var k_decay := 1.0
var cd_const := 0.0          ## > 0: ignora a curva e usa este Cd
var re_crit := 3.0e5         ## Reynolds da crise do arrasto

# registro para telemetria (última avaliação das forças)
var rec := false
var o_re := 0.0
var o_a := 0.0
var o_cl := 0.0
var o_cd := 0.0
var o_drag := Vector3.ZERO   ## N
var o_lift := Vector3.ZERO   ## N
var o_wind := Vector3.ZERO

# saídas de _deriv
var _dv := Vector3.ZERO
var _dw := Vector3.ZERO

func setup(mass: float, diameter: float, a: Air) -> void:
	m = mass
	r = diameter * 0.5
	area = PI * r * r
	inertia = 0.4 * m * r * r
	air = a

## [estimado] Reynolds crítico de esfera rugosa: ajuste aproximado à tendência de Achenbach (1974).
## e = rugosidade / diâmetro.
static func critical_re(e: float) -> float:
	return minf(3.0e5, 4.6e3 * pow(maxf(e, 1e-6), -0.6))

func energy() -> float:
	return 0.5 * m * vel.length_squared()

## Curva padrão de arrasto da esfera (Clift, Grace & Weber, 1978).
static func cd_static(re: float) -> float:
	if re < 1.0:
		return 24.0 / maxf(re, 1e-3)
	if re < 1200.0:
		return 24.0 / re * (1.0 + 0.15 * pow(re, 0.687))
	var w := log(re) / 2.302585092994046
	if re < 12000.0:
		return pow(10.0, -2.4571 + 2.5558 * w - 0.9295 * w * w + 0.1049 * w * w * w)
	if re < 44000.0:
		return pow(10.0, -1.9181 + 0.6370 * w - 0.0636 * w * w)
	return pow(10.0, -4.3390 + 1.5809 * w - 0.1546 * w * w)

static func _tab(t: Array[float], i: int, f: float) -> float:
	return t[i] + (t[i + 1] - t[i]) * f

## (Cl, Cd) para Reynolds e parâmetro de rotação.
static func coeffs(re: float, a: float) -> Vector2:
	var x := minf(a / 0.2, 9.9999)
	var i := int(x)
	var f := x - i
	var cl: float
	var kd: float
	if re < RE_1:
		var g := clampf(log(maxf(re, 1.0) / RE_LO) / log(RE_1 / RE_LO), 0.0, 1.0)
		cl = lerpf(_tab(CL_LO, i, f), _tab(CL_1, i, f), g)
		kd = lerpf(_tab(KD_LO, i, f), _tab(KD_1, i, f), g)
	else:
		var g := clampf(log(re / RE_1) / log(RE_2 / RE_1), 0.0, 1.0)
		cl = lerpf(_tab(CL_1, i, f), _tab(CL_2, i, f), g)
		kd = lerpf(_tab(KD_1, i, f), _tab(KD_2, i, f), g)
	return Vector2(cl, cd_static(re) * kd)

func _deriv(p: Vector3, v: Vector3, w: Vector3) -> void:
	var rho := air.rho
	var wind := air.mean(p, p.y - ground_ref) + extra_wind
	var u := v - wind
	var s := u.length()
	# gravidade com empuxo do ar
	_dv = Vector3(0.0, -air.gravity * (1.0 - rho * (4.0 / 3.0) * area * r / m), 0.0)
	_dw = Vector3.ZERO
	if rec:
		o_re = 0.0; o_a = 0.0; o_cl = 0.0; o_cd = 0.0
		o_drag = Vector3.ZERO
		o_lift = Vector3.ZERO
		o_wind = wind
	if s < 1e-4 or rho < 1e-9:      # parada em relação ao ar, ou vácuo
		return
	var re := rho * s * 2.0 * r / air.mu
	var mag := w.cross(u)
	var ml := mag.length()
	var a := r * ml / (s * s)
	var c := coeffs(re, a)
	if cd_const > 0.0:
		c.y = cd_const
	elif re_crit < 2.9e5:
		# crise do arrasto antecipada pela rugosidade (queda para ~55% do Cd)
		c.y *= 1.0 - 0.45 / (1.0 + exp(-(log(re) - log(re_crit)) / 0.12))
	c.x *= k_cl
	c.y *= k_cd
	var q := 0.5 * rho * area * s / m
	_dv -= u * (q * c.y)                                # arrasto
	if ml > 1e-6:
		_dv += mag * (q * s * c.x / ml)                 # Magnus
	if rec:
		o_re = re
		o_a = a
		o_cl = c.x
		o_cd = c.y
		o_drag = -u * (q * c.y * m)
		o_lift = mag * (q * s * c.x / ml * m) if ml > 1e-6 else Vector3.ZERO
		o_wind = wind
	var wl := w.length()
	if wl > 1e-3:
		# Decaimento da rotação: camada limite laminar da translação + rotação própria.
		var re_w := rho * wl * r * r / air.mu
		var m_trans := 0.5 * rho * s * (wl * r) * (1.328 / sqrt(re)) * (8.0 * PI / 3.0) * r * r * r
		var m_rot := 0.5 * rho * wl * wl * pow(r, 5) * (6.45 / sqrt(re_w) + 32.1 / re_w)
		_dw = w * (-k_decay * (m_trans + m_rot) / (inertia * wl))

## Forças no estado atual, para telemetria.
func probe() -> Vector3:
	rec = true
	_deriv(pos, vel, omega)
	rec = false
	return _dv

## Um passo RK4.
func step(dt: float) -> void:
	var h := dt * 0.5
	_deriv(pos, vel, omega)
	var v1 := vel; var a1 := _dv; var b1 := _dw
	var v2 := vel + a1 * h
	_deriv(pos + v1 * h, v2, omega + b1 * h)
	var a2 := _dv; var b2 := _dw
	var v3 := vel + a2 * h
	_deriv(pos + v2 * h, v3, omega + b2 * h)
	var a3 := _dv; var b3 := _dw
	var v4 := vel + a3 * dt
	_deriv(pos + v3 * dt, v4, omega + b3 * dt)
	pos += (v1 + 2.0 * v2 + 2.0 * v3 + v4) * (dt / 6.0)
	vel += (a1 + 2.0 * a2 + 2.0 * a3 + _dv) * (dt / 6.0)
	omega += (b1 + 2.0 * b2 + 2.0 * b3 + _dw) * (dt / 6.0)
	time += dt
	if wake > 0.0 and rng:
		_wake_kick(dt)

## Força lateral irregular da esteira (desprendimento de vórtices), como ruído branco
## com tempo de correlação ~ d/U.
func _wake_kick(dt: float) -> void:
	var s := vel.length()
	if s < 1.0:
		return
	var a := 0.5 * air.rho * area * s * s * wake / m
	var sd := a * sqrt(2.0 * (2.0 * r / s) * dt)
	var f := vel / s
	var side := f.cross(Vector3.UP)
	if side.length_squared() < 1e-6:
		return
	side = side.normalized()
	vel += side * rng.randfn(0.0, sd) + side.cross(f) * rng.randfn(0.0, sd)

## Colisão de esfera rígida com superfície: restituição normal + atrito de Coulomb,
## acoplando deslizamento e rotação. Devolve a energia transferida (J).
func bounce(n: Vector3, e: float, fric: float) -> float:
	var e0 := 0.5 * m * vel.length_squared() + 0.5 * inertia * omega.length_squared()
	var vn := vel.dot(n)
	if vn >= 0.0:
		return 0.0
	var arm := -n * r
	var slip := vel - n * vn + omega.cross(arm)
	slip -= n * slip.dot(n)
	var jn := -(1.0 + e) * m * vn
	var sl := slip.length()
	vel += n * (jn / m)
	if sl > 1e-6:
		var jt := minf(fric * jn, (2.0 / 7.0) * m * sl)   # 2/7: parar o deslizamento
		var imp := -slip / sl * jt
		vel += imp / m
		omega += arm.cross(imp) / inertia
	return e0 - 0.5 * m * vel.length_squared() - 0.5 * inertia * omega.length_squared()
