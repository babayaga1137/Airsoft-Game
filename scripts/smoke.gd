class_name Smoke
extends Node3D
## Fumaça da granada do Support. São bolas de fumaça sorteadas por uma semente, iguais em todas as máquinas da sala.
## O desenho e a vista dos bots usam a mesma conta: quanto mais fumaça no caminho, menos se vê, até sobrar FLOOR.

const N := 24
const LIFE := 25.0               ## s até sumir de vez [arbitrado]
const FADE := 6.0                ## s finais, em que ela se desfaz
const R := 3.4                   ## m do centro da bola mais afastada
const TALL := 2.7
const FLOOR := 0.2               ## o que sobra da vista atrás da fumaça (pedido do Lucas: 20%)
const THICK := 0.30              ## extinção por metro dentro de cada bola

const CODE := """shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
uniform sampler2D zbuf : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 puffs[24];
uniform float dens = 0.0;
uniform float t = 0.0;
uniform float thick = 0.30;
uniform float rest = 0.2;
uniform vec3 tint : source_color = vec3(0.86, 0.87, 0.88);
varying vec3 wp;
float h3(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float noise(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 o = INV_VIEW_MATRIX[3].xyz;
	vec3 d = normalize(wp - o);
	float z = texture(zbuf, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, z) * 2.0 - 1.0, 1.0);
	// até onde a vista vai: a fumaça atrás disso não conta. No céu a profundidade não vale nada
	float far = z <= 0.00001 || z >= 0.99999 ? 1e4 : length(v.xyz / v.w);
	float sum = 0.0;
	vec3 at = vec3(0.0);
	for (int i = 0; i < 24; i++) {
		vec3 q = o - puffs[i].xyz;
		float b = dot(q, d);
		float disc = b * b - dot(q, q) + puffs[i].w * puffs[i].w;
		if (disc > 0.0) {
			float r = sqrt(disc);
			float a = max(-b - r, 0.0);
			// beirada macia: o fator vai a zero no contorno da bola
			float l = max(0.0, min(-b + r, far) - a) * disc / (puffs[i].w * puffs[i].w);
			sum += l;
			at += (o + d * clamp(-b, a, max(a, min(-b + r, far)))) * l;
		}
	}
	if (sum < 0.01) { discard; }
	at /= sum;
	vec3 drift = vec3(0.0, -t * 0.35, t * 0.12);
	float n = noise(at * 1.3 + drift) * 0.65 + noise(at * 3.1 + drift * 1.7) * 0.35;
	vec3 skin = at - d * 0.8;
	float s = noise(skin * 1.1 + drift) * 0.6 + noise(skin * 2.7 + drift * 1.5) * 0.4;
	float k = sum * thick * dens;
	ALPHA = min(1.0 - exp(-k * mix(0.7, 2.6, n)), 1.0 - rest);
	ALBEDO = tint * mix(0.74, 1.14, s) * mix(0.86, 1.0, clamp((skin.y - puffs[0].y) * 0.4 + 0.5, 0.0, 1.0));
}"""

var time := 0.0
var from := Vector3.ZERO
var _end: PackedVector4Array = []      ## bolas já abertas
var _now: PackedVector4Array = []
var _dens := 0.0
var _mat: ShaderMaterial
var _box := MeshInstance3D.new()
static var _shader: Shader

## Abre em volta de p, sem passar para o outro lado de parede, laje ou muro.
func place(space: PhysicsDirectSpaceState3D, p: Vector3, seed_: int, age := 0.0) -> void:
	from = p
	global_position = p
	time = age
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var o := p + Vector3.UP * 0.25
	if not Nade.clear(space, p, o):
		o = p
	_end.clear()
	for i in N:
		var a := rng.randf() * TAU
		var q := Vector3(cos(a), 0, sin(a)) * R * sqrt((i + 0.5) / N) + Vector3.UP * rng.randf_range(0.3, TALL)
		var r := rng.randf_range(1.15, 1.6)
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + q, 1))
		if not h.is_empty():
			var l := o.distance_to(h.position)
			r = clampf(l * 0.5, 0.5, r)
			q = q.normalized() * maxf(0.0, l - 0.3)
		_end.append(Vector4(o.x + q.x, o.y + q.y, o.z + q.z, r))
	_spread()

func _ready() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.render_priority = 101       # depois do céu do clima, que também é transparente
	_mat.set_shader_parameter("thick", THICK)
	_mat.set_shader_parameter("rest", FLOOR)
	var m := BoxMesh.new()
	m.size = Vector3(R * 2.0 + 3.2, TALL + 3.6, R * 2.0 + 3.2)
	_box.mesh = m
	_box.position.y = 1.4
	_box.material_override = _mat
	_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_box)

func advance(dt: float) -> void:
	time += dt
	_spread()

func done() -> bool:
	return time >= LIFE

func _spread() -> void:
	var g := 1.0 - exp(-time * 1.3)
	_dens = smoothstep(0.0, 0.6, time) * (1.0 - smoothstep(LIFE - FADE, LIFE, time))
	_now.resize(_end.size())
	for i in _end.size():
		var e := _end[i]
		var p := from.lerp(Vector3(e.x, e.y, e.z), 0.1 + 0.9 * g)
		_now[i] = Vector4(p.x, p.y, p.z, e.w * (0.3 + 0.7 * g))

func _process(_dt: float) -> void:
	_mat.set_shader_parameter("puffs", _now)
	_mat.set_shader_parameter("dens", _dens)
	_mat.set_shader_parameter("t", time)

## Quanto da vista de a até b passa por esta fumaça: 1 livre, FLOOR com ela fechada no caminho.
func veil(a: Vector3, b: Vector3) -> float:
	var mid := from + Vector3.UP * 1.4
	if Geometry3D.get_closest_point_to_segment(mid, a, b).distance_to(mid) > R + 2.6:
		return 1.0
	var len := a.distance_to(b)
	var n := (b - a) / maxf(len, 0.01)
	var sum := 0.0
	for q in _now:
		var o := a - Vector3(q.x, q.y, q.z)
		var bq := o.dot(n)
		var disc := bq * bq - o.length_squared() + q.w * q.w
		if disc > 0.0:
			var r := sqrt(disc)
			sum += maxf(0.0, minf(-bq + r, len) - maxf(-bq - r, 0.0)) * disc / (q.w * q.w)      # igual ao desenho
	return maxf(FLOOR, exp(-sum * THICK * _dens))
