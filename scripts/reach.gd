class_name Reach
extends RefCounted
## Espaço à frente da arma: perto de uma parede ou cobertura, quem segura a arma tem de erguê-la.

const GAP := 0.04          ## m de folga entre a ponta do cano e a parede
const HYST := 0.05         ## m a mais de espaço para baixar a arma de novo: sem isso ela treme no limite
const PULL := 0.16         ## m que a arma recua contra o corpo antes de precisar subir

## Quanto falta de espaço, em m, para uma arma cuja ponta fica a `reach` m de `from` na direção `dir`; negativo: sobra (até HYST).
## `eye`: ponto livre dentro do corpo, de onde se confere se `from` não está já dentro da parede.
static func short(space: PhysicsDirectSpaceState3D, eye: Vector3, from: Vector3, dir: Vector3, reach: float, prone: bool) -> float:
	if not eye.is_equal_approx(from) and _block(space, eye, from, prone) < INF:
		return reach + GAP
	var far := reach + GAP + HYST
	return reach + GAP - minf(far, _block(space, from, from + dir * far, prone))

## Distância até o que segura a arma; INF se nada. O chão não conta: quem deita encosta o cano nele.
static func _block(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, prone: bool) -> float:
	var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))
	if h.is_empty() or h.collider.has_meta("borda") or h.normal.y > 0.6 and (prone or h.collider.get_meta("kind", "") == "chao"):
		return INF
	return a.distance_to(h.position)
