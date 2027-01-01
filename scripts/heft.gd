class_name Heft
extends RefCounted
## Peso da arma nas mãos do jogador: ela segue o olhar com atraso, passa um pouco do ponto e assenta.
## Mola amortecida: w é o ritmo (rad/s, menor = mais pesada), z o amortecimento (menor = mais balanço ao parar),
## far o maior atraso em graus (daí em diante o braço arrasta a arma), bring o ritmo de levar a arma ao olho.
## Ordem pedida: Assault < DMR < Sniper < Support. Valores arbitrados.

const OF := {
	"pistol": {"w": 27.0, "z": 0.80, "far": 2.0, "bring": 1.15},
	"assault": {"w": 22.0, "z": 0.76, "far": 3.0, "bring": 1.0},
	"dmr": {"w": 14.5, "z": 0.66, "far": 4.7, "bring": 0.85},
	"sniper": {"w": 10.5, "z": 0.57, "far": 6.8, "bring": 0.72},
	"support": {"w": 7.5, "z": 0.49, "far": 10.0, "bring": 0.6},
}
const STEP := 0.004              ## s: passo da conta, para dar igual em qualquer taxa de quadros
const JUMP := 1.0                ## rad num quadro só: não é giro, é a pessoa posta em outro lugar
const SHIFT := 0.35              ## quanto da mudança de velocidade do corpo a arma deixa de acompanhar
const SWING := 0.15              ## e quanto dela vira giro do cano, rad por m
const ROLL := 0.6                ## a arma tomba um pouco para o lado do giro, só fora da mira

var lag := Vector2.ZERO          ## cano em relação ao olhar (x: subida, y: giro), rad
var off := Vector3.ZERO          ## deslocamento da arma, m, na base da câmera
var _v := Vector2.ZERO
var _ov := Vector3.ZERO
var _near := 0.0                 ## 1: no olho, sem deslocamento, porque a linha de mira tem de continuar no olho

func reset() -> void:
	lag = Vector2.ZERO
	off = Vector3.ZERO
	_v = Vector2.ZERO
	_ov = Vector3.ZERO

## turn: quanto o olhar girou no quadro; push: quanto mudou a velocidade do corpo, na base do olhar, m/s.
## load: inércia em relação à arma de fábrica da classe (SRS 0.7, drum mag 1.3): 1.3 = atrasa e assenta 30% mais.
func tick(dt: float, wep: String, turn: Vector2, push: Vector3, aimed: bool, load := 1.0) -> void:
	_near = move_toward(_near, 1.0 if aimed else 0.0, dt * 6.0)
	if turn.length() > JUMP:
		reset()
		return
	if dt <= 0.0:
		return
	var c: Dictionary = OF[Roster.class_of(wep)]
	var w: float = c.w / load
	var damp: float = 2.0 * c.z * w
	var far := deg_to_rad(c.far * load)
	_v += Vector2(-push.y, push.x) * SWING
	_ov -= push * SHIFT
	var n := clampi(ceili(dt / STEP), 1, 60)
	var h := dt / n
	for i in n:
		_v -= (lag * w * w + _v * damp) * h
		lag = (lag + _v * h - turn / n).limit_length(far)
		_ov -= (off * w * w + _ov * damp) * h
		off = (off + _ov * h).limit_length(0.012 * c.far * load)

func pose(raise: float) -> Transform3D:
	var k := 1.0 - smoothstep(0.0, 1.0, _near)
	return Transform3D(Basis.from_euler(Vector3(lag.x, lag.y, lag.y * ROLL * k)), off * k * (1.0 - raise))
