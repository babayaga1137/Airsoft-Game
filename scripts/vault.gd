class_name Vault
extends RefCounted
## Passar por cima de obstáculos baixos (toras, sacos de areia, muretas), e pôr no chão quem é atingido no ar.
## Só usa a colisão do cenário (camada 1): vale para qualquer objeto do mapa. Valores arbitrados.

const JUMP := 3.0                ## velocidade do pulo, m/s: sobe 0,46 m
const LOW := 0.45                ## mais baixo que isso, o pulo já passa
const TOP := 1.25                ## altura máxima do obstáculo, m
const DEEP := 1.5                ## espessura máxima no sentido do movimento, m
const REACH := 0.65              ## do corpo ao obstáculo, m
const DROP := 1.0                ## o outro lado pode ficar até isto mais baixo...
const RISE := 0.5                ## ...ou isto mais alto
const R := 0.28                  ## raio do corpo
const STEP := 0.08

## Procura o que transpor a partir de `p` na direção `dir` (horizontal, unitária). `y`: chão de onde se saiu.
## `tall`: altura do corpo ao chegar. Devolve {"to", "top", "deep"}; vazio se não dá.
static func find(space: PhysicsDirectSpaceState3D, p: Vector3, dir: Vector3, y: float, tall: float, extra := 0.0) -> Dictionary:
	var side := Vector3(-dir.z, 0, dir.x) * 0.22
	var from := -1.0
	var top := y
	var end := -1.0
	var d := 0.12
	while d < R + REACH + extra + DEEP + 0.4:
		var h := -INF
		for k: float in [-1.0, 0.0, 1.0]:
			var a := Vector3(p.x, y, p.z) + dir * d + side * k
			var q := PhysicsRayQueryParameters3D.create(a + Vector3.UP * (TOP + 0.15), a + Vector3.DOWN * (DROP + 0.3), 1)
			q.hit_from_inside = true
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				h = maxf(h, hit.position.y)
		if from < 0.0:
			if h > y + LOW:
				from = d
			elif d > R + REACH + extra:
				return {}
		if from >= 0.0:
			if h > y + TOP:
				return {}
			if h < top - 0.35:
				if end < 0.0:
					end = d
				if d - end >= R * 2.0:
					break
			else:
				end = -1.0
			top = maxf(top, h)
			if d - from > DEEP + R * 2.0 + STEP:
				return {}
		d += STEP
	if end < 0.0 or end - from > DEEP:
		return {}
	var to := Vector3(p.x, y, p.z) + dir * (end + R + 0.04)
	var land := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(to.x, top + 0.1, to.z), Vector3(to.x, y - DROP, to.z), 1))
	if land.is_empty() or land.position.y > y + RISE or land.normal.y < 0.7:
		return {}
	to.y = land.position.y + 0.03
	# o corpo agachado tem de subir, passar por cima e descer sem esbarrar em nada
	var over := top + 0.05
	var a := Vector3(p.x, maxf(p.y, y) + 0.04, p.z)
	var b := Vector3(p.x, maxf(over, a.y), p.z)
	var c := Vector3(to.x, b.y, to.z)
	if not (_free(space, a, b) and _free(space, b, c) and _free(space, c, to + Vector3.UP * 0.06)):
		return {}
	if not room(space, to, tall):
		return {}
	return {"to": to, "top": top, "deep": end - from}

static func _body(at: Vector3, r: float, h: float) -> PhysicsShapeQueryParameters3D:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CapsuleShape3D.new()
	s.radius = r
	s.height = h
	q.shape = s
	q.collision_mask = 1
	q.transform.origin = at + Vector3.UP * h * 0.5
	return q

static func _free(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	var q := _body(a, R - 0.04, 1.1)
	if not space.intersect_shape(q, 1).is_empty():
		return false
	q.motion = b - a
	return space.cast_motion(q)[0] >= 0.999

## Cabe um corpo de altura h com os pés em p?
static func room(space: PhysicsDirectSpaceState3D, p: Vector3, h: float) -> bool:
	return space.intersect_shape(_body(p + Vector3.UP * 0.12, R - 0.03, h - 0.12), 1).is_empty()

## Chão mais próximo em que cabe um corpo agachado: quem é atingido no ar não fica pendurado nem dentro de um muro.
static func settle(space: PhysicsDirectSpaceState3D, world: World, p: Vector3) -> Vector3:
	for r: float in [0.0, 0.35, 0.6, 0.85, 1.1, 1.4]:
		for i in (1 if r == 0.0 else 12):
			var q := Vector2(p.x, p.z) + Vector2.from_angle(i * TAU / 12.0) * r
			var at := Vector3(q.x, world.floor_y(q, p.y), q.y)
			if absf(at.y - p.y) < 2.2 and room(space, at, 1.15):
				return at
	return Vector3(p.x, world.floor_y(Vector2(p.x, p.z), p.y), p.z)
