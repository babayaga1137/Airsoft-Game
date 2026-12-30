class_name Steps
extends RefCounted
## Passos e folhagem de uma pessoa (Player ou Bot), pela distância que ela de fato andou.
## Vale para bots e para quem joga em outra máquina: nada disso passa pela rede.

var phase := 0.0                 ## passos dados; a parte inteira muda no contato do pé
var _at := Vector3.INF
var _gap := 0.0                  ## distância desde o último teste de arbusto
var _brush := 0.0                ## distância dentro do arbusto desde o último som
var _in := false
var _air := 0.0                  ## s no ar: não há passos, e a queda faz barulho

func tick(u: Node3D, bbs: BBManager, world: World, sfx: Sfx, dt: float) -> void:
	var p := u.global_position
	var d := Vector2(p.x - _at.x, p.z - _at.z).length() if _at != Vector3.INF else 0.0
	_at = p
	if u.airborne():
		_air += dt
		return
	if _air > 0.2:
		sfx.step(world.surface(Vector2(p.x, p.z), p.y), p + Vector3.UP * 0.1, 3.0)
	_air = 0.0
	if d < 0.2 * dt or d > 0.5:                 # parado, ou mudou de lugar de uma vez (volta ao spawn)
		return
	var v := d / dt
	var n := int(phase)
	phase += d / (0.6 + 0.2 * minf(v, 6.0))     # passada de 1,1 m andando a 1,7 m correndo
	var cam := u.get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(p) > Sfx.HEAR:
		return
	var vol := clampf(24.0 * log(v / 3.2) / log(10.0), -12.0, 5.0)      # agachado e devagar faz menos barulho
	if int(phase) != n:
		sfx.step(world.surface(Vector2(p.x, p.z), p.y), p + Vector3.UP * 0.2, vol)
	_gap += d
	if _gap < 0.2:
		return
	var k := bbs.brush(p, u.eye)
	_brush += _gap
	_gap = 0.0
	if k > 0.08 and (not _in or _brush > 0.6):
		_brush = 0.0
		sfx.step("moita", p + Vector3.UP * u.eye * 0.45, vol - 8.0 * (1.0 - minf(1.0, k * 2.0)))
	_in = k > 0.08
