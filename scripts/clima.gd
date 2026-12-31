class_name Clima
extends Node3D
## Clima da partida: luz, céu com nuvens e sol, neblina, chuva e neve. É desenho e visibilidade: não muda a colisão,
## e o sorteio depende só da semente, então é igual em todas as máquinas da sala.

const KINDS := {"sol": "Sol", "nublado": "Nublado", "chuva": "Chuva", "neve": "Neve", "neblina": "Neblina"}
const ODDS := {"sol": 35, "nublado": 25, "chuva": 15, "neve": 10, "neblina": 15}      ## chance de cada um no sorteio, %
## top e hor: céu no alto e no horizonte (hor é também a cor da neblina); sun, amb: luz direta e difusa; cover: nuvens, 0 a 1;
## cloud e shade: nuvem clara e escura; fog: extinção por metro.
const LOOK := {
	"sol": {"top": Color(0.20, 0.42, 0.74), "hor": Color(0.68, 0.79, 0.88), "sun": 1.25, "amb": 0.58, "tint": Color(0.66, 0.75, 0.88), "cover": 0.42,
		"cloud": Color(1.0, 0.99, 0.97), "shade": Color(0.68, 0.74, 0.82), "fog": 0.0060},
	"nublado": {"top": Color(0.36, 0.54, 0.76), "hor": Color(0.68, 0.74, 0.77), "sun": 0.55, "amb": 0.72, "tint": Color(0.72, 0.77, 0.80), "cover": 0.95,
		"cloud": Color(0.87, 0.89, 0.91), "shade": Color(0.58, 0.63, 0.69), "fog": 0.0085},
	"chuva": {"top": Color(0.33, 0.37, 0.41), "hor": Color(0.50, 0.55, 0.58), "sun": 0.22, "amb": 0.82, "tint": Color(0.66, 0.73, 0.80), "cover": 1.0,
		"cloud": Color(0.52, 0.56, 0.60), "shade": Color(0.27, 0.31, 0.35), "fog": 0.0140},
	"neve": {"top": Color(0.64, 0.68, 0.73), "hor": Color(0.78, 0.81, 0.84), "sun": 0.25, "amb": 0.66, "tint": Color(0.82, 0.84, 0.87), "cover": 1.0,
		"cloud": Color(0.80, 0.83, 0.86), "shade": Color(0.62, 0.66, 0.71), "fog": 0.0170},
	"neblina": {"top": Color(0.70, 0.74, 0.76), "hor": Color(0.73, 0.77, 0.78), "sun": 0.25, "amb": 0.74, "tint": Color(0.76, 0.80, 0.82), "cover": 0.0,
		"cloud": Color.WHITE, "shade": Color.GRAY, "fog": 0.0450},
}
const BASE_FOG := 0.0085         ## neblina com que a visão dos bots foi calibrada
const CONTRAST := 0.05           ## contraste mínimo para se distinguir alguém: a definição de alcance meteorológico da OMM
const SUN_UP := [30.0, 42.0]     ## altura do sol na partida, graus
const CELL := 0.5                ## malha das partes cobertas, m
const RAYS := 2500               ## por quadro, enquanto a malha é feita

const SKY := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D noise : repeat_enable, filter_linear;
uniform vec4 top : source_color;
uniform vec4 hor : source_color;
uniform vec4 cloud : source_color;
uniform vec4 shade : source_color;
uniform vec3 sun;
uniform sampler2D puffs : repeat_enable, filter_linear_mipmap;
uniform float cover = 0.4;
uniform float deck = 0.0;        // 1: camada fechada de nuvens, em vez de nuvens soltas
uniform float gaps = 0.0;        // aberturas por onde se vê o azul
uniform float bright = 1.0;      // 1: disco à vista; 0: escondido
uniform float veil = 0.0;        // claridade do sol atrás das nuvens
uniform vec2 drift;
varying vec3 dir;
void vertex() {
	dir = VERTEX;
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX * 385.0, 1.0);      // atrás de tudo: as câmeras veem até 400 m
}
void fragment() {
	vec3 d = normalize(dir);
	float up = max(d.y, 0.0);
	float c = max(dot(d, sun), 0.0);
	vec3 o = mix(hor.rgb, top.rgb, pow(smoothstep(0.0, 0.75, up), 0.6));
	vec2 uv = d.xz / (up + 0.14) * 0.16 + drift;
	float a = texture(noise, uv).r * 0.68 + texture(noise, uv * 2.9 - drift * 0.7).r * 0.32;
	float b = texture(noise, uv + sun.xz * 0.025).r * 0.68 + texture(noise, (uv + sun.xz * 0.025) * 2.9 - drift * 0.7).r * 0.32;
	float clear = bright * smoothstep(0.93, 0.997, c) * 0.35;      // o céu abre em volta do sol
	float k = cover - clear;
	float den = smoothstep(0.86 - k * 0.72, 1.10 - k * 0.62, a) * smoothstep(0.0, 0.16, up);
	float lit = clamp(0.55 + (a - b) * 3.5 - (a - 0.5) * 0.9, 0.0, 1.0);
	o += bright * vec3(1.0, 0.93, 0.80) * (pow(c, 6.0) * 0.10 + pow(c, 90.0) * 0.35);
	if (deck > 0.0) {
		// camada baixa: massas largas e arredondadas, base escura e bordas claras, que se perdem na bruma do horizonte
		vec2 q = d.xz / (up + 0.24) * 0.13 + drift;
		vec2 warp = vec2(texture(noise, q * 0.55).r, texture(noise, q * 0.55 + 0.37).r) - 0.5;
		q += warp * 0.16;
		float big = texture(noise, q * 0.42 + 0.71).r;
		float p = texture(puffs, q).r * 0.72 + texture(puffs, q * 2.3 + 0.19).r * 0.28;
		float thick = clamp(big * 0.75 + p * 0.55 - 0.15, 0.0, 1.0);
		vec3 c2 = mix(cloud.rgb, shade.rgb, smoothstep(0.32, 0.86, thick));
		float hole = gaps * smoothstep(0.47, 0.33, thick);
		c2 = mix(c2, vec3(1.0), 0.15 * gaps * smoothstep(0.58, 0.42, thick));      // borda fina, acesa pelo sol
		o = mix(mix(c2, o, hole), hor.rgb, exp(-up * 7.0));
	} else {
		o = mix(o, mix(shade.rgb, cloud.rgb, lit), den);
	}
	o += veil * vec3(1.0, 0.97, 0.92) * (pow(c, 10.0) * 0.12 + pow(c, 150.0) * 0.22);
	o += bright * vec3(1.0, 0.97, 0.88) * (pow(c, 1500.0) * 0.8 + smoothstep(0.99983, 0.99990, c) * 2.0);
	ALBEDO = min(o, vec3(1.0));
}"""

const FALL := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D roof : filter_nearest, repeat_disable;
uniform float half_m = 100.0;
uniform vec3 box;
uniform vec3 center;
uniform vec3 drift;
uniform vec3 vel;
uniform vec4 tint : source_color;
uniform float clock = 0.0;
varying float fade;
void vertex() {
	vec3 p = VERTEX * box + drift * (0.85 + 0.3 * UV2.x);
	SNOW_SWAY
	vec3 o = center - box * 0.5;
	p = mod(p - o, box) + o;
	float r = textureLod(roof, p.xz / (2.0 * half_m) + 0.5, 0.0).r;
	vec3 to = p - CAMERA_POSITION_WORLD;
	float d = length(to);
	fade = smoothstep(0.35, 1.2, d) * (1.0 - smoothstep(box.x * 0.35, box.x * 0.62, length(p.xz - center.xz))) * (0.55 + 0.45 * UV2.y);
	SHAPE
	NORMAL = vec3(0.0, 1.0, 0.0);
	if (r > p.y) { fade = 0.0; p = CAMERA_POSITION_WORLD; }
	VERTEX = p;
}
void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a * fade * EDGE;
}"""
const RAIN := """vec3 v = normalize(vel); vec3 s = normalize(cross(v, to));
	p += s * (UV.x - 0.5) * max(0.006, d * 0.0016) + v * (UV.y - 0.5) * 0.62;"""
const FLAKE := """float w = max(0.013 + 0.016 * UV2.y, d * 0.0022);
	p += (INV_VIEW_MATRIX[0].xyz * (UV.x - 0.5) + INV_VIEW_MATRIX[1].xyz * (UV.y - 0.5)) * w * 1.6;"""

const SPLASH := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float clock;
uniform vec4 tint : source_color;
varying float t;
void vertex() {
	t = (clock - INSTANCE_CUSTOM.x) / 0.20;
	float w = t < 1.0 ? 0.03 + 0.13 * t : 0.0;
	VERTEX = vec3(VERTEX.x * w, 0.02, VERTEX.y * w);      // anel deitado no chão
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = tint.rgb;
	ALPHA = clamp(1.0 - t, 0.0, 1.0) * smoothstep(1.0, 0.85, r) * smoothstep(0.45, 0.8, r) * 0.6;
}"""

## Chão e objetos molhados ou nevados. Só onde o céu alcança: a malha `roof` diz a altura do telhado.
const SKIN := """shader_type spatial;
render_mode CULL;
uniform sampler2D roof : filter_nearest, repeat_disable;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex : source_color, repeat_enable, filter_linear_mipmap, hint_default_white;
uniform float half_m = 100.0;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float vcol = 0.0;
uniform bool srgb = false;
uniform float rough = 1.0;
uniform float tri = 0.0;
uniform vec4 sky : source_color;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mat3 q = mat3(MODEL_MATRIX);
	wn = q * (NORMAL / vec3(dot(q[0], q[0]), dot(q[1], q[1]), dot(q[2], q[2])));      // troncos e copas são esticados
	if (srgb && !OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), COLOR.rgb * (1.0 / 12.92), lessThan(COLOR.rgb, vec3(0.04045)));
	}
}
void fragment() {
	vec3 n = normalize(wn);
	vec3 a = albedo.rgb * mix(vec3(1.0), COLOR.rgb, vcol);
	if (tri > 0.0) {
		vec3 w = abs(n); w /= w.x + w.y + w.z;
		a *= texture(tex, wp.zy * tri).rgb * w.x + texture(tex, wp.xz * tri).rgb * w.y + texture(tex, wp.xy * tri).rgb * w.z;
	}
	float open = textureLod(roof, (wp.xz + n.xz * 0.3) / (2.0 * half_m) + 0.5, 0.0).r > wp.y + 0.05 || n.y < -0.3 ? 0.0 : 1.0;
	float g = texture(noise, wp.xz * 0.045).r;
	float f = texture(noise, wp.xz * 0.31).r;
	ROUGHNESS = rough;
	COVERING
	ALBEDO = a;
}"""
const WET := """float flat_ = smoothstep(0.985, 0.998, n.y) * open;
	float pud = flat_ * smoothstep(0.60, 0.68, g * 0.85 + f * 0.15);
	a *= mix(1.0, 0.62, open * (0.55 + 0.45 * max(n.y, 0.0)));
	ROUGHNESS = mix(ROUGHNESS, 0.55, open * 0.7);
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	a = mix(a, a * 0.55, pud);
	EMISSION = sky.rgb * pud * (0.10 + 0.60 * fr);
	ROUGHNESS = mix(ROUGHNESS, 0.12, pud);"""
const SNOW := """float s = smoothstep(0.50, 0.80, n.y + (g - 0.5) * 0.45 + (f - 0.5) * 0.35) * open;
	s = max(s, open * 0.22 * smoothstep(0.45, 0.8, f));
	a = mix(a, vec3(0.82, 0.84, 0.87) * (0.90 + 0.14 * f), s);
	ROUGHNESS = mix(ROUGHNESS, 0.85, s);"""

static var _noise: ImageTexture
static var _puffs: ImageTexture

var kind := "nublado"
var world: World
var bbs: BBManager
var air: Air
var sfx: Sfx
var sun_dir := Vector3.UP        ## para onde está o sol
var fog := BASE_FOG
var half := 85.0
var ready_cover := false         ## a malha das partes cobertas já está pronta
var _roof := PackedFloat32Array()
var _n := 0
var _todo: Array = []            ## [índice da célula, x, z]
var _at := 0
var _img: Image
var _tex: ImageTexture
var _sky := ShaderMaterial.new()
var _fall: ShaderMaterial
var _box := Vector3.ONE
var _drift := Vector3.ZERO
var _clouds := Vector2.ZERO
var _splash: MultiMesh
var _splash_mat: ShaderMaterial
var _si := 0
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
var _rain_t := 0.0

## Clima da partida: o escolhido ou, com "", um sorteado pela semente. Quem não diz nada (testes) tem o tempo nublado.
static func pick(opt: Dictionary, map_seed: int) -> String:
	var k: String = opt.get("weather", "nublado")
	if KINDS.has(k):
		return k
	var r := RandomNumberGenerator.new()
	r.seed = hash([map_seed, "clima"])
	var x := r.randf() * 100.0
	for q: String in ODDS:
		x -= ODDS[q]
		if x < 0.0:
			return q
	return "nublado"

static func noise() -> ImageTexture:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.seed = 21
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.016
		n.fractal_octaves = 5
		n.fractal_gain = 0.55
		var i := n.get_seamless_image(256, 256)
		i.generate_mipmaps()
		_noise = ImageTexture.create_from_image(i)
	return _noise

## Massas arredondadas de nuvem: células de tamanhos variados, com o contorno torcido.
static func puffs() -> ImageTexture:
	if _puffs == null:
		var n := FastNoiseLite.new()
		n.seed = 5
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN_SQUARED
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
		n.cellular_jitter = 1.0
		n.frequency = 0.020
		n.fractal_octaves = 3
		n.fractal_gain = 0.42
		n.domain_warp_enabled = true
		n.domain_warp_amplitude = 26.0
		n.domain_warp_frequency = 0.018
		var i := n.get_seamless_image(256, 256, true)      # invertido: claro no meio de cada massa
		i.generate_mipmaps()
		_puffs = ImageTexture.create_from_image(i)
	return _puffs

## Monta luz, neblina e céu. Vem antes do terreno, porque o sol depende só do mapa sorteado.
func light(w: World, k: String) -> void:
	world = w
	kind = k
	half = w.half
	_rng.seed = hash([w.map_seed, "tempo"])
	var l: Dictionary = LOOK[k]
	var top: Color = l.top
	var hor: Color = l.hor
	var tint: Color = l.tint
	var sun := DirectionalLight3D.new()
	sun.light_energy = l.sun
	sun.light_color = Color(1.0, 0.95, 0.85) if k == "sol" else Color(0.96, 0.98, 1.0)
	fog = l.fog
	if w.place == "cidade":              # poeira no ar e areia clara
		hor = hor.lerp(Color(0.86, 0.82, 0.72), 0.45 if k == "sol" else 0.2)
		tint = tint.lerp(Color(0.86, 0.80, 0.70), 0.35)
		fog *= 0.7 if k in ["sol", "nublado"] else 1.0
	elif w.place == "fabrica":
		fog *= 0.8 if k in ["sol", "nublado"] else 1.0
	if w.mode == "estande":
		sun.rotation_degrees = Vector3(-48, 35, 0)
	else:
		# de lado para a linha entre os spawns: nenhum time joga contra o sol
		var side := w.axis.orthogonal().rotated(_rng.randf_range(-0.5, 0.5)) * (1.0 if _rng.randf() < 0.5 else -1.0)
		var up := deg_to_rad(_rng.randf_range(SUN_UP[0], SUN_UP[1]))
		sun_dir = Vector3(side.x * cos(up), sin(up), side.y * cos(up))
		sun.basis = Basis.looking_at(-sun_dir)
	sun.shadow_enabled = not World.light and k in ["sol", "nublado"]
	sun.shadow_opacity = 1.0 if k == "sol" else 0.5
	sun.directional_shadow_max_distance = 55.0
	add_child(sun)
	sun_dir = sun.basis.z
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = hor
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = tint
	env.ambient_light_energy = l.amb
	if w.mode == "mata":
		env.fog_enabled = true
		env.fog_light_color = hor
		if World.light:                  # o celular desenha menos longe
			fog = maxf(fog, {"cidade": 0.013, "fabrica": 0.014}.get(w.place, 0.016))
		env.fog_density = fog
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_dome(l, top, hor)
	_clouds = Vector2(_rng.randf(), _rng.randf())

func _dome(l: Dictionary, top: Color, hor: Color) -> void:
	_sky.shader = Shader.new()
	_sky.shader.code = SKY
	_sky.render_priority = 100           # por último entre os opacos: só pinta o que sobrou
	for q: Array in [["top", top], ["hor", hor], ["cloud", l.cloud], ["shade", l.shade], ["cover", l.cover], ["sun", sun_dir], ["noise", noise()], ["puffs", puffs()], ["deck", 1.0 if kind in ["nublado", "chuva", "neve"] else 0.0], ["gaps", 0.6 if kind == "nublado" else 0.0],
			["bright", 1.0 if kind == "sol" else 0.0], ["veil", {"nublado": 0.65, "neblina": 0.7, "neve": 0.5}.get(kind, 0.0)]]:
		_sky.set_shader_parameter(q[0], q[1])
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 24
	s.rings = 12
	_everywhere(s, _sky)

func _everywhere(m: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	add_child(mi)
	return mi

## Depois do mapa pronto: molha ou cobre de neve o que está a céu aberto e solta o que cai.
func dress() -> void:
	if not kind in ["chuva", "neve"]:
		return
	_n = ceili(half * 2.0 / CELL)
	_roof.resize(_n * _n)
	_roof.fill(-1000.0)
	_img = Image.create(_n, _n, false, Image.FORMAT_RH)
	_img.fill(Color(-1000.0, 0, 0))
	_tex = ImageTexture.create_from_image(_img)
	var done := {}
	for b: Build in world.builds:
		var r: float = Build.PAD[b.kind] + 5.0
		for i in range(maxi(0, _i(b.c.x - r)), mini(_n - 1, _i(b.c.x + r)) + 1):
			for j in range(maxi(0, _i(b.c.y - r)), mini(_n - 1, _i(b.c.y + r)) + 1):
				var p := Vector2(i + 0.5, j + 0.5) * CELL - Vector2.ONE * half
				var k := j * _n + i
				if not done.has(k) and b.holds(p, 0.6):
					done[k] = true
					_todo.append([k, p.x, p.y])
	var made := {}
	for n: Node in world.find_children("*", "GeometryInstance3D", true, false):
		if not is_ancestor_of(n) and (n is MeshInstance3D or n is MultiMeshInstance3D):
			_skin(n, made)
	_drops()

func _i(x: float) -> int:
	return floori((x + half) / CELL)

func _skin(n: GeometryInstance3D, made: Dictionary) -> void:
	var m: Material = n.material_override
	if m == null and n is MeshInstance3D and n.mesh:
		m = n.mesh.surface_get_material(0)
	if not m is StandardMaterial3D or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return
	if not made.has(m):
		var s := ShaderMaterial.new()
		s.shader = _skin_shader(m.cull_mode == BaseMaterial3D.CULL_DISABLED)
		s.set_shader_parameter("albedo", m.albedo_color)
		s.set_shader_parameter("vcol", 1.0 if m.vertex_color_use_as_albedo else 0.0)
		s.set_shader_parameter("srgb", m.vertex_color_is_srgb)
		s.set_shader_parameter("rough", m.roughness)
		if m.albedo_texture and m.uv1_triplanar:
			s.set_shader_parameter("tex", m.albedo_texture)
			s.set_shader_parameter("tri", m.uv1_scale.x)
		s.set_shader_parameter("sky", LOOK[kind].hor)
		s.set_shader_parameter("noise", noise())
		s.set_shader_parameter("roof", _tex)
		s.set_shader_parameter("half_m", _n * CELL * 0.5)
		made[m] = s
	n.material_override = made[m]

var _shaders := {}
func _skin_shader(two: bool) -> Shader:
	if not _shaders.has(two):
		var s := Shader.new()
		s.code = SKIN.replace("CULL", "cull_disabled" if two else "cull_back").replace("COVERING", SNOW if kind == "neve" else WET)
		_shaders[two] = s
	return _shaders[two]

func _drops() -> void:
	var snow := kind == "neve"
	var n := (1300 if World.light else 4200) if snow else (1100 if World.light else 3600)
	_box = Vector3(20, 11, 20) if snow else Vector3(26, 15, 26)
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var ix := PackedInt32Array()
	for i in n:
		var p := Vector3(_rng.randf(), _rng.randf(), _rng.randf())
		var r := Vector2(_rng.randf(), _rng.randf())
		for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			v.append(p)
			uv.append(q)
			uv2.append(r)
		for q: int in [0, 1, 2, 0, 2, 3]:
			ix.append(i * 4 + q)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_fall = ShaderMaterial.new()
	_fall.shader = Shader.new()
	_fall.shader.code = FALL.replace("SNOW_SWAY", "p.xz += vec2(sin(clock * 0.9 + UV2.x * 40.0), cos(clock * 0.7 + UV2.y * 40.0)) * 0.35;" if snow else "") \
		.replace("SHAPE", FLAKE if snow else RAIN).replace("EDGE", "smoothstep(0.5, 0.25, length(UV - 0.5))" if snow else "smoothstep(0.0, 0.4, UV.y) * smoothstep(1.0, 0.6, UV.y)")
	_fall.set_shader_parameter("roof", _tex)
	_fall.set_shader_parameter("half_m", _n * CELL * 0.5)
	_fall.set_shader_parameter("box", _box)
	_fall.set_shader_parameter("tint", Color(0.97, 0.98, 1.0, 0.95) if snow else Color(0.80, 0.86, 0.92, 0.34))
	_everywhere(m, _fall).layers = 1
	if snow:
		return
	_splash_mat = ShaderMaterial.new()
	_splash_mat.shader = Shader.new()
	_splash_mat.shader.code = SPLASH
	_splash_mat.set_shader_parameter("tint", Color(0.86, 0.91, 0.95))
	_splash = MultiMesh.new()
	_splash.transform_format = MultiMesh.TRANSFORM_3D
	_splash.use_custom_data = true
	_splash.mesh = QuadMesh.new()
	_splash.instance_count = 60 if World.light else 168
	for i in _splash.instance_count:
		_splash.set_instance_transform(i, Transform3D())
		_splash.set_instance_custom_data(i, Color(-9, 0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _splash
	mi.material_override = _splash_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	add_child(mi)

# ---------- visibilidade ----------
## Quanto da nitidez sobra a d metros, em relação ao tempo em que os bots foram calibrados: 1 igual, 0 não se vê.
func clear(d: float) -> float:
	if fog <= BASE_FOG or World.light and kind in ["sol", "nublado"]:
		return 1.0
	var f: float = LOOK[kind].fog             # a do clima, não a do celular: na sala, quem hospeda decide pelos bots
	return 0.0 if exp(-f * d) < CONTRAST else minf(1.0, exp(-0.5 * (f - BASE_FOG) * d))      # raiz: a perda de contraste atrasa, mas não na mesma proporção

## Parte do sol à vista do ponto p (0 a 1): paredes, troncos, copas, folhas e pessoas tapam.
func sun_seen(p: Vector3, skip: Array[RID]) -> float:
	if kind != "sol":
		return 0.0
	var o := 0.0
	var space := get_world_3d().direct_space_state
	var s := sun_dir.cross(Vector3.UP).normalized() * 0.013
	for q: Vector3 in [Vector3.ZERO, s, -s]:
		var d := (sun_dir + q).normalized()
		if world.crown_hit(p, d):
			continue
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + d * 160.0, 3, skip))
		if h.is_empty() or h.collider.has_meta("borda") or world.city and h.position.y > 3.3 and maxf(absf(h.position.x), absf(h.position.z)) > world.city.lim:
			o += 1.0 / 3.0                   # acima do muro do limite, a barreira é invisível
	return o * bbs.view(p, p + sun_dir * 9.0) if o > 0.0 else 0.0

## Está coberto por um telhado ou laje?
func covered(p: Vector3) -> bool:
	var i := _i(p.x)
	var j := _i(p.z)
	return i >= 0 and j >= 0 and i < _n and j < _n and _roof[j * _n + i] > p.y

# ---------- quadro a quadro ----------
func _process(dt: float) -> void:
	_clock += dt
	var cam := get_viewport().get_camera_3d()
	var v := air.mean(Vector3(0, 0, air.origin_z), 2.0) if air else Vector3(1, 0, 0)
	var w := air._dir * air.wind_speed if air else Vector3(1.5, 0, 0)
	_clouds -= Vector2(w.x, w.z) * dt * 0.0005
	_sky.set_shader_parameter("drift", _clouds)
	if _fall == null or cam == null:
		return
	var vel := Vector3(v.x, -1.3, v.z) if kind == "neve" else Vector3(v.x * 1.5, -9.0, v.z * 1.5)
	_drift += vel * dt
	var f := -cam.global_basis.z
	_fall.set_shader_parameter("vel", vel)
	_fall.set_shader_parameter("drift", _drift)
	_fall.set_shader_parameter("clock", fmod(_clock, 1000.0))
	_fall.set_shader_parameter("center", cam.global_position + Vector3(f.x, 0, f.z) * _box.x * 0.3)
	if kind == "chuva":
		_splash_mat.set_shader_parameter("clock", _clock)
		_rain_t -= dt
		if sfx and _rain_t <= 0.0:
			_rain_t = 0.15
			sfx.rain(1.0, covered(cam.global_position))

func _physics_process(_dt: float) -> void:
	if _fall == null:
		return
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 1
	if not ready_cover:
		if _clock == 0.0:                # o motor físico só enxerga o mapa depois do primeiro passo
			return
		var end := mini(_todo.size(), _at + RAYS)
		while _at < end:
			var t: Array = _todo[_at]
			var g := world.height(t[1], t[2])
			q.from = Vector3(t[1], g + 28.0, t[2])
			q.to = Vector3(t[1], g + 1.9, t[2])      # mais baixo que isso não é teto
			var h := space.intersect_ray(q)
			if not h.is_empty() and not h.collider.has_meta("borda"):
				var y: float = h.position.y - 0.12
				_roof[t[0]] = y
				_img.set_pixel(int(t[0]) % _n, int(t[0]) / _n, Color(y, 0, 0))
			_at += 1
		if _at >= _todo.size():
			ready_cover = true
			_todo.clear()
			_tex.update(_img)
		return
	var cam := get_viewport().get_camera_3d()
	if _splash == null or cam == null:
		return
	var f := -cam.global_basis.z
	var c := cam.global_position + Vector3(f.x, 0, f.z).normalized() * 6.0
	for i in 5 if World.light else 14:
		var p := c + Vector3(randf_range(-8, 8), 14.0, randf_range(-8, 8))
		q.from = p
		q.to = p - Vector3.UP * 26.0
		var h := space.intersect_ray(q)
		if h.is_empty() or h.collider.has_meta("borda"):
			continue
		_splash.set_instance_transform(_si, Transform3D(Basis(), h.position))
		_splash.set_instance_custom_data(_si, Color(_clock, 0, 0))
		_si = (_si + 1) % _splash.instance_count

func _exit_tree() -> void:
	if sfx and kind == "chuva":
		sfx.rain(0.0, false)
