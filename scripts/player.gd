class_name Player
extends CharacterBody3D

signal fired(shot)
signal was_hit(energy: float)

const EYE := {"em pé": 1.60, "agachado": 1.00, "deitado": 0.32}
const SWAY := {"em pé": 2.6, "agachado": 1.2, "deitado": 0.35}      # mrad
const SPEED := {"em pé": 3.2, "agachado": 1.6, "deitado": 0.5}
const BASE_FOV := 70.0

var load_: Loadout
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
var free_look := false      ## navegador sem captura do mouse: mira pela posição do cursor
var _clicked := false        ## clique mais curto que um quadro também dispara
var _trigger_used := false
var _t := 0.0
var _noise := FastNoiseLite.new()
var _agit := 0.0
var _recoil := 0.0

func _ready() -> void:
	set_meta("kind", "corpo")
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

func _build_gun() -> void:
	for d in [[Vector3(0.045, 0.07, 0.42), Vector3(0, -0.02, 0.0), Color(0.36, 0.40, 0.27)],
			[Vector3(0.022, 0.022, 0.42), Vector3(0, 0.0, -0.40), Color(0.25, 0.25, 0.25)],
			[Vector3(0.034, 0.034, 0.22), Vector3(0, 0.055, -0.05), Color(0.2, 0.2, 0.2)],
			[Vector3(0.03, 0.09, 0.05), Vector3(0, -0.09, -0.02), Color(0.33, 0.37, 0.25)]]:
		var n := world.box(d[0], d[1], d[2], "", gun) as MeshInstance3D
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gun.position = Vector3(0.2, -0.2, -0.62)

func set_stance(s: String) -> void:
	stance = s if stance != s else "em pé"
	var h: float = {"em pé": 1.75, "agachado": 1.15, "deitado": 0.56}[stance]
	shape.height = h
	col.position.y = h * 0.5

func _unhandled_input(ev: InputEvent) -> void:
	if not active:
		return
	if ev is InputEventMouseMotion and (free_look or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		var k := 0.0022 / (zoom if scoped else 1.0)
		yaw -= ev.relative.x * k
		pitch = clampf(pitch - ev.relative.y * k, -1.4, 1.4)
	elif ev is InputEventMouseButton and ev.pressed:
		match ev.button_index:
			MOUSE_BUTTON_LEFT: _clicked = free_look or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			MOUSE_BUTTON_RIGHT: scoped = not scoped
			MOUSE_BUTTON_WHEEL_UP: zoom = minf(zoom * 1.15, 16.0)
			MOUSE_BUTTON_WHEEL_DOWN: zoom = maxf(zoom / 1.15, 2.0)
	elif ev is InputEventKey and ev.pressed:
		match ev.physical_keycode:
			KEY_UP: click_e += 0.1
			KEY_DOWN: click_e -= 0.1
			KEY_RIGHT: click_w += 0.1
			KEY_LEFT: click_w -= 0.1
			KEY_0:
				click_e = 0.0
				click_w = 0.0
			KEY_C: if not ev.echo: set_stance("agachado")
			KEY_Z: if not ev.echo: set_stance("deitado")
			KEY_R: if not ev.echo and reload_t <= 0.0 and ammo < load_.mag: reload_t = 2.4

## Sem captura o cursor para na borda da tela; ali a visão continua girando.
func _edge_turn(dt: float) -> void:
	var sz := get_viewport().get_visible_rect().size
	var p := get_viewport().get_mouse_position() / sz * 2.0 - Vector2.ONE
	var push := func(v: float) -> float: return signf(v) * clampf((absf(v) - 0.8) / 0.2, 0.0, 1.0)
	var k := dt * 2.4 / (zoom if scoped else 1.0)
	yaw -= push.call(p.x) * k
	pitch = clampf(pitch - push.call(p.y) * k * 0.6, -1.4, 1.4)

func _physics_process(dt: float) -> void:
	_t += dt
	if active and free_look and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_edge_turn(dt)
	var dir := Vector3.ZERO
	var run := false
	if active:
		var f := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
		var s := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		dir = (Basis(Vector3.UP, yaw) * Vector3(s, 0, -f)).normalized()
		run = Input.is_physical_key_pressed(KEY_SHIFT) and not scoped and stance == "em pé"
	var sp: float = SPEED[stance] * (1.7 if run else 1.0) * (0.5 if scoped else 1.0)
	velocity.x = move_toward(velocity.x, dir.x * sp, 18 * dt)
	velocity.z = move_toward(velocity.z, dir.z * sp, 18 * dt)
	velocity.y = velocity.y - 9.8 * dt if not is_on_floor() else -0.5
	move_and_slide()
	move_speed = Vector2(velocity.x, velocity.z).length()
	_agit = move_toward(_agit, clampf(move_speed / 2.5, 0.0, 2.0), dt * (2.0 if move_speed > 0.3 else 0.5))
	# respiração
	holding = active and scoped and Input.is_physical_key_pressed(KEY_SHIFT) and breath > 0.0
	breath = clampf(breath + (-dt if holding else dt * 0.7), 0.0, 5.0)
	# ciclo de tiro
	cooldown = maxf(0.0, cooldown - dt)
	if reload_t > 0.0:
		reload_t -= dt
		if reload_t <= 0.0:
			ammo = load_.mag
	var trig := active and (free_look or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) and (_clicked or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	if _clicked:
		_clicked = false
		_trigger_used = false
	if trig and cooldown <= 0.0 and reload_t <= 0.0 and ammo > 0 and (load_.fire_mode == "auto" or not _trigger_used):
		_trigger_used = true
		shoot()
	if not trig:
		_trigger_used = false
	_aim(dt)

func _aim(dt: float) -> void:
	eye = lerpf(eye, EYE[stance], minf(1.0, dt * 7.0))
	cam.position.y = eye
	var a: float = SWAY[stance] * (0.2 if holding else 1.0) * (1.0 + 2.5 * _agit) * 1e-3
	if breath < 0.3 and not holding:
		a *= 1.8
	_recoil = move_toward(_recoil, 0.0, dt * 0.02)
	var sx := _noise.get_noise_2d(_t * 0.55, 0.0) * 2.0 * a + sin(_t * 1.6) * a * 0.5
	var sy := _noise.get_noise_2d(_t * 0.55, 77.0) * 2.0 * a
	cam.rotation = Vector3(pitch + sx + _recoil, yaw + sy, 0)
	var fov := BASE_FOV if not scoped else rad_to_deg(2.0 * atan(tan(deg_to_rad(BASE_FOV) * 0.5) / zoom))
	cam.fov = fov
	gun.visible = not scoped
	gun.position.z = lerpf(gun.position.z, -0.62, dt * 12.0)

func barrel() -> Basis:
	var b := cam.global_basis.orthonormalized()
	b = b.rotated(b.x, (load_.zero_elev + click_e) * 1e-3)
	return b.rotated(cam.global_basis.y.normalized(), -click_w * 1e-3)

func muzzle() -> Vector3:
	return cam.global_position - cam.global_basis.z * 0.45 - cam.global_basis.y * load_.sight_height

func shoot() -> void:
	ammo -= 1
	cooldown = load_.cycle
	var s := bbs.fire(load_, muzzle(), barrel(), self, true, global_position.y)
	gun.position.z += 0.03
	_recoil += 0.0006
	sfx.play("mola" if load_.fire_mode != "auto" else "aeg", muzzle())
	if load_.fire_mode == "ferrolho":
		get_tree().create_timer(0.35).timeout.connect(func() -> void: sfx.play("ferrolho", cam.global_position, -8))
	fired.emit(s)
