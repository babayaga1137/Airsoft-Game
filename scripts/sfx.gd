class_name Sfx
extends Node3D
## Som 3D: aqui se calcula o que cada som perde no caminho (distância, mata, obstáculo) e o atraso de 340 m/s.
## No navegador quem toca é web/som.js (HRTF e eco da mata); fora dele, os tocadores 3D da Godot.

const TAKES := 3
const STEPS := 4                 ## variações de cada piso e do arbusto
const HEAR := 45.0               ## m: além disso o passo some
const CRIES := 5                 ## vozes de quem pede socorro, cada uma com "médico!" e "ajuda!" em duas tomadas
const DENIERS := 5               ## vozes de highlander (tools/negou.py), mais do que os highlanders de uma partida
const DENIES := 2                ## tomadas de "não pegou, hein!" de cada uma
const SHOUTS := 16               ## gritos de "morto!", cada um com voz e entonação próprias
var _s := {}
var _last := -1
var _foot := 0
var _take := 0
var _t := 0.0
var _kill_t := 0.0               ## quando pode tocar o próximo som de abate
var _queue: Array = []
var _voices: Array[AudioStreamPlayer3D] = []
var _v := 0
var _js: Variant                 ## web/som.js; nulo fora do navegador

func _ready() -> void:
	# réplicas: gravações reais montadas por tools/tiros.py; três variações de cada, perto e longe
	for w in ["assault", "dmr", "support", "sniper"]:
		for i in TAKES:
			for t in ["", "_l"]:
				_s["tiro_%s%d%s" % [w, i, t]] = load("res://audio/tiro_%s_%d%s.wav" % [w, i + 1, t])
	# passos e folhagem: gravações reais montadas por tools/passos.py
	for k: String in World.SURFACES:
		for i in STEPS:
			_s["passo_%s%d" % [k, i]] = load("res://audio/passo_%s_%d.wav" % [k, i + 1])
	for i in STEPS:
		_s["moita%d" % i] = load("res://audio/moita_%d.wav" % (i + 1))
	for i in 3:
		_s["folha%d" % i] = load("res://audio/folha_%d.wav" % (i + 1))
	_s["uav"] = _make(0.22, func(t: float) -> float: return sin(t * TAU * (1250.0 if t < 0.09 else 1670.0)) * minf(1.0, t * 200.0) * exp(-fmod(t, 0.09) * 14.0) * minf(1.0, (0.22 - t) * 30.0) * 0.5)
	# caixa de suprimentos: aperto do rádio na chamada e a caixa batendo no chão
	_s["radio"] = _make(0.34, func(t: float) -> float: return ((randf() * 2 - 1) * 0.35 * float(t < 0.05 or t > 0.27) + sin(t * TAU * 980.0) * 0.45 * float(t > 0.07 and t < 0.24)) * minf(1.0, t * 300.0) * minf(1.0, (0.34 - t) * 60.0))
	_s["baque"] = _make(0.6, func(t: float) -> float: return tanh(sin(TAU * (62.0 * t + 1.4 * (1.0 - exp(-t * 35.0)))) * exp(-t * 9.0) * 1.3 + (randf() * 2 - 1) * (exp(-t * 60.0) * 0.8 + exp(-t * 11.0) * 0.12) + sin(t * 1900.0) * exp(-t * 45.0) * 0.5) * 0.9)
	_s["bip"] = _make(0.26, func(t: float) -> float: return sin(t * TAU * 2350.0) * (1.0 if fmod(t, 0.15) < 0.09 else 0.0) * minf(1.0, fmod(t, 0.15) * 400.0) * minf(1.0, maxf(0.0, 0.09 - fmod(t, 0.15)) * 400.0) * 0.5)
	_s["ferrolho"] = load("res://audio/ferrolho.wav")
	_s["ferrolho_srs"] = load("res://audio/ferrolho_srs.wav")      # o mesmo, com 30% mais tempo entre abrir e fechar
	_s["vazio_aeg"] = load("res://audio/vazio_aeg.wav")
	# recarga: um som por gesto de cada arma, montados por tools/recarga.py
	for w: String in Recarga.SOUND:
		for q: Array in Recarga.SOUND[w]:
			_s["re_" + q[1]] = load("res://audio/re_%s.wav" % q[1])
	_s["pistola"] = _make(0.13, func(t: float) -> float: return (randf() * 2 - 1) * exp(-t * 45) * 0.6 + sin(t * 1500) * exp(-t * 30) * 0.4)
	_s["aco"] = _make(0.7, func(t: float) -> float: return (sin(t * 13800) + 0.6 * sin(t * 21400) + 0.4 * sin(t * 8200)) * exp(-t * 9) * 0.35)
	_s["papel"] = _make(0.05, func(t: float) -> float: return (randf() * 2 - 1) * exp(-t * 110) * 0.6)
	_s["madeira"] = _make(0.08, func(t: float) -> float: return sin(t * 3900) * exp(-t * 70) * 0.8)
	_s["corpo"] = _make(0.09, func(t: float) -> float: return sin(t * 900) * exp(-t * 50) * 0.9)
	_s["granada"] = _crack()
	_s["abate"] = _confirm()
	# fumaça: estalo do pavio e o gás escapando
	var gas := [0.0]
	_s["fumaca"] = _make(2.6, func(t: float) -> float:
		var n := randf_range(-1.0, 1.0)
		gas[0] = lerpf(gas[0], n, 0.35)
		return n * exp(-t * 90.0) * 0.7 + (n * 0.35 + gas[0] * 0.65) * smoothstep(0.02, 0.15, t) * exp(-t * 0.9) * (1.0 - smoothstep(1.8, 2.6, t)) * 0.6)
	# ofegante: inspira pela boca, mais agudo, e solta o ar, mais grave e forte (Player.GASP_RATE)
	var air := [0.0, 0.0]
	_s["ofega"] = _make(1.3, func(t: float) -> float:
		var out := t > 0.62
		air[0] += (randf_range(-1.0, 1.0) - air[0]) * (0.28 if out else 0.45)
		air[1] += (air[0] - air[1]) * 0.07      # tira o grave: sobra o sopro
		var e := 0.9 * pow(sin(PI * clampf((t - 0.66) / 0.6, 0.0, 1.0)), 1.3) if out else 0.5 * pow(sin(PI * clampf(t / 0.58, 0.0, 1.0)), 1.6)
		return tanh((air[0] - air[1]) * e * 1.6))
	_s["quica"] = _make(0.09, func(t: float) -> float: return (sin(t * 7200) * 0.5 + sin(t * 2300) * 0.6) * exp(-t * 60))
	_s["pino"] = _make(0.12, func(t: float) -> float: return (sin(t * 31000) * 0.5 + (randf() * 2 - 1) * 0.4) * (exp(-t * 90) + 0.7 * exp(-absf(t - 0.06) * 200)) * 0.6)
	_s["zunido"] = _make(0.14, func(t: float) -> float: return (randf() * 2 - 1) * exp(-pow((t - 0.05) * 30, 2)) * 0.5)
	# gatilho sem BB na mola e na pistola: só o estalo
	_s["vazio"] = _make(0.07, func(t: float) -> float: return ((randf() * 2 - 1) * 0.5 + sin(t * 21000) * 0.5) * (exp(-t * 260) + 0.6 * exp(-absf(t - 0.028) * 320)) * 0.55)
	for i in SHOUTS:
		_s["morto%d" % i] = load("res://audio/morto_%02d.wav" % (i + 1))
		_s["morto%d_l" % i] = load("res://audio/morto_%02d_l.wav" % (i + 1))   # abafado, para ouvir de longe
	for v in CRIES:
		for f in 2:
			for k in 2:
				_s["socorro%d" % (v * 4 + f * 2 + k)] = load("res://audio/socorro_%d_%d_%d.wav" % [v, f, k])
	for v in DENIERS:
		for k in DENIES:
			_s["negou%d" % (v * DENIES + k)] = load("res://audio/negou_%d_%d.wav" % [v, k])
	# velcro e catraca do torniquete
	_s["torniquete"] = _make(0.55, func(t: float) -> float: return (randf() * 2 - 1) * (0.5 * smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.16, 0.24, t)) * (0.6 + 0.4 * signf(sin(t * 700.0))) + 0.9 * exp(-fmod(maxf(0.0, t - 0.28), 0.085) * 220.0) * float(t > 0.28)))
	_s["hit"] = _make(0.5, func(t: float) -> float: return signf(sin(t * TAU * (210 - 60 * t))) * exp(-pow((t - 0.2) * 5, 2)) * 0.25)
	if OS.has_feature("web"):
		var j: Variant = JavaScriptBridge.get_interface("airsoftSom")
		if j != null and j.ready():
			_js = j
			for id: String in _s:
				if not id.ends_with("_l"):       # de longe, o abafamento e o eco são calculados na hora
					_send(id, _s[id])
	set_volume(volume, voice)

## Entrega um som à página, já decodificado (os WAV são importados comprimidos).
func _send(id: String, st: AudioStreamWAV) -> void:
	var p := st.instantiate_playback()
	p.start()
	var rate := AudioServer.get_mix_rate()
	var f := p.mix_audio(1.0, int(st.get_length() * rate))
	var d := PackedByteArray()
	d.resize(f.size() * 2)
	for i in f.size():
		d.encode_s16(i * 2, int(clampf(f[i].x, -1.0, 1.0) * 32767.0))
	_js.load(id, rate, Marshalls.raw_to_base64(d))

## Volumes de 0 a 1, escolhidos no menu. 0,7 é o nível de projeto.
var volume := 0.7
var voice := 0.7
func set_volume(a: float, b: float) -> void:
	volume = a
	voice = b
	if _js != null:
		_js.vol(pow(a / 0.7, 2.0), pow(b / 0.7, 2.0))
	else:
		AudioServer.set_bus_volume_db(0, linear_to_db(pow(a / 0.7, 2.0)))

## Granada: estalo seco e agudo. Quase tudo acima de 2 kHz, com só um toque de corpo para não soar como um clique.
func _crack() -> AudioStreamWAV:
	var hiss := _hiss()
	return _make(0.32, func(t: float) -> float:
		var n: float = hiss.call()
		var ring := sin(t * TAU * 3400.0) * 0.5 + sin(t * TAU * 5250.0) * 0.4 + sin(t * TAU * 7900.0) * 0.25
		return tanh(n * (2.6 * exp(-t * 260.0) + 0.22 * exp(-t * 24.0)) + ring * exp(-t * 95.0) * 1.1 + sin(t * TAU * 210.0) * exp(-t * 60.0) * 0.35) * 0.95, 44100)

## Acerto confirmado, feito do zero: batida de metal, outra mais forte 0,2 s depois com um grave curto, e o metal tinindo até sumir.
func _confirm() -> AudioStreamWAV:
	var hiss := _hiss()
	return _make(0.95, func(t: float) -> float:
		var n: float = hiss.call()
		var y := _clank(t, n, 1.06) * 0.62 + sin(TAU * (70.0 * t + 1.2 * (1.0 - exp(-t * 40.0)))) * exp(-t * 28.0) * 0.45
		var u := t - 0.2
		if u > 0.0:
			y += _clank(u, n, 1.0) + sin(TAU * (58.0 * u + 1.6 * (1.0 - exp(-u * 30.0)))) * exp(-u * 7.0) * 0.8
		return tanh(y * 1.1) * 0.92 * minf(1.0, (0.95 - t) * 12.0), 44100)

## Uma batida de metal: estalo e parciais que não são múltiplas entre si; os agudos morrem antes e sobra o tinido em 3,3 kHz.
func _clank(t: float, n: float, k: float) -> float:
	var w := t * TAU * k
	var y := n * (exp(-t * 170.0) * 1.3 + exp(-t * 34.0) * 0.22) + sin(w * 3310.0) * exp(-t * 5.0) * 0.27
	if t < 0.35:
		y += sin(w * 1890.0) * exp(-t * 30.0) * 0.26 + sin(w * 2640.0) * exp(-t * 22.0) * 0.24 + sin(w * 4720.0) * exp(-t * 10.0) * 0.25 + sin(w * 5930.0) * exp(-t * 12.0) * 0.22 + sin(w * 8870.0) * exp(-t * 20.0) * 0.12
	return y

## Chiado só com agudos, sempre igual.
func _hiss() -> Callable:
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var q := [0.0, 0.0]               # amostra anterior e filtro: a energia fica entre 2 e 9 kHz, onde o ouvido é mais sensível
	return func() -> float:
		var x := r.randf_range(-1.0, 1.0)
		q[1] += ((x - q[0]) - q[1]) * 0.42
		q[0] = x
		return q[1] * 1.3

func _make(dur: float, f: Callable, rate := 22050) -> AudioStreamWAV:
	var n := int(dur * rate)
	var d := PackedByteArray()
	d.resize(n * 2)
	for i in n:
		d.encode_s16(i * 2, int(clampf(f.call(i / float(rate)), -1, 1) * 32000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = d
	return w

## Tiro de uma réplica. O ferrolho do Sniper vem depois, no ritmo da animação.
func shot(wep: String, pos: Vector3) -> void:
	if wep == "pistol":
		play("pistola", pos)
		return
	var long := wep == "srs"
	wep = Roster.class_of(wep)           # a segunda arma da classe usa as gravações da primeira
	_take = (_take + 1 + randi() % (TAKES - 1)) % TAKES
	play("tiro_%s%d" % [wep, _take], pos)
	if wep == "sniper":
		play("ferrolho_srs" if long else "ferrolho", pos, 0.0, 0.35)

## Um gesto da recarga (Recarga.SOUND).
func reload(k: String, pos: Vector3) -> void:
	play("re_" + k, pos)

## "Morto!", numa entonação sorteada que não repete a anterior.
func shout(pos: Vector3) -> void:
	var i := randi() % SHOUTS
	if i == _last:
		i = (i + 1) % SHOUTS
	_last = i
	play("morto%d" % i, pos)

## Você derrubou um adversário. Toca no centro, sem distância nem atraso; dois de uma vez saem em sequência.
func kill() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := maxf(_t, _kill_t)
	_kill_t = at + 0.15
	play("abate", cam.global_position, 0.0, at - _t)

## Pedido de socorro: cada pessoa tem a sua voz; r sorteia a frase e a tomada.
func cry(who: int, r: int, pos: Vector3) -> void:
	play("socorro%d" % (who % CRIES * 4 + absi(r) % 4), pos)

## Highlander que levou o hit e não acusa: v é a voz dele; n alterna a tomada.
func deny(v: int, n: int, pos: Vector3) -> void:
	play("negou%d" % (v % DENIERS * DENIES + n % DENIES), pos)

## Passo num piso (World.surface) ou corpo num arbusto ("moita"); a variação nunca se repete em seguida.
func step(kind: String, pos: Vector3, vol := 0.0) -> void:
	_foot = (_foot + 1 + randi() % (STEPS - 1)) % STEPS
	play("%s%d" % ["moita" if kind == "moita" else "passo_" + kind, _foot], pos, vol)

## BB tocando em folhas.
func leaf(pos: Vector3) -> void:
	play("folha%d" % (randi() % 3), pos)

const OWN := 0.6                 ## m: som da própria pessoa (mesma constante em web/som.js)
const NEAR := 2.0                ## m: distância em que valem os níveis abaixo
const FAR := 130.0
## Nível a 2 m, em dB. Entre as armas, segue a distância em que cada uma denuncia a posição (Match.shot_fired).
const LEVEL := {"tiro_assault": -9.0, "tiro_dmr": -10.0, "tiro_support": -8.0, "tiro_sniper": -14.0, "pistola": -12.0, "ferrolho": -19.0, "recarga": -20.0,
	"vazio_aeg": -16.0, "vazio": -18.0, "morto": -12.0, "socorro": -11.0, "negou": -9.0, "torniquete": -18.0, "hit": -10.0, "zunido": -14.0, "aco": -9.0, "papel": -14.0, "madeira": -12.0, "corpo": -12.0,
	"passo_grama": -27.0, "passo_terra": -26.0, "passo_folhas": -23.0, "passo_brita": -21.0, "passo_madeira": -21.0, "passo_metal": -18.0, "passo_concreto": -25.0,
	"moita": -20.0, "folha": -24.0, "uav": -20.0, "bip": -15.0, "radio": -20.0, "baque": -8.0,
	"granada": -4.0, "fumaca": -15.0, "ofega": -22.0, "abate": -10.0, "quica": -20.0, "pino": -22.0}
const OWN_DB := -1.0             ## a própria réplica, junto do rosto: perto do nível de outra igual a 2 m
const ECHO := -18.0              ## eco da mata contra o som direto, a 2 m

static func level(id: String) -> float:
	if id.begins_with("re_"):        # as diferenças entre os gestos já estão nos arquivos
		return LEVEL.recarga
	return LEVEL.get(id.trim_suffix("_l").trim_suffix("_srs").rstrip("0123456789"), -12.0)

## Queda do som direto: 6 dB a cada dobro da distância, mais a perda na mata.
static func fall(d: float) -> float:
	return -20.0 * log(maxf(d, NEAR) / NEAR) / log(10.0) - 0.05 * maxf(0.0, d - NEAR)

## Queda do eco: só 2 dB a cada dobro. Longe, sobra mais eco que som direto, e é isso que o ouvido lê como distância.
static func fall_echo(d: float) -> float:
	return ECHO - 20.0 / 3.0 * log(maxf(d, NEAR) / NEAR) / log(10.0) - 0.05 * maxf(0.0, d - NEAR)

## Agudos que chegam, em Hz: folhas e ar tiram primeiro os agudos.
static func cut(d: float) -> float:
	return maxf(700.0, 18000.0 * exp(-d / 45.0))

## Barricada ou morro no caminho: 0 livre, 1 dá para contornar por cima, 2 tapado. Tronco não segura o som.
func blocked(a: Vector3, b: Vector3) -> int:
	if not _wall(a, b):
		return 0
	var up := Vector3.UP * 1.5
	# laje ou telhado sobre um dos dois: não há como contornar por cima
	return 2 if _wall(a, a + up) or _wall(b, b + up) or _wall(a + up, b + up) else 1

func _wall(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	var skip: Array[RID] = []
	for i in 8:
		var h := get_world_3d().direct_space_state.intersect_ray(q)
		if h.is_empty() or h.position.distance_to(b) < 0.15:       # o próprio impacto não se tapa
			return false
		if h.collider.has_meta("tapa") or h.collider.get_meta("kind", "") == "chao":
			return true
		skip.append(h.rid)
		q.exclude = skip
	return false

## O que chega ao ouvido: [dB direto, dB de eco, corte em Hz, atraso em s].
func path(id: String, ear: Vector3, pos: Vector3, vol := 0.0) -> Array:
	var d := ear.distance_to(pos)
	var l := level(id) + vol
	if d < OWN:
		return [l + OWN_DB, l + OWN_DB + ECHO - 4.0, 18000.0, 0.0]
	var k := blocked(ear, pos)
	return [l + fall(d) - [0.0, 5.0, 11.0][k], l + fall_echo(d) - [0.0, 1.0, 3.0][k], maxf(500.0, cut(d) * [1.0, 0.45, 0.2][k]), d / 340.0]

func play(id: String, pos: Vector3, vol := 0.0, wait := 0.0) -> void:
	var cam := get_viewport().get_camera_3d()
	if not _s.has(id) or cam == null:
		return
	var d := cam.global_position.distance_to(pos)
	if d > FAR or _queue.size() > 60:
		return
	var h := path(id, cam.global_position, pos, vol)
	if maxf(h[0], h[1]) < -66.0:
		return
	var rate := 1.0
	if id.begins_with("tiro") or id.begins_with("re_"):
		rate = randf_range(0.975, 1.025)
	elif id.begins_with("passo") or id.begins_with("moita") or id.begins_with("folha"):
		rate = randf_range(0.93, 1.07)
	if _js != null:
		_js.play(id, pos.x, pos.y, pos.z, h[0], h[1], h[2], (wait + h[3]) / Engine.time_scale, rate)
		return
	# fora do navegador: a versão gravada de longe faz o papel do abafamento e do eco
	var t: float = _t + wait + h[3]
	var k := smoothstep(12.0, 60.0, d) if _s.has(id + "_l") else 0.0
	if k > 0.02:
		_queue.append([t, id + "_l", pos, h[0] + linear_to_db(k), rate])
	if k < 0.98:
		_queue.append([t, id, pos, h[0] + linear_to_db(1.0 - k), rate])

## Chuva: ruído contínuo, sem direção; `inside` abafa. k = 0 desliga.
var _rain: AudioStreamPlayer
func rain(k: float, inside: bool) -> void:
	var db := (-39.0 if inside else -33.0) if k > 0.0 else -80.0
	if _js != null:
		_js.rain(db_to_linear(db) if k > 0.0 else 0.0, 900.0 if inside else 7500.0)
		return
	if _rain == null:
		if k <= 0.0:
			return
		var q := [0.0]
		var st := _make(3.0, func(_x: float) -> float:
			q[0] = lerpf(q[0], randf_range(-1.0, 1.0), 0.5)
			return q[0])
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_end = int(3.0 * 22050)
		_rain = AudioStreamPlayer.new()
		_rain.stream = st
		add_child(_rain)
	_rain.volume_db = db
	if k <= 0.0:
		_rain.stop()
	elif not _rain.playing:
		_rain.play()

func _process(dt: float) -> void:
	_t += dt
	if _js != null:
		var cam := get_viewport().get_camera_3d()
		if cam:
			var o := cam.global_position
			var b := cam.global_basis.orthonormalized()
			_js.ear(o.x, o.y, o.z, -b.z.x, -b.z.y, -b.z.z, b.y.x, b.y.y, b.y.z)
		return
	for i in range(_queue.size() - 1, -1, -1):
		if _queue[i][0] <= _t:
			var q: Array = _queue[i]
			_queue.remove_at(i)
			if _voices.size() < 28:
				var n := AudioStreamPlayer3D.new()
				# o volume já vem calculado por path(); aqui só a direção
				n.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
				n.attenuation_filter_db = 0.0
				n.max_distance = 0.0
				add_child(n)
				_voices.append(n)
			_v = (_v + 1) % _voices.size()
			var p := _voices[_v]
			p.stream = _s[q[1]]
			p.volume_db = q[3]
			p.pitch_scale = q[4]
			p.global_position = q[2]
			p.play()
