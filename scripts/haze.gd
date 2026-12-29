class_name Haze
extends ColorRect
## Visão borrada pela supressão: cobre a imagem do jogo, por baixo do HUD.
## Só existe na tela enquanto há supressão; sem ela, custo zero. No celular usa menos amostras.

const CODE := """shader_type canvas_item;
render_mode unshaded;
uniform sampler2D view : hint_screen_texture, repeat_disable, filter_linear;
uniform float k = 0.0;            // 0 a 1
uniform float px = 1.0;           // altura de um pixel de tela em UV
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 one = vec2(px * SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y, px);
	vec2 c = uv - 0.5;
	float edge = smoothstep(0.05, 0.65, length(c));
	// raio em fração da altura da tela: até 1,3% no centro e 3,3% na borda
	float r = k * mix(0.013, 0.033, edge) / px;
	float turn = 6.2832 * fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))));
	vec3 sum = texture(view, uv).rgb;
	for (int i = 0; i < TAPS; i++) {
		float f = (float(i) + 0.5) / float(TAPS);
		float a = float(i) * 2.39996 + turn;
		sum += texture(view, uv + vec2(cos(a), sin(a)) * sqrt(f) * r * one).rgb;
	}
	vec3 o = sum / float(TAPS + 1);
	o = mix(o, vec3(dot(o, vec3(0.3, 0.59, 0.11))), 0.45 * k);
	o *= 1.0 - k * (0.10 + 0.62 * edge);
	COLOR = vec4(o, 1.0);
}"""

var m: Node
var _mat := ShaderMaterial.new()

func _init(main: Node = null) -> void:
	m = main
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	visible = false
	var sh := Shader.new()
	sh.code = CODE.replace("TAPS", "10" if World.light else "24")
	_mat.shader = sh
	material = _mat

func _process(_dt: float) -> void:
	var p: Variant = m.player
	var k: float = p.blur() if is_instance_valid(p) and m.game != null else 0.0
	visible = k > 0.02
	if visible:
		_mat.set_shader_parameter("k", k)
		_mat.set_shader_parameter("px", 1.0 / maxf(1.0, get_viewport_rect().size.y))
