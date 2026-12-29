class_name Maleta
extends Node3D
## Objeto do modo Posse. Está no chão ou com alguém; as regras ficam em Match (_possess).

var holder: Node3D               ## quem a carrega; null = no chão
var home := Vector3.ZERO
var loose := 0.0                 ## s no chão desde que saiu da mão de alguém
var from: Node3D                 ## quem a soltou de propósito: só pega de novo depois de se afastar
var _lamp: StandardMaterial3D

const LAMP := Color("ff3b1f")

func _ready() -> void:
	var shell := _mat(Color("e07a1f"))
	var dark := _mat(Color("20242a"))
	_box(Vector3(0.14, 0.34, 0.48), Vector3(0, 0.18, 0), shell)
	_box(Vector3(0.15, 0.025, 0.49), Vector3(0, 0.22, 0), dark)
	for z: float in [-0.21, 0.21]:
		_box(Vector3(0.155, 0.35, 0.03), Vector3(0, 0.18, z), dark)
	for z: float in [-0.08, 0.08]:
		_box(Vector3(0.03, 0.05, 0.02), Vector3(0, 0.375, z), dark)
	_box(Vector3(0.03, 0.02, 0.18), Vector3(0, 0.40, 0), dark)
	_lamp = _mat(LAMP)
	_lamp.emission_enabled = true
	_lamp.emission = LAMP
	_box(Vector3(0.05, 0.04, 0.05), Vector3(0, 0.37, 0.17), _lamp)

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	return m

func _box(s: Vector3, p: Vector3, m: Material) -> void:
	var b := BoxMesh.new()
	b.size = s
	b.material = m
	var n := MeshInstance3D.new()
	n.mesh = b
	n.position = p
	add_child(n)

func p2() -> Vector2:
	return Vector2(global_position.x, global_position.z)

## Na mão esquerda de quem a leva.
func follow() -> void:
	if is_instance_valid(holder):
		global_position = holder.global_position + Basis(Vector3.UP, holder.yaw) * Vector3(-0.36, holder.eye * 0.24, 0.05)
		rotation.y = holder.yaw

## Luz acesa no instante do bip. since: s desde o último.
func glow(since: float) -> void:
	_lamp.emission_energy_multiplier = 0.2 + 5.0 * clampf(1.0 - since * 2.5, 0.0, 1.0)

func _process(_dt: float) -> void:
	follow()
