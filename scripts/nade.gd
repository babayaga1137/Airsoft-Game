class_name Nade
extends Node3D
## Granada: quica no cenário e, no fim do pavio, solta 50 BBs em direções sorteadas.
## O sorteio sai de uma semente, então as BBs são as mesmas em todas as máquinas da sala.
## A do Support não tem BBs: no fim do pavio abre fumaça (Smoke).

const DELAY := 2.0               ## s do primeiro toque em algo (chão, parede) à explosão
const AIR_MAX := 6.0             ## s: se não tocar em nada, explode assim mesmo
const FUSE := 2.5                ## a de fumaça: s do arremesso à abertura
const COUNT := 50
const PER_LIFE := 2              ## granadas por vida
const REACH := 20.0              ## m: a granada nunca passa disto, na horizontal, contando quique e rolagem
const THROW := 12.5              ## m/s, arremesso mais forte: em terreno plano chega perto de REACH
const LOFT := 0.21               ## rad acima da mira
const R := 0.035                 ## raio, m
const STEP := 1.0 / 60.0
const MASS_G := 0.25
const ENERGY := 1.0              ## J por BB [arbitrado]

var key := 0
var smoke := false               ## de fumaça; vale a classe de quem arremessou, na hora do arremesso
var from: Node3D
var vel := Vector3.ZERO
var time := 0.0
var touch := -1.0               ## time do primeiro toque; -1 enquanto voa
var rest := false
var p0 := Vector3.ZERO           ## arremesso: com p0, v0 e t0 qualquer máquina refaz o mesmo caminho
var v0 := Vector3.ZERO
var t0 := 0.0                    ## relógio da partida
var sfx: Sfx
var _acc := 0.0
var _prev := Vector3.ZERO
var _at := Vector3.ZERO
var _body := Node3D.new()
static var _load: Loadout

func _ready() -> void:
	var k := Kit.new()
	k.cyl(0.031, 0.031, Vector3(0, -0.05, 0), Vector3(0, 0.05, 0), Color("8b9094") if smoke else Color("4f5a34"), 12)
	k.cyl(0.032, 0.032, Vector3(0, -0.012, 0), Vector3(0, 0.012, 0), Color.WHITE if smoke else Kit.TIP, 12)
	k.cyl(0.013, 0.010, Vector3(0, 0.05, 0), Vector3(0, 0.075, 0), Kit.STEEL, 8)
	k.box(Vector3(0.012, 0.07, 0.005), Vector3(0, 0.04, 0.034), Kit.STEEL)
	k.node(_body)
	add_child(_body)

func place(p: Vector3, v: Vector3, t: float) -> void:
	p0 = p
	v0 = v
	t0 = t
	_at = p
	_prev = p
	vel = v
	global_position = p

## Onde a granada está na física; global_position é a posição desenhada.
func at() -> Vector3:
	return _at

func advance(dt: float) -> void:
	_acc += dt
	while _acc >= STEP - 1e-6:
		_acc -= STEP
		time += STEP
		_prev = _at
		if rest:
			continue
		var s := fly(get_world_3d().direct_space_state, p0, _at, vel)
		_at = s[0]
		vel = s[1]
		rest = s[2]
		if touch < 0.0 and touched(s):
			touch = time
		if s[3] > 1.2 and sfx:
			sfx.play("quica", _at, clampf(20.0 * log(s[3] / 8.0) / log(10.0), -14.0, 0.0))

## Instante (em time) em que ela explode ou, a de fumaça, abre.
func due() -> float:
	if smoke:
		return FUSE
	return touch + DELAY if touch >= 0.0 else AIR_MAX

## Um passo de move() ou fly() encostou em algo?
static func touched(s: Array) -> bool:
	return s[2] or s[3] > 0.0

func _process(dt: float) -> void:
	global_position = _prev.lerp(_at, Engine.get_physics_interpolation_fraction())
	if not rest:
		_body.rotate_x(dt * minf(vel.length(), 14.0))

## move() sem passar do alcance: de uma torre ou morro abaixo, no limite ela perde o embalo e cai.
static func fly(space: PhysicsDirectSpaceState3D, o: Vector3, p: Vector3, v: Vector3) -> Array:
	var s := move(space, p, v)
	var d := Vector3(s[0].x - o.x, 0, s[0].z - o.z)
	if d.length() > REACH:
		var n := d.normalized()
		s[0] -= n * (d.length() - REACH)
		s[1] -= n * maxf(0.0, s[1].dot(n))
	return s

## Granadas por vida: o Assault leva as de BBs, e o Support, as de fumaça.
static func count(cls: String) -> int:
	return PER_LIFE if cls in ["assault", "support"] else 0

static func is_smoke(cls: String) -> bool:
	return cls == "support"

## Um passo do voo: [posição, velocidade, parou, velocidade da batida].
static func move(space: PhysicsDirectSpaceState3D, p: Vector3, v: Vector3) -> Array:
	var p1 := p
	v.y -= 9.81 * STEP
	var hit := 0.0
	var left := STEP
	for i in 3:
		var d := v * left
		if d.length_squared() < 1e-10:
			break
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + d + d.normalized() * R, 1))
		if h.is_empty():
			p += d
			break
		var n: Vector3 = h.normal
		var vn := v.dot(n)
		if vn >= 0.0:                    # já está saindo da superfície
			p += d
			break
		left *= clampf((p.distance_to(h.position) - R) / d.length(), 0.0, 1.0) * -1.0 + 1.0
		p = h.position + n * R
		hit = maxf(hit, -vn)
		var along := v - n * vn
		if -vn < 0.6 and n.y > 0.7:      # rolando: o atrito segura
			v = along * (1.0 - 5.0 * STEP)
			if v.length() < 0.35:
				return [p, Vector3.ZERO, true, 0.0]
		else:
			v = along * 0.6 - n * vn * 0.35
	if not clear(space, p1, p):          # quina entre duas superfícies: não entra em nenhuma
		p = p1
		v *= 0.5
	return [p, v, false, hit]

static func clear(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	return a.distance_squared_to(b) < 1e-10 or space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()

## Ponto de onde saem as BBs: um pouco acima da granada, sem passar para dentro de um teto encostado nela.
static func burst_point(space: PhysicsDirectSpaceState3D, p: Vector3) -> Vector3:
	var up := p + Vector3.UP * 0.04
	return up if clear(space, p, up + Vector3.UP * 0.01) else p

## Ponto em que ela explode se for arremessada assim (IA).
static func landing(space: PhysicsDirectSpaceState3D, p: Vector3, v: Vector3, smoke_ := false) -> Vector3:
	var o := p
	var left := roundi((FUSE if smoke_ else AIR_MAX) / STEP)
	var hit := false
	while left > 0:
		left -= 1
		var s := fly(space, o, p, v)
		p = s[0]
		v = s[1]
		if s[2]:
			break
		if not hit and not smoke_ and touched(s):
			hit = true
			left = roundi(DELAY / STEP)
	return p

static func bb() -> Loadout:
	if _load == null:
		_load = Loadout.new()
		_load.name = "Granada"
		_load.mass_g = MASS_G
		_load.energy = ENERGY
		_load.set_hop(0.0)
		_load.med = 0.0
	return _load

## Direções das BBs: sorteio uniforme na esfera. Encostada numa superfície, o que iria para dentro dela sai para o outro lado.
static func rays(space: PhysicsDirectSpaceState3D, p: Vector3, seed_: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var n := Vector3.ZERO
	var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.02, p + Vector3.DOWN * 0.15, 1))
	if not h.is_empty():
		n = h.normal
	var o := []
	for i in COUNT:
		var y := rng.randf_range(-1.0, 1.0)
		var a := rng.randf() * TAU
		var r := sqrt(1.0 - y * y)
		var d := Vector3(r * cos(a), y, r * sin(a))
		d -= n * 2.0 * minf(0.0, d.dot(n))
		o.append([d, bb().muzzle_speed() * rng.randf_range(0.92, 1.08), rng.randi() & 0xffff])
	return o

static var _gas: SphereMesh
static var _fade: Gradient

## Forma e cor da nuvem, feitas uma vez e guardadas. Refeitas a cada explosão, a placa de vídeo recompilava tudo
## e o jogo travava um instante, mais nos computadores fracos.
static func _gas_kit() -> void:
	if _gas != null:
		return
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.vertex_color_use_as_albedo = true
	_gas = SphereMesh.new()
	_gas.radius = 0.22
	_gas.height = 0.44
	_gas.radial_segments = 8
	_gas.rings = 4
	_gas.material = mt
	_fade = Gradient.new()
	_fade.set_color(0, Color(0.92, 0.92, 0.88, 0.55))
	_fade.set_color(1, Color(0.8, 0.8, 0.78, 0.0))

## Nuvem curta de gás, só visual.
static func puff(parent: Node3D, p: Vector3) -> CPUParticles3D:
	_gas_kit()
	var c := CPUParticles3D.new()
	c.mesh = _gas
	c.amount = 10 if World.light else 22
	c.one_shot = true
	c.explosiveness = 1.0
	c.lifetime = 0.9
	c.direction = Vector3.UP
	c.spread = 100.0
	c.gravity = Vector3(0, 0.4, 0)
	c.initial_velocity_min = 1.0
	c.initial_velocity_max = 3.5
	c.damping_min = 3.0
	c.damping_max = 4.0
	c.scale_amount_min = 0.6
	c.scale_amount_max = 1.5
	c.color_ramp = _fade
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(c)
	c.global_position = p + Vector3.UP * 0.1
	c.finished.connect(c.queue_free)
	c.emitting = true
	return c

## No começo da partida, desenha diante da câmera uma nuvem e uma fumaça invisíveis: a placa de vídeo
## prepara as duas ali, e não na primeira explosão.
static func warm(cam: Camera3D) -> void:
	var at := cam.global_position - cam.global_basis.z * 4.0
	var c := puff(cam, at)
	c.color = Color(1, 1, 1, 0)
	var s := Smoke.new()                 # sem advance(), a densidade fica em zero
	cam.add_child(s)
	s.global_position = at
	c.finished.connect(s.queue_free)
