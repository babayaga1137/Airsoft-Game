class_name Kit
extends RefCounted
## Modelos simples montados por código. Cada Kit vira uma malha só (um desenho por peça).
## Frente = -Z, metros.

const BLACK := Color("34373a")
const CLOTH := Color(1, 1, 1, 0)       ## alfa 0: recebe a estampa da roupa (Wear.mat)
const CLOTH2 := Color(0.72, 0.72, 0.72, 0)
const STEEL := Color("565b60")
const OLIVE := Color("55583a")
const TAN := Color("8a7752")
const WOOD := Color("7a4526")          ## madeira laminada da Dragunov e da PKM
const WOOD2 := Color("5e331b")
const FDE := Color("9a8360")           ## carcaça da SRS
const TIP := Color("ff6a13")          ## ponta laranja, exigida em réplicas no Brasil
static var _mat: StandardMaterial3D

## Vértices, normais e cores. SurfaceTool gastava umas 5 vezes mais memória, e num mapa grande faltaria no navegador.
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
static var _paint := {}               ## cor de fábrica -> pintura, enquanto uma arma é montada
var paint := {}

func _init() -> void:
	paint = _paint

static func mat() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.75
	return _mat

func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	if not paint.is_empty():
		col = paint.get(col, col)
	col = Color(pow(col.r, 1.4), pow(col.g, 1.4), pow(col.b, 1.4), col.a)
	_v.push_back(a)
	_v.push_back(b)
	_v.push_back(c)
	for i in 3:
		_n.push_back(n)
		_c.push_back(col)

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	tri(a, b, c, col)
	tri(a, c, d, col)

func box(size: Vector3, pos: Vector3, col: Color, b := Basis()) -> Kit:
	var h := size * 0.5
	for f in [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.BACK, Vector3.RIGHT, Vector3.UP]]:
		for s: float in [1.0, -1.0]:
			var n: Vector3 = f[0] * h * s
			var u: Vector3 = f[1] * h
			var w: Vector3 = f[2] * h * s
			quad(pos + b * (n - u - w), pos + b * (n - u + w), pos + b * (n + u + w), pos + b * (n + u - w), col)
	return self

## Tronco de cone ao longo de `axis`, com tampas.
func cyl(r0: float, r1: float, from: Vector3, to: Vector3, col: Color, seg := 10) -> Kit:
	var ax := (to - from).normalized()
	var x := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var y := ax.cross(x)
	for i in seg:
		var a := i * TAU / seg
		var b := (i + 1) * TAU / seg
		var da := x * cos(a) + y * sin(a)
		var db := x * cos(b) + y * sin(b)
		quad(from + da * r0, to + da * r1, to + db * r1, from + db * r0, col)
		tri(from, from + da * r0, from + db * r0, col)
		tri(to, to + db * r1, to + da * r1, col)
	return self

## Aro voltado para o atirador.
func ring(r0: float, r1: float, depth: float, c: Vector3, col: Color, seg := 20) -> Kit:
	for i in seg:
		var a := i * TAU / seg
		var b := (i + 1) * TAU / seg
		var u := Vector3(cos(a), sin(a), 0)
		var v := Vector3(cos(b), sin(b), 0)
		var f := Vector3(0, 0, depth * 0.5)
		quad(c + u * r0 + f, c + v * r0 + f, c + v * r1 + f, c + u * r1 + f, col)
		quad(c + u * r1 - f, c + v * r1 - f, c + v * r0 - f, c + u * r0 - f, col)
		quad(c + u * r1 + f, c + v * r1 + f, c + v * r1 - f, c + u * r1 - f, col)
		quad(c + u * r0 - f, c + v * r0 - f, c + v * r0 + f, c + u * r0 + f, col)
	return self

## Silhueta lateral (z, y) com espessura `w`.
func prof(pts: Array, w: float, col: Color, x := 0.0) -> Kit:
	var p := PackedVector2Array()
	for q in pts:
		p.append(Vector2(q[0], q[1]))
	if Geometry2D.is_polygon_clockwise(p):
		p.reverse()
	var idx := Geometry2D.triangulate_polygon(p)
	var at := func(i: int, s: float) -> Vector3: return Vector3(x + s * w * 0.5, p[i].y, p[i].x)
	for i in range(0, idx.size(), 3):
		tri(at.call(idx[i], 1.0), at.call(idx[i + 1], 1.0), at.call(idx[i + 2], 1.0), col)
		tri(at.call(idx[i], -1.0), at.call(idx[i + 2], -1.0), at.call(idx[i + 1], -1.0), col)
	for i in p.size():
		var j := (i + 1) % p.size()
		quad(at.call(i, 1.0), at.call(i, -1.0), at.call(j, -1.0), at.call(j, 1.0), col)
	return self

func node(parent: Node3D = null, nm := "", shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	if not _v.is_empty():
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _v
		a[Mesh.ARRAY_NORMAL] = _n
		a[Mesh.ARRAY_COLOR] = _c
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mi.mesh = mesh
	_v = PackedVector3Array()            # já estão na malha: cada Kit vira uma só vez
	_n = PackedVector3Array()
	_c = PackedColorArray()
	mi.material_override = mat()
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if nm != "":
		mi.name = nm
	if parent:
		parent.add_child(mi)
	return mi

# ---------- armas ----------
## Nó com a arma; filhos "mag", "bolt", "slide" e "lid" são móveis (Recarga). Origem no gatilho.
## look: peças escolhidas (Parts); vazio é a de fábrica.
static func gun(cls: String, shadow := true, look := {}) -> Node3D:
	var n := Node3D.new()
	look = Parts.stock(cls) if look.is_empty() else look
	_paint = _colors(look.tinta)
	match cls:
		"assault": _m4(n, shadow, look)
		"smg": _mp5(n, shadow, look)
		"dmr": _sr25(n, shadow, look)
		"svd": _svd(n, shadow, look)
		"pkm": _pkm(n, shadow)
		"srs": _srs(n, shadow, look)
		"support": _m249(n, shadow)
		"pistol": _pistol(n, shadow, look)
		_: _m24(n, shadow, look)
	_paint = {}
	return n

## Pintura: cada peça de plástico ou alumínio recebe a cor, mais clara ou mais escura como era. Aço, ponta laranja e miras ficam.
static func _colors(id: String) -> Dictionary:
	var to: Color = {"preto": Color("34373a"), "tan": TAN, "verde": Color("5a5f40"), "cinza": Color("767c80")}.get(id, Color.BLACK)
	var o := {}
	if id == "fabrica":
		return o
	for c: Color in [BLACK, Color("2d3033"), Color("303336"), Color("2f3234"), Color("3b3f42"), Color("4a4d50")]:
		o[c] = to * (1.0 + (c.v - BLACK.v) * 1.5)
		o[c].a = 1.0
	for c: Color in [OLIVE, WOOD, FDE]:
		o[c] = to
	o[WOOD2] = to.darkened(0.25)
	o[Color("454830")] = to.darkened(0.15)
	return o

## Miras, sem a pintura da arma. `add` é o que passa do lugar de fábrica em altura.
static func _optic(k: Kit, w: String, look: Dictionary) -> void:
	var keep := k.paint
	k.paint = {}
	var s := Parts.sight(w, look)
	var up := Parts.rise(w, look)
	var top: float = Parts.GUNS[w].get("rail", 0.0)
	match look.mira:
		"holo": _holo(k, s[1] - 0.024, up, top)
		"dot": _dot(k, s[0], s[1], top)
		"ferro": _irons(k, w, s)
		"lpvo", "luneta4", "luneta9", "luneta10":
			var q: Dictionary = Parts.SIGHTS[look.mira]
			_scope(k, s[0], s[1] - 0.08 - q.len, s[1] - 0.08, q.r, look.mira == "lpvo")
	k.paint = keep

## Holográfica: janela retangular com capa e corpo da bateria.
static func _holo(k: Kit, z: float, up: float, top: float) -> void:
	k.box(Vector3(0.034, 0.016, 0.092), Vector3(0, 0.056 + up, z - 0.005), BLACK)
	if up > 0.0:
		k.box(Vector3(0.026, up + 0.004, 0.07), Vector3(0, top + up * 0.5, z - 0.005), Color("3f4346"))
	k.prof([[z - 0.055, 0.064 + up], [z - 0.055, 0.078 + up], [z - 0.03, 0.078 + up], [z - 0.022, 0.064 + up]], 0.030, Color("3f4346"))
	for x in [-0.0215, 0.0215]:
		k.prof([[z - 0.018, 0.05 + up], [z - 0.018, 0.098 + up], [z + 0.022, 0.108 + up], [z + 0.026, 0.108 + up], [z + 0.026, 0.05 + up]], 0.003, BLACK, x)
	k.box(Vector3(0.046, 0.003, 0.012), Vector3(0, 0.107 + up, z + 0.021), BLACK)
	k.box(Vector3(0.046, 0.003, 0.034), Vector3(0, 0.1025 + up, z), BLACK, Basis(Vector3.RIGHT, -0.25))
	for x in [-0.010, 0.010]:
		k.box(Vector3(0.010, 0.005, 0.002), Vector3(x, 0.0565 + up, z + 0.0415), STEEL)

## Red dot de tubo curto; z é a borda de trás.
static func _dot(k: Kit, y: float, z: float, top: float) -> void:
	k.ring(0.0125, 0.0155, 0.044, Vector3(0, y, z - 0.022), BLACK, 28)
	k.ring(0.0125, 0.0168, 0.006, Vector3(0, y, z - 0.003), Color("3f4346"), 28)
	k.ring(0.0125, 0.0168, 0.006, Vector3(0, y, z - 0.041), Color("3f4346"), 28)
	k.cyl(0.008, 0.008, Vector3(0.013, y, z - 0.022), Vector3(0.024, y, z - 0.022), BLACK, 12)
	k.box(Vector3(0.018, y - 0.0145 - top, 0.034), Vector3(0, (y - 0.0145 + top) * 0.5, z - 0.022), BLACK)
	k.box(Vector3(0.026, 0.008, 0.038), Vector3(0, top + 0.003, z - 0.022), Color("3f4346"))
	k.box(Vector3(0.008, 0.006, 0.012), Vector3(0.016, top + 0.003, z - 0.022), STEEL)

## Alça com furo e massa com abas, sobre o trilho.
static func _irons(k: Kit, w: String, s: Array) -> void:
	var top: float = Parts.GUNS[w].rail
	var front := -0.298 if w == "smg" else -0.31
	k.box(Vector3(0.026, 0.010, 0.022), Vector3(0, top + 0.004, s[1]), BLACK)
	k.box(Vector3(0.012, s[0] - 0.008 - top, 0.006), Vector3(0, (s[0] - 0.008 + top) * 0.5, s[1]), BLACK)
	k.ring(0.0052, 0.0092, 0.005, Vector3(0, s[0], s[1]), BLACK, 24)
	k.box(Vector3(0.022, 0.012, 0.022), Vector3(0, top + 0.004, front), BLACK)
	_front(k, top + 0.010, s[0], front, 0.012)

## Janela pequena no ferrolho da pistola.
static func _mini(k: Kit, y: float, z: float) -> void:
	var keep := k.paint
	k.paint = {}
	k.box(Vector3(0.024, 0.009, 0.040), Vector3(0, 0.0265, z - 0.012), BLACK)
	for x in [-0.0135, 0.0135]:
		k.box(Vector3(0.0022, 0.022, 0.008), Vector3(x, y - 0.001, z), BLACK)
	k.box(Vector3(0.0292, 0.0022, 0.008), Vector3(0, y + 0.0105, z), BLACK)
	k.paint = keep

static func muzzle_z(cls: String) -> float:
	return {"assault": -0.52, "smg": -0.37, "svd": -0.86, "pkm": -0.82, "srs": -0.52, "dmr": -0.74, "support": -0.72, "sniper": -0.80, "pistol": -0.17}[cls]

## Altura do eixo do cano no modelo.
const BORE := {"assault": 0.018, "smg": 0.014, "svd": 0.016, "pkm": 0.03, "srs": 0.02, "dmr": 0.018, "support": 0.03, "sniper": 0.025, "pistol": 0.011}

## Massa de mira com abas de proteção; a ponta fica na altura `y1`.
static func _front(k: Kit, y0: float, y1: float, z: float, wing: float) -> void:
	k.box(Vector3(0.0034, y1 - y0, 0.004), Vector3(0, (y0 + y1) * 0.5, z), BLACK)
	k.box(Vector3(wing * 2.0 + 0.004, 0.006, 0.014), Vector3(0, y0, z), BLACK)
	for x in [-wing, wing]:
		k.box(Vector3(0.003, y1 - y0 + 0.007, 0.012), Vector3(x, (y0 + y1) * 0.5 + 0.0035, z), BLACK)


static func _grip(k: Kit, col: Color) -> void:
	k.prof([[0.015, -0.03], [0.05, -0.03], [0.085, -0.125], [0.045, -0.13], [0.01, -0.05]], 0.026, col)
	k.prof([[0.015, -0.032], [-0.055, -0.032], [-0.05, -0.062], [0.012, -0.064], [0.012, -0.057], [-0.044, -0.056], [-0.047, -0.038], [0.015, -0.038]], 0.01, col)
	k.box(Vector3(0.006, 0.02, 0.006), Vector3(0, -0.043, -0.012), STEEL)

static func _scope(k: Kit, y: float, z0: float, z1: float, r := 0.017, straight := false) -> void:
	k.cyl(r, r, Vector3(0, y, z0), Vector3(0, y, z1), BLACK, 28)
	var o := 1.0 if straight else 1.6      # LPVO: tubo reto, sem a campânula da frente
	k.cyl(r, r * o, Vector3(0, y, z0 + 0.0), Vector3(0, y, z0 - 0.05), BLACK, 28)
	k.cyl(r * o, r * o, Vector3(0, y, z0 - 0.05), Vector3(0, y, z0 - 0.10), BLACK, 28)
	k.cyl(r, r * 1.55, Vector3(0, y, z1), Vector3(0, y, z1 + 0.04), BLACK, 28)
	k.cyl(r * 1.55, r * 1.55, Vector3(0, y, z1 + 0.04), Vector3(0, y, z1 + 0.08), BLACK, 28)
	k.cyl(r * (o - 0.15), r * (o - 0.15), Vector3(0, y, z0 - 0.1005), Vector3(0, y, z0 - 0.101), Color("2d5a7a"), 28)
	var m := (z0 + z1) * 0.5
	k.cyl(0.011, 0.011, Vector3(0, y, m), Vector3(0, y + r + 0.016, m), BLACK, 8)
	k.cyl(0.011, 0.011, Vector3(0, y, m), Vector3(r + 0.016, y, m), BLACK, 8)
	for z in [z0 + 0.02, z1 - 0.02]:
		k.box(Vector3(0.03, y - 0.035, 0.022), Vector3(0, (y + 0.035) * 0.5, z), STEEL)

static func _rail(k: Kit, z0: float, z1: float, y: float) -> void:
	k.box(Vector3(0.02, 0.006, z1 - z0), Vector3(0, y, (z0 + z1) * 0.5), BLACK)
	var z := z0 + 0.006
	while z < z1:
		k.box(Vector3(0.021, 0.004, 0.006), Vector3(0, y + 0.005, z), STEEL)
		z += 0.013

static func _ar(k: Kit, long: bool) -> void:
	var l := 0.045 if long else 0.0         # SR-25: receptor maior
	k.prof([[0.10, 0.03], [0.10, -0.005], [0.05, -0.032], [-0.045, -0.032], [-0.05, -0.06], [-0.115 - l, -0.055], [-0.115 - l, 0.0], [-0.12 - l, 0.03]], 0.028, BLACK)
	k.prof([[0.10, 0.005], [0.10, 0.042], [-0.12 - l, 0.042], [-0.12 - l, 0.002]], 0.034, Color("2d3033"))
	k.box(Vector3(0.002, 0.016, 0.055), Vector3(0.018, 0.022, -0.045), STEEL)            # janela de ejeção
	k.cyl(0.007, 0.007, Vector3(0.015, 0.024, 0.045), Vector3(0.03, 0.028, 0.06), BLACK, 8)  # forward assist
	if not long:                                                                          # alavanca de manejo; na SR-25 é móvel
		_handle(k)
	k.box(Vector3(0.004, 0.012, 0.02), Vector3(0.016, -0.02, 0.03), STEEL)
	_grip(k, BLACK)

static func _handle(k: Kit) -> void:
	k.box(Vector3(0.045, 0.006, 0.016), Vector3(0, 0.039, 0.10), STEEL)

static func _m4(n: Node3D, sh: bool, look: Dictionary) -> void:
	var k := Kit.new()
	_ar(k, false)
	_rail(k, -0.12, 0.09, 0.044)
	# guarda-mão quadrado com trilhos
	k.box(Vector3(0.046, 0.046, 0.17), Vector3(0, 0.018, -0.205), Color("303336"))
	_rail(k, -0.29, -0.12, 0.044)
	for x in [-0.025, 0.025]:
		k.box(Vector3(0.006, 0.018, 0.165), Vector3(x, 0.018, -0.205), BLACK)
	match look.punho:                                                                     # punho frontal
		"vertical": k.prof([[-0.16, -0.006], [-0.185, -0.006], [-0.195, -0.085], [-0.168, -0.085]], 0.024, BLACK)
		"angular": k.prof([[-0.135, -0.004], [-0.262, -0.004], [-0.255, -0.016], [-0.205, -0.030], [-0.172, -0.048], [-0.158, -0.046]], 0.024, BLACK)
	k.prof([[-0.295, 0.052], [-0.325, 0.052], [-0.33, 0.02], [-0.295, 0.0]], 0.016, BLACK)  # base da massa
	k.cyl(0.009, 0.0085, Vector3(0, 0.018, -0.28), Vector3(0, 0.018, -0.47), STEEL)
	k.cyl(0.0115, 0.0115, Vector3(0, 0.018, -0.465), Vector3(0, 0.018, -0.50), BLACK)
	k.cyl(0.0117, 0.0117, Vector3(0, 0.018, -0.50), Vector3(0, 0.018, -0.52), TIP)
	# tubo e coronha retrátil
	k.cyl(0.015, 0.015, Vector3(0, 0.018, 0.10), Vector3(0, 0.018, 0.24), BLACK)
	k.prof([[0.16, 0.038], [0.30, 0.04], [0.30, -0.10], [0.28, -0.10], [0.245, -0.012], [0.16, -0.008]], 0.034, BLACK)
	_optic(k, "assault", look)
	if look.mira != "ferro":
		k.box(Vector3(0.02, 0.008, 0.03), Vector3(0, 0.05, -0.31), BLACK)      # massa rebatida
	k.node(n, "", sh)
	var m := Kit.new()
	if Parts.has_drum(look):
		_drum(m, -0.055, -0.11, 0.022)
	else:
		m.prof([[-0.055, -0.005], [-0.11, -0.005], [-0.118, -0.12], [-0.135, -0.195], [-0.083, -0.21], [-0.062, -0.12]], 0.022, Color("4a4d50"))
	m.node(n, "mag", sh)

## Drum mag: pescoço no poço do carregador (z de `a` a `b`) e tambor deitado no eixo do cano, com nervuras e tampa.
static func _drum(k: Kit, a: float, b: float, w: float) -> void:
	var body := Color("3b3f42")
	var z := (a + b) * 0.5 - 0.008
	var c := Vector3(0, -0.146, z)
	k.prof([[a, -0.005], [b, -0.005], [z - 0.026, -0.10], [z + 0.026, -0.10]], w, Color("4a4d50"))
	k.cyl(0.062, 0.062, c + Vector3(0, 0, 0.032), c - Vector3(0, 0, 0.032), body, 24)
	k.cyl(0.056, 0.050, c + Vector3(0, 0, 0.032), c + Vector3(0, 0, 0.037), Color("4a4d50"), 24)
	k.cyl(0.056, 0.050, c - Vector3(0, 0, 0.032), c - Vector3(0, 0, 0.037), Color("4a4d50"), 24)
	k.cyl(0.012, 0.012, c + Vector3(0, 0, 0.036), c + Vector3(0, 0, 0.041), STEEL, 12)
	for i in 12:
		var t := Basis(Vector3.BACK, i * TAU / 12.0)
		k.box(Vector3(0.008, 0.003, 0.058), c + t * Vector3(0, 0.0625, 0), BLACK, t)

static func _mp5(n: Node3D, sh: bool, look: Dictionary) -> void:
	var k := Kit.new()
	var dark := Color("2d3033")
	k.prof([[0.105, 0.040], [0.105, -0.002], [-0.125, -0.006], [-0.135, 0.004], [-0.135, 0.040]], 0.032, dark)      # receptor estampado
	k.prof([[0.095, 0.0], [0.095, -0.016], [0.05, -0.032], [-0.045, -0.032], [-0.05, -0.006]], 0.030, BLACK)          # punho e gatilho
	k.prof([[-0.060, 0.0], [-0.066, -0.046], [-0.112, -0.046], [-0.114, 0.0]], 0.028, dark)                           # poço do carregador
	k.box(Vector3(0.002, 0.014, 0.046), Vector3(0.0165, 0.022, -0.055), STEEL)                                        # janela de ejeção
	for x in [-0.0165, 0.0165]:
		k.box(Vector3(0.002, 0.004, 0.20), Vector3(x, 0.008, -0.01), BLACK)                                            # friso
	k.box(Vector3(0.004, 0.012, 0.022), Vector3(-0.017, -0.018, 0.035), STEEL)                                        # seletor
	_grip(k, BLACK)
	k.prof([[-0.135, 0.030], [-0.135, -0.014], [-0.160, -0.022], [-0.285, -0.016], [-0.290, 0.030]], 0.046, Color("3b3f42"))      # guarda-mão
	for i in 5:
		k.box(Vector3(0.048, 0.016, 0.006), Vector3(0, 0.002, -0.175 - i * 0.022), BLACK)
	k.cyl(0.0125, 0.0125, Vector3(0, 0.037, -0.13), Vector3(0, 0.037, -0.305), dark, 12)                              # tubo da alavanca
	_rail(k, -0.16, 0.09, 0.044)
	k.box(Vector3(0.022, 0.046, 0.020), Vector3(0, 0.022, -0.298), BLACK)                                             # torre da massa, com o aro que a marca
	if look.mira != "ferro":
		k.ring(0.0090, 0.0125, 0.014, Vector3(0, 0.054, -0.298), BLACK, 20)
		k.box(Vector3(0.0026, 0.012, 0.003), Vector3(0, 0.048, -0.298), BLACK)
	k.cyl(0.0085, 0.0085, Vector3(0, 0.014, -0.28), Vector3(0, 0.014, -0.35), STEEL)
	k.cyl(0.0105, 0.0105, Vector3(0, 0.014, -0.325), Vector3(0, 0.014, -0.35), BLACK)
	k.cyl(0.0107, 0.0107, Vector3(0, 0.014, -0.35), Vector3(0, 0.014, -0.37), TIP)
	# coronha retrátil: duas hastes e a soleira
	k.box(Vector3(0.036, 0.046, 0.022), Vector3(0, 0.018, 0.112), BLACK)
	for x in [-0.0165, 0.0165]:
		k.box(Vector3(0.005, 0.011, 0.17), Vector3(x, 0.020, 0.20), STEEL)
	k.prof([[0.275, 0.036], [0.298, 0.036], [0.298, -0.085], [0.284, -0.085]], 0.034, BLACK)
	_optic(k, "smg", look)
	k.node(n, "", sh)
	var m := Kit.new()
	if Parts.has_drum(look):
		_drum(m, -0.066, -0.108, 0.020)
	else:
		m.prof([[-0.068, -0.005], [-0.106, -0.005], [-0.107, -0.065], [-0.111, -0.105], [-0.118, -0.145], [-0.128, -0.185], [-0.134, -0.203], [-0.098, -0.214], [-0.091, -0.193], [-0.081, -0.150], [-0.074, -0.108], [-0.070, -0.065]], 0.020, Color("4a4d50"))
	m.node(n, "mag", sh)
	var c := Kit.new()                                                                       # alavanca de manejo, à esquerda
	c.cyl(0.0045, 0.0045, Vector3(-0.008, 0.037, -0.275), Vector3(-0.034, 0.039, -0.275), STEEL, 8)
	c.cyl(0.0065, 0.0055, Vector3(-0.026, 0.0385, -0.275), Vector3(-0.042, 0.040, -0.275), BLACK, 8)
	c.node(n, "slide", sh)

static func _sr25(n: Node3D, sh: bool, look: Dictionary) -> void:
	var k := Kit.new()
	_ar(k, true)
	_rail(k, -0.42, 0.09, 0.044)
	k.cyl(0.027, 0.027, Vector3(0, 0.016, -0.165), Vector3(0, 0.016, -0.42), Color("303336"), 12)
	for i in 6:
		k.box(Vector3(0.056, 0.008, 0.022), Vector3(0, 0.016, -0.20 - i * 0.036), BLACK)
	k.cyl(0.0115, 0.010, Vector3(0, 0.018, -0.42), Vector3(0, 0.018, -0.69), STEEL)
	k.box(Vector3(0.018, 0.034, 0.03), Vector3(0, 0.03, -0.45), BLACK)
	k.cyl(0.0125, 0.0125, Vector3(0, 0.018, -0.67), Vector3(0, 0.018, -0.72), BLACK)
	k.cyl(0.0127, 0.0127, Vector3(0, 0.018, -0.72), Vector3(0, 0.018, -0.74), TIP)
	# coronha fixa
	k.prof([[0.10, 0.036], [0.36, 0.03], [0.365, -0.10], [0.345, -0.105], [0.22, -0.035], [0.10, -0.01]], 0.036, BLACK)
	k.box(Vector3(0.03, 0.018, 0.11), Vector3(0, 0.042, 0.22), BLACK)
	# bipé dobrado
	for x in [-0.018, 0.018]:
		k.cyl(0.005, 0.005, Vector3(x, -0.016, -0.40), Vector3(x, -0.022, -0.20), STEEL, 6)
	_optic(k, "dmr", look)
	k.node(n, "", sh)
	var m := Kit.new()
	m.prof([[-0.055, -0.005], [-0.145, -0.005], [-0.15, -0.165], [-0.062, -0.17]], 0.026, Color("4a4d50"))
	m.node(n, "mag", sh)
	var c := Kit.new()
	_handle(c)
	c.box(Vector3(0.012, 0.005, 0.10), Vector3(0, 0.0385, 0.05), STEEL)                   # haste, escondida no receptor
	c.node(n, "slide", sh)

const LID_AT := Vector3(0, 0.046, -0.215)      ## dobradiça da tampa da M249
static func _m249(n: Node3D, sh: bool) -> void:
	var k := Kit.new()
	k.box(Vector3(0.046, 0.075, 0.38), Vector3(0, 0.005, -0.06), Color("2f3234"))           # receptor
	k.box(Vector3(0.07, 0.012, 0.07), Vector3(-0.012, 0.03, -0.13), STEEL)                  # bandeja
	_grip(k, BLACK)
	k.prof([[-0.25, 0.03], [-0.25, -0.035], [-0.41, -0.028], [-0.43, 0.02]], 0.052, OLIVE)      # guarda-mão
	k.cyl(0.012, 0.011, Vector3(0, 0.03, -0.25), Vector3(0, 0.03, -0.66), STEEL)
	k.cyl(0.008, 0.008, Vector3(0, -0.004, -0.41), Vector3(0, -0.004, -0.52), STEEL, 8)      # tubo de gás
	k.box(Vector3(0.016, 0.05, 0.022), Vector3(0, 0.013, -0.52), BLACK)
	k.prof([[-0.60, 0.035], [-0.605, 0.085], [-0.62, 0.085], [-0.63, 0.035]], 0.014, BLACK)     # base da massa
	_front(k, 0.083, 0.112, -0.612, 0.012)
	k.cyl(0.015, 0.015, Vector3(0, 0.03, -0.64), Vector3(0, 0.03, -0.695), BLACK)
	k.cyl(0.0152, 0.0152, Vector3(0, 0.03, -0.695), Vector3(0, 0.03, -0.72), TIP)
	# alça de transporte
	k.box(Vector3(0.045, 0.012, 0.012), Vector3(0.03, 0.036, -0.29), BLACK)
	k.cyl(0.012, 0.012, Vector3(0.056, 0.036, -0.27), Vector3(0.056, 0.036, -0.38), BLACK, 8)
	# coronha
	k.prof([[0.13, 0.035], [0.36, 0.03], [0.37, -0.09], [0.34, -0.095], [0.27, -0.03], [0.13, -0.03]], 0.04, BLACK)
	# bipé
	for s in [-1.0, 1.0]:
		k.cyl(0.006, 0.005, Vector3(s * 0.01, -0.02, -0.47), Vector3(s * 0.03, -0.035, -0.26), STEEL, 6)
	k.node(n, "", sh)
	# tampa de alimentação com a alça de mira; gira na dobradiça da frente
	var t := Kit.new()
	t.prof([[0.305, -0.003], [0.305, 0.014], [0.115, 0.029], [0.015, 0.024], [-0.005, -0.003]], 0.05, BLACK)
	t.box(Vector3(0.028, 0.03, 0.03), Vector3(0, 0.029, 0.265), BLACK)
	t.ring(0.0085, 0.012, 0.006, Vector3(0, 0.066, 0.265), BLACK)
	t.box(Vector3(0.010, 0.012, 0.01), Vector3(0, 0.049, 0.265), BLACK)
	t.node(n, "lid", sh).position = LID_AT
	var c := Kit.new()                                                                      # alavanca do ferrolho, à direita
	c.box(Vector3(0.026, 0.010, 0.014), Vector3(0.034, 0.008, -0.02), STEEL)
	c.node(n, "slide", sh)
	var m := Kit.new()
	m.box(Vector3(0.09, 0.13, 0.15), Vector3(-0.012, -0.10, -0.135), OLIVE)
	m.box(Vector3(0.094, 0.012, 0.154), Vector3(-0.012, -0.04, -0.135), Color("454830"))
	for i in 5:
		m.cyl(0.006, 0.006, Vector3(-0.045 - 0.004 * i, -0.03 + i * 0.013, -0.15), Vector3(-0.045 - 0.004 * i, -0.03 + i * 0.013, -0.10), Color("b9924a"), 6)
	m.node(n, "mag", sh)

static func _m24(n: Node3D, sh: bool, look: Dictionary) -> void:
	var k := Kit.new()
	# coronha inteiriça
	k.prof([[-0.40, 0.012], [-0.41, -0.012], [-0.38, -0.028], [-0.12, -0.034], [-0.05, -0.036], [0.02, -0.034], [0.05, -0.05], [0.075, -0.115],
		[0.115, -0.11], [0.12, -0.05], [0.17, -0.045], [0.40, -0.10], [0.42, -0.095], [0.415, 0.022], [0.20, 0.018], [0.13, 0.0], [0.09, 0.012]], 0.044, OLIVE)
	k.box(Vector3(0.036, 0.13, 0.016), Vector3(0, -0.038, 0.424), BLACK)
	k.prof([[0.02, -0.034], [-0.06, -0.034], [-0.055, -0.06], [0.015, -0.062], [0.015, -0.055], [-0.048, -0.054], [-0.05, -0.04], [0.02, -0.04]], 0.01, BLACK)
	k.box(Vector3(0.006, 0.018, 0.006), Vector3(0, -0.044, -0.015), STEEL)
	k.cyl(0.0165, 0.0165, Vector3(0, 0.025, 0.09), Vector3(0, 0.025, -0.16), STEEL, 12)
	k.cyl(0.015, 0.0105, Vector3(0, 0.025, -0.16), Vector3(0, 0.025, -0.78), Color("33373a"), 12)
	k.cyl(0.0108, 0.0108, Vector3(0, 0.025, -0.78), Vector3(0, 0.025, -0.80), TIP, 12)
	k.box(Vector3(0.028, 0.012, 0.09), Vector3(0, -0.04, -0.10), BLACK)
	for x in [-0.02, 0.02]:
		k.cyl(0.005, 0.005, Vector3(x, -0.034, -0.37), Vector3(x, -0.045, -0.17), STEEL, 6)
	_optic(k, "sniper", look)
	k.node(n, "", sh)
	var b := Kit.new()
	b.cyl(0.009, 0.009, Vector3(0, 0.025, 0.05), Vector3(0, 0.025, 0.125), Color("8d9296"), 10)
	b.cyl(0.005, 0.005, Vector3(0.012, 0.022, 0.065), Vector3(0.05, 0.0, 0.075), Color("8d9296"), 8)
	b.cyl(0.010, 0.010, Vector3(0.046, 0.002, 0.074), Vector3(0.062, -0.007, 0.078), BLACK, 8)
	b.node(n, "bolt", sh)
	var m := Kit.new()
	m.box(Vector3(0.024, 0.05, 0.06), Vector3(0, -0.055, -0.10), BLACK)
	m.node(n, "mag", sh)

## Dragunov (SVD): guarda-mão de madeira com frestas, carregador curto, coronha vazada que serve de punho, cano fino e longo.
static func _svd(n: Node3D, sh: bool, look: Dictionary) -> void:
	var k := Kit.new()
	var dark := Color("2d3033")
	k.prof([[0.075, 0.036], [0.085, 0.012], [0.07, -0.028], [-0.19, -0.028], [-0.19, 0.030], [-0.13, 0.042]], 0.034, dark)            # receptor
	k.prof([[0.075, 0.034], [0.06, 0.048], [-0.12, 0.050], [-0.135, 0.040]], 0.028, BLACK)                                            # tampa estampada
	for i in 5:
		k.box(Vector3(0.030, 0.003, 0.006), Vector3(0, 0.050, 0.03 - i * 0.032), dark)
	k.box(Vector3(0.002, 0.014, 0.075), Vector3(0.018, 0.022, -0.085), STEEL)                                                       # janela de ejeção
	k.box(Vector3(0.006, 0.026, 0.11), Vector3(-0.020, 0.006, -0.03), BLACK)                                                         # trilho lateral
	k.prof([[0.02, 0.012], [0.02, 0.052], [-0.08, 0.052], [-0.08, 0.012]], 0.005, BLACK, -0.024)                                     # suporte da luneta
	k.box(Vector3(0.040, 0.008, 0.10), Vector3(-0.006, 0.054, -0.03), BLACK)
	k.prof([[0.03, -0.028], [-0.06, -0.028], [-0.055, -0.060], [0.020, -0.062], [0.024, -0.054], [-0.046, -0.053], [-0.050, -0.034], [0.03, -0.034]], 0.010, BLACK)
	k.box(Vector3(0.006, 0.020, 0.006), Vector3(0, -0.042, -0.012), STEEL)
	k.prof([[-0.185, 0.046], [-0.185, -0.026], [-0.30, -0.022], [-0.485, -0.008], [-0.485, 0.042], [-0.40, 0.050]], 0.044, WOOD)      # guarda-mão
	for i in 6:
		for x in [-0.0222, 0.0222]:
			k.box(Vector3(0.001, 0.009, 0.026), Vector3(x, 0.022, -0.235 - i * 0.040), WOOD2, Basis(Vector3.RIGHT, 0.35))
	k.box(Vector3(0.046, 0.058, 0.010), Vector3(0, 0.016, -0.489), STEEL)
	k.cyl(0.0095, 0.0085, Vector3(0, 0.016, -0.48), Vector3(0, 0.016, -0.79), STEEL, 12)
	k.cyl(0.0060, 0.0060, Vector3(0, 0.036, -0.49), Vector3(0, 0.036, -0.575), STEEL, 8)                                            # gás
	k.box(Vector3(0.018, 0.036, 0.030), Vector3(0, 0.027, -0.575), BLACK)
	k.box(Vector3(0.016, 0.026, 0.026), Vector3(0, 0.026, -0.755), BLACK)                                                            # base da massa
	_front(k, 0.040, 0.062, -0.755, 0.009)
	k.cyl(0.0115, 0.0115, Vector3(0, 0.016, -0.775), Vector3(0, 0.016, -0.835), BLACK, 12)                                           # quebra-chamas com fendas
	for i in 5:
		var t := Basis(Vector3.BACK, i * TAU / 5.0)
		k.box(Vector3(0.003, 0.002, 0.040), Vector3(0, 0.016, -0.805) + t * Vector3(0, 0.0115, 0), STEEL, t)
	k.cyl(0.0117, 0.0117, Vector3(0, 0.016, -0.835), Vector3(0, 0.016, -0.86), TIP, 12)
	# coronha vazada: punho, barra de cima, barra de baixo e soleira
	k.prof([[0.028, -0.026], [0.078, -0.026], [0.112, -0.112], [0.100, -0.130], [0.066, -0.128], [0.034, -0.060]], 0.030, WOOD)
	k.prof([[0.070, 0.026], [0.335, 0.012], [0.335, -0.020], [0.20, -0.018], [0.070, -0.030]], 0.032, WOOD)
	k.prof([[0.285, 0.0], [0.335, 0.0], [0.340, -0.120], [0.275, -0.112]], 0.032, WOOD)
	k.prof([[0.085, -0.108], [0.085, -0.130], [0.30, -0.114], [0.30, -0.088]], 0.030, WOOD)
	k.prof([[0.15, 0.018], [0.28, 0.012], [0.27, 0.036], [0.17, 0.040]], 0.036, BLACK)                                               # apoio do rosto
	k.box(Vector3(0.034, 0.134, 0.008), Vector3(0, -0.053, 0.342), BLACK, Basis(Vector3.RIGHT, -0.03))
	_optic(k, "svd", look)
	k.node(n, "", sh)
	var m := Kit.new()
	m.prof([[-0.070, -0.010], [-0.168, -0.010], [-0.178, -0.118], [-0.082, -0.134]], 0.026, Color("4a4d50"))
	for i in 3:
		m.prof([[-0.086 - i * 0.026, -0.035], [-0.096 - i * 0.026, -0.035], [-0.104 - i * 0.026, -0.116], [-0.094 - i * 0.026, -0.118]], 0.029, BLACK)
	m.node(n, "mag", sh)
	var c := Kit.new()                                                                                                               # alavanca do ferrolho, à direita
	c.cyl(0.005, 0.0065, Vector3(0.014, 0.022, -0.060), Vector3(0.046, 0.022, -0.060), STEEL, 8)
	c.node(n, "slide", sh)

## PKM: receptor longo, tampa com nervuras, fita pela direita, caixa embaixo, cano fino, tubo de gás por baixo e coronha vazada.
static func _pkm(n: Node3D, sh: bool) -> void:
	var k := Kit.new()
	var dark := Color("2f3234")
	k.prof([[0.10, 0.040], [0.10, -0.030], [-0.30, -0.034], [-0.32, 0.0], [-0.30, 0.044]], 0.044, dark)
	k.box(Vector3(0.082, 0.012, 0.070), Vector3(0.018, 0.032, -0.14), STEEL)                                                          # bandeja, para a direita
	k.box(Vector3(0.002, 0.020, 0.06), Vector3(-0.023, 0.014, -0.13), STEEL)                                                         # ejeção, à esquerda
	_grip(k, BLACK)
	k.cyl(0.0115, 0.0095, Vector3(0, 0.03, -0.30), Vector3(0, 0.03, -0.74), STEEL, 12)
	k.cyl(0.0165, 0.0150, Vector3(0, 0.03, -0.30), Vector3(0, 0.03, -0.36), dark, 12)
	k.cyl(0.0105, 0.0105, Vector3(0, -0.004, -0.31), Vector3(0, -0.004, -0.56), STEEL, 10)                                           # tubo de gás
	k.box(Vector3(0.022, 0.056, 0.032), Vector3(0, 0.012, -0.555), BLACK)
	k.cyl(0.0125, 0.0125, Vector3(0, -0.004, -0.57), Vector3(0, -0.004, -0.60), BLACK, 8)                                            # regulador
	k.box(Vector3(0.016, 0.026, 0.024), Vector3(0, 0.046, -0.70), BLACK)
	_front(k, 0.062, 0.094, -0.70, 0.011)
	k.cyl(0.012, 0.0145, Vector3(0, 0.03, -0.73), Vector3(0, 0.03, -0.795), BLACK, 12)                                               # quebra-chamas curto
	k.cyl(0.0147, 0.0147, Vector3(0, 0.03, -0.795), Vector3(0, 0.03, -0.82), TIP, 12)
	# alça de transporte, à esquerda do cano
	k.box(Vector3(0.040, 0.008, 0.012), Vector3(-0.026, 0.044, -0.335), BLACK)
	k.cyl(0.011, 0.011, Vector3(-0.050, 0.050, -0.30), Vector3(-0.050, 0.050, -0.40), WOOD, 8)
	# coronha vazada de madeira
	k.prof([[0.10, 0.034], [0.365, 0.022], [0.365, -0.006], [0.10, -0.004]], 0.036, WOOD)
	k.prof([[0.10, -0.002], [0.145, -0.002], [0.165, -0.050], [0.10, -0.034]], 0.036, WOOD)
	k.prof([[0.125, -0.030], [0.165, -0.046], [0.33, -0.088], [0.33, -0.113], [0.135, -0.064]], 0.034, WOOD)
	k.prof([[0.315, 0.0], [0.365, 0.0], [0.375, -0.118], [0.325, -0.112]], 0.036, WOOD)
	k.box(Vector3(0.038, 0.142, 0.008), Vector3(0, -0.048, 0.373), BLACK, Basis(Vector3.RIGHT, -0.07))
	# bipé dobrado junto do tubo de gás, com as sapatas para trás
	for s in [-1.0, 1.0]:
		k.cyl(0.006, 0.006, Vector3(s * 0.010, -0.012, -0.55), Vector3(s * 0.026, -0.030, -0.30), STEEL, 6)
		k.box(Vector3(0.016, 0.006, 0.030), Vector3(s * 0.026, -0.033, -0.295), BLACK)
	k.node(n, "", sh)
	var t := Kit.new()                                                                                                               # tampa, com alça de mira e nervuras
	t.prof([[0.30, -0.003], [0.30, 0.018], [0.12, 0.026], [0.015, 0.022], [-0.010, -0.003]], 0.046, BLACK)
	for x in [-0.014, 0.0, 0.014]:
		t.box(Vector3(0.005, 0.004, 0.12), Vector3(x, 0.026, 0.085), dark, Basis(Vector3.RIGHT, -0.03))
	t.box(Vector3(0.026, 0.012, 0.050), Vector3(0, 0.028, 0.185), BLACK)
	t.box(Vector3(0.022, 0.016, 0.003), Vector3(0, 0.040, 0.208), BLACK)
	t.node(n, "lid", sh).position = LID_AT
	var c := Kit.new()
	c.box(Vector3(0.030, 0.010, 0.014), Vector3(0.036, -0.004, -0.06), STEEL)
	c.node(n, "slide", sh)
	var m := Kit.new()                                                                                                               # caixa 50% maior que a da M249
	m.box(Vector3(0.100, 0.150, 0.190), Vector3(0.006, -0.116, -0.150), OLIVE)
	m.box(Vector3(0.104, 0.012, 0.194), Vector3(0.006, -0.048, -0.150), Color("454830"))
	for z in [-0.20, -0.10]:
		m.box(Vector3(0.102, 0.13, 0.008), Vector3(0.006, -0.120, z), Color("454830"))
	for i in 6:
		m.cyl(0.0065, 0.0065, Vector3(0.054 + 0.003 * sin(i * 0.9), -0.038 + i * 0.013, -0.17), Vector3(0.054 + 0.003 * sin(i * 0.9), -0.038 + i * 0.013, -0.11), Color("b9924a"), 6)
	m.node(n, "mag", sh)

## SRS: bullpup de ferrolho; trilho inteiriço, guarda-mão oitavado, carregador e ferrolho atrás do punho.
static func _srs(n: Node3D, sh: bool, look: Dictionary) -> void:
	var k := Kit.new()
	k.prof([[-0.06, 0.040], [-0.06, -0.022], [-0.03, -0.032], [0.06, -0.032], [0.10, -0.050], [0.19, -0.050], [0.215, -0.078], [0.335, -0.100], [0.345, -0.095], [0.345, 0.022], [0.30, 0.034], [0.19, 0.040]], 0.046, FDE)
	k.prof([[0.20, 0.034], [0.325, 0.028], [0.315, 0.050], [0.215, 0.054]], 0.038, BLACK)                                            # apoio do rosto
	k.box(Vector3(0.042, 0.132, 0.020), Vector3(0, -0.036, 0.354), BLACK)                                                            # soleira
	k.cyl(0.009, 0.009, Vector3(0, -0.088, 0.29), Vector3(0, -0.118, 0.29), BLACK, 8)                                                # apoio traseiro
	for x in [-0.0235, 0.0235]:
		k.prof([[0.11, 0.030], [0.25, 0.026], [0.25, -0.004], [0.11, 0.0]], 0.002, BLACK, x)                                          # janela do ferrolho
		for z: float in [-0.02, 0.07, 0.27]:
			k.cyl(0.0045, 0.0045, Vector3(x * 0.96, -0.012, z), Vector3(x * 1.06, -0.012, z), STEEL, 6)                                # parafusos da carcaça
	k.prof([[0.015, -0.030], [0.055, -0.030], [0.088, -0.122], [0.046, -0.130], [0.012, -0.050]], 0.030, BLACK)                       # punho
	k.prof([[0.02, -0.032], [-0.060, -0.030], [-0.054, -0.062], [0.014, -0.064], [0.014, -0.057], [-0.046, -0.055], [-0.050, -0.036], [0.02, -0.038]], 0.010, BLACK)
	k.box(Vector3(0.006, 0.020, 0.006), Vector3(0, -0.044, -0.012), STEEL)
	# guarda-mão oitavado, com trilhos curtos dos lados e embaixo
	k.cyl(0.033, 0.033, Vector3(0, 0.014, -0.055), Vector3(0, 0.014, -0.345), FDE, 8)
	k.cyl(0.0345, 0.0345, Vector3(0, 0.014, -0.338), Vector3(0, 0.014, -0.350), BLACK, 8)
	for i in 4:
		for x in [-0.0315, 0.0315]:
			k.box(Vector3(0.003, 0.012, 0.040), Vector3(x, 0.014, -0.10 - i * 0.060), BLACK)
	_rail(k, -0.345, 0.17, 0.046)
	k.box(Vector3(0.022, 0.008, 0.10), Vector3(0, -0.020, -0.285), BLACK)
	k.cyl(0.0135, 0.0120, Vector3(0, 0.02, -0.34), Vector3(0, 0.02, -0.455), Color("33373a"), 14)
	k.cyl(0.0165, 0.0165, Vector3(0, 0.02, -0.450), Vector3(0, 0.02, -0.500), BLACK, 12)                                             # freio de boca
	for i in 2:
		k.box(Vector3(0.0345, 0.010, 0.008), Vector3(0, 0.02, -0.465 - i * 0.018), STEEL)
	k.cyl(0.0167, 0.0167, Vector3(0, 0.02, -0.500), Vector3(0, 0.02, -0.52), TIP, 12)
	_optic(k, "srs", look)
	k.node(n, "", sh)
	var b := Kit.new()
	b.cyl(0.010, 0.010, Vector3(0, 0.018, 0.13), Vector3(0, 0.018, 0.235), Color("8d9296"), 10)
	b.cyl(0.005, 0.005, Vector3(0.020, 0.016, 0.205), Vector3(0.050, 0.004, 0.205), Color("8d9296"), 8)
	b.cyl(0.011, 0.011, Vector3(0.048, 0.005, 0.205), Vector3(0.064, -0.002, 0.205), BLACK, 10)
	b.node(n, "bolt", sh)
	var m := Kit.new()
	m.prof([[0.112, -0.030], [0.184, -0.030], [0.188, -0.112], [0.114, -0.106]], 0.026, BLACK)
	m.node(n, "mag", sh)

static func _pistol(n: Node3D, sh: bool, look: Dictionary) -> void:
	var k := Kit.new()
	var c := Kit.new()                                                             # ferrolho, com as miras
	c.prof([[0.045, 0.022], [0.045, -0.002], [-0.135, -0.002], [-0.135, 0.022]], 0.024, Color("3b3f42"))
	k.prof([[0.05, -0.002], [0.055, -0.012], [0.075, -0.095], [0.03, -0.10], [0.012, -0.03], [-0.04, -0.022], [-0.12, -0.02], [-0.12, -0.002]], 0.022, BLACK)
	k.prof([[0.012, -0.03], [-0.035, -0.024], [-0.04, -0.045], [0.005, -0.05], [0.005, -0.044], [-0.032, -0.040], [-0.03, -0.03], [0.012, -0.034]], 0.009, BLACK)
	for i in 5:
		c.box(Vector3(0.026, 0.016, 0.003), Vector3(0, 0.011, 0.012 + i * 0.006), BLACK)
	if look.mira == "mini":
		var s := Parts.sight("pistol", look)
		_mini(c, s[0], s[1])
	c.box(Vector3(0.0034, 0.009, 0.006), Vector3(0, 0.0265, -0.125), BLACK)       # massa
	c.box(Vector3(0.0022, 0.0022, 0.001), Vector3(0, 0.0285, -0.1215), Color("ffd9a0"))
	for x in [-0.0064, 0.0064]:                                                   # entalhe com pontos
		c.box(Vector3(0.0068, 0.009, 0.007), Vector3(x, 0.0265, 0.036), BLACK)
		c.box(Vector3(0.0022, 0.0022, 0.001), Vector3(x * 0.95, 0.0285, 0.0398), Color("ffd9a0"))
	k.cyl(0.006, 0.006, Vector3(0, 0.011, -0.13), Vector3(0, 0.011, -0.155), STEEL, 8)
	k.cyl(0.0065, 0.0065, Vector3(0, 0.011, -0.155), Vector3(0, 0.011, -0.17), TIP, 8)
	k.node(n, "", sh)
	c.node(n, "slide", sh)
	var m := Kit.new()
	m.prof([[0.034, -0.09], [0.072, -0.085], [0.076, -0.108], [0.032, -0.112]], 0.02, STEEL)
	m.prof([[0.018, -0.032], [0.046, -0.032], [0.068, -0.092], [0.036, -0.092]], 0.016, Color("4a4d50"))      # corpo, dentro do punho
	m.node(n, "mag", sh)

## Braços em primeira pessoa segurando a arma: dois nós, para a recarga mover cada mão (reach_arm).
static func arms(n: Node3D, cls: String, fit := "verde_oliva") -> Dictionary:
	var glove := Color("33342f")
	var fore: float = {"assault": -0.20, "smg": -0.20, "svd": -0.30, "pkm": -0.34, "srs": -0.20, "dmr": -0.27, "support": -0.33, "sniper": -0.24, "pistol": 0.0}[cls]
	var kr := Kit.new()
	var kl := Kit.new()
	var right := [Vector3(0.012, -0.10, 0.075), Vector3(0.12, -0.24, 0.36)]
	var left := [Vector3(-0.02, -0.055, fore + 0.03), Vector3(-0.22, -0.26, fore + 0.42)]
	var hr := Vector3(0.002, -0.075, 0.045)
	var hl := Vector3(0, -0.035, fore)
	if cls == "pistol":
		right = [Vector3(0.01, -0.075, 0.07), Vector3(0.10, -0.20, 0.42)]
		left = [Vector3(-0.03, -0.075, 0.06), Vector3(-0.16, -0.20, 0.40)]
		hr = Vector3(0.004, -0.055, 0.048)
		hl = Vector3(-0.024, -0.062, 0.03)
		kr.box(Vector3(0.05, 0.075, 0.05), hr, glove)
		kl.box(Vector3(0.05, 0.06, 0.05), hl, glove.lightened(0.06))
	else:
		kr.box(Vector3(0.05, 0.085, 0.05), hr, glove, Basis(Vector3.RIGHT, -0.35))
		kr.box(Vector3(0.016, 0.018, 0.06), Vector3(0.016, -0.035, 0.0), glove)
		kl.box(Vector3(0.066, 0.034, 0.085), hl, glove)
		kl.box(Vector3(0.014, 0.05, 0.07), Vector3(-0.032, -0.008, fore), glove)
	kr.cyl(0.036, 0.046, right[0], right[1], CLOTH, 10)
	kl.cyl(0.034, 0.046, left[0], left[1], CLOTH, 10)
	if Wear.GHILLIES.has(fit):
		var g := RandomNumberGenerator.new()
		g.seed = 7
		for q in [[kr, right], [kl, left]]:
			Wear.leaves(q[0], fit, q[1][0].lerp(q[1][1], 0.3), q[1][1], 0.038, 0.046, 26, g)
	var r := {"right": kr.node(n, "arm_r", false), "left": kl.node(n, "arm_l", false), "hand_r": hr, "hand_l": hl, "elbow_r": right[1], "elbow_l": left[1]}
	for k in ["right", "left"]:
		r[k].material_override = Wear.mat(fit)
	return r

## Leva a mão de `h0` para `h`. O cotovelo `e0`, fora da tela, acompanha só uma parte do caminho.
static func reach_arm(arm: Node3D, h0: Vector3, e0: Vector3, h: Vector3) -> void:
	var b := Basis(Quaternion((e0 - h0).normalized(), (e0 - h0 - (h - h0) * 0.4).normalized()))
	arm.transform = Transform3D(b, h - b * h0)

# ---------- jogador visto de fora ----------
const NECK := 0.60               ## alturas acima do quadril em que a cabeça e os braços giram, m
const SHOULDER := 0.50

## Articulação na altura y; o que se prende ao filho usa as coordenadas do corpo.
static func _joint(body: Node3D, y: float) -> Node3D:
	var j := Node3D.new()
	j.position.y = y
	body.add_child(j)
	var o := Node3D.new()
	o.position.y = -y
	j.add_child(o)
	return j

## Ombro, cotovelo e mão em posição de tiro; o índice 0 é o lado direito.
const LIMB := [[Vector3(0.23, 0.50, 0), Vector3(0.25, 0.27, -0.10), Vector3(0.12, 0.40, -0.24)],
	[Vector3(-0.23, 0.50, 0), Vector3(-0.25, 0.27, -0.10), Vector3(0.05, 0.42, -0.48)]]

## Parte 0: do ombro ao cotovelo; 1: antebraço e mão. As folhas saem sempre iguais, para a troca de peças não aparecer.
static func _limb(k: Kit, part: int, s: float, team: Color, dark: Color, hard: Color, fit: String, ghillie: bool) -> void:
	var q: Array = LIMB[0 if s > 0.0 else 1]
	var g := RandomNumberGenerator.new()
	g.seed = hash([fit, part, s])
	if part == 0:
		k.cyl(0.066, 0.056, q[0], q[1], CLOTH, 9)
		k.cyl(0.07, 0.068, Vector3(s * 0.235, 0.45, -0.02), Vector3(s * 0.242, 0.39, -0.045), team, 9)   # braçadeira
		k.box(Vector3(0.08, 0.09, 0.08), Vector3(s * 0.255, 0.275, -0.085), dark, Basis(Vector3.RIGHT, 0.4))   # cotoveleira
		if ghillie:
			Wear.leaves(k, fit, q[0], q[1], 0.068, 0.058, 46, g)
	else:
		k.cyl(0.052, 0.042, q[1], q[2], CLOTH, 9)
		k.box(Vector3(0.07, 0.07, 0.08), q[2], hard)
		if ghillie:
			Wear.leaves(k, fit, q[1], q[1].lerp(q[2], 0.75), 0.055, 0.045, 34, g)

## Dobra o braço para a mão chegar a `h`. O cotovelo gira junto com a direção do braço; parado, cai no lugar de sempre.
static func bend_arm(arm: Node3D, side: int, h: Vector3) -> void:
	var s: Vector3 = LIMB[side][0]
	var e0: Vector3 = LIMB[side][1]
	var h0: Vector3 = LIMB[side][2]
	var a := s.distance_to(e0)
	var b := e0.distance_to(h0)
	var d := clampf(s.distance_to(h), absf(a - b) + 0.01, a + b - 0.005)
	var u := (h - s).normalized()
	var turn := Quaternion((h0 - s).normalized(), u)
	var pole: Vector3 = turn * (e0 - s)
	pole = (pole - u * pole.dot(u)).normalized()
	var along := (a * a + d * d - b * b) / (2.0 * d)
	var e := s + u * along + pole * sqrt(maxf(0.0, a * a - along * along))
	var end := s + u * d
	var b0 := Basis(Quaternion((e0 - s).normalized(), (e - s).normalized()))
	var b1 := Basis(Quaternion((h0 - e0).normalized(), (end - e).normalized()))
	(arm.get_child(0) as Node3D).transform = Transform3D(b0, s - b0 * s)
	(arm.get_child(1) as Node3D).transform = Transform3D(b1, e - b1 * e0)

static func soldier(n: Node3D, cls: String, team: Color, fit: String, looks := {}) -> Dictionary:
	var gear := Wear.gear(fit)
	var dark := gear.darkened(0.35)
	var hard := Color("26282a")
	var ghillie: bool = Wear.GHILLIES.has(fit)
	var g := RandomNumberGenerator.new()
	g.seed = hash(fit)
	var body := Node3D.new()
	n.add_child(body)
	var k := Kit.new()
	# origem do tronco no quadril (y = 0)
	k.box(Vector3(0.33, 0.17, 0.21), Vector3(0, 0.05, 0), CLOTH2)
	k.box(Vector3(0.345, 0.05, 0.225), Vector3(0, 0.12, 0), dark)                            # cinto
	k.box(Vector3(0.37, 0.42, 0.22), Vector3(0, 0.33, 0), CLOTH)
	for s in [-1.0, 1.0]:
		k.cyl(0.075, 0.066, Vector3(s * 0.15, 0.50, 0), Vector3(s * 0.225, 0.50, 0), CLOTH, 9)
	if not ghillie:
		# colete porta-placas com porta-carregadores, rádio e bolsa nas costas
		k.box(Vector3(0.30, 0.33, 0.29), Vector3(0, 0.35, 0), gear)
		k.box(Vector3(0.40, 0.13, 0.25), Vector3(0, 0.25, 0), gear.darkened(0.12))
		for s in [-1.0, 1.0]:
			k.box(Vector3(0.05, 0.10, 0.27), Vector3(s * 0.12, 0.515, 0), gear.darkened(0.12))
		for x in [-0.095, 0.0, 0.095]:
			k.box(Vector3(0.078, 0.13, 0.05), Vector3(x, 0.26, -0.168), gear.darkened(0.2))
			k.box(Vector3(0.05, 0.05, 0.03), Vector3(x, 0.34, -0.165), hard)
		k.box(Vector3(0.17, 0.05, 0.035), Vector3(0, 0.44, -0.155), gear.darkened(0.2))
		k.box(Vector3(0.055, 0.12, 0.045), Vector3(-0.165, 0.40, 0.05), hard)                # rádio
		k.cyl(0.005, 0.003, Vector3(-0.175, 0.46, 0.05), Vector3(-0.185, 0.66, 0.06), hard, 5)
		k.box(Vector3(0.24, 0.28, 0.09), Vector3(0, 0.36, 0.185), gear.darkened(0.15))
	k.cyl(0.06, 0.055, Vector3(0, 0.52, 0), Vector3(0, 0.63, 0), dark, 9)                   # pescoço
	if ghillie:
		Wear.leaves(k, fit, Vector3(0, 0.02, 0), Vector3(0, 0.58, 0), 0.20, 0.20, 420, g, 0.85)
		Wear.leaves(k, fit, Vector3(-0.22, 0.52, 0), Vector3(0.22, 0.52, 0), 0.08, 0.08, 110, g, 0.8)
	k.node(body, "torso").material_override = Wear.mat(fit)
	# cabeça e braços giram à parte: agachado, o tronco se curva e eles seguem voltados para a frente
	var head := _joint(body, NECK)
	k = Kit.new()
	# cabeça: balaclava, máscara telada e óculos
	k.cyl(0.085, 0.09, Vector3(0, 0.62, 0), Vector3(0, 0.76, 0), dark, 11)
	k.box(Vector3(0.15, 0.095, 0.07), Vector3(0, 0.655, -0.07), hard.lightened(0.10))        # máscara
	k.box(Vector3(0.09, 0.055, 0.03), Vector3(0, 0.645, -0.112), hard.lightened(0.18))
	k.box(Vector3(0.175, 0.062, 0.06), Vector3(0, 0.735, -0.072), hard)                      # óculos
	k.box(Vector3(0.145, 0.042, 0.01), Vector3(0, 0.735, -0.104), Color("6d7f86"))
	if ghillie:
		for q in [[0.115, 0.125, 0.66, 0.76], [0.125, 0.105, 0.76, 0.85], [0.105, 0.05, 0.85, 0.90]]:
			k.cyl(q[0], q[1], Vector3(0, q[2], 0.025), Vector3(0, q[3], 0.025), CLOTH2, 11)
		Wear.leaves(k, fit, Vector3(0, 0.64, 0.02), Vector3(0, 0.90, 0.02), 0.125, 0.07, 150, g, 0.12)
	else:
		# capacete com trilhos, suporte frontal e abafadores
		for q in [[0.124, 0.128, 0.755, 0.80], [0.128, 0.112, 0.80, 0.86], [0.112, 0.07, 0.86, 0.898]]:
			k.cyl(q[0], q[1], Vector3(0, q[2], 0.008), Vector3(0, q[3], 0.008), CLOTH if fit != "preto" else gear, 14)
		k.box(Vector3(0.05, 0.05, 0.02), Vector3(0, 0.825, -0.118), hard)
		for s in [-1.0, 1.0]:
			k.box(Vector3(0.014, 0.024, 0.14), Vector3(s * 0.127, 0.79, 0.01), hard)
			k.box(Vector3(0.035, 0.085, 0.065), Vector3(s * 0.108, 0.70, 0.015), dark)
			k.box(Vector3(0.012, 0.09, 0.016), Vector3(s * 0.082, 0.655, -0.03), hard)           # jugular
	k.node(head.get_child(0), "cabeca").material_override = Wear.mat(fit)
	var arms := _joint(body, SHOULDER)
	var hold := arms.get_child(0)
	# braços já na posição de tiro, uma peça cada; o esquerdo dá lugar à mão levantada de quem foi atingido.
	# Na recarga, dão lugar a versões com cotovelo (bend_arm), iguais em repouso.
	var bent := []
	var whole := []
	for s: float in [1.0, -1.0]:
		var parts := [Kit.new(), Kit.new()]
		for i in 2:
			_limb(parts[i], i, s, team, dark, hard, fit, ghillie)
		var one := Kit.new()
		for i in 2:
			_limb(one, i, s, team, dark, hard, fit, ghillie)
		var o := one.node(hold, "braco_d" if s > 0.0 else "braco_e")
		o.material_override = Wear.mat(fit)
		whole.append(o)
		var j := Node3D.new()
		hold.add_child(j)
		j.visible = false
		for i in 2:
			parts[i].node(j).material_override = Wear.mat(fit)
		bent.append(j)
	var arm_l: Node3D = whole[1]
	var main := Parts.main_gun(cls, looks)
	var w := gun(main, true, looks.get(main, {}))
	w.position = Vector3(0.10, 0.49, -0.24)
	hold.add_child(w)
	var pst: Node3D = null
	if Roster.has_pistol(cls):
		pst = gun("pistol", true, looks.get("pistol", {}))
		pst.position = Vector3(0.04, 0.47, -0.46)
		pst.visible = false
		hold.add_child(pst)
	var legs := []
	for s in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(s * 0.10, 0, 0)
		body.add_child(hip)
		var a := Kit.new()
		a.cyl(0.098, 0.072, Vector3.ZERO, Vector3(0, -0.42, 0), CLOTH, 10)
		a.box(Vector3(0.05, 0.15, 0.10), Vector3(s * 0.095, -0.20, 0.01), CLOTH2)            # bolso cargo
		if ghillie:
			Wear.leaves(a, fit, Vector3(0, -0.02, 0), Vector3(0, -0.40, 0), 0.10, 0.075, 130, g, 1.0)
		a.node(hip).material_override = Wear.mat(fit)
		var knee := Node3D.new()
		knee.position = Vector3(0, -0.42, 0)
		hip.add_child(knee)
		var b := Kit.new()
		b.cyl(0.072, 0.056, Vector3.ZERO, Vector3(0, -0.36, 0), CLOTH, 10)
		b.box(Vector3(0.12, 0.15, 0.055), Vector3(0, -0.02, -0.062), dark)                       # joelheira
		b.box(Vector3(0.085, 0.09, 0.03), Vector3(0, -0.02, -0.098), hard.lightened(0.08))
		b.box(Vector3(0.15, 0.022, 0.14), Vector3(0, 0.035, 0.0), dark)
		b.box(Vector3(0.14, 0.022, 0.13), Vector3(0, -0.085, 0.0), dark)
		b.cyl(0.062, 0.066, Vector3(0, -0.29, 0), Vector3(0, -0.42, 0), Color("2e2a24"), 9)      # bota
		b.box(Vector3(0.10, 0.075, 0.25), Vector3(0, -0.415, -0.045), Color("2e2a24"))
		if ghillie:
			Wear.leaves(b, fit, Vector3(0, -0.06, 0), Vector3(0, -0.36, 0), 0.075, 0.06, 80, g, 0.9)
		b.node(knee).material_override = Wear.mat(fit)
		legs.append([hip, knee])
	# mão levantada de quem foi atingido e pano vermelho de eliminado
	var arm := Node3D.new()
	arm.position = Vector3(-0.23, 0.50, 0)
	hold.add_child(arm)
	var r := Kit.new()
	r.cyl(0.055, 0.05, Vector3.ZERO, Vector3(0, 0.55, 0), CLOTH, 8)
	r.box(Vector3(0.07, 0.09, 0.05), Vector3(0, 0.58, 0), hard)
	r.cyl(0.062, 0.06, Vector3(0, 0.10, 0), Vector3(0, 0.17, 0), team, 9)
	r.node(arm).material_override = Wear.mat(fit)
	arm.visible = false
	var rag := Node3D.new()
	arm.add_child(rag)
	var c := Kit.new()
	c.box(Vector3(0.30, 0.24, 0.02), Vector3(0.14, 0.64, 0), Color("e0201b"))
	c.node(rag).material_override = Wear.mat(fit)
	rag.visible = false
	return {"body": body, "head": head, "arms": arms, "gun": w, "pistol": pst, "legs": legs, "arm": arm_l, "arm_r": whole[0], "bent": bent, "up": arm, "rag": rag}
