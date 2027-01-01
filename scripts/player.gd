class_name Player
extends CharacterBody3D

signal fired(shot)
signal was_hit(energy: float)

const EYE := {"em pé": 1.60, "agachado": 0.85, "deitado": 0.32}
const LOW := 1.00                ## altura de quem está agachado, m: some atrás de qualquer cover baixo (World.COVER)
const SWAY := {"em pé": 2.6, "agachado": 1.2, "deitado": 0.35}      # mrad
const SPEED := {"em pé": 3.2, "agachado": 1.6, "deitado": 0.5}
const FOV := 95.0                      ## campo de visão padrão: graus na horizontal, numa tela 16:9
const FOV_LIM := [80.0, 110.0]
const HIP := Vector3(0.16, -0.17, -0.40)
const RAISED := Vector3(0.19, -0.23, -0.17)      ## arma erguida, junto do peito
const UP_TURN := Vector2(1.45, -0.6)              ## erguida: cano para cima e carregador virado para dentro, rad
const HIP_FAR := 100.0      ## m: distância usada sem mirar quando não há nada no centro da tela
const RUN_CONE := 0.9        ## direcional do toque: corre até uns 25 graus para cada lado do reto [arbitrado]
const AIR_UNREST := 5.0     ## atirar no ar dispersa como correr, m/s

var load_: Loadout
# campos comuns a Player e Bot
var team := 0
var squad: Squad
var cls := "sniper"
var nick := "Você"
var fit := "verde_oliva"
var alive := true
var falls := 0              ## quedas desde a última volta: cada uma dá menos tempo para o socorro
var down := false           ## abatido: agachado, à espera de um torniquete
var tqs := Match.TQ         ## torniquetes
var act := 0                ## 1 aplicando torniquete, 2 puxando
var act_on: Node3D
var t_care := 0             ## o mesmo, pelo botão de toque
var drag_to := Vector3.INF  ## abatido, em sala: onde quem hospeda diz que ele está
var stam := Stamina.new()
var supp := 0.0
var shock := 0.0            ## clarão curto de borrão a cada raspão, 0..1
var _calm := 0.0            ## s até a supressão começar a baixar
var _jolt := Vector2.ZERO   ## desvio da mira na tela agora (x: subida, y: giro), rad
var _jolt_to := Vector2.ZERO
var kills := 0
var deaths := 0
var speed := 0.0
var heat := 0.0            ## tiro contínuo, 0 a 1: abre a dispersão da M249 (Roster.heat_spread)
var shot_at := -99.0       ## relógio das BBs no último tiro
var unrest := 0.0          ## velocidade recente, m/s: abre a dispersão (Roster.move_spread)
var nades := 0
var thrown := 0
var _throw_t := 0.0         ## s até a mão voltar à arma depois do arremesso
var spare := -1             ## carregadores extras; -1 = sem limite (estande)
var optic := "scope"
var parts := {}             ## peças da arma na mão (Parts)
var sight := [0.088, 0.15, 0.06]        ## linha de mira: altura, z da peça de trás e distância dela ao olho, m
var lens_r := 0.0           ## raio da lente ocular, m; 0 = sem luneta
var zooms := [1.0, 1.0]     ## aumento mínimo e máximo
var _parts_rev := 0
var wep := "sniper"         ## arma na mão: a classe ou "pistol"
var slots: Array = []       ## [{l, ammo, spare}] primária e secundária
var slot := 0
var gone := false
var id := 0
var model: Node3D
var _prev := Vector3.ZERO
var arms := {}              ## braços em primeira pessoa (Kit.arms)
var _re := Recarga.new()
var bbs: BBManager
var world: World
var sfx: Sfx
var cam := Camera3D.new()
var hold := Node3D.new()          ## segura a arma e gira em torno do olho: é onde o peso aparece (Heft)
var gun := Node3D.new()
var heft := Heft.new()
var _look := Vector2.ZERO           ## pitch e yaw do quadro anterior
var _vel := Vector3.ZERO
var shape := CapsuleShape3D.new()
var col := CollisionShape3D.new()
var stance := "em pé"
var scoped := false:             ## mirando pela arma; o Support não mira
	set(v): scoped = v and optic != "none"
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
var lean := 0.0
var _lean_prev := 0.0
var _inside := 0.0          ## > 0: cursor na janela (ou saiu há menos de 1 s)
var lens: MeshInstance3D
var lens_vp := SubViewport.new()        ## imagem ampliada, só dentro da lente
var lens_cam := Camera3D.new()
var _burst := 0
static var swap_buttons := false        ## true: esquerdo mira, direito atira
static var fov := FOV                  ## escolhido no menu
static var mouse_sens := 1.0            ## multiplica o giro pelo mouse; o toque não muda
var touch := false          ## tela de toque: scripts/touch.gd preenche os campos t_
var t_move := Vector2.ZERO
var t_fire := false
var t_breath := false
var t_lean := 0.0
var free_look := false      ## navegador sem captura do mouse: mira pela posição do cursor
var _clicked := false        ## clique mais curto que um quadro também dispara
var _trigger_used := false
var _t := 0.0
var _noise := FastNoiseLite.new()
var _agit := 0.0
var _recoil := 0.0
var _steps := Steps.new()
var _vault := {}            ## transposição em curso: {a, to, top, t, dur, v}
var _air_t := 0.0           ## s no ar
var _jump_y := 0.0          ## chão de onde pulou
var _reach_t := 0.0         ## s depois do pulo em que ainda agarra um obstáculo à frente
var _press_t := 0.0         ## espaço apertado um instante antes de tocar o chão ainda vale
var _land_t := 0.0          ## s até poder pular de novo
var raised := false         ## sem espaço à frente: a arma está erguida e não atira (Reach)
var _raise := 0.0           ## o quanto já subiu, 0..1
var _pull := 0.0            ## m que a arma recuou por falta de espaço
var _mid := 0.0             ## 1: trazida para o centro, porque só o lado direito está tapado
var _dip := 0.0             ## a visão abaixa um pouco na queda

func _ready() -> void:
	set_meta("kind", "corpo")
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.35             # desce escada e rampa sem sair do chão
	shape.radius = 0.28
	shape.height = 1.75
	col.shape = shape
	col.position.y = 0.875
	add_child(col)
	cam.fov = view_fov()
	cam.near = 0.03
	cam.far = 400.0
	add_child(cam)
	cam.add_child(hold)
	hold.add_child(gun)
	lens_vp.size = Vector2i(320, 320) if World.light else Vector2i(512, 512)
	lens_vp.msaa_3d = Viewport.MSAA_DISABLED if World.light else Viewport.MSAA_2X
	lens_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	lens_vp.add_child(lens_cam)
	lens_cam.cull_mask = 1               # não desenha a própria arma
	lens_cam.near = 0.3
	lens_cam.far = 400.0
	add_child(lens_vp)
	_build_gun()
	_noise.frequency = 1.0

## Troca o modelo da arma conforme a réplica em uso.
func _build_gun() -> void:
	for c in gun.get_children():
		c.queue_free()
	wep = Roster.of(load_.name)
	if wep != "pistol" and squad == null:
		cls = Roster.class_of(wep)
	parts = Parts.chosen(wep)
	parts.pente = "drum" if load_.drum else "comum"      # o da arma na mão: escolha nova só vale na próxima vida
	stam.cap = Roster.info(Roster.of(slots[0].l.name) if squad and not slots.is_empty() else wep).get("stamina", 1.0)
	sight = Parts.sight(wep, parts)
	model = Kit.gun(wep, false, parts)
	gun.add_child(model)
	arms = Kit.arms(model, wep, fit)
	_re = Recarga.new()
	lens = null
	_burst = 0
	optic = Parts.kind(parts)
	var q: Dictionary = Parts.SIGHTS.get(parts.mira, {})
	lens_r = q.get("lens", 0.0)
	zooms = q.get("zoom", [1.0, 1.0])
	if lens_r > 0.0:
		lens = lens_node(lens_vp, sight, lens_r)
		model.add_child(lens)
	for c in model.find_children("*", "MeshInstance3D", true, false):
		c.layers = 2
	zoom = zooms[0] if parts.mira == "lpvo" else lerpf(zooms[0], zooms[1], 0.35)
	scoped = false
	raised = false
	_raise = 0.0
	heft.reset()
	gun.position = HIP

const LENS_SHADER := """shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform sampler2D img : source_color, filter_linear;
uniform float on = 0.0;
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	vec3 c = mix(vec3(0.02, 0.035, 0.05), texture(img, UV).rgb * smoothstep(1.0, 0.93, d), on);
	ALBEDO = c;
	if (d > 1.0) { discard; }
}"""

## Lente ocular, com a imagem de `vp`. Também na prévia da tela de peças.
static func lens_node(vp: SubViewport, at: Array, r: float) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * r * 2.0
	o.mesh = q
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = LENS_SHADER
	m.shader = sh
	m.set_shader_parameter("img", vp.get_texture())
	o.material_override = m
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.position = Vector3(0, at[0], at[1] + 0.0008)
	return o

## Lente ativa: imagem no aumento escolhido. O aumento é real: a mesma lente mostra
## 1/zoom do campo que mostraria sem luneta.
func _scope_view() -> void:
	var on := lens != null and scoped and alive and reload_t <= 0.0
	lens_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if lens:
		(lens.material_override as ShaderMaterial).set_shader_parameter("on", 1.0 if on else 0.0)
	if on:
		lens_cam.global_transform = Transform3D((cam.global_basis * hold.basis).orthonormalized(), cam.global_position)
		lens_cam.fov = rad_to_deg(2.0 * atan(lens_tan() / zoom))

## Campo de visão vertical da câmera, em graus, com a visão aproximada `z` vezes.
## A altura é fixa: telas mais largas que 16:9 mostram mais dos lados.
static func view_fov(z := 1.0) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) * 9.0 / 16.0 / z))

## Tangente do meio-ângulo que a lente ocupa na visão.
func lens_tan() -> float:
	return lens_r / sight[2]

## Olhando pela luneta do Sniper, que brilha para quem está longe (Glint).
func scope_aim() -> bool:
	return alive and Roster.class_of(wep) == "sniper" and scope_on() and reload_t <= 0.0

func scope_on() -> bool:
	return scoped and optic == "scope" and lens != null

## Hop escolhido para cada arma, guardado entre partidas. Só o hop é ajustável em jogo.
const HOP_CFG := "user://hop.cfg"

func tuned(w: String, base: Loadout) -> Loadout:
	var l := base.copy()
	var c := ConfigFile.new()
	c.load(HOP_CFG)
	var h: Variant = c.get_value("hop", w, -1.0)
	var own: bool = h is float and h >= 0.0
	if own:
		l.set_hop(clampf(h, 0.0, 1.0))
	Parts.apply(l, w, Parts.chosen(w))
	if own or l.zero_dist != base.zero_dist or l.sight_height != base.sight_height:
		zero(l)
	return l

func keep_hop() -> void:
	var c := ConfigFile.new()
	c.load(HOP_CFG)
	c.set_value("hop", wep, load_.hop)
	c.save(HOP_CFG)

func zero(l: Loadout) -> void:
	l.zero_elev = Solver.elevation_for(l, bbs.air.calm(), l.zero_dist)

## Arma da partida: primária da classe e, se houver distância mínima, pistola.
func equip(c: String, guns: Dictionary) -> void:
	cls = c
	_parts_rev = Parts.rev
	nades = Nade.count(c)
	tqs = Match.TQ
	slots = []
	for w: String in [Parts.primary(c)] + (["pistol"] if Roster.has_pistol(c) else []):
		slots.append({"l": tuned(w, guns[w])})
	_fill()
	slot = 0
	load_ = slots[0].l
	ammo = slots[0].ammo
	spare = slots[0].spare
	_build_gun()

## Carregadores cheios em todas as armas.
func _fill() -> void:
	for q in slots:
		q.ammo = q.l.mag
		q.spare = full_spare(q.l)

static func full_spare(l: Loadout) -> int:
	return Roster.pack(Roster.of(l.name), l.drum).spare

## Volta com outra classe. Quem chama põe a pessoa em jogo em seguida (revive).
func become(c: String, f: String) -> void:
	fit = Wear.valid(c, f)
	click_e = 0.0
	click_w = 0.0
	equip(c, squad.game.guns)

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
	cooldown = 0.0

## Inclinação: lean de -1 (esquerda) a +1 (direita). Deslocamento lateral da cabeça, em m.
const LEAN := {"em pé": 0.38, "agachado": 0.30, "deitado": 0.16}

## Deslocamento lateral do corpo na altura h.
func side(h: float) -> Vector3:
	return Basis(Vector3.UP, yaw).x * lean * LEAN[stance] * clampf(h / maxf(eye, 0.1), 0.0, 1.1)

## Q e E: inclina o corpo para espiar. Uma parede ao lado limita o movimento.
func _lean_tick(dt: float, run: bool) -> void:
	_lean_prev = lean
	var want := 0.0
	if active and not run and _vault.is_empty():
		want = clampf(float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q)) + t_lean, -1.0, 1.0)
	if want != 0.0:
		var q := PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 0.14
		q.shape = ball
		q.collision_mask = 1
		q.transform.origin = global_position + Vector3.UP * eye
		q.motion = Basis(Vector3.UP, yaw).x * want * LEAN[stance]
		want *= get_world_3d().direct_space_state.cast_motion(q)[0]
	lean = move_toward(lean, want, dt * 5.0)

func p2() -> Vector2:
	return Vector2(global_position.x, global_position.z)

func place(p: Vector2) -> void:
	global_position = Vector3(p.x, world.height(p.x, p.y) + 0.2, p.y)
	_prev = global_position
	velocity = Vector3.ZERO

## Raspão: borra a visão e dá um tranco na mira, para longe do lado em que a BB passou.
## k: 0 a 1, maior quanto mais perto; w: arma de quem atirou.
const RECOIL_MAX := 0.035        ## rad: no automático a mira sobe até 2 graus e para [arbitrado]
const JOLT_MAX := 0.090          ## rad: rajada não vira a mira sem limite
const JOLT_GAIN := 1.5           ## reforço da parte que volta, só na mira do jogador
## Tremor sob supressão [arbitrado], em mrad: soma-se ao balanço normal, e deitar ou prender o ar só o reduz.
const SHAKE := {"em pé": 26.0, "agachado": 20.0, "deitado": 14.0}
## Ofegante (Stamina.winded) e mirando: o peito leva a mira para cima e para baixo a cada respiração [arbitrado], em mrad de pico.
const GASP := {"em pé": 16.0, "agachado": 11.0, "deitado": 7.0}
const GASP_RATE := 0.7           ## respirações por segundo, 42 por minuto
var _gasp := 0.0                 ## 0..1, entra e sai aos poucos
var _gasp_t := 0.0               ## respirações desde que começou
const JOLT_KEEP := 0.3           ## parte do desvio que não volta sozinha

func suppress(k: float, _from: Node3D, at := Vector3.ZERO, w := "") -> void:
	if not alive:
		return
	supp = minf(1.0, supp + Roster.supp_gain(k, w))
	stam.scare()
	shock = minf(1.0, shock + k * (1.0 if w in Roster.HEAVY or w == "support" else 0.7))
	_calm = 0.5
	var away := signf(cam.to_local(at).x)      # +1: passou à direita, a mira vai para a esquerda
	if away == 0.0:
		away = 1.0
	var d := Vector2(randf_range(-0.35, 0.75), away * randf_range(0.6, 1.0)).normalized() * Roster.flinch(k, w)
	_jolt_to = (_jolt_to + d * (1.0 - JOLT_KEEP) * JOLT_GAIN).limit_length(JOLT_MAX)
	pitch = clampf(pitch + d.x * JOLT_KEEP, -1.4, 1.4)
	yaw += d.y * JOLT_KEEP
	_look += d * JOLT_KEEP               # o tranco leva a arma junto
	sfx.play("zunido", at)            # no ponto em que a BB passou: dá para ouvir de que lado

func calm_down() -> void:
	supp = 0.0
	shock = 0.0
	_jolt = Vector2.ZERO
	_jolt_to = Vector2.ZERO

## Quanto a visão está borrada, 0..1.
func blur() -> float:
	return clampf(supp * 0.75 + shock * 0.55, 0.0, 1.0) if alive else 0.0

## Fora da partida até a volta.
func hit(_by: Node3D) -> void:
	if alive:
		deaths += 1
	down = false
	_drop_all()
	sfx.shout(cam.global_position)

## Levou o disparo: agacha, levanta a mão e espera.
func fall(_by: Node3D) -> void:
	deaths += 1
	falls += 1
	_drop_all()
	down = true
	drag_to = Vector3.INF
	stance = "em pé"
	set_stance("agachado")
	sfx.play("hit", cam.global_position)

func _drop_all() -> void:
	if alive and airborne():
		global_position = Vault.settle(get_world_3d().direct_space_state, world, _vault.a.lerp(_vault.to, roundf(_vault.t / _vault.dur)) if not _vault.is_empty() else global_position)
		_prev = global_position
	_still()
	alive = false
	calm_down()
	act = 0
	act_on = null
	t_care = 0
	lean = 0.0
	t_lean = 0.0
	scoped = false
	reload_t = 0.0
	_burst = 0
	velocity = Vector3.ZERO
	speed = 0.0
	move_speed = 0.0
	collision_layer = 0
	gun.visible = false

## Torniquete posto: segue de onde está, com a munição que tinha.
func stand() -> void:
	alive = true
	down = false
	calm_down()
	unrest = 0.0
	_throw_t = 0.0
	cooldown = 0.6
	_clicked = false
	collision_layer = 2
	_prev = global_position

func _still() -> void:
	_vault = {}
	_air_t = 0.0
	_reach_t = 0.0
	_land_t = 0.0
	_press_t = 0.0
	_dip = 0.0

func airborne() -> bool:
	return not _vault.is_empty() or _air_t > 0.05

## Espaço: levanta se está deitado, passa por cima do que houver logo à frente ou pula.
func jump() -> void:
	if not alive or act != 0 or not _vault.is_empty():
		return
	if airborne() or _land_t > 0.0 or not is_on_floor():
		if _press_t <= 0.0:
			_press_t = 0.12
		return
	_press_t = 0.0
	if stance == "deitado":
		if Vault.room(get_world_3d().direct_space_state, global_position, 1.75):
			set_stance("em pé")
		return
	_jump_y = global_position.y
	if _try_vault():
		return
	if stance == "agachado":
		if not Vault.room(get_world_3d().direct_space_state, global_position, 1.75):
			return
		set_stance("em pé")
	if not stam.jump():                  # transpor um obstáculo não custa: ninguém fica preso atrás de uma mureta
		return
	velocity.y = Vault.JUMP
	_reach_t = 0.6
	_air_t = 0.06

## Direção: a do movimento, se for para a frente; parado, a do olhar.
func _try_vault() -> bool:
	var f := -Basis(Vector3.UP, yaw).z
	var v := Vector3(velocity.x, 0, velocity.z)
	var d := v.normalized() if v.length() > 0.8 else f
	if d.dot(f) < 0.5:
		return false
	var o := Vault.find(get_world_3d().direct_space_state, global_position, d, _jump_y, shape.height, v.length() * 0.06)
	if o.is_empty():
		return false
	var h: float = o.top - _jump_y
	o.a = global_position
	o.t = 0.0
	o.dur = (0.36 + 0.26 * h + 0.12 * o.deep) / sqrt(Roster.CLASSES[cls].speed)
	o.v = d * minf(v.length(), 3.0)
	_vault = o
	scoped = false
	_burst = 0
	velocity = Vector3.ZERO
	sfx.step(world.surface(p2(), global_position.y), global_position + Vector3.UP * 0.4, 0.0)
	return true

## Sobe, passa por cima e desce. O caminho já foi conferido em Vault.find.
func _vault_tick(dt: float) -> void:
	_vault.t += dt
	var s: float = clampf(_vault.t / _vault.dur, 0.0, 1.0)
	var a: Vector3 = _vault.a
	var b: Vector3 = _vault.to
	var p := a.lerp(b, smoothstep(0.05, 1.0, s) * 0.5 + s * 0.5)
	var over: float = maxf(_vault.top + 0.04, a.y)
	p.y = lerpf(a.y, over, smoothstep(0.0, 0.42, s)) if s < 0.55 else lerpf(over, b.y, smoothstep(0.55, 1.0, s))
	velocity = (p - global_position) / dt       # os outros e a dispersão veem o movimento real
	global_position = p
	scoped = false
	_air_t += dt
	if s >= 1.0:
		velocity = _vault.v
		_vault = {}
		_landed(0.5)

func _landed(k: float) -> void:
	_land_t = 0.25
	_dip = maxf(_dip, 0.10 * k)

## Abatido do time na mira e ao alcance da mão.
func care_target() -> Node3D:
	if squad == null or not alive:
		return null
	var a := cam.global_position
	var f := -cam.global_basis.z
	var best: Node3D = null
	var by := 0.5
	for u in squad.units:
		if not is_instance_valid(u) or not squad.game.can_care(self, u, Match.CARE_R):
			continue
		var p: Vector3 = u.global_position
		var q := Geometry3D.get_closest_points_between_segments(a, a + f * 3.5, p + Vector3.UP * 0.1, p + Vector3.UP * 1.3)
		var d := q[0].distance_to(q[1])
		if d < by and get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, p + Vector3.UP * 0.7, 1)).is_empty():
			by = d
			best = u
	return best

## T aplica o torniquete, X puxa: só enquanto a tecla estiver apertada.
func _care_tick() -> void:
	var want := 0
	if active and squad and not airborne():
		if Input.is_physical_key_pressed(KEY_T) or t_care == 1:
			want = 1
		elif Input.is_physical_key_pressed(KEY_X) or t_care == 2:
			want = 2
	if want == 1 and tqs <= 0 or _throw_t > 0.0:
		want = 0
	var on: Node3D = act_on if want != 0 and want == act and is_instance_valid(act_on) and squad.game.can_care(self, act_on, Match.CARE_R + 0.6) else null
	if want != 0 and on == null:
		on = care_target()
	act = want if on else 0
	act_on = on
	if act != 0:
		scoped = false
		reload_t = 0.0

func revive(p: Vector2) -> void:
	if Match.FALLS_RESET:
		falls = 0
	_still()
	alive = true
	down = false
	calm_down()
	stam.fill()
	unrest = 0.0
	nades = Nade.count(cls)
	tqs = Match.TQ
	_throw_t = 0.0
	collision_layer = 2
	stance = "agachado"
	set_stance("em pé")
	place(p)
	yaw = atan2(p.x, p.y)
	pitch = 0.0
	if _parts_rev != Parts.rev and squad:      # mexeu nas peças durante a partida: valem a partir desta vida
		equip(cls, squad.game.guns)
	_fill()
	slot = 0
	if not slots.is_empty():
		load_ = slots[0].l
		ammo = slots[0].ammo
		spare = slots[0].spare
		_build_gun()
	reload_t = 0.0

## Falta BB em alguma arma.
func short() -> bool:
	for i in slots.size():
		var q: Dictionary = slots[i]
		var on := i == slot
		if (ammo if on else q.ammo) < q.l.mag or (spare if on else q.spare) < full_spare(q.l):
			return true
	return false

## Caixa de suprimentos: BBs de todas as armas, como no começo da vida. Granadas e torniquetes, não.
func restock() -> void:
	_fill()
	ammo = slots[slot].ammo
	spare = slots[slot].spare

## Eliminação: segue a rodada no corpo de um bot (Bot.state), com o que ele tinha.
func take_over(s: Dictionary) -> void:
	become(str(s.cls), str(s.fit))
	revive(p2())
	falls = int(s.falls)
	nades = int(s.nades)
	tqs = int(s.tqs)
	supp = float(s.supp)
	stam.fill(float(s.get("stam", 1.0)))
	var l: Loadout = slots[0].l          # a arma é a da pessoa; as BBs, as que o bot tinha
	slots[0].ammo = mini(int(s.ammo), l.mag)
	slots[0].spare = mini(roundi(int(s.spare) * float(squad.game.guns[cls].mag) / l.mag), full_spare(l))
	ammo = slots[0].ammo
	spare = slots[0].spare
	if slots.size() > 1:
		slots[1].ammo = int(s.ammo2)
		if s.pist == true:
			swap(1)
	var space := get_world_3d().direct_space_state
	global_position = Vault.settle(space, world, Net._v3(s.p))      # o bot passa mais rente às paredes do que uma pessoa
	_prev = global_position
	yaw = float(s.yaw)
	pitch = float(s.pitch)
	var st := str(s.st)
	if st == "em pé" and not Vault.room(space, global_position, 1.75):
		st = "agachado"
	if st != "em pé":
		set_stance(st)
	eye = EYE[stance]
	_clicked = false

func set_stance(s: String) -> void:
	stance = s if stance != s else "em pé"
	var h: float = {"em pé": 1.75, "agachado": LOW, "deitado": 0.56}[stance]
	shape.height = h
	col.position.y = h * 0.5

func _unhandled_input(ev: InputEvent) -> void:
	if not active:
		return
	if touch and ev is InputEventMouse:      # o navegador também manda o toque como mouse
		return
	if ev is InputEventMouseMotion and (free_look or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		_inside = 2.0
		var k := 0.0022 * mouse_sens / (zoom if scoped else 1.0)
		yaw -= ev.relative.x * k
		pitch = clampf(pitch - ev.relative.y * k, -1.4, 1.4)
	elif not alive:                      # abatido só olha em volta
		return
	elif ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == _fire_btn():
			_clicked = free_look or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		elif ev.button_index == _aim_btn():
			scoped = not scoped
		match ev.button_index:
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
			KEY_G: if not ev.echo: throw_nade()
			KEY_SPACE: if not ev.echo: jump()

## Granada: sai na direção da mira, um pouco para cima.
func throw_nade() -> void:
	if squad == null or not alive or nades <= 0 or _throw_t > 0.0 or reload_t > 0.0 or act != 0 or not _vault.is_empty():
		return
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, minf(pitch + Nade.LOFT, 1.4))
	var a := cam.global_position
	var p := a - b.z * 0.45 + b.x * 0.18
	if not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, p - b.z * 0.1, 1)).is_empty():
		p = a                            # encostado numa parede
	_throw_t = 0.8
	squad.game.throw_nade(self, p, (-b.z * Nade.THROW + Vector3(velocity.x, 0, velocity.z) * 0.5).limit_length(Nade.THROW))

func look(d: Vector2) -> void:
	var k := 0.0022 / (zoom if scoped else 1.0)
	yaw -= d.x * k
	pitch = clampf(pitch - d.y * k, -1.4, 1.4)

func _fire_btn() -> MouseButton:
	return MOUSE_BUTTON_RIGHT if swap_buttons else MOUSE_BUTTON_LEFT

func _aim_btn() -> MouseButton:
	return MOUSE_BUTTON_LEFT if swap_buttons else MOUSE_BUTTON_RIGHT

func _zoom(k: float) -> void:
	if optic == "scope":
		zoom = clampf(zoom * k, zooms[0], zooms[1])

func _reload() -> void:
	if act == 0 and reload_t <= 0.0 and spare != 0 and ammo < (load_.mag if spare < 0 else Roster.next_mag(wep, spare, load_.drum)):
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
	_calm -= dt
	if _calm <= 0.0:
		supp = maxf(0.0, supp - dt * 0.3)
	shock *= exp(-dt * 3.5)
	if active and free_look and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_edge_turn(dt)
	if down and drag_to != Vector3.INF:
		global_position = drag_to if global_position.distance_to(drag_to) > 3.0 else global_position.lerp(drag_to, minf(1.0, dt * 12.0))
	elif down:
		_crawl()
	if not alive:
		stam.tick(dt, false)
		return
	_care_tick()
	var dir := Vector3.ZERO
	var run := false
	if active:
		var f := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
		var s := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		dir = (Basis(Vector3.UP, yaw) * Vector3(s + t_move.x, 0, -f + t_move.y)).limit_length(1.0)
		# só se corre para a frente: W sem A nem D, ou o direcional do toque no fim e quase reto
		var ahead := f > 0.0 and s == 0.0 and Input.is_physical_key_pressed(KEY_SHIFT) or t_move.length() > 0.96 and t_move.y < -RUN_CONE
		run = ahead and not scoped and stance == "em pé" and act == 0 and not (squad and squad.game.holds(self))      # com a maleta não se corre
		run = run and dir != Vector3.ZERO and stam.can()
		if run:
			dir = Basis(Vector3.UP, yaw) * Vector3.FORWARD      # o polegar torto não faz correr de lado
	stam.tick(dt, run)
	var sp: float = SPEED[stance] * (1.7 if run else 1.0) * (0.5 if scoped else 1.0) * Roster.CLASSES[cls].speed
	_lean_tick(dt, run)
	sp *= 1.0 - 0.4 * absf(lean)
	sp *= [1.0, 0.0, Match.DRAG_PACE][act]
	# anda com o corpo reto; a cápsula que recebe os hits acompanha a inclinação
	col.transform = Transform3D(Basis(), Vector3.UP * shape.height * 0.5)
	_land_t = maxf(0.0, _land_t - dt)
	_press_t = maxf(0.0, _press_t - dt)
	_reach_t = maxf(0.0, _reach_t - dt)
	if not _vault.is_empty():
		_vault_tick(dt)
	elif not (_reach_t > 0.0 and dir.length() > 0.3 and _try_vault()):      # pulou andando: ainda agarra o obstáculo
		var rising := _reach_t > 0.0 and velocity.y > 0.0
		var grip := 18.0 if is_on_floor() and not rising else 4.0      # no ar quase não se muda de direção
		velocity.x = move_toward(velocity.x, dir.x * sp, grip * dt)
		velocity.z = move_toward(velocity.z, dir.z * sp, grip * dt)
		velocity.y = velocity.y - 9.8 * dt if not is_on_floor() or rising else -0.5
		var fall_v := -velocity.y
		move_and_slide()
		if rising or not is_on_floor():
			_air_t += dt
		else:
			if _air_t > 0.2:
				_landed(clampf(fall_v / 5.0, 0.3, 1.0))
			_reach_t = 0.0
			_air_t = 0.0
			if _press_t > 0.0:
				jump()
	if absf(lean) > 0.01:
		var off := side(eye)
		var ax := Vector3(off.x, shape.height, off.z).normalized()
		col.transform = Transform3D(Basis(Quaternion(Vector3.UP, ax)), ax * shape.height * 0.5)
	move_speed = Vector2(velocity.x, velocity.z).length()
	speed = move_speed
	unrest = maxf(maxf(speed, AIR_UNREST) if airborne() else speed, unrest - Roster.SETTLE * dt)
	_throw_t = maxf(0.0, _throw_t - dt)
	_steps.tick(self, bbs, world, sfx, dt)
	_agit = move_toward(_agit, clampf(move_speed / 2.5, 0.0, 2.0), dt * (2.0 if move_speed > 0.3 else 0.5))
	_room_tick(dt)
	# respiração
	holding = active and scoped and (Input.is_physical_key_pressed(KEY_SHIFT) or t_breath) and breath > 0.0 and not stam.winded      # ofegante não dá para prender o ar
	breath = clampf(breath + (-dt if holding else dt * 0.7), 0.0, 5.0)
	# ciclo de tiro
	cooldown = maxf(-0.05, cooldown - dt)
	if reload_t > 0.0:
		reload_t -= dt
		if reload_t <= 0.0:
			ammo = load_.mag if spare < 0 else Roster.next_mag(wep, spare, load_.drum)
			if spare > 0:
				spare -= 1
	elif ammo <= 0 and _clicked and cooldown <= 0.0:
		if spare < 0:                     # estande: recarrega sozinho
			_reload()
		else:
			sfx.play("vazio_aeg" if load_.type == "AEG" else "vazio", muzzle())
			cooldown = 0.18
	var trig := active and (touch and (_clicked or t_fire) or not touch and (free_look or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) and (_clicked or Input.is_mouse_button_pressed(_fire_btn())))
	if _clicked:
		_clicked = false
		_trigger_used = false
	if _throw_t > 0.0 or act != 0 or not _vault.is_empty() or no_room():      # as mãos estão ocupadas, ou a arma está erguida
		trig = false
		_burst = 0
	if load_.fire_mode == "burst":
		# cada acionamento solta o burst inteiro; segurar repete depois da pausa
		if reload_t > 0.0 or ammo <= 0 or not active:
			_burst = 0
		elif cooldown <= 0.0 and (trig or _burst > 0):
			if _burst <= 0:
				_burst = load_.burst
			_burst -= 1
			shoot()
			if _burst == 0:
				cooldown = load_.burst_gap
	elif trig and cooldown <= 0.0 and reload_t <= 0.0 and ammo > 0 and (load_.fire_mode == "auto" or not _trigger_used):
		_trigger_used = true
		shoot()
	if not trig:
		_trigger_used = false

## A arma cabe à frente? Recua um pouco, vai para o centro se só o lado direito está tapado e, se nem assim couber, sobe.
func _room_tick(dt: float) -> void:
	if act != 0 or not _vault.is_empty():
		raised = false
		_pull = 0.0
	else:
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
		var o := global_position + Vector3.UP * eye + side(eye)
		var ahead := clampf(-velocity.dot(b.z), 0.0, 6.0) * 0.16      # correndo para a parede, sobe antes de chegar
		var aiming := scoped and reload_t <= 0.0      # recarregando, a arma sai da mira
		var p := aim_pos() if aiming else HIP
		var give := (0.2 if wep == "pistol" else 0.0) if aiming else Reach.PULL      # com o olho na mira não há para onde recuar
		var need := INF
		for x: float in ([0.0] if aiming else [HIP.x, 0.03]):
			need = Reach.short(get_world_3d().direct_space_state, o, o + b * Vector3(x, p.y + Kit.BORE[wep], 0.0), -b.z, -p.z - Kit.muzzle_z(wep) + ahead, stance == "deitado")
			_mid = 1.0 if x == 0.03 else 0.0
			if need <= give - (Reach.HYST if raised else 0.0):
				break
		raised = need > give - (Reach.HYST if raised else 0.0)
		_pull = clampf(need, 0.0, give)
	_raise = move_toward(_raise, 1.0 if raised else 0.0, dt * 7.0)
	if raised and _raise > 0.5:
		scoped = false

func no_room() -> bool:
	return raised or _raise > 0.3

## Abatido: arrasta-se bem devagar, com as mesmas teclas de andar.
func _crawl() -> void:
	if squad == null or not squad.game.can_crawl(self):      # puxado ou socorrido: quem manda na posição é a partida
		velocity = Vector3.ZERO
		speed = 0.0
		return
	var v := Vector3.ZERO
	if active:
		var f := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
		var s := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		v = (Basis(Vector3.UP, yaw) * Vector3(s + t_move.x, 0, -f + t_move.y)).limit_length(1.0) * Match.CRAWL
	velocity = Vector3(v.x, velocity.y - 9.8 * get_physics_process_delta_time() if not is_on_floor() else -0.5, v.z)
	move_and_slide()
	speed = Vector2(velocity.x, velocity.z).length()

func _process(dt: float) -> void:
	if alive or down:
		_aim(dt)

func _aim(dt: float) -> void:
	_dip = move_toward(_dip, 0.0, dt * 0.35)
	eye = lerpf(eye, EYE[stance] - _dip if _vault.is_empty() else minf(EYE[stance], 1.15), minf(1.0, dt * 7.0))
	# a física roda a 60 Hz; a câmera interpola para telas mais rápidas
	cam.position = (_prev - global_position) * (1.0 - Engine.get_physics_interpolation_fraction()) + Vector3.UP * eye
	var ln := lerpf(_lean_prev, lean, Engine.get_physics_interpolation_fraction())
	cam.position += Basis(Vector3.UP, yaw).x * ln * LEAN[stance]
	var a: float = SWAY[stance] * (0.2 if holding else 1.0) * (1.0 + 2.5 * _agit) * (1.0 + 4.0 * supp) * 1e-3
	if Roster.class_of(wep) == "support":
		a *= {"em pé": 2.2, "agachado": 1.4}.get(stance, 1.0)      # pesada: firme só deitado, no bipé
	if breath < 0.3 and not holding:
		a *= 1.8
	_recoil = move_toward(_recoil, 0.0, dt * 0.02)
	var sx := _noise.get_noise_2d(_t * 0.55, 0.0) * 2.0 * a + sin(_t * 1.6) * a * 0.5
	var sy := _noise.get_noise_2d(_t * 0.55, 77.0) * 2.0 * a
	var k: float = SHAKE[stance] * supp * (0.6 if holding else 1.0) * 1e-3
	sx += _noise.get_noise_2d(_t * 1.8, 150.0) * 2.0 * k
	sy += _noise.get_noise_2d(_t * 1.8, 230.0) * 2.0 * k
	_gasp_tick(dt)
	var g: float = GASP[stance] * _gasp * lerpf(1.0, 0.6, minf(1.0, stam.left / Stamina.CALM)) * 1e-3
	var ph := _gasp_t * TAU
	sx += (sin(ph) * 0.9 + sin(ph * 2.0 + 0.6) * 0.15 + _noise.get_noise_2d(_t * 1.5, 310.0) * 0.3) * g
	sy += (sin(ph * 0.5 + 0.8) * 0.3 + _noise.get_noise_2d(_t * 1.5, 390.0) * 0.5) * g
	# sobe em uns 50 ms e volta em uns 0,4 s
	_jolt_to *= exp(-dt * 2.8)
	_jolt = _jolt.lerp(_jolt_to, 1.0 - exp(-dt * 28.0))
	cam.rotation = Vector3(pitch + sx + _recoil + _jolt.x, yaw + sy + _jolt.y, -ln * 0.11 + (sin(PI * minf(1.0, _vault.t / _vault.dur)) * 0.07 if not _vault.is_empty() else 0.0))
	# mirar aproxima só um pouco a visão geral; a ampliação da luneta fica dentro da lente
	var z := (1.1 if optic == "scope" else zoom) if scoped and reload_t <= 0.0 else 1.0
	cam.fov = lerpf(cam.fov, view_fov(z), minf(1.0, dt * 14.0))
	_heft_tick(dt)
	if alive:
		_gun_pose(dt)
	_scope_view()

## Respiração de quem mira sem fôlego: um sopro por ciclo, no ritmo da mira.
func _gasp_tick(dt: float) -> void:
	var on := alive and scoped and stam.winded
	if on and _gasp <= 0.0:
		_gasp_t = 0.0
		sfx.play("ofega", cam.global_position)
	var n := floorf(_gasp_t)
	_gasp = move_toward(_gasp, 1.0 if on else 0.0, dt * 2.5)
	_gasp_t += dt * GASP_RATE
	if on and floorf(_gasp_t) > n:
		sfx.play("ofega", cam.global_position)

## A arma fica para trás quando o olhar gira ou o corpo arranca, para ou cai.
func _heft_tick(dt: float) -> void:
	var now := Vector2(pitch, yaw)
	var turn := Vector2(now.x - _look.x, angle_difference(_look.y, now.y))
	_look = now
	var push := Basis.from_euler(Vector3(pitch, yaw, 0.0)).inverse() * (velocity - _vel) if _vault.is_empty() else Vector3.ZERO
	_vel = velocity
	heft.tick(dt, wep, turn, push, scoped and reload_t <= 0.0, _load())
	hold.transform = heft.pose(_raise)

## Inércia em relação à arma de fábrica da classe.
func _load() -> float:
	return Roster.info(wep).get("lag", 1.0) * (Roster.DRUM_LAG if load_.drum else 1.0)

## Para onde a arma aponta; parada, é o centro da tela.
func aim_dir() -> Vector3:
	return -(cam.global_basis * hold.basis).z.normalized()

## O mesmo ponto na tela.
func aim_px() -> Vector2:
	return cam.unproject_position(cam.global_position + aim_dir())

## Posição da arma com a linha de mira no centro da tela.
func aim_pos() -> Vector3:
	return Vector3(0, -sight[0], -sight[1] - sight[2])

## Mira, coice, recarga e ferrolho da arma em primeira pessoa.
func _gun_pose(dt: float) -> void:
	gun.visible = true
	_re.tick(dt, reload_t > 0.0, wep, 1.0 - reload_t / Roster.info(wep).reload)
	for k: String in _re.sounds(reload_t > 0.0):
		sfx.reload(k, cam.global_position)
	var aiming := scoped and reload_t <= 0.0
	var to := HIP
	if aiming:
		to = aim_pos()
	elif act != 0 or not _vault.is_empty():      # as mãos estão no companheiro ou no obstáculo
		to = HIP + Vector3(0.05, -0.30, 0.08)
	elif move_speed > 4.0:
		to = HIP + Vector3(0.02, -0.05, 0.03)
	if not aiming and act == 0 and _vault.is_empty():
		to.x = lerpf(to.x, 0.03, _mid)
	to = (to + Vector3(0, 0, _pull)).lerp(RAISED, smoothstep(0.0, 1.0, _raise))
	var add := _re.pose()
	to += add[0] * (1.0 - _raise)
	var pace: float = 24.0 if _raise > 0.0 else 14.0 * (1.0 if _re.active() else Heft.OF[Roster.class_of(wep)].bring / _load())
	gun.position = gun.position.lerp(to + Vector3(0, sin(_t * 9.0) * (0.0006 if aiming else 0.004) * _agit, 0), minf(1.0, dt * pace))
	if _throw_t > 0.0:                   # a arma baixa enquanto a outra mão arremessa
		gun.position.y -= 0.9 * dt * smoothstep(0.2, 0.6, _throw_t)
	gun.rotation = gun.rotation.lerp(add[1] * (1.0 - 0.8 * _raise) + Vector3(UP_TURN.x, 0.0, UP_TURN.y) * _raise, minf(1.0, dt * (14.0 if _raise == 0.0 else 24.0)))
	if _re.active():
		_reload_pose()
		return
	if _hands:
		_hands = false
		Recarga.rest(model)
		arms.left.transform = Transform3D()
		arms.right.transform = Transform3D()
	var bolt := model.get_node_or_null("bolt") as Node3D
	if bolt:
		var g := clampf((load_.cycle - cooldown - 0.25) / (load_.cycle - 0.35), 0.0, 1.0) if cooldown > 0.0 else 1.0
		var lift := smoothstep(0.0, 0.2, g) * (1.0 - smoothstep(0.8, 1.0, g))
		bolt.position.z = 0.075 * smoothstep(0.2, 0.45, g) * (1.0 - smoothstep(0.55, 0.8, g))
		bolt.rotation.z = lift * 0.9

var _hands := false                 ## as mãos saíram do lugar para recarregar
const POUCH := Vector3(-0.12, -0.52, -0.30)      ## porta-carregador no colete, fora da tela, na base da câmera

func _reload_pose() -> void:
	_hands = true
	var x := gun.transform
	_re.solve(model, x, x * (arms.hand_l as Vector3), x * (arms.hand_r as Vector3), POUCH, cam.global_basis.inverse() * Vector3.DOWN)
	var i := x.affine_inverse()
	Kit.reach_arm(arms.left, arms.hand_l, arms.elbow_l, i * _re.left)
	Kit.reach_arm(arms.right, arms.hand_r, arms.elbow_r, i * _re.right)

## Boca do cano como aparece na tela, na base da câmera.
func _tip() -> Vector3:
	return hold.transform * gun.transform * Vector3(0.0, Kit.BORE[wep], Kit.muzzle_z(wep))

## 0: arma no quadril; 1: na linha de mira.
func _aimed() -> float:
	if not scoped:
		return 0.0
	var a := aim_pos()
	return smoothstep(0.0, 0.9, 1.0 - gun.position.distance_to(a) / HIP.distance_to(a))

func barrel() -> Basis:
	# a cabeça tomba, mas a arma fica nivelada: hop inclinado desviaria a BB para o lado
	var n := _level()
	var k := _aimed()
	var up := (load_.zero_elev + click_e) * 1e-3
	var turn := -click_w * 1e-3
	if k < 1.0:
		var h := _hip_aim(n)
		up = lerpf(h.x, up, k)
		turn = lerpf(h.y, turn, k)
	return n.rotated(n.x, up).rotated(n.y, turn)

## Sem mirar: elevação e giro que levam a BB da ponta do cano ao que está no centro da tela, a qualquer distância.
## A queda é compensada só até a distância do zero, como na mira: além dela, a BB cai igual.
func _hip_aim(n: Basis) -> Vector2:
	var o := cam.global_position
	var m := muzzle()
	var q := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(o, o - n.z * HIP_FAR, 3, [get_rid()]))
	var far := HIP_FAR if q.is_empty() else o.distance_to(q.position)
	var v := n.inverse() * (o - n.z * maxf(far, (m - o).dot(-n.z) + 0.3) - m)
	var d := clampf(v.length(), 1.0, load_.zero_dist)
	return Vector2(atan2(v.y, Vector2(v.x, v.z).length()) + _drop_angle(d), atan2(-v.x, -v.z))

var _drop_key: Array = []
var _drop: Solver.Traj

## Elevação que compensa a queda (ou a subida do hop) em d metros, em rad. A curva é refeita só quando a réplica muda.
func _drop_angle(d: float) -> float:
	var key := [load_, load_.hop, load_.spin_mode, load_.energy, load_.mass_g, load_.zero_elev, load_.zero_dist]
	if key != _drop_key:
		_drop_key = key
		_drop = Solver.run(load_, bbs.air.calm(), load_.zero_elev, load_.zero_dist + 2.0, 60.0)
	var i := mini(int(d), _drop.y.size() - 2)
	if i < 0:
		return load_.zero_elev * 1e-3
	var y := lerpf(_drop.y[i], _drop.y[i + 1], minf(d - i, 1.0)) + load_.sight_height
	return load_.zero_elev * 1e-3 - atan(y / d)

## Base da linha de mira, com a arma nivelada.
func _level() -> Basis:
	var d := aim_dir()
	return Basis.from_euler(Vector3(asin(clampf(d.y, -1.0, 1.0)), atan2(-d.x, -d.z), 0.0))

## De onde sai a BB: sem mirar, da ponta visível do cano; mirando, logo abaixo da linha de mira, que é onde o zero foi calculado.
func muzzle() -> Vector3:
	var o := cam.global_position
	var m := (cam.global_transform * _tip()).lerp(o + aim_dir() * 0.45 - _level().y * load_.sight_height, _aimed())
	# encostado numa parede fina ou em alguém, o cano não passa para o outro lado
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(o, m, 3, [get_rid()]))
	return m if h.is_empty() else o.lerp(h.position, 0.8)

func shoot() -> void:
	ammo -= 1
	# só a rajada compensa a fração de quadro; no semi e no ferrolho o intervalo é um mínimo
	cooldown = load_.cycle + (minf(cooldown, 0.0) if load_.fire_mode in ["auto", "burst"] else 0.0)
	var from := muzzle()
	var s := bbs.fire(load_, from, barrel(), self, true, global_position.y)
	gun.position.z += 0.012 if load_.fire_mode in ["auto", "burst"] else (0.012 if scoped else 0.03)
	_recoil = minf(_recoil + (0.0016 if Roster.class_of(wep) == "support" and stance == "em pé" else 0.0006), RECOIL_MAX)
	sfx.shot(wep, from)
	fired.emit(s)
