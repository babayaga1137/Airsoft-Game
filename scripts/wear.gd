class_name Wear
extends RefCounted
## Roupas. Estampas em camo/ (geradas por tools/camos.py); ghillies são folhas de verdade
## sobre o uniforme, com a paleta de cada modelo. Tudo é aproximação, não cópia.

const CAMOS := {
	"multicam": "MultiCam", "multicam_tropic": "MultiCam Tropic", "multicam_black": "MultiCam Black", "multicam_arid": "MultiCam Arid", "multicam_alpine": "MultiCam Alpine",
	"preto": "Preto total", "verde_oliva": "Verde oliva", "ranger": "Ranger Green", "tan": "Tan", "coyote": "Coyote", "cinza": "Cinza",
	"flecktarn": "Flecktarn", "tropentarn": "Tropentarn", "m81": "M81 Woodland", "marpat": "MARPAT Woodland", "marpat_deserto": "MARPAT Desert",
	"aor1": "AOR1", "aor2": "AOR2", "cadpat": "CADPAT", "eb": "Exército Brasileiro", "tigerstripe": "Tigerstripe", "dpm": "DPM", "vegetato": "Vegetato",
	"emr": "EMR", "m05": "M05", "pencott": "PenCott GreenZone", "atacs_fg": "A-TACS FG", "ucp": "UCP", "kryptek": "Kryptek Mandrake", "kryptek_typhon": "Kryptek Typhon"}
## cores das folhas, estampa do tecido por baixo, corte da folha: "folha", "carvalho" ou "longa"
const GHILLIES := {
	"nov_kreuzotter": ["Novritsch Kreuzotter", ["5f6b38", "7a6a42", "4a4329", "8b7f55", "6b4c33"], "atacs_fg", "folha"],
	"nov_adaptive": ["Novritsch Kreuzotter Adaptive", ["6f7347", "85785a", "5b5637", "978b68", "6e5a42"], "atacs_fg", "folha"],
	"nov_kamber": ["Novritsch Kreuzotter Amber", ["8a6a35", "6d5230", "a0834f", "5a4a2c", "77683f"], "coyote", "folha"],
	"nov_flecktarn": ["Novritsch Flecktarn", ["4f5f3a", "7b7d56", "5c4433", "2e3326", "6d7a4a"], "flecktarn", "folha"],
	"nov_everglade": ["Novritsch Everglade", ["4c6a2e", "66803a", "38522a", "7d8c4a", "4f5a30"], "multicam_tropic", "folha"],
	"nov_amber": ["Novritsch Amber", ["a07a3c", "8a5f30", "b7975a", "6b4a2a", "93793f"], "coyote", "folha"],
	"nov_acp": ["Novritsch ACP", ["8b7d5a", "6f6a48", "a39670", "5d5a3e", "7b6a4c"], "multicam", "folha"],
	"oak_base": ["Oak Master Base", ["6c6a4a", "7f7756", "565539", "918868"], "ranger", "carvalho"],
	"oak_floor": ["Oak Master Forest Floor", ["7b5a38", "5e4630", "94744a", "4a3a2a", "a58a5e"], "coyote", "carvalho"],
	"oak_multi": ["Oak Master Multi-Season", ["647040", "7d6440", "4d5632", "93845a", "59452f"], "multicam", "carvalho"],
	"oak_brown": ["Oak Master High Contrast Brown", ["6a4a2e", "a88d62", "3c2e22", "856540"], "coyote", "carvalho"],
	"ktn_main": ["KTN Mainland", ["56682f", "6f7a3f", "3f4d28", "76623c", "8a8450"], "multicam_tropic", "longa"],
	"ktn_waste": ["KTN Wasteland", ["9a8a5c", "7f6f48", "b3a274", "6a5c3e", "8c7d50"], "multicam_arid", "longa"]}
const DEFAULT := {"assault": "multicam", "dmr": "ranger", "support": "m81", "sniper": "nov_everglade"}
## Cor do colete, capacete e joelheiras que combina com cada estampa.
const GEAR := {"preto": "2a2c2f", "multicam_black": "2a2c2f", "kryptek_typhon": "2a2c2f", "multicam_alpine": "c9ccc9", "ucp": "8b8f80", "cinza": "4a4e50",
	"tan": "8d7450", "multicam_arid": "a58c65", "marpat_deserto": "9c8560", "aor1": "9c8560", "tropentarn": "9c8560", "coyote": "6b5438", "multicam": "7a6a4c"}
const CFG := "user://roupa.cfg"

static var _mats := {}

static func options(cls: String) -> Array:
	var o := []
	if cls == "sniper":
		o.append_array(GHILLIES.keys())
	o.append_array(CAMOS.keys())
	return o

static func title(id: String) -> String:
	return GHILLIES[id][0] if GHILLIES.has(id) else CAMOS.get(id, "")

static func valid(cls: String, id: String) -> String:
	return id if CAMOS.has(id) or cls == "sniper" and GHILLIES.has(id) else DEFAULT[cls]

static func random(cls: String) -> String:
	if cls == "sniper":
		return GHILLIES.keys().pick_random()
	return CAMOS.keys().filter(func(k: String) -> bool: return k != "multicam_alpine").pick_random()

static func chosen(cls: String) -> String:
	var c := ConfigFile.new()
	c.load(CFG)
	return valid(cls, str(c.get_value("roupa", cls, "")))

static func choose(cls: String, id: String) -> void:
	var c := ConfigFile.new()
	c.load(CFG)
	c.set_value("roupa", cls, id)
	c.save(CFG)

static func fabric(id: String) -> String:
	return GHILLIES[id][2] if GHILLIES.has(id) else id

static func gear(id: String) -> Color:
	return Color(GEAR.get(fabric(id), "5a5f45"))

const SHADER := """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D camo : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 p;
varying vec3 n;
void vertex() { p = VERTEX / 0.55; n = NORMAL; }
void fragment() {
	vec3 c = COLOR.rgb;
	if (COLOR.a < 0.5) {
		vec3 w = pow(abs(n), vec3(4.0));
		w /= w.x + w.y + w.z;
		c *= texture(camo, p.zy).rgb * w.x + texture(camo, p.xz).rgb * w.y + texture(camo, vec2(p.x, p.y)).rgb * w.z;
	}
	ALBEDO = c;
	ROUGHNESS = 0.9;
}"""

static func mat(id: String) -> ShaderMaterial:
	var f := fabric(id)
	if not _mats.has(f):
		var m := ShaderMaterial.new()
		if _mats.has(""):
			m.shader = _mats[""]
		else:
			m.shader = Shader.new()
			m.shader.code = SHADER
			_mats[""] = m.shader
		m.set_shader_parameter("camo", load("res://camo/%s.png" % f))
		_mats[f] = m
	return _mats[f]

## Folhas espalhadas em volta de um eixo (tronco, braço, perna, capuz).
static func leaves(k: Kit, id: String, a: Vector3, b: Vector3, r0: float, r1: float, n: int, rng: RandomNumberGenerator, front := 1.0) -> void:
	var g: Array = GHILLIES[id]
	var ax := (b - a).normalized()
	var x := ax.cross(Vector3.BACK if absf(ax.z) < 0.9 else Vector3.UP).normalized()
	var y := ax.cross(x)
	for i in n:
		var t := rng.randf()
		var ang := rng.randf() * TAU
		var d := x * cos(ang) + y * sin(ang)
		if d.z < -0.35 and rng.randf() > front:       # frente mais limpa: mãos, arma e máscara
			continue
		var r := lerpf(r0, r1, t)
		var c := a.lerp(b, t) + d * (r + rng.randf_range(0.0, 0.025))
		var col := Color(g[1][rng.randi() % g[1].size()]).lightened(rng.randf() * 0.12).darkened(rng.randf() * 0.18)
		var down := (Vector3.DOWN * rng.randf_range(0.5, 1.1) + d * rng.randf_range(0.15, 0.7) + d.cross(Vector3.UP) * rng.randf_range(-0.6, 0.6)).normalized()
		var wide := down.cross(d).normalized()
		match g[3]:
			"longa":
				var l := rng.randf_range(0.10, 0.20)
				var w := wide * rng.randf_range(0.008, 0.016)
				k.quad(c - w, c + w, c + down * l * 0.6 + w * 0.8 + d * 0.012, c + down * l * 0.6 - w * 0.8 + d * 0.012, col)
				k.tri(c + down * l * 0.6 - w, c + down * l * 0.6 + w, c + down * l, col)
			"carvalho":
				var l := rng.randf_range(0.07, 0.12)
				var w := wide * l * 0.36
				k.tri(c, c + down * l * 0.35 + w, c + down * l * 0.55 + d * 0.01, col)
				k.tri(c, c + down * l * 0.55 + d * 0.01, c + down * l * 0.35 - w, col)
				k.tri(c + down * l * 0.45, c + down * l * 0.75 + w * 0.9, c + down * l, col.darkened(0.08))
				k.tri(c + down * l * 0.45, c + down * l, c + down * l * 0.75 - w * 0.9, col.darkened(0.08))
			_:
				var l := rng.randf_range(0.06, 0.11)
				var w := wide * l * 0.28
				k.tri(c, c + down * l * 0.5 + w + d * 0.008, c + down * l, col)
				k.tri(c, c + down * l, c + down * l * 0.5 - w + d * 0.008, col.darkened(0.1))
