class_name Parts
extends RefCounted
## Peças de cada arma: mira, onde ela fica, retículo, zero, punho e cor. Guardadas neste aparelho.
## Mudam o que se vê e a geometria da mira (altura, distância ao olho e zero). Energia, BB, cadência e dispersão são da arma.
## Exceção: o drum mag, que muda capacidade, inércia e dispersão (Roster.DRUM_*). Também guarda a primária de cada classe.

const CFG := "user://armas.cfg"
## kind: "holo" = ponto colimado, sem aumento; "scope" = aumento dentro da lente; "iron" = miras de ferro.
const SIGHTS := {
	"holo": {"title": "Holográfica", "kind": "holo", "zoom": [1.25, 1.25], "text": "Janela larga, sem aumento. Os dois olhos abertos."},
	"dot": {"title": "Red dot", "kind": "holo", "zoom": [1.25, 1.25], "text": "Tubo pequeno, sem aumento: tapa pouco a visão em volta."},
	"ferro": {"title": "Miras de ferro", "kind": "iron", "zoom": [1.15, 1.15], "text": "Alça e massa. A massa tapa parte do alvo de longe."},
	"lpvo": {"title": "LPVO 1 a 6x", "kind": "scope", "zoom": [1.0, 6.0], "lens": 0.0241, "len": 0.17, "r": 0.017, "text": "Começa em 1x, para perto, e vai a 6x na roda do mouse."},
	"luneta4": {"title": "Luneta 2 a 4x", "kind": "scope", "zoom": [2.0, 4.0], "lens": 0.0241, "len": 0.16, "r": 0.017, "text": "Aumento baixo, com campo largo para a meia distância."},
	"luneta9": {"title": "Luneta 3 a 9x", "kind": "scope", "zoom": [3.0, 9.0], "lens": 0.0241, "len": 0.17, "r": 0.017, "text": "A faixa mais larga: serve à meia e à longa distância."},
	"luneta10": {"title": "Luneta 6 a 10x", "kind": "scope", "zoom": [6.0, 10.0], "lens": 0.0227, "len": 0.17, "r": 0.016, "text": "Para longe. Campo estreito: difícil achar alguém perto."},
	"mini": {"title": "Mini red dot", "kind": "holo", "zoom": [1.15, 1.15], "text": "Janela pequena presa ao ferrolho."},
}
## Por classe, a pedido do Lucas: Assault só com miras de 1x, DMR só com LPVO, Sniper só com luneta (que brilha: Glint).
## sights: a primeira é a de fábrica. eye: do gatilho ao olho, m. y: altura da mira. rail: topo do trilho.
## far: distância da mira ao olho, cm [mínima, máxima, de fábrica]. zero: m [mínimo, máximo].
const GUNS := {
	"assault": {"sights": ["holo", "dot", "ferro"], "eye": 0.174, "y": 0.084, "rail": 0.047, "iron_z": 0.068, "far": [10, 40, 15], "zero": [10, 60], "grips": true, "drum": true},
	"smg": {"sights": ["holo", "dot", "ferro"], "eye": 0.174, "y": 0.084, "rail": 0.047, "iron_z": 0.068, "far": [10, 40, 15], "zero": [10, 50], "drum": true},
	"dmr": {"sights": ["lpvo"], "eye": 0.20, "y": 0.092, "zero": [20, 80]},
	"support": {"sights": [], "eye": 0.22, "y": 0.112},
	"sniper": {"sights": ["luneta10", "luneta9", "luneta4"], "eye": 0.21, "y": 0.088, "zero": [30, 80]},
	"svd": {"sights": ["lpvo"], "eye": 0.20, "y": 0.092, "zero": [20, 90]},
	"pkm": {"sights": [], "eye": 0.22, "y": 0.112},
	"srs": {"sights": ["luneta10", "luneta9", "luneta4"], "eye": 0.21, "y": 0.088, "zero": [30, 80]},
	"pistol": {"sights": ["ferro", "mini"], "eye": 0.456, "y": 0.031, "mini_y": 0.0435, "mini_z": 0.018, "iron_z": 0.036, "zero": [5, 30]},
}
const RISE := [["Baixo", 0.0], ["Médio (+8 mm)", 0.008], ["Alto (+16 mm)", 0.016]]
const RETS := {"anel": "Anel e ponto", "ponto": "Só o ponto", "cruz": "Cruz", "seta": "Seta"}
const INKS := {"vermelho": ["Vermelho", "ff291a"], "verde": ["Verde", "3dff5a"], "ambar": ["Âmbar", "ffb31a"]}
const DOTS := ["Pequeno", "Médio", "Grande"]
const GRIPS := {"vertical": "Vertical", "angular": "Angular", "sem": "Sem punho"}
const MAGS := {"comum": "Comum", "drum": "Drum mag"}
const PAINTS := {"fabrica": "De fábrica", "preto": "Preto", "tan": "Tan", "verde": "Verde-oliva", "cinza": "Cinza"}

static var rev := 0              ## sobe a cada mudança, para quem já está com a arma na mão

static func stock(w: String) -> Dictionary:
	var g: Dictionary = GUNS[w]
	var s: String = g.sights[0] if not g.sights.is_empty() else ""
	return {"mira": s, "dist": g.far[2] if g.has("far") else 0, "alt": 0, "ret": "anel" if w in ["assault", "smg"] else "ponto", "cor": "vermelho", "ponto": 0,
		"zero": int(Roster.PRESETS[Roster.info(w).preset].zero_dist), "punho": "vertical", "tinta": "fabrica", "pente": "comum"}

## Só valores que existem: o que vem do arquivo ou da rede passa por aqui.
static func clean(w: String, v: Variant) -> Dictionary:
	var o := stock(w)
	if not v is Dictionary:
		return o
	var g: Dictionary = GUNS[w]
	var num := func(k: String, a: int, b: int) -> void:
		var x: Variant = v.get(k)
		if (x is float or x is int) and is_finite(float(x)):
			o[k] = clampi(roundi(clampf(float(x), -1e6, 1e6)), a, b)
	var one := func(k: String, list: Array) -> void:
		if str(v.get(k, "")) in list:
			o[k] = str(v[k])
	one.call("mira", g.sights)
	one.call("ret", RETS.keys())
	one.call("cor", INKS.keys())
	one.call("punho", GRIPS.keys())
	one.call("tinta", PAINTS.keys())
	if g.has("drum"):
		one.call("pente", MAGS.keys())
	num.call("alt", 0, RISE.size() - 1)
	num.call("ponto", 0, DOTS.size() - 1)
	if g.has("far"):
		num.call("dist", g.far[0], g.far[1])
	if g.has("zero"):
		num.call("zero", g.zero[0], g.zero[1])
	return o

static func chosen(w: String) -> Dictionary:
	var c := ConfigFile.new()
	c.load(CFG)
	return clean(w, c.get_value("pecas", w, {}))

static func keep(w: String, d: Dictionary) -> void:
	var c := ConfigFile.new()
	c.load(CFG)
	c.set_value("pecas", w, clean(w, d))
	c.save(CFG)
	rev += 1

## Primária com que a classe entra em campo neste aparelho.
static func primary(cls: String) -> String:
	var c := ConfigFile.new()
	c.load(CFG)
	var w := str(c.get_value("primaria", cls, cls))
	return w if w in Roster.primaries(cls) else cls

static func take(w: String) -> void:
	var c := ConfigFile.new()
	c.load(CFG)
	c.set_value("primaria", Roster.class_of(w), w)
	c.save(CFG)
	rev += 1

## Primária de alguém, pelo que veio dele (looks). Sem nada, a de fábrica: é o caso dos bots.
static func main_gun(cls: String, v: Dictionary) -> String:
	var q: Dictionary = v.get("primaria", {})
	return q.get(cls, cls)

static func has_drum(d: Dictionary) -> bool:
	return d.get("pente", "") == "drum"

## O que os outros veem, por arma: vai com a pessoa para a sala.
static func looks() -> Dictionary:
	var o := {}
	for w in Roster.WEAPONS:
		o[w] = chosen(w)
	o.primaria = {}
	for c: String in Roster.PRIMARY:
		o.primaria[c] = primary(c)
	return o

static func clean_looks(v: Variant) -> Dictionary:
	var o := {}
	for w in Roster.WEAPONS:
		o[w] = clean(w, v.get(w) if v is Dictionary else null)
	var p: Variant = v.get("primaria") if v is Dictionary else null
	o.primaria = {}
	for c: String in Roster.PRIMARY:
		var w := str(p.get(c, c)) if p is Dictionary else c
		o.primaria[c] = w if w in Roster.PRIMARY[c] else c
	return o

static func kind(d: Dictionary) -> String:
	return SIGHTS[d.mira].kind if d.mira != "" else "none"

## Dá para mudar de lugar no trilho e de altura?
static func slides(w: String, d: Dictionary) -> bool:
	return GUNS[w].has("far") and kind(d) == "holo"

static func mounts(w: String, d: Dictionary) -> bool:
	return w != "pistol" and kind(d) in ["holo", "scope"]

static func rise(w: String, d: Dictionary) -> float:
	return RISE[d.alt][1] if mounts(w, d) else 0.0

## Linha de mira: altura, z da peça de trás e distância dela até o olho, m.
static func sight(w: String, d: Dictionary) -> Array:
	var g: Dictionary = GUNS[w]
	var y: float = g.y
	var z: float = 0.05
	match kind(d):
		"scope": z = g.eye - 0.06
		"iron": z = g.iron_z
		"holo":
			if w == "pistol":
				y = g.mini_y
				z = g.mini_z
			else:
				z = g.eye - d.dist * 0.01
	return [y + rise(w, d), z, g.eye - z]

## Altura da mira sobre o cano, zero e carregador. Quem chama recalcula a elevação.
static func apply(l: Loadout, w: String, d: Dictionary) -> void:
	l.sight_height = Loadout.new().sight_height + sight(w, d)[0] - sight(w, stock(w))[0]
	l.zero_dist = float(d.zero)
	var drum := has_drum(d)
	if GUNS[w].has("drum"):
		l.mag = Roster.pack(w, drum).mag
	if drum != l.drum:                   # multiplica, para não apagar a dispersão que a pessoa escolheu no estande
		l.disp *= Roster.DRUM_SPREAD if drum else 1.0 / Roster.DRUM_SPREAD
		l.drum = drum
