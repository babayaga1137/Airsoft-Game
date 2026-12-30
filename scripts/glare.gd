class_name Glare
extends ColorRect
## Brilho do sol na imagem (halo, raios e reflexos de lente) e ofuscamento de quem olha para ele: a vista
## clareia em meio segundo, volta em um ou dois e fica uma mancha onde o sol estava. Fica por baixo do HUD.

const CODE := """shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
uniform vec2 at;                  // sol, em alturas de tela a partir do centro
uniform vec2 spot;                // mancha na vista
uniform float seen = 0.0;         // sol à vista na imagem, 0 a 1
uniform float veil = 0.0;         // claridade
uniform float after = 0.0;        // mancha
uniform float ratio = 1.78;
void fragment() {
	vec2 p = (SCREEN_UV - 0.5) * vec2(ratio, 1.0);
	vec2 d = p - at;
	float r = length(d);
	vec3 o = vec3(0.0);
	if (seen > 0.0) {
		float g = 0.020 / (r * r * 7.0 + 0.020) * 0.75 + 0.30 * exp(-r * 3.2);
		float an = atan(d.y, d.x);
		float ray = pow(abs(cos(an * 4.0 + 0.4)), 60.0) + 0.5 * pow(abs(cos(an * 7.0 + 1.3)), 90.0);
		g += ray * 0.30 * exp(-r * 6.5);
		o += vec3(1.0, 0.94, 0.82) * g;
		// reflexos entre as lentes, na linha do sol ao centro
		for (int i = 0; i < 4; i++) {
			float f = float(i);
			float q = length(p + at * (0.35 + 0.42 * f));
			float s = 0.030 + 0.022 * mod(f * 2.0, 3.0);
			vec3 c = i == 0 ? vec3(0.9, 0.6, 0.3) : (i == 1 ? vec3(0.4, 0.8, 0.5) : (i == 2 ? vec3(0.4, 0.55, 0.95) : vec3(0.9, 0.5, 0.6)));
			o += c * (smoothstep(s, s * 0.82, q) * 0.05 + smoothstep(s * 0.12, 0.0, abs(q - s * 0.92)) * 0.04);
		}
		o *= seen;
	}
	float a = veil * (0.72 + 0.28 * exp(-r * 2.2));
	vec3 w = vec3(1.0, 0.98, 0.92) * a;
	float m = after * smoothstep(0.085, 0.035, length(p - spot)) * 0.55;
	a = a + m - a * m;
	COLOR = vec4(o * (1.0 - veil) + w * (1.0 - m) + vec3(0.10, 0.16, 0.13) * m, a);
}"""
const NEAR := 5.0                ## graus entre o centro da visão e o sol: até aqui ofusca por inteiro
const FAR := 22.0                ## daqui em diante, não ofusca
const MAX := 0.62                ## claridade máxima: ainda se percebem os vultos
const MAX_SCOPE := 0.85          ## pela luneta
const RISE := 0.35               ## s
const FALL := 0.9                ## s
const SPOT := 2.6                ## s até a mancha sumir

var m: Node
var veil := 0.0
var after := 0.0
var seen := 0.0
var _goal := 0.0
var _next := 0.0
var _spot := Vector2.ZERO
var _mat := ShaderMaterial.new()

func _init(main: Node = null) -> void:
	m = main
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	visible = false
	_mat.shader = Shader.new()
	_mat.shader.code = CODE
	material = _mat

func reset() -> void:
	veil = 0.0
	after = 0.0
	seen = 0.0
	_goal = 0.0

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var k: Clima = m.world.clima if is_instance_valid(m.world) else null
	if cam == null or k == null or k.kind != "sol" or get_viewport().disable_3d:
		reset()
		visible = false
		return
	var f := -cam.global_basis.z
	var ang := rad_to_deg(f.angle_to(k.sun_dir))
	var ahead := ang < 80.0
	_next -= dt
	if _next <= 0.0:
		_next = 0.05
		var skip: Array[RID] = []
		if is_instance_valid(m.player):
			skip.append(m.player.get_rid())
		_goal = k.sun_seen(cam.global_position, skip) if ahead else 0.0
	seen = move_toward(seen, _goal, dt * 9.0)
	var size_ := get_viewport_rect().size
	var at := (cam.unproject_position(cam.global_position + k.sun_dir * 50.0) - size_ * 0.5) / size_.y if ahead else Vector2(9, 9)
	# só ofusca quem vê pelos próprios olhos, não a câmera de eliminado
	var own: bool = is_instance_valid(m.player) and cam == m.player.cam
	var look := seen * smoothstep(FAR, NEAR, ang) if own else 0.0
	if not own:
		veil = 0.0
		after = 0.0
	var to := look * (MAX_SCOPE if own and m.player.scope_on() else MAX)
	veil = lerpf(veil, to, 1.0 - exp(-dt / (RISE if to > veil else FALL)))
	if look > 0.35:
		after = minf(1.0, after + dt * look * 1.4)
		_spot = at
	else:
		after = maxf(0.0, after - dt / SPOT)
	var halo := seen * smoothstep(75.0, 35.0, ang)
	visible = halo > 0.01 or veil > 0.01 or after > 0.01
	if visible:
		for q: Array in [["at", at], ["spot", _spot], ["seen", halo], ["veil", veil], ["after", after if look < 0.35 else 0.0], ["ratio", size_.x / size_.y]]:
			_mat.set_shader_parameter(q[0], q[1])
