class_name Predio
extends Casa
## Prédios da fábrica: almoxarifado (casa térrea com terraço), escritório (sobrado) e subestação (fechada). A planta é a da Casa.

const GREYS: Array[Color] = [Color("a9a79c"), Color("9aa096"), Color("b5aa97"), Color("a48f7d"), Color("8f9490"), Color("b8b4a6")]

func _init(w: World, t: String, at: Vector2, quarter: int, width: int, deep: int, seed_: int) -> void:
	super(w, t, at, quarter, width, deep, seed_)
	_tone = GREYS[_rng.randi() % GREYS.size()]
	_inner = _tone.lerp(Color("93a093"), 0.5).darkened(0.1)

## Papéis e cacos no lugar do tapete.
func _rug() -> void:
	for i in 7:
		var z := _rng.randf_range(0.12, 0.3)
		_kit.box(Vector3(z, 0.015, z * 0.7), Vector3(_rng.randf_range(-hw + 0.8, hw - 2.0), 0.012 + i * 0.001, _rng.randf_range(-hd + 1.0, hd - 1.0)), Color("c9c6b8").darkened(_rng.randf() * 0.5), Basis(Vector3.UP, _rng.randf() * TAU))

## Marquise de concreto no lugar do toldo.
func _awning(x: float, w: float) -> void:
	_kit.box(Vector3(w, 0.14, 1.1), Vector3(x, 2.5, -hd - 0.6), Color("85857e"))

## Manchas de reboco caído, com o tijolo à mostra.
func _beams(y: float) -> void:
	for s: float in [-1.0, 1.0]:
		for i in 3:
			var w := _rng.randf_range(0.5, 1.3)
			var h := _rng.randf_range(0.2, 0.45)
			_kit.box(Vector3(w, h, 0.03), Vector3(_rng.randf_range(-hw + 1.0, hw - 1.0), y - 0.05, (hd + 0.1) * s), Color("8a5240").darkened(_rng.randf() * 0.25))
