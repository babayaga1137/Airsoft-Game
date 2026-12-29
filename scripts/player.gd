class_name Player
extends CharacterBody3D

signal fired(shot)
signal was_hit(energy: float)

const EYE := {"em pé": 1.60, "agachado": 1.00, "deitado": 0.32}
const SWAY := {"em pé": 2.6, "agachado": 1.2, "deitado": 0.35}      # mrad
const SPEED := {"em pé": 3.2, "agachado": 1.6, "deitado": 0.5}
const BASE_FOV := 70.0
const HIP := Vector3(0.16, -0.17, -0.40)

var load_: Loadout
# campos comuns a Player e Bot
var team := 0
var squad: Squad
var cls := "sniper"
var nick := "Você"
var alive := true
var supp := 0.0
var kills := 0
var deaths := 0
var speed := 0.0
var spare := -1             ## carregadores extras; -1 = sem limite (estande)
var optic := "scope"
var wep := "sniper"         ## arma na mão: a classe ou "pistol"
var slots: Array = []       ## [{l, ammo, spare}] primária e secundária
var slot := 0
var gone := false
var id := 0
var model: Node3D
var _prev := Vector3.ZERO
var _mag_y := 0.0
var _bolt := 0.0
var bbs: BBManager
var world: World
var sfx: Sfx
var cam := Camera3D.new()
var gun := Node3D.new()
var shape := CapsuleShape3D.new()
var col := CollisionShape3D.new()
var stance := "em pé"
var scoped := false
var zoom := 4.0
var click_e := 0.0          ## mrad na torre
var click_w := 0.0
var ammo := 30
var breath := 5.0
var holding := false
var cooldown := 0.0
var reload_t := 0.0
var active := false
var yaw := 0.0
var pitch := 0.0
var eye := 1.6
var move_speed := 0.0
var _inside := 0.0          ## > 0: cursor na janela (ou saiu há menos de 1 s)
var free_look := false      ## navegador sem captura do mouse: mira pela posição do cursor
var _clicked := false        ## clique mais curto que um quadro também dispara
var _trigger_used := false
var _t := 0.0
var _noise := FastNoiseLite.new()
var _agit := 0.0
var _recoil := 0.0

func _ready() -> void:
	set_meta("kind", "corpo")
	collision_layer = 2
	collision_mask = 1
	shape.radius = 0.28
	shape.height = 1.75
	col.shape = shape
	col.position.y = 0.875
	add_child(col)
	cam.fov = BASE_FOV
	cam.near = 0.03
	cam.far = 400.0
	add_child(cam)
	cam.add_child(gun)
	_build_gun()
	_noise.frequency = 1.0

## Troca o modelo da arma conforme a réplica em uso.
func _build_gun() -> void:
	for c in gun.get_children():
		c.queue_free()
	wep = Roster.of(load_.name)
	if wep != "pistol" and squad == null:
		cls = wep
	model = Kit.gun(wep, false)
	gun.add_child(model)
	Kit.arms(model, wep)
	var inf := Roster.info(wep)
	optic = inf.optic
	zoom = inf.zoom[1] if optic == "dot" else lerpf(inf.zoom[0], inf.zoom[1], 0.35)
	scoped = false
	gun.position = HIP

## Arma da partida: primária da classe e, se houver distância mínima, pistola.
func equip(c: String, guns: Dictionary) -> void:
	cls = c
	slots = [{"l": guns[c], "ammo": guns[c].mag, "spare": Roster.CLASSES[c].spare}]
	if Roster.has_pistol(c):
		slots.append({"l": guns.pistol, "ammo": guns.pistol.mag, "spare": Roster.PISTOL.spare})
	slot = 0
	load_ = slots[0].l
	ammo = slots[0].ammo
	spare = slots[0].spare
	_build_gun()

func swap(i: int) -> void:
	if i == slot or i >= slots.size() or not alive:
		return
	slots[slot].ammo = ammo
	slots[slot].spare = spare
	slot = i
	load_ = slots[i].l
	ammo = slots[i].ammo
	spare = slots[i].spare
	reload_t = 0.0
	cooldown = 0.45
	click_e = 0.0
	click_w = 0.0
	_build_gun()
	gun.position = HIP + Vector3(0, -0.25, 0.05)

func refit() -> void:
	_build_gun()
	ammo = load_.mag
	reload_t = 0.0

func p2() -> Vector2:
	return Vector2(global_position.x, global_position.z)

func place(p: Vector2) -> void:
	global_position = Vector3(p.x, world.height(p.x, p.y) + 0.2, p.y)
	_prev = global_position
	velocity = Vector3.ZERO

func suppress(k: float, _from: Node3D) -> void:
	supp = minf(1.0, supp + k)
	sfx.play("zunido", cam.global_position + Vector3(randf_range(-1, 1), 0.2, randf_range(-1, 1)), -4.0)

func hit(_by: Node3D) -> void:
	alive = false
	deaths += 1
	scoped = false
	collision_layer = 0
	gun.visible = false
	sfx.play("hit", cam.global_position)

func revive(p: Vector2) -> void:
	alive = true
	supp = 0.0
	collision_layer = 2
	stance = "agachado"
	set_stance("em pé")
	place(p)
	yaw = PI if team == 1 else 0.0
	pitch = 0.0
	for q in slots:
		q.ammo = q.l.mag
		q.spare = Roster.info(Roster.of(q.l.name)).spare
	slot = 0
	if not slots.is_empty():
		load_ = slots[0].l
		ammo = slots[0].ammo
		spare = slots[0].spare
		_build_gun()
	reload_t = 0.0

func set_stance(s: String) -> void:
	stance = s if stance != s else "em pé"
	var h: float = {"em pé": 1.75, "agachado": 1.15, "deitado": 0.56}[stance]
	shape.height = h
	col.position.y = h * 0.5

func _unhandled_input(ev: InputEvent) -> void:
	if not active:
		return
	if ev is InputEventMouseMotion and (free_look or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		_inside = 2.0
		var k := 0.0022 / (zoom if scoped else 1.0)
		yaw -= ev.relative.x * k
		pitch = clampf(pitch - ev.relative.y * k, -1.4, 1.4)
	elif ev is InputEventMouseButton and ev.pressed:
		match ev.button_index:
			MOUSE_BUTTON_LEFT: _clicked = free_look or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			MOUSE_BUTTON_RIGHT: scoped = not scoped
			MOUSE_BUTTON_WHEEL_UP: _zoom(1.15)
			MOUSE_BUTTON_WHEEL_DOWN: _zoom(1.0 / 1.15)
	elif ev is InputEventKey and ev.pressed:
		match ev.physical_keycode:
			KEY_UP: click_e += 0.1
			KEY_DOWN: click_e -= 0.1
			KEY_RIGHT: click_w += 0.1
			KEY_LEFT: click_w -= 0.1
			KEY_0:
				click_e = 0.0
				click_w = 0.0
			KEY_1: if not slots.is_empty(): swap(0)
			KEY_2: if not slots.is_empty(): swap(1)
			KEY_C: if not ev.echo: set_stance("agachado")
			KEY_Z: if not ev.echo: set_stance("deitado")
			KEY_R: if not ev.echo: _reload()

func _zoom(k: float) -> void:
	if optic == "scope":
		var z: Array = Roster.info(wep).zoom
		zoom = clampf(zoom * k, z[0], z[1])

func _reload() -> void:
	if reload_t <= 0.0 and ammo < load_.mag and spare != 0:
		reload_t = Roster.info(wep).reload

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_inside = minf(_inside, 1.0)

## Sem captura o cursor para na borda da tela; ali a visão continua girando.
func _edge_turn(dt: float) -> void:
	if _inside <= 0.0:
		return
	if _inside <= 1.0:            # saiu da janela: gira mais um instante e para
		_inside -= dt
	var sz := get_viewport().get_visible_rect().size
	var p := get_viewport().get_mouse_position() / sz * 2.0 - Vector2.ONE
	var push := func(v: float) -> float: return signf(v) * clampf((absf(v) - 0.8) / 0.2, 0.0, 1.0)
	var k := dt * 2.4 / (zoom if scoped else 1.0)
	yaw -= push.call(p.x) * k
	pitch = clampf(pitch - push.call(p.y) * k * 0.6, -1.4, 1.4)

func _physics_process(dt: float) -> void:
	_t += dt
	_prev = global_position
	supp = maxf(0.0, supp - dt * 0.3)
	if not alive:
		return
	if active and free_look and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_edge_turn(dt)
	var dir := Vector3.ZERO
	var run := false
	if active:
		var f := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
		var s := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		dir = (Basis(Vector3.UP, yaw) * Vector3(s, 0, -f)).normalized()
		run = Input.is_physical_key_pressed(KEY_SHIFT) and not scoped and stance == "em pé"
	var sp: float = SPEED[stance] * (1.7 if run else 1.0) * (0.5 if scoped else 1.0) * Roster.CLASSES[cls].speed
	velocity.x = move_toward(velocity.x, dir.x * sp, 18 * dt)
	velocity.z = move_toward(velocity.z, dir.z * sp, 18 * dt)
	velocity.y = velocity.y - 9.8 * dt if not is_on_floor() else -0.5
	move_and_slide()
	move_speed = Vector2(velocity.x, velocity.z).length()
	speed = move_speed
	_agit = move_toward(_agit, clampf(move_speed / 2.5, 0.0, 2.0), dt * (2.0 if move_speed > 0.3 else 0.5))
	# respiração
	holding = active and scoped and Input.is_physical_key_pressed(KEY_SHIFT) and breath > 0.0
	breath = clampf(breath + (-dt if holding else dt * 0.7), 0.0, 5.0)
	# ciclo de tiro
	cooldown = maxf(-0.05, cooldown - dt)
	if reload_t > 0.0:
		reload_t -= dt
		if reload_t <= 0.0:
			ammo = load_.mag
			if spare > 0:
				spare -= 1
	elif ammo <= 0 and _clicked:
		_reload()
	var trig := active and (free_look or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) and (_clicked or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	if _clicked:
		_clicked = false
		_trigger_used = false
	if trig and cooldown <= 0.0 and reload_t <= 0.0 and ammo > 0 and (load_.fire_mode == "auto" or not _trigger_used):
		_trigger_used = true
		shoot()
	if not trig:
		_trigger_used = false

func _process(dt: float) -> void:
	if alive:
		_aim(dt)

func _aim(dt: float) -> void:
	eye = lerpf(eye, EYE[stance], minf(1.0, dt * 7.0))
	# a física roda a 60 Hz; a câmera interpola para telas mais rápidas
	cam.position = (_prev - global_position) * (1.0 - Engine.get_physics_interpolation_fraction()) + Vector3.UP * eye
	var a: float = SWAY[stance] * (0.2 if holding else 1.0) * (1.0 + 2.5 * _agit) * (1.0 + 2.5 * supp) * 1e-3
	if breath < 0.3 and not holding:
		a *= 1.8
	_recoil = move_toward(_recoil, 0.0, dt * 0.02)
	var sx := _noise.get_noise_2d(_t * 0.55, 0.0) * 2.0 * a + sin(_t * 1.6) * a * 0.5
	var sy := _noise.get_noise_2d(_t * 0.55, 77.0) * 2.0 * a
	cam.rotation = Vector3(pitch + sx + _recoil, yaw + sy, 0)
	var fov := BASE_FOV if not scoped else rad_to_deg(2.0 * atan(tan(deg_to_rad(BASE_FOV) * 0.5) / zoom))
	cam.fov = fov
	_gun_pose(dt)

## Mira, coice, recarga e ferrolho da arma em primeira pessoa.
func _gun_pose(dt: float) -> void:
	gun.visible = not (scoped and optic == "scope")
	var to := HIP
	if scoped:
		to = Vector3(0, {"assault": -0.083, "pistol": -0.034}.get(wep, -0.118), -0.42 if wep == "pistol" else -0.22)
	elif move_speed > 4.0:
		to = HIP + Vector3(0.02, -0.05, 0.03)
	gun.position = gun.position.lerp(to + Vector3(0, sin(_t * 9.0) * 0.004 * _agit, 0), minf(1.0, dt * 14.0))
	var tilt := 0.0
	var mag := model.get_node_or_null("mag") as Node3D
	if reload_t > 0.0:
		var f: float = 1.0 - reload_t / Roster.info(wep).reload
		tilt = sin(f * PI) * 0.45
		if mag:
			mag.position.y = -0.35 * smoothstep(0.1, 0.35, f) * (1.0 - smoothstep(0.55, 0.85, f))
	elif mag:
		mag.position.y = 0.0
	gun.rotation = gun.rotation.lerp(Vector3(tilt * 0.5, 0.0, tilt), minf(1.0, dt * 10.0))
	var bolt := model.get_node_or_null("bolt") as Node3D
	if bolt:
		var g := clampf((load_.cycle - cooldown - 0.25) / (load_.cycle - 0.35), 0.0, 1.0) if cooldown > 0.0 else 1.0
		var lift := smoothstep(0.0, 0.2, g) * (1.0 - smoothstep(0.8, 1.0, g))
		bolt.position.z = 0.075 * smoothstep(0.2, 0.45, g) * (1.0 - smoothstep(0.55, 0.8, g))
		bolt.rotation.z = lift * 0.9

func barrel() -> Basis:
	var b := cam.global_basis.orthonormalized()
	b = b.rotated(b.x, (load_.zero_elev + click_e) * 1e-3)
	return b.rotated(cam.global_basis.y.normalized(), -click_w * 1e-3)

func muzzle() -> Vector3:
	return cam.global_position - cam.global_basis.z * 0.45 - cam.global_basis.y * load_.sight_height

func shoot() -> void:
	ammo -= 1
	cooldown += load_.cycle
	if cooldown < load_.cycle * 0.5:
		cooldown = load_.cycle
	var s := bbs.fire(load_, muzzle(), barrel(), self, true, global_position.y)
	gun.position.z += 0.012 if load_.fire_mode == "auto" else 0.03
	_recoil += 0.0006
	sfx.play({"sniper": "mola", "pistol": "pistola"}.get(wep, "aeg"), muzzle())
	if load_.fire_mode == "ferrolho":
		get_tree().create_timer(0.35).timeout.connect(func() -> void: sfx.play("ferrolho", cam.global_position, -8))
	fired.emit(s)
