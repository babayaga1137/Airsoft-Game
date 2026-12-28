class_name Bot
extends CharacterBody3D
## Adversário: patrulha, percebe, engaja com a MESMA física de BB do jogador.

signal eliminated(bot)

var world: World
var bbs: BBManager
var player: Player
var sfx: Sfx
var gun: Loadout
var table: Array = []            ## [distância, elevação (mrad), tempo de voo]
var state := "patrulha"          ## patrulha, alerta, combate, fora
var suspicion := 0.0
var goal := Vector3.ZERO
var last_seen := Vector3.ZERO
var _think := 0.0
var _wait := 0.0
var _burst := 0
var _next_shot := 0.0
var _engaged := 0.0
var _lost := 0.0
var _out := 0.0
var _seen := false
var _stuck := 0.0
var _arm: Node3D

func _ready() -> void:
	set_meta("kind", "corpo")
	var c := CapsuleShape3D.new()
	c.radius = 0.25
	c.height = 1.78
	var cs := CollisionShape3D.new()
	cs.shape = c
	cs.position.y = 0.89
	add_child(cs)
	var camo := [Color(0.27, 0.30, 0.18), Color(0.33, 0.28, 0.19), Color(0.22, 0.25, 0.20)].pick_random() as Color
	world.box(Vector3(0.44, 0.62, 0.26), Vector3(0, 1.17, 0), camo, "", self)
	world.box(Vector3(0.48, 0.40, 0.32), Vector3(0, 1.22, 0), Color(0.18, 0.2, 0.13), "", self)
	for x in [-0.11, 0.11]:
		world.box(Vector3(0.17, 0.86, 0.2), Vector3(x, 0.43, 0), camo.darkened(0.15), "", self)
	world.box(Vector3(0.2, 0.24, 0.22), Vector3(0, 1.62, 0), Color(0.62, 0.48, 0.38), "", self)
	world.box(Vector3(0.24, 0.13, 0.27), Vector3(0, 1.72, 0), camo.darkened(0.25), "", self)
	world.box(Vector3(0.05, 0.09, 0.75), Vector3(0.14, 1.38, -0.42), Color(0.07, 0.07, 0.07), "", self)
	_arm = world.box(Vector3(0.1, 0.55, 0.1), Vector3(-0.28, 1.72, 0), camo, "", self)
	world.box(Vector3(0.3, 0.22, 0.03), Vector3(0, 0.35, 0), Color(0.9, 0.05, 0.05), "", _arm)
	_arm.visible = false
	_think = randf() * 0.2
	_new_goal()

func _new_goal() -> void:
	goal = global_position + Vector3(randf_range(-28, 28), 0, randf_range(-22, 28))
	var to := player.global_position - global_position      # o time avança aos poucos
	goal += to.normalized() * randf_range(6.0, 20.0)
	goal.x = clampf(goal.x, -72, 72)
	goal.z = clampf(goal.z, -74, 74)
	_wait = randf_range(1.0, 6.0)

func hear(p: Vector3, radius: float) -> void:
	if state == "fora":
		return
	var d := global_position.distance_to(p)
	if d < radius:
		suspicion = minf(suspicion + 0.35, 0.95)
		if state == "patrulha":
			state = "alerta"
			_lost = 0.0
		if state == "alerta":
			last_seen = p + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * d * 0.25

func near_miss(from: Vector3) -> void:
	hear(from, 1000.0)

func hit() -> void:
	if state == "fora":
		return
	state = "fora"
	collision_layer = 0
	_arm.visible = true
	sfx.play("hit", global_position + Vector3.UP * 1.6, 4.0)
	eliminated.emit(self)

## Fração do jogador que se enxerga através da folhagem (0 = oculto).
func _visibility() -> float:
	var eye := global_position + Vector3.UP * 1.62
	var best := 0.0
	for h in [player.eye, player.eye * 0.55]:
		var p: Vector3 = player.global_position + Vector3.UP * h
		var q := PhysicsRayQueryParameters3D.create(eye, p)
		q.exclude = [get_rid(), player.get_rid()]
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		var d := p - eye
		var len := d.length()
		var inside := 0.0
		var done := {}
		for i in int(len / 2.0) + 1:
			var c := eye + d * (i * 2.0 / len)
			var cell: Variant = bbs.leaves.get(Vector2i(floori(c.x / 4.0), floori(c.z / 4.0)))
			if cell == null:
				continue
			for l: Vector4 in cell:
				if not done.has(l):
					done[l] = true
					inside += BBManager.chord(eye, d / len, len, l)
		best = maxf(best, exp(-inside / 0.8))
	return best

func _perceive(dt: float) -> void:
	var to := player.global_position - global_position
	var d := to.length()
	var vis := _visibility() if d < 90.0 and player.active else 0.0
	_seen = vis > 0.15
	var ang := (-global_basis.z).angle_to(to)
	var fov := 1.0 if ang < 0.6 else (0.35 if ang < 1.4 else 0.0)
	var st: float = {"em pé": 1.0, "agachado": 0.5, "deitado": 0.2}[player.stance]
	var rate := vis * fov * st * (0.5 + player.move_speed * 0.7) * pow(18.0 / maxf(d, 4.0), 1.5)
	suspicion = clampf(suspicion + rate * dt * (2.5 if state == "alerta" else 1.0) - 0.04 * dt, 0.0, 1.0)
	if state != "combate" and suspicion >= 1.0:
		state = "combate"
		_engaged = 0.0
		_next_shot = randf_range(0.5, 1.1)
	if state == "combate":
		if _seen:
			last_seen = player.global_position
			_lost = 0.0
		else:
			_lost += dt
			if _lost > 5.0:
				state = "alerta"
				suspicion = 0.6
				_lost = 0.0

func _physics_process(dt: float) -> void:
	var move := Vector3.ZERO
	var speed := 1.3
	var look := goal
	if state == "fora":
		_out += dt
		look = Vector3(global_position.x * 3.0, 0, global_position.z)
		move = look - global_position
		if _out > 14.0:
			queue_free()
			return
	else:
		_think -= dt
		if _think <= 0.0:
			_perceive(0.2)
			_think = 0.2
		match state:
			"patrulha":
				if _flat(goal) < 1.5:
					_wait -= dt
					rotation.y += sin(bbs.clock * 0.8 + get_instance_id() % 7) * dt * 0.8
					if _wait <= 0.0:
						_new_goal()
				else:
					move = goal - global_position
			"alerta":
				look = last_seen
				_lost += dt
				if _lost > 3.0 and _flat(last_seen) > 12.0:
					move = last_seen - global_position
					speed = 1.0
				if _lost > 20.0:
					state = "patrulha"
					_lost = 0.0
					_new_goal()
			"combate":
				look = last_seen
				_engaged += dt
				if _flat(last_seen) > 50.0 or not _seen:
					move = last_seen - global_position
					speed = 2.0
				_shoot(dt)
	move.y = 0.0
	var dir := move.normalized() if move.length() > 0.3 else Vector3.ZERO
	if _stuck > 0.6:                         # contornar troncos
		dir = dir.rotated(Vector3.UP, 1.3)
		_stuck += dt
		if _stuck > 1.6:
			_stuck = 0.0
	velocity = Vector3(dir.x * speed, velocity.y - 9.8 * dt if not is_on_floor() else -0.5, dir.z * speed)
	move_and_slide()
	if dir != Vector3.ZERO and Vector2(get_real_velocity().x, get_real_velocity().z).length() < speed * 0.3:
		_stuck += dt
	if global_position.y < world.height(global_position.x, global_position.z) - 1.0:
		global_position.y = world.height(global_position.x, global_position.z) + 0.2
	if state != "patrulha" or dir != Vector3.ZERO:
		var f := look - global_position if state != "patrulha" else dir
		if Vector2(f.x, f.z).length() > 0.2:
			rotation.y = lerp_angle(rotation.y, atan2(-f.x, -f.z), minf(1.0, dt * 5.0))

func _flat(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()

func _solution(d: float) -> Vector2:
	for i in range(1, table.size()):
		if d <= table[i][0]:
			var f: float = (d - table[i - 1][0]) / (table[i][0] - table[i - 1][0])
			return Vector2(lerpf(table[i - 1][1], table[i][1], f), lerpf(table[i - 1][2], table[i][2], f))
	return Vector2(table[-1][1], table[-1][2])

func _shoot(dt: float) -> void:
	_next_shot -= dt
	if _next_shot > 0.0 or not _seen:
		return
	var m := global_position + Vector3.UP * 1.45 - global_basis.z * 0.8
	var target := player.global_position + Vector3.UP * player.eye * 0.75
	var d := m.distance_to(target)
	if d > 58.0:
		return
	var sol := _solution(maxf(d, 10.0))
	target += player.velocity * Vector3(1, 0, 1) * sol.y * 0.8
	var err := (5.0 + 9.0 * exp(-_engaged / 4.0)) * 1e-3
	var b := Basis.looking_at(target - m)
	b = b.rotated(b.x, sol.x * 1e-3 + randfn(0, err))
	b = b.rotated(Vector3.UP, randfn(0, err))
	bbs.fire(gun, m, b, self, false, global_position.y)
	sfx.play("aeg", m)
	if _burst <= 0:
		_burst = randi_range(2, 5)
	_burst -= 1
	_next_shot = 0.11 if _burst > 0 else randf_range(0.7, 1.6)
