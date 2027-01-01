class_name Recarga
extends RefCounted
## Animação de recarga de cada arma, segundo a mecânica dela. Serve à primeira pessoa e ao boneco: os dois
## dizem onde está a arma, onde as mãos descansam e onde ficam os carregadores no corpo, e aqui sai o resto.
## A duração é a de Roster ("reload"); os tempos abaixo são frações dela.

## Onde a mão pega, nas coordenadas da arma (centro da palma).
const GRAB := {
	"assault": {"mag": Vector3(0, -0.222, -0.108), "out": Vector3(0, -0.345, -0.125), "bolt": Vector3(-0.052, -0.004, 0.012), "tap": Vector3(-0.030, -0.004, 0.012)},
	"smg": {"mag": Vector3(0, -0.222, -0.112), "out": Vector3(0, -0.345, -0.130), "charge": Vector3(-0.048, 0.040, -0.275), "off": Vector3(-0.060, 0.115, -0.215)},
	"dmr": {"mag": Vector3(0, -0.188, -0.105), "out": Vector3(0, -0.325, -0.115), "charge": Vector3(-0.036, 0.034, 0.115), "off": Vector3(-0.075, 0.02, 0.13)},
	"support": {"mag": Vector3(-0.012, -0.185, -0.135), "out": Vector3(-0.09, -0.31, -0.135), "lid": Vector3(0, 0.105, 0.075),
		"belt": Vector3(-0.075, 0.0, -0.125), "tray": Vector3(-0.045, 0.062, -0.125), "charge": Vector3(0.058, 0.008, -0.02)},
	"sniper": {"mag": Vector3(0, -0.10, -0.10), "out": Vector3(0, -0.22, -0.10), "bolt": Vector3(0.050, 0.004, 0.072)},
	"svd": {"mag": Vector3(0, -0.150, -0.118), "out": Vector3(0, -0.290, -0.140), "charge": Vector3(0.046, 0.022, -0.060)},
	"pkm": {"mag": Vector3(0.0, -0.215, -0.150), "out": Vector3(-0.09, -0.34, -0.150), "lid": Vector3(0, 0.105, 0.075),
		"belt": Vector3(0.060, 0.0, -0.140), "tray": Vector3(0.030, 0.062, -0.140), "charge": Vector3(0.058, -0.004, -0.06)},
	"srs": {"mag": Vector3(0, -0.125, 0.150), "out": Vector3(0, -0.235, 0.150), "bolt": Vector3(0.056, 0.002, 0.205)},
	"pistol": {"mag": Vector3(0, -0.128, 0.058), "out": Vector3(0, -0.215, 0.086), "slide": Vector3(-0.036, 0.014, 0.026)},
}
## Partilhados pelas duas armas da classe.
const BELT := {"hold": [0.21, 0.53],
		"left": [[0.0, "rest"], [0.06, "lid"], [0.08, "lid"], [0.13, "lid"], [0.19, "mag"], [0.21, "mag"], [0.27, "out"], [0.35, "pouch"], [0.41, "pouch"], [0.48, "out"], [0.53, "mag"], [0.56, "mag"], [0.61, "belt"], [0.67, "tray"], [0.70, "tray"],
			[0.75, "lid"], [0.80, "lid"], [0.83, "lid"], [0.91, "rest"], [1.0, "rest"]],
		"right": [[0.0, "rest"], [0.82, "rest"], [0.87, "charge"], [0.915, "charge"], [0.94, "charge"], [1.0, "rest"]],
		"lid": [[0.08, 0.0], [0.13, 1.0], [0.75, 1.0], [0.80, 0.0]],
		"slide": [[0.87, 0.0], [0.915, 1.0], [0.94, 0.0]],
		"pose": [[0.0, Vector3.ZERO, Vector3.ZERO], [0.06, Vector3(-0.05, -0.01, 0.0), Vector3(-0.02, -0.12, 0.20)], [0.13, Vector3(-0.05, -0.02, 0.0), Vector3(-0.02, -0.14, 0.24)], [0.21, Vector3(-0.05, 0.05, 0.0), Vector3(0.12, -0.10, -0.16)], [0.27, Vector3(-0.05, 0.06, 0.0), Vector3(0.14, -0.10, -0.20)],
			[0.48, Vector3(-0.05, 0.05, 0.0), Vector3(0.12, -0.10, -0.18)], [0.53, Vector3(-0.05, 0.075, 0.0), Vector3(0.14, -0.10, -0.16)], [0.61, Vector3(-0.05, 0.0, 0.0), Vector3(0.0, -0.14, 0.24)], [0.70, Vector3(-0.05, -0.02, 0.0), Vector3(-0.03, -0.16, 0.28)],
			[0.80, Vector3(-0.05, -0.035, 0.0), Vector3(-0.05, -0.12, 0.20)], [0.83, Vector3(-0.05, -0.01, 0.0), Vector3(0.0, -0.10, 0.16)], [0.87, Vector3(-0.08, 0.02, 0.0), Vector3(0.05, 0.14, 0.34)], [0.915, Vector3(-0.08, 0.015, 0.025), Vector3(0.08, 0.16, 0.36)], [0.94, Vector3(-0.08, 0.02, 0.0), Vector3(0.05, 0.12, 0.30)], [1.0, Vector3.ZERO, Vector3.ZERO]]}
const BOLT := {"hold": [0.29, 0.66],
		"right": [[0.0, "rest"], [0.07, "bolt"], [0.82, "bolt"], [0.86, "bolt"], [0.94, "rest"], [1.0, "rest"]],
		"left": [[0.0, "rest"], [0.17, "rest"], [0.26, "mag"], [0.29, "mag"], [0.35, "out"], [0.44, "pouch"], [0.50, "pouch"], [0.59, "out"], [0.66, "mag"], [0.70, "mag"], [0.80, "rest"], [1.0, "rest"]],
		"lift": [[0.07, 0.0], [0.11, 1.0], [0.80, 1.0], [0.84, 0.0]],
		"slide": [[0.11, 0.0], [0.17, 1.0], [0.73, 1.0], [0.80, 0.0]],
		"pose": [[0.0, Vector3.ZERO, Vector3.ZERO], [0.07, Vector3(-0.05, 0.01, 0.0), Vector3(0.04, 0.05, 0.10)], [0.17, Vector3(-0.055, 0.02, 0.02), Vector3(0.08, 0.06, 0.16)], [0.29, Vector3(-0.05, 0.06, 0.0), Vector3(0.22, 0.10, -0.40)], [0.35, Vector3(-0.05, 0.075, 0.0), Vector3(0.28, 0.10, -0.46)],
			[0.59, Vector3(-0.05, 0.06, 0.0), Vector3(0.22, 0.10, -0.42)], [0.66, Vector3(-0.05, 0.085, 0.0), Vector3(0.26, 0.10, -0.40)], [0.73, Vector3(-0.05, 0.03, 0.02), Vector3(0.10, 0.06, 0.08)], [0.80, Vector3(-0.05, 0.01, 0.0), Vector3(0.03, 0.04, 0.14)], [0.86, Vector3(-0.04, 0.0, 0.0), Vector3(0.03, 0.03, 0.08)], [1.0, Vector3.ZERO, Vector3.ZERO]]}
## left, right: caminho das mãos, [fração, ponto]. "rest": onde a mão fica ao atirar; "pouch": porta-carregador no corpo.
## hold: enquanto o carregador vai na mão esquerda. drop: cai sozinho (só a pistola).
## slide, lift, lid: peças móveis, [fração, quanto], de 0 a 1.
## pose: [fração, deslocamento da arma, rotação], para a primeira pessoa; o boneco usa parte da rotação.
const SPEC := {
	# M4: carregador fora, novo dentro, tapa na base e na trava do ferrolho
	"assault": {"hold": [0.17, 0.64],
		"left": [[0.0, "rest"], [0.13, "mag"], [0.17, "mag"], [0.24, "out"], [0.36, "pouch"], [0.43, "pouch"], [0.56, "out"], [0.64, "mag"], [0.67, "mag"], [0.71, "out"], [0.75, "mag"], [0.84, "bolt"], [0.87, "tap"], [0.90, "bolt"], [1.0, "rest"]],
		"pose": [[0.0, Vector3.ZERO, Vector3.ZERO], [0.13, Vector3(-0.05, 0.05, 0.0), Vector3(0.20, 0.10, -0.42)], [0.24, Vector3(-0.05, 0.065, 0.0), Vector3(0.30, 0.10, -0.50)], [0.56, Vector3(-0.05, 0.05, 0.0), Vector3(0.24, 0.10, -0.46)],
			[0.64, Vector3(-0.05, 0.075, 0.0), Vector3(0.28, 0.10, -0.46)], [0.71, Vector3(-0.05, 0.055, 0.0), Vector3(0.24, 0.10, -0.42)], [0.75, Vector3(-0.05, 0.075, 0.0), Vector3(0.27, 0.10, -0.40)],
			[0.84, Vector3(-0.05, 0.03, 0.0), Vector3(0.12, -0.06, 0.12)], [0.87, Vector3(-0.042, 0.03, 0.0), Vector3(0.12, -0.08, 0.17)], [0.90, Vector3(-0.045, 0.025, 0.0), Vector3(0.10, -0.05, 0.12)], [1.0, Vector3.ZERO, Vector3.ZERO]]},
	# MP5: alavanca puxada e presa atrás, carregador fora, novo dentro, tapa na alavanca, que corre para a frente
	"smg": {"hold": [0.27, 0.67],
		"left": [[0.0, "rest"], [0.07, "charge"], [0.09, "charge"], [0.15, "charge"], [0.23, "mag"], [0.27, "mag"], [0.33, "out"], [0.43, "pouch"], [0.49, "pouch"], [0.60, "out"], [0.67, "mag"], [0.71, "mag"], [0.82, "off"], [0.86, "charge"], [0.885, "charge"], [1.0, "rest"]],
		"slide": [[0.09, 0.0], [0.15, 1.0], [0.86, 1.0], [0.885, 0.0]],
		"pose": [[0.0, Vector3.ZERO, Vector3.ZERO], [0.09, Vector3(-0.05, 0.02, 0.0), Vector3(0.10, -0.06, 0.06)], [0.15, Vector3(-0.05, 0.02, 0.02), Vector3(0.14, -0.08, 0.04)], [0.27, Vector3(-0.05, 0.055, 0.0), Vector3(0.22, 0.10, -0.42)], [0.33, Vector3(-0.05, 0.065, 0.0), Vector3(0.30, 0.10, -0.50)],
			[0.60, Vector3(-0.05, 0.05, 0.0), Vector3(0.24, 0.10, -0.46)], [0.67, Vector3(-0.05, 0.075, 0.0), Vector3(0.28, 0.10, -0.44)], [0.71, Vector3(-0.05, 0.055, 0.0), Vector3(0.22, 0.08, -0.36)],
			[0.82, Vector3(-0.05, 0.01, 0.0), Vector3(0.08, -0.06, 0.06)], [0.86, Vector3(-0.05, 0.01, 0.0), Vector3(0.08, -0.06, 0.06)], [0.885, Vector3(-0.045, -0.005, 0.0), Vector3(0.03, -0.05, 0.09)], [1.0, Vector3.ZERO, Vector3.ZERO]]},
	# SR-25: igual no carregador, mas quem fecha é a alavanca de manejo, puxada para trás e solta
	"dmr": {"hold": [0.16, 0.56],
		"left": [[0.0, "rest"], [0.12, "mag"], [0.16, "mag"], [0.22, "out"], [0.33, "pouch"], [0.39, "pouch"], [0.49, "out"], [0.56, "mag"], [0.60, "mag"], [0.71, "charge"], [0.74, "charge"], [0.82, "charge"], [0.86, "off"], [1.0, "rest"]],
		"slide": [[0.74, 0.0], [0.82, 1.0], [0.83, 1.0], [0.855, 0.0]],
		"pose": [[0.0, Vector3.ZERO, Vector3.ZERO], [0.12, Vector3(-0.05, 0.04, 0.0), Vector3(0.18, 0.08, -0.40)], [0.22, Vector3(-0.05, 0.055, 0.0), Vector3(0.26, 0.08, -0.48)], [0.49, Vector3(-0.05, 0.04, 0.0), Vector3(0.20, 0.08, -0.44)],
			[0.56, Vector3(-0.05, 0.07, 0.0), Vector3(0.24, 0.08, -0.44)], [0.60, Vector3(-0.05, 0.05, 0.0), Vector3(0.20, 0.06, -0.36)], [0.71, Vector3(-0.05, -0.005, 0.0), Vector3(0.05, -0.18, 0.30)],
			[0.82, Vector3(-0.055, -0.01, 0.02), Vector3(0.09, -0.22, 0.32)], [0.855, Vector3(-0.05, -0.005, 0.0), Vector3(0.04, -0.18, 0.28)], [1.0, Vector3.ZERO, Vector3.ZERO]]},
	# Dragunov: carregador com a esquerda e, com a direita, o ferrolho puxado e solto
	"svd": {"hold": [0.16, 0.58],
		"left": [[0.0, "rest"], [0.12, "mag"], [0.16, "mag"], [0.22, "out"], [0.33, "pouch"], [0.39, "pouch"], [0.50, "out"], [0.58, "mag"], [0.63, "mag"], [0.76, "rest"], [1.0, "rest"]],
		"right": [[0.0, "rest"], [0.64, "rest"], [0.73, "charge"], [0.75, "charge"], [0.82, "charge"], [0.855, "charge"], [0.97, "rest"], [1.0, "rest"]],
		"slide": [[0.75, 0.0], [0.82, 1.0], [0.83, 1.0], [0.855, 0.0]],
		"pose": [[0.0, Vector3.ZERO, Vector3.ZERO], [0.12, Vector3(-0.05, 0.04, 0.0), Vector3(0.18, 0.08, -0.40)], [0.22, Vector3(-0.05, 0.055, 0.0), Vector3(0.26, 0.08, -0.48)], [0.50, Vector3(-0.05, 0.04, 0.0), Vector3(0.20, 0.08, -0.44)],
			[0.58, Vector3(-0.05, 0.07, 0.0), Vector3(0.24, 0.08, -0.44)], [0.63, Vector3(-0.05, 0.05, 0.0), Vector3(0.18, 0.08, -0.30)], [0.74, Vector3(-0.08, 0.02, 0.0), Vector3(0.05, 0.14, 0.30)],
			[0.82, Vector3(-0.08, 0.015, 0.025), Vector3(0.08, 0.16, 0.32)], [0.855, Vector3(-0.08, 0.02, 0.0), Vector3(0.04, 0.12, 0.28)], [1.0, Vector3.ZERO, Vector3.ZERO]]},
	# M249: abre a tampa, troca a caixa, deita a fita na bandeja, fecha a tampa e puxa o ferrolho com a direita
	"support": BELT, "pkm": BELT,
	# M24: a direita abre o ferrolho e o segura atrás, a esquerda troca o carregador, a direita fecha
	"sniper": BOLT, "srs": BOLT,
	# pistola: o carregador vazio cai sozinho, a esquerda traz o novo e puxa o ferrolho por cima
	"pistol": {"hold": [0.28, 0.56], "drop": [0.08, 0.26],
		"left": [[0.0, "rest"], [0.22, "pouch"], [0.30, "pouch"], [0.47, "out"], [0.56, "mag"], [0.62, "mag"], [0.74, "slide"], [0.77, "slide"], [0.84, "slide"], [0.88, "slide"], [1.0, "rest"]],
		"slide": [[0.77, 0.0], [0.84, 1.0], [0.85, 1.0], [0.875, 0.0]],
		"pose": [[0.0, Vector3.ZERO, Vector3.ZERO], [0.08, Vector3(-0.07, 0.09, 0.0), Vector3(0.22, 0.16, -0.34)], [0.14, Vector3(-0.07, 0.11, 0.0), Vector3(0.32, 0.18, -0.42)], [0.47, Vector3(-0.07, 0.10, 0.0), Vector3(0.28, 0.16, -0.40)], [0.56, Vector3(-0.07, 0.125, 0.0), Vector3(0.32, 0.16, -0.38)],
			[0.62, Vector3(-0.07, 0.10, 0.0), Vector3(0.24, 0.10, -0.26)], [0.74, Vector3(-0.07, 0.055, 0.0), Vector3(0.12, 0.22, 0.10)], [0.84, Vector3(-0.07, 0.05, 0.015), Vector3(0.15, 0.24, 0.12)], [0.88, Vector3(-0.07, 0.055, 0.0), Vector3(0.10, 0.20, 0.08)], [1.0, Vector3.ZERO, Vector3.ZERO]]},
}
## Sons, [fração, arquivo]: cada um começa quando o movimento chega ali. Nos de encaixe, o atrito vem antes da trava,
## por isso começam 0,06 a 0,07 s antes de o carregador entrar. Montados por tools/recarga.py.
const SOUND := {
	"assault": [[0.165, "m4_tira"], [0.34, "bolso"], [0.611, "m4_poe"], [0.745, "m4_tapa"], [0.865, "m4_trava"]],
	"smg": [[0.09, "sr_puxa"], [0.265, "m4_tira"], [0.41, "bolso"], [0.641, "m4_poe"], [0.86, "m4_trava"]],
	"dmr": [[0.155, "sr_tira"], [0.31, "bolso"], [0.535, "sr_poe"], [0.74, "sr_puxa"], [0.835, "sr_solta"]],
	"svd": [[0.155, "sr_tira"], [0.31, "bolso"], [0.555, "sr_poe"], [0.75, "sr_puxa"], [0.835, "sr_solta"]],
	"support": [[0.08, "saw_abre"], [0.21, "saw_tira"], [0.355, "bolso"], [0.519, "saw_poe"], [0.60, "saw_fita"], [0.795, "saw_fecha"], [0.87, "saw_puxa"], [0.92, "saw_solta"]],
	"pkm": [[0.08, "saw_abre"], [0.21, "saw_tira"], [0.355, "bolso"], [0.519, "saw_poe"], [0.60, "saw_fita"], [0.795, "saw_fecha"], [0.87, "saw_puxa"], [0.92, "saw_solta"]],
	"sniper": [[0.07, "m24_abre"], [0.29, "m24_tira"], [0.43, "bolso"], [0.641, "m24_poe"], [0.735, "m24_fecha"]],
	"srs": [[0.07, "m24_abre"], [0.29, "m24_tira"], [0.43, "bolso"], [0.641, "m24_poe"], [0.735, "m24_fecha"]],
	"pistol": [[0.075, "gbb_tira"], [0.20, "bolso"], [0.37, "gbb_chao"], [0.527, "gbb_poe"], [0.77, "gbb_puxa"], [0.858, "gbb_solta"]],
}
const TRAVEL := {"smg": 0.075, "dmr": 0.075, "svd": 0.085, "support": 0.09, "pkm": 0.10, "sniper": 0.075, "srs": 0.075, "pistol": 0.034}      ## curso da peça "slide", m
const AHEAD := Vector3(0.0, 0.03, -0.22)      ## a SRS troca o carregador atrás do punho: a arma vai à frente para dar lugar às mãos
const LIFT := 0.9                ## giro da alavanca do M24, rad
const LID := 1.25                ## abertura da tampa da M249, rad
const FALL := 9.0                ## m/s²: queda do carregador da pistola

var f := 0.0                     ## fração da recarga, 0 a 1
var w := 0.0                     ## peso: volta a zero em 0,15 s se a recarga é interrompida
var gun := ""
var _heard := -1.0               ## fração até onde os sons já saíram; -1: ainda não começou
# resultado de solve(), no espaço em que a arma foi dada
var left := Vector3.ZERO
var right := Vector3.ZERO

func tick(dt: float, on: bool, cls: String, at: float) -> void:
	if cls != gun:
		gun = cls
		w = 0.0
	if on:
		f = clampf(at, 0.0, 1.0)
		w = 1.0
	else:
		w = 0.0 if f >= 1.0 else maxf(0.0, w - dt / 0.15)

## Sons que o movimento alcançou desde a última chamada. Interrompida, a recarga se cala.
func sounds(on: bool) -> Array:
	if not on or f < _heard:         # parou, ou começou outra
		_heard = -1.0
	if not on:
		return []
	var out := []
	for q: Array in SOUND[gun]:
		if q[0] > _heard and q[0] <= f:
			out.append(q[1])
	_heard = f
	return out

func active() -> bool:
	return w > 0.0

static func _num(t: Array, x: float) -> float:
	var a: Array = t[0]
	for b: Array in t:
		if x < b[0]:
			return lerpf(a[1], b[1], smoothstep(a[0], b[0], x)) if b[0] > a[0] else a[1]
		a = b
	return a[1]

func _part(k: String) -> float:
	return _num(SPEC[gun][k], f) * w if SPEC[gun].has(k) else 0.0

## Deslocamento (origem) e rotação que a recarga soma à arma.
func pose() -> Array:
	if w <= 0.0:
		return [Vector3.ZERO, Vector3.ZERO]
	var far: Vector3 = AHEAD * smoothstep(0.0, 0.12, f) * (1.0 - smoothstep(0.86, 1.0, f)) if gun == "srs" else Vector3.ZERO
	var a: Array = SPEC[gun].pose[0]
	for b: Array in SPEC[gun].pose:
		if f < b[0]:
			var k := smoothstep(a[0], b[0], f)
			return [(a[1].lerp(b[1], k) + far) * w, a[2].lerp(b[2], k) * w]
		a = b
	return [a[1] * w, a[2] * w]

## Um ponto de pega, já seguindo a peça que se move.
func _grab(k: String) -> Vector3:
	var p: Vector3 = GRAB[gun]["bolt" if k == "tap" and gun != "assault" else k]
	match k:
		"lid":
			return Kit.LID_AT + Basis(Vector3.RIGHT, -LID * _part("lid")) * (p - Kit.LID_AT)
		"bolt":
			return Basis(Vector3.BACK, LIFT * _part("lift")) * p + Vector3(0, 0, TRAVEL.get(gun, 0.0) * _part("slide")) if SPEC[gun].has("lift") else p
		"charge", "slide":
			return p + Vector3(0, 0, TRAVEL[gun] * _part("slide"))
	return p

func _hand(k: String, x: Transform3D, rest: Vector3, pouch: Vector3) -> Vector3:
	if not SPEC[gun].has(k):
		return rest
	var at := func(n: String) -> Vector3: return rest if n == "rest" else (pouch if n == "pouch" else x * _grab(n))
	var a: Array = SPEC[gun][k][0]
	for b: Array in SPEC[gun][k]:
		if f < b[0]:
			var p: Vector3 = at.call(a[1])
			return rest.lerp(p.lerp(at.call(b[1]), smoothstep(a[0], b[0], f)), w)
		a = b
	return rest.lerp(at.call(a[1]), w)

## Move as peças do modelo `m` (de Kit.gun) e calcula as mãos. x: arma no espaço de quem chama; rest_l, rest_r, pouch: pontos nesse espaço.
## down: para onde cai o carregador solto, nesse espaço.
func solve(m: Node3D, x: Transform3D, rest_l: Vector3, rest_r: Vector3, pouch: Vector3, down := Vector3.DOWN) -> void:
	left = _hand("left", x, rest_l, pouch)
	right = _hand("right", x, rest_r, pouch)
	var mag := m.get_node("mag") as Node3D
	var h: Array = SPEC[gun].hold
	mag.visible = true
	mag.position = Vector3.ZERO
	if f > h[0] and f < h[1]:
		mag.position = (x.affine_inverse() * left - GRAB[gun].mag) * w
	elif SPEC[gun].has("drop") and f > SPEC[gun].drop[0] and f <= h[0]:
		var d: Array = SPEC[gun].drop
		var t: float = (f - d[0]) * Roster.info(gun).reload
		mag.visible = f < d[1]
		var out: Vector3 = GRAB[gun].out - GRAB[gun].mag      # sai pelo punho e depois só cai
		mag.position = (out * minf(t / 0.10, 1.0) + x.basis.inverse() * down * FALL * 0.5 * pow(maxf(0.0, t - 0.06), 2.0)) * w
	var s := m.get_node_or_null("slide") as Node3D
	if s:
		s.position.z = TRAVEL[gun] * _part("slide")
	var b := m.get_node_or_null("bolt") as Node3D
	if b:
		b.position.z = TRAVEL[gun] * _part("slide")
		b.rotation.z = LIFT * _part("lift")
	var l := m.get_node_or_null("lid") as Node3D
	if l:
		l.rotation.x = -LID * _part("lid")

## Tudo de volta ao lugar.
static func rest(m: Node3D) -> void:
	for k in ["mag", "slide", "bolt", "lid"]:
		var n := m.get_node_or_null(k) as Node3D
		if n:
			n.visible = true
			n.position = Kit.LID_AT if k == "lid" else Vector3.ZERO
			n.rotation = Vector3.ZERO
