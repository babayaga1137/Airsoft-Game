class_name Air
extends RefCounted
## Atmosfera: densidade, viscosidade e vento.

var temp_c := 20.0
var altitude := 934.0        ## m (Curitiba)
var humidity := 75.0         ## %
var wind_speed := 1.0        ## m/s a 2 m do solo
var wind_from := 90.0        ## graus: 0 = de frente, 90 = da direita, 180 = de trás, 270 = da esquerda
var gust := 0.25             ## intensidade de turbulência (desvio / média)
var shelter := 1.0           ## fração do vento que passa (mata fechada < 1)

var rho := 1.2               ## kg/m³
var mu := 1.8e-5             ## Pa·s
var _dir := Vector3.ZERO
var _noise := FastNoiseLite.new()

func _init() -> void:
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 1.0
	refresh()

## Recalcular após mudar temperatura, altitude, umidade ou vento.
func refresh() -> void:
	var t := temp_c + 273.15
	var p := 101325.0 * pow(1.0 - 2.25577e-5 * altitude, 5.25588)       # ISA
	var pv := humidity / 100.0 * 610.78 * exp(17.27 * temp_c / (temp_c + 237.3))  # Tetens
	rho = (p - pv) / (287.05 * t) + pv / (461.5 * t)
	mu = 1.716e-5 * pow(t / 273.15, 1.5) * (273.15 + 110.4) / (t + 110.4)  # Sutherland
	var a := deg_to_rad(wind_from)
	# O atirador olha para -Z. Vento "de frente" sopra para +Z; "da direita" sopra para -X.
	_dir = Vector3(-sin(a), 0.0, cos(a))

## Vento médio na altura h (lei de potência).
func wind_mean(h: float) -> Vector3:
	return _dir * (wind_speed * shelter * pow(clampf(h, 0.05, 20.0) / 2.0, 0.2))

## Fator de rajada, comum a todo o campo e variando no tempo.
func gust_vector(time: float) -> Vector3:
	var s := wind_speed * shelter * gust * 2.0
	return _dir * (s * _noise.get_noise_2d(time * 0.35, 0.0)) \
		+ _dir.cross(Vector3.UP) * (s * 0.6 * _noise.get_noise_2d(time * 0.35, 50.0))

## Mesma atmosfera, sem vento (para zerar a luneta).
func calm() -> Air:
	var a := Air.new()
	a.temp_c = temp_c
	a.altitude = altitude
	a.humidity = humidity
	a.wind_speed = 0.0
	a.refresh()
	return a
