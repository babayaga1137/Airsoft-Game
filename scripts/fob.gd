class_name Fob
extends Node3D
## FOB (base avançada): montada pelo mapa (MapPanel) perto da última zona tomada. O time renasce em volta dela até
## o adversário a destruir a tiros. As regras ficam em Match (fob_spot, call_fob, fob_shot).

const EVERY := 240.0             ## s entre duas FOBs do mesmo time (pedido do Lucas: uma a cada 4 minutos)
const RANGE := 100.0             ## m da última zona tomada (pedido do Lucas)
const HITS := 100                ## tiros do adversário para destruí-la (pedido do Lucas)
const SIZE := Vector3(2.0, 1.3, 1.4)      ## o que segura BB
const SIGHT := 90.0              ## m: de mais longe ninguém a nota [arbitrado]
const TELL := 3                  ## voltas nela até o adversário deduzir onde fica [arbitrado]
const WARN := 12.0               ## s entre dois avisos de ataque [arbitrado]

var team := 0
var spot := Vector3.ZERO
var hp := HITS
var shut: Array[Vector2i] = []   ## pontos da malha dos bots que ela fechou
var known := false               ## o adversário sabe onde ela fica
var hit_t := -99.0               ## último tiro levado
var born: Array = []             ## horas em que alguém voltou nela
var said := HITS                 ## hp no último aviso de ataque
var said_t := -99.0
var body := StaticBody3D.new()

func setup(t: int, p: Vector3) -> void:
	team = t
	spot = p

func _ready() -> void:
	global_position = spot
	var col := Match.COLORS[team]
	var sand := Color("a08c62")
	var wood := Color("6e5a3c")
	var green := Color("48543a")
	var k := Kit.new()
	k.box(Vector3(SIZE.x - 0.1, 0.6, SIZE.z - 0.1), Vector3(0, -0.28, 0), sand.darkened(0.35))      # pé: em ladeira não fica no ar
	for j in 5:                          # sacos de areia em volta, desencontrados
		var y := 0.1 + j * 0.2
		var tone := sand.darkened(0.05 * (j % 3))
		for z: float in [-1.0, 1.0]:
			for i in 4:
				k.box(Vector3(0.46, 0.18, 0.28), Vector3(-0.75 + i * 0.5 + (0.03 if j % 2 else -0.03), y, z * (SIZE.z * 0.5 - 0.14)), tone.lightened(0.04 * ((i + j) % 2)))
		for x: float in [-1.0, 1.0]:
			for i in 2:
				k.box(Vector3(0.28, 0.18, 0.40), Vector3(x * (SIZE.x * 0.5 - 0.14), y, -0.21 + i * 0.42), tone.lightened(0.04 * ((i + j) % 2)))
	k.box(Vector3(1.46, 0.96, 0.86), Vector3(0, 0.5, 0), wood)
	k.box(Vector3(0.72, 0.3, 0.5), Vector3(-0.35, 1.14, 0), green)      # rádio e caixa
	k.box(Vector3(0.5, 0.24, 0.02), Vector3(-0.35, 1.14, 0.26), green.darkened(0.4))
	k.box(Vector3(0.56, 0.24, 0.5), Vector3(0.45, 1.1, 0), wood.lightened(0.12))
	k.box(Vector3(0.12, 0.25, 0.52), Vector3(0.45, 1.1, 0), col)
	for x: float in [-1.0, 1.0]:         # lona sobre quatro estacas; não segura BB
		for z: float in [-1.0, 1.0]:
			k.cyl(0.025, 0.025, Vector3(x * 1.3, -0.3, z * 1.0), Vector3(x * 1.3, 2.15, z * 1.0), wood.darkened(0.3), 6)
	for z: float in [-1.0, 1.0]:
		k.box(Vector3(2.8, 0.03, 1.14), Vector3(0, 2.3, z * 0.54), green, Basis(Vector3.RIGHT, z * 0.26))
	k.cyl(0.02, 0.012, Vector3(-0.35, 1.2, 0), Vector3(-0.35, 4.6, 0), Color("23272a"), 6)
	k.box(Vector3(0.9, 0.5, 0.02), Vector3(0.12, 4.25, 0), col)      # bandeira do time
	k.node(self)
	body.set_meta("kind", "madeira")
	body.set_meta("fob", self)
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = SIZE
	cs.shape = sh
	cs.position.y = SIZE.y * 0.5
	body.add_child(cs)
	add_child(body)

func p2() -> Vector2:
	return Vector2(spot.x, spot.z)

## Quantos voltaram nela nos últimos 90 s: o quanto ela rende ao time.
func use(clock: float) -> int:
	return born.filter(func(t: float) -> bool: return clock - t < 90.0).size()

## Onde os adversários miram.
func heart() -> Vector3:
	return spot + Vector3.UP * SIZE.y * 0.55

## FOB no mapa e no minimapa: uma barraca na cor do time.
static func icon(c: CanvasItem, s: Vector2, r: float, col: Color) -> void:
	var tent := PackedVector2Array([s + Vector2(0, -r), s + Vector2(r * 1.25, r * 0.8), s + Vector2(-r * 1.25, r * 0.8)])
	var back := PackedVector2Array([s + Vector2(0, -r - 3.0), s + Vector2(r * 1.25 + 3.5, r * 0.8 + 2.0), s + Vector2(-r * 1.25 - 3.5, r * 0.8 + 2.0)])
	c.draw_colored_polygon(back, Color(0, 0, 0, 0.75))
	c.draw_colored_polygon(tent, col)
	c.draw_colored_polygon(PackedVector2Array([s + Vector2(0, -r * 0.1), s + Vector2(r * 0.42, r * 0.8), s + Vector2(-r * 0.42, r * 0.8)]), Color(0.08, 0.1, 0.11))
