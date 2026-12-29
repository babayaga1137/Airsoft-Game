class_name Sfx
extends Node3D
## Sons sintetizados. O atraso do som (340 m/s) é aplicado pela distância.

const TAKES := 3
const SHOUTS := 16               ## gritos de "morto!", cada um com voz e entonação próprias
var _s := {}
var _last := -1
var _take := 0
var _t := 0.0
var _queue: Array = []
var _voices: Array[AudioStreamPlayer3D] = []
var _v := 0

func _ready() -> void:
	# réplicas: gravações reais montadas por tools/tiros.py; três variações de cada, perto e longe
	for w in ["assault", "dmr", "support", "sniper"]:
		for i in TAKES:
			for t in ["", "_l"]:
				_s["tiro_%s%d%s" % [w, i, t]] = load("res://audio/tiro_%s_%d%s.wav" % [w, i + 1, t])
	_s["ferrolho"] = load("res://audio/ferrolho.wav")
	_s["vazio_aeg"] = load("res://audio/vazio_aeg.wav")
	_s["pistola"] = _make(0.13, func(t: float) -> float: return (randf() * 2 - 1) * exp(-t * 45) * 0.6 + sin(t * 1500) * exp(-t * 30) * 0.4)
	_s["aco"] = _make(0.7, func(t: float) -> float: return (sin(t * 13800) + 0.6 * sin(t * 21400) + 0.4 * sin(t * 8200)) * exp(-t * 9) * 0.35)
	_s["papel"] = _make(0.05, func(t: float) -> float: return (randf() * 2 - 1) * exp(-t * 110) * 0.6)
	_s["madeira"] = _make(0.08, func(t: float) -> float: return sin(t * 3900) * exp(-t * 70) * 0.8)
	_s["corpo"] = _make(0.09, func(t: float) -> float: return sin(t * 900) * exp(-t * 50) * 0.9)
	_s["zunido"] = _make(0.14, func(t: float) -> float: return (randf() * 2 - 1) * exp(-pow((t - 0.05) * 30, 2)) * 0.5)
	# gatilho sem BB na mola e na pistola: só o estalo
	_s["vazio"] = _make(0.07, func(t: float) -> float: return ((randf() * 2 - 1) * 0.5 + sin(t * 21000) * 0.5) * (exp(-t * 260) + 0.6 * exp(-absf(t - 0.028) * 320)) * 0.55)
	for i in SHOUTS:
		_s["morto%d" % i] = load("res://audio/morto_%02d.wav" % (i + 1))
		_s["morto%d_l" % i] = load("res://audio/morto_%02d_l.wav" % (i + 1))   # abafado, para ouvir de longe
	_s["hit"] = _make(0.5, func(t: float) -> float: return signf(sin(t * TAU * (210 - 60 * t))) * exp(-pow((t - 0.2) * 5, 2)) * 0.25)

func _make(dur: float, f: Callable) -> AudioStreamWAV:
	var n := int(dur * 22050)
	var d := PackedByteArray()
	d.resize(n * 2)
	for i in n:
		d.encode_s16(i * 2, int(clampf(f.call(i / 22050.0), -1, 1) * 32000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = d
	return w

## Tiro de uma réplica. O ferrolho do Sniper vem depois, no ritmo da animação.
func shot(wep: String, pos: Vector3, vol := 0.0) -> void:
	if wep == "pistol":
		play("pistola", pos, vol)
		return
	_take = (_take + 1 + randi() % (TAKES - 1)) % TAKES
	play("tiro_%s%d" % [wep, _take], pos, vol + {"support": -1.0, "sniper": 1.0}.get(wep, 0.0))
	if wep == "sniper":
		play("ferrolho", pos, vol - 8.0, 0.35)

## "Morto!", numa entonação sorteada que não repete a anterior.
func shout(pos: Vector3) -> void:
	var i := randi() % SHOUTS
	if i == _last:
		i = (i + 1) % SHOUTS
	_last = i
	play("morto%d" % i, pos, 6.0)

const NEAR := 4.0                ## m: volume cheio até aqui
const FAR := 110.0

## Queda de volume pela distância: 6 dB a cada dobro, mais a perda do som na mata.
static func fall(d: float) -> float:
	return -20.0 * log(maxf(d, NEAR) / NEAR) / log(10.0) - 0.07 * maxf(0.0, d - NEAR)

## Toca com o atraso do som. Vozes fixas: em tiroteio, a mais antiga é reaproveitada.
func play(id: String, pos: Vector3, vol := 0.0, wait := 0.0) -> void:
	var cam := get_viewport().get_camera_3d()
	if not _s.has(id) or cam == null:
		return
	var d := cam.global_position.distance_to(pos)
	if d > FAR or _queue.size() > 60:
		return
	vol += fall(d)
	if vol < -46.0:
		return
	if _s.has(id + "_l"):
		# perto: voz inteira. Longe: só os graves. No meio, uma dá lugar à outra.
		var k := smoothstep(12.0, 60.0, d)
		if k > 0.02:
			_queue.append([_t + wait + d / 340.0, id + "_l", pos, vol + linear_to_db(k)])
		if k < 0.98:
			_queue.append([_t + wait + d / 340.0, id, pos, vol + linear_to_db(1.0 - k)])
		return
	_queue.append([_t + wait + d / 340.0, id, pos, vol])

func _process(dt: float) -> void:
	_t += dt
	for i in range(_queue.size() - 1, -1, -1):
		if _queue[i][0] <= _t:
			var q: Array = _queue[i]
			_queue.remove_at(i)
			if _voices.size() < 28:
				var n := AudioStreamPlayer3D.new()
				# o volume já vem calculado por fall(); aqui só a direção
				n.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
				n.attenuation_filter_db = 0.0
				n.max_distance = 0.0
				add_child(n)
				_voices.append(n)
			_v = (_v + 1) % _voices.size()
			var p := _voices[_v]
			p.stream = _s[q[1]]
			p.volume_db = q[3]
			p.max_db = 6.0
			p.pitch_scale = randf_range(0.975, 1.025) if q[1].begins_with("tiro") else 1.0
			p.global_position = q[2]
			p.play()
