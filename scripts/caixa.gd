class_name Caixa
extends Node3D
## Caixa de suprimentos: chamada pelo mapa (MapPanel), desce de paraquedas e enche a munição de quem é do time e fica perto.
## A altura sai do relógio da partida, então é a mesma em todas as máquinas da sala. As regras ficam em Match (_crates).

const EVERY := 360.0             ## s entre duas chamadas do mesmo time (pedido do Lucas: uma a cada 6 minutos)
const HIGH := 60.0               ## m: altura em que aparece
const FALL := 6.0                ## m/s [arbitrado]
const STAY := 120.0              ## s no chão até ser recolhida [arbitrado]
const REACH := 2.2               ## m do centro da caixa
const LOAD := 3.0                ## s perto dela, sem atirar nem recarregar, para encher tudo [arbitrado]
const SIZE := Vector3(1.1, 0.8, 0.8)

var team := 0
var t0 := 0.0                    ## relógio da partida na chamada
var spot := Vector3.ZERO         ## onde pousa
var landed := false
var solid := false
var prog := {}                   ## unidade -> s reabastecendo
var shut: Array[Vector2i] = []   ## pontos da malha dos bots que ela fechou
var _chute := Node3D.new()
var _body: StaticBody3D

func setup(t: int, p: Vector3, at: float) -> void:
	team = t
	spot = p
	t0 = at

func _ready() -> void:
	var col := Match.COLORS[team]
	var k := Kit.new()
	var wood := Color("8a6a45")
	k.box(SIZE - Vector3(0.06, 0.06, 0.06), Vector3(0, SIZE.y * 0.5, 0), wood)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			k.box(Vector3(0.08, SIZE.y, 0.08), Vector3(x * (SIZE.x * 0.5 - 0.04), SIZE.y * 0.5, z * (SIZE.z * 0.5 - 0.04)), wood.darkened(0.35))
	for y: float in [0.04, SIZE.y - 0.04]:
		k.box(Vector3(SIZE.x, 0.08, SIZE.z), Vector3(0, y, 0), wood.darkened(0.35))
	k.box(Vector3(0.22, SIZE.y + 0.02, SIZE.z + 0.02), Vector3(0, SIZE.y * 0.5, 0), col)      # cinta na cor do time
	k.box(Vector3(SIZE.x + 0.2, 0.5, SIZE.z + 0.2) * Vector3(0.7, 1, 0.7), Vector3(0, -0.24, 0), wood.darkened(0.5))      # pé: em ladeira não fica no ar
	k.node(self)
	_body = StaticBody3D.new()
	_body.set_meta("kind", "madeira")
	_body.collision_layer = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = SIZE
	cs.shape = sh
	cs.position.y = SIZE.y * 0.5
	_body.add_child(cs)
	add_child(_body)
	# paraquedas: doze gomos, um sim e um não na cor do time, e as cordas
	var c := Kit.new()
	var r := 2.6
	var y0 := 3.6
	for i in 12:
		var a := i * TAU / 12.0
		var b := (i + 1) * TAU / 12.0
		var paint := col if i % 2 == 0 else Color("e9e6da")
		for j in 4:
			var u := j * PI / 8.0
			var v := (j + 1) * PI / 8.0
			var p := func(ang: float, e: float) -> Vector3: return Vector3(cos(ang) * cos(e) * r, y0 + sin(e) * 1.5, sin(ang) * cos(e) * r)
			c.quad(p.call(a, u), p.call(b, u), p.call(b, v), p.call(a, v), paint)
		if i % 2 == 0:
			var q := Vector3(cos(a), 0, sin(a))
			c.cyl(0.012, 0.012, Vector3(signf(q.x) * 0.4, SIZE.y, signf(q.z) * 0.3), q * r + Vector3.UP * y0, Color("d8d4c4"), 4)
	var mi := c.node(_chute)
	var m: StandardMaterial3D = Kit.mat().duplicate()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	add_child(_chute)

func p2() -> Vector2:
	return Vector2(spot.x, spot.z)

func due() -> float:
	return t0 + HIGH / FALL

## s até sumir, contados no chão.
func left(clock: float) -> float:
	return due() + STAY - clock

func advance(clock: float) -> void:
	var h := maxf(0.0, (due() - clock) * FALL)
	var k := clampf(h / 6.0, 0.0, 1.0)      # o balanço some perto do chão
	global_position = spot + Vector3.UP * h
	rotation = Vector3(sin(clock * 1.3) * 0.10 * k, t0, cos(clock * 1.1) * 0.10 * k)
	if h > 0.0:
		return
	landed = true
	var s := clampf((clock - due()) / 1.6, 0.0, 1.0)      # o pano murcha e cai para o lado
	_chute.visible = s < 1.0
	_chute.scale = Vector3(1.0 + s * 0.2, maxf(0.05, 1.0 - s), 1.0 + s * 0.2)
	_chute.position = Vector3(s * 2.0, 0, 0)

## Só fica sólida quando ninguém que ande nesta máquina está no lugar dela.
func harden() -> void:
	solid = true
	_body.collision_layer = 1
