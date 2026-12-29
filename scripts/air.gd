class_name Air
extends RefCounted
## Atmosfera: densidade, viscosidade, vento médio, zonas, rajadas e turbulência.
## Eixos: o atirador olha para -Z, +X é a direita, +Y é para cima.

const KEYS := ["gravity", "temp_c", "altitude", "humidity", "auto_p", "pressure", "auto_rho", "rho",
	"wind_speed", "wind_from", "gust", "turb", "turb_len", "zones_on", "zones"]
const NOISE_2D := 0.323      ## desvio-padrão do ruído simplex 2D (medido em 200 mil amostras)
const NOISE_3D := 0.256      ## idem, 3D

var gravity := 9.80665       ## m/s²
var temp_c := 20.0
var altitude := 934.0        ## m (Curitiba)
var humidity := 75.0         ## %
var auto_p := true           ## pressão calculada pela altitude
var pressure := 1013.25      ## hPa
var auto_rho := true         ## densidade calculada por pressão, temperatura e umidade
var rho := 1.2               ## kg/m³
var mu := 1.8e-5             ## Pa·s
var wind_speed := 1.0        ## m/s a 2 m do solo
var wind_from := 90.0        ## graus: 0 = de frente, 90 = da direita, 180 = de trás, 270 = da esquerda
var gust := 0.25             ## intensidade da rajada (fração do vento médio)
var turb := 0.0              ## turbulência: desvio-padrão por eixo, m/s
var turb_len := 5.0          ## escala espacial da turbulência, m
var zones_on := false
var zones: Array = [[0.0, 1.0, 90.0], [25.0, 2.0, 90.0], [50.0, 3.0, 270.0]]  ## [início m, m/s, graus]
var shelter := 1.0           ## fração do vento que passa (mata fechada < 1)
var origin_z := 0.0          ## z do atirador, para medir a distância das zonas

var _dir := Vector3.ZERO
var _noise := FastNoiseLite.new()

func _init() -> void:
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 1.0
	refresh()

## Recalcular após mudar qualquer campo.
func refresh() -> void:
	var t := temp_c + 273.15
	if auto_p:
		pressure = 1013.25 * pow(1.0 - 2.25577e-5 * altitude, 5.25588)        # ISA
	if auto_rho:
		var pv := humidity / 100.0 * 610.78 * exp(17.27 * temp_c / (temp_c + 237.3))  # Tetens
		rho = (pressure * 100.0 - pv) / (287.05 * t) + pv / (461.5 * t)
	mu = 1.716e-5 * pow(t / 273.15, 1.5) * (273.15 + 110.4) / (t + 110.4)     # Sutherland
	_dir = dir_from(wind_from)

static func dir_from(deg: float) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(-sin(a), 0.0, cos(a))

## Vento de referência (a 2 m) na distância d do atirador; transição suave de 2 m entre zonas.
func _base(d: float) -> Vector3:
	if not zones_on or zones.is_empty():
		return _dir * wind_speed
	var w: Vector3 = dir_from(zones[0][2]) * float(zones[0][1])
	for i in range(1, zones.size()):
		w = w.lerp(dir_from(zones[i][2]) * float(zones[i][1]), smoothstep(-1.0, 1.0, d - float(zones[i][0])))
	return w

## Vento médio no ponto p, à altura h do solo (lei de potência, expoente 0,2).
func mean(p: Vector3, h: float) -> Vector3:
	return _base(origin_z - p.z) * (shelter * pow(clampf(h, 0.05, 20.0) / 2.0, 0.2))

## Parte variável do vento: rajada (comum ao campo) + turbulência (campo 3D congelado,
## carregado pelo vento médio). Função determinística de posição e tempo.
func fluct(p: Vector3, time: float) -> Vector3:
	var o := Vector3.ZERO
	if gust > 0.0:
		var b := _base(origin_z - p.z) * (shelter * gust / NOISE_2D)
		o = b * _noise.get_noise_2d(time * 0.35, 0.0) + b.cross(Vector3.UP) * (0.6 * _noise.get_noise_2d(time * 0.35, 50.0))
	if turb > 0.0:
		var q := (p - _dir * wind_speed * shelter * time) / maxf(turb_len, 0.1)
		var k := turb * shelter / NOISE_3D
		o += Vector3(_noise.get_noise_3dv(q), _noise.get_noise_3d(q.x + 91.7, q.y, q.z), _noise.get_noise_3d(q.x, q.y + 53.1, q.z)) * k
	return o

func copy() -> Air:
	var a := Air.new()
	for k in KEYS:
		var v: Variant = get(k)
		a.set(k, v.duplicate(true) if v is Array else v)
	a.shelter = shelter
	a.origin_z = origin_z
	a.refresh()
	return a

## Mesmo ar visto por quem está virado para `yaw` (rad), sem rajada: o Solver atira sempre para -Z.
func facing(yaw: float) -> Air:
	var a := copy()
	a.gust = 0.0
	a.turb = 0.0
	a.wind_from = fposmod(wind_from + rad_to_deg(yaw), 360.0)
	for z in a.zones:
		z[2] = fposmod(float(z[2]) + rad_to_deg(yaw), 360.0)
	a.refresh()
	return a

## Mesma atmosfera, sem vento (para zerar a luneta).
func calm() -> Air:
	var a := copy()
	a.wind_speed = 0.0
	a.gust = 0.0
	a.turb = 0.0
	a.zones_on = false
	a.refresh()
	return a
