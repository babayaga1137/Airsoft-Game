class_name Glint
extends MeshInstance3D
## Brilho da luneta do Sniper: enquanto ele mira, quem está à frente e longe vê a lente faiscar. Um por unidade.
## O tamanho é em ângulo, não em metros, e por isso não some com a distância. Quem está perto ou ao lado não vê.

const CODE := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
uniform float k = 0.0;            // o quanto se vê: paredes, folhas, fumaça e tempo já descontados
uniform vec3 fwd = vec3(0.0, 0.0, -1.0);
uniform float near = 12.0;
uniform float far = 25.0;
uniform float full = 0.99;        // cosseno do ângulo até onde o brilho é inteiro
uniform float none = 0.90;        // e de onde ele some
varying float g;
void vertex() {
	vec3 c = (VIEW_MATRIX * vec4(NODE_POSITION_WORLD, 1.0)).xyz;
	float d = max(length(c), 0.01);
	vec3 to = normalize((INV_VIEW_MATRIX * vec4(-c, 0.0)).xyz);
	g = k * smoothstep(near, far, d) * smoothstep(none, full, dot(to, fwd));
	// por uma lente de aumento cresce menos do que o resto, para não tapar o alvo
	float s = 0.043 * pow(1.0 / (abs(PROJECTION_MATRIX[1][1]) * 0.7), 0.55) * (0.6 + 0.4 * g);
	// desenhado a 1,5 m de quem olha, na mesma direção: a arma na mão tapa, o cenário em volta da lente não corta
	VERTEX = c / d * 1.5 + vec3(VERTEX.xy * 2.0, 0.0) * s * 1.5;
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float beam = exp(-abs(p.y) * 38.0) * exp(-abs(p.x) * 3.2) + 0.6 * exp(-abs(p.x) * 38.0) * exp(-abs(p.y) * 5.0);
	float o = 1.4 * exp(-r * r * 110.0) + 0.22 * exp(-r * 6.5) + 0.42 * beam;
	o *= smoothstep(1.0, 0.6, r) * (0.88 + 0.12 * sin(TIME * 9.0));
	ALBEDO = vec3(1.0, 0.97, 0.88) * o * g;
}"""
const NEAR := 12.0               ## m: daqui para perto não aparece
const FAR := 25.0                ## m: daqui em diante, inteiro
const FULL := 9.0                ## graus entre a luneta e quem olha: até aqui, inteiro
const NONE := 26.0               ## daqui em diante, nada
const DULL := 0.75               ## sem sol o brilho é menor
const LEAK := 2.0                ## o quanto um bot percebe mais rápido quem o ofusca: até 1 + LEAK vezes [arbitrado]

static var _shader: Shader
static var _quad: QuadMesh
var u: Node3D
var on := 0.0                    ## sobe e desce em 0,15 s
var _see := 0.0
var _next := 0.0
var _mat := ShaderMaterial.new()

func _init(who: Node3D = null) -> void:
	u = who
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
		_quad = QuadMesh.new()
	mesh = _quad
	_mat.shader = _shader
	_mat.render_priority = 102      # depois da fumaça, que já entra na conta
	_mat.set_shader_parameter("near", NEAR)
	_mat.set_shader_parameter("far", FAR)
	_mat.set_shader_parameter("full", cos(deg_to_rad(FULL)))
	_mat.set_shader_parameter("none", cos(deg_to_rad(NONE)))
	material_override = _mat
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 6.0
	top_level = true
	visible = false

static func dir(who: Node3D) -> Vector3:
	return -(Basis(Vector3.UP, who.yaw) * Basis(Vector3.RIGHT, who.pitch)).z

## Quanto do brilho de `who` chega a quem está em `p`, 0 a 1, sem contar obstáculos.
static func reach(who: Node3D, p: Vector3) -> float:
	if not who.scope_aim():
		return 0.0
	var to: Vector3 = p - (who.global_position + Vector3.UP * who.eye)
	return smoothstep(NEAR, FAR, to.length()) * smoothstep(NONE, FULL, rad_to_deg(dir(who).angle_to(to)))

## Ponta da frente da luneta no boneco.
func _lens() -> Vector3:
	var w := Parts.main_gun("sniper", u.looks)
	var s := Parts.sight(w, u.looks.get(w, Parts.stock(w)))
	return (u._body.gun as Node3D).global_transform * Vector3(0, s[0], s[1] - 0.36)

func _process(dt: float) -> void:
	on = move_toward(on, 1.0 if u.scope_aim() else 0.0, dt / 0.15)
	visible = on > 0.0
	if not visible:
		return
	global_position = _lens()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_next -= dt
	if _next <= 0.0:
		_next = 0.05
		_see = _open(cam.global_position)
	_mat.set_shader_parameter("fwd", dir(u))
	_mat.set_shader_parameter("k", on * _see)

## Parede e tronco tapam; folhas, fumaça e neblina apagam aos poucos.
func _open(a: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var eye: Vector3 = u.global_position + Vector3.UP * u.eye + u.side(u.eye)
	for b: Vector3 in [global_position, eye]:
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty():
			var k: Clima = u.world.clima
			return u.bbs.view(a, b) * u.game.veil(a, b) * k.clear(a.distance_to(b)) * (1.0 if k.kind == "sol" else DULL)
	return 0.0
