class_name Roster
extends RefCounted
## Classes de jogador. Energia e papel definidos no game design; cadência, carregador e
## peso de BB seguem réplicas e regras de campo; dispersão calibrada por Monte Carlo
## (tools/calibrate.gd) para o agrupamento-alvo de cada classe. Ver DESIGN.md.

const ORDER := ["assault", "dmr", "support", "sniper"]
## spare: carregadores extras; last: BBs do último deles, quando o total não dá carregadores cheios.
const CLASSES := {
	"assault": {"title": "Assault", "gun": "M4", "preset": "Assault (M4)", "letter": "A",
		"reload": 2.4, "spare": 16, "last": 40, "speed": 1.20, "shake": 1.0, "range": [12.0, 40.0], "limit": 99,
		"group": "40 cm a 30 m", "text": "A classe mais rápida e a única com granadas de BBs, duas por vida. Forte até uns 40 m. Avança e flanqueia."},
	"dmr": {"title": "DMR", "gun": "SR-25", "preset": "DMR (SR-25)", "letter": "D",
		"reload": 2.8, "spare": 17, "last": 5, "speed": 1.0, "shake": 1.3, "range": [25.0, 58.0], "limit": 99, "med": 20.0,
		"group": "45 cm a 60 m", "text": "Semiautomática com LPVO de 1 a 6x. Cobre o avanço e acerta além do alcance do assault."},
	"support": {"title": "Support", "gun": "M249", "preset": "Support (M249)", "letter": "S",
		"reload": 6.5, "spare": 17, "sustain": 22.0, "speed": 0.70, "shake": 1.3, "range": [15.0, 45.0], "limit": 1,
		"group": "150 cm a 30 m", "text": "Automática, com caixa de 200 BBs: prende o adversário no abrigo. Quanto mais tempo atira sem parar, mais espalha. Não tem mira: aponta com o corpo. Duas granadas de fumaça por vida, para esconder o time. Sem pistola. A classe mais lenta. Um por equipe."},
	"sniper": {"title": "Sniper", "gun": "M24", "preset": "Sniper (M24)", "letter": "N",
		"reload": 3.2, "spare": 9, "last": 16, "speed": 0.85, "shake": 1.8, "range": [38.0, 72.0], "limit": 99, "med": 30.0,
		"group": "27 cm a 60 m", "text": "Um tiro por vez, com o maior alcance e o menor agrupamento. Segura ângulos longos. Enquanto mira, a luneta brilha para quem está à frente e longe."},
}
const PRESETS := {
	"Assault (M4)": {"type": "AEG", "fire_mode": "semi", "cycle": 0.125, "mag": 50, "energy": 1.5, "mass_g": 0.25, "zero_dist": 40.0,
		"sd_speed": 2.0, "sd_hop": 0.09, "sd_axis_deg": 5.6, "sd_bore": 2.3},
	"DMR (SR-25)": {"type": "AEG", "fire_mode": "semi", "cycle": 0.5, "mag": 35, "energy": 1.9, "mass_g": 0.35, "zero_dist": 50.0,
		"sd_speed": 1.0, "sd_hop": 0.027, "sd_axis_deg": 1.6, "sd_bore": 0.65},
	"Support (M249)": {"type": "AEG", "fire_mode": "auto", "cycle": 1.0 / 15.0, "mag": 200, "energy": 1.5, "mass_g": 0.25, "zero_dist": 40.0,
		"sd_speed": 6.5, "sd_hop": 0.325, "sd_axis_deg": 18.8, "sd_bore": 10.0},
	"Pistola (GBB)": {"type": "GBB", "fire_mode": "semi", "cycle": 0.16, "mag": 24, "energy": 1.0, "mass_g": 0.25, "zero_dist": 15.0,
		"sd_speed": 2.0, "sd_hop": 0.10, "sd_axis_deg": 7.0, "sd_bore": 5.5},
	"Sniper (M24)": {"type": "Spring", "fire_mode": "ferrolho", "cycle": 2.0, "mag": 20, "energy": 2.4, "mass_g": 0.48, "zero_dist": 60.0,
		"sd_speed": 0.7, "sd_hop": 0.018, "sd_axis_deg": 1.0, "sd_bore": 0.3},
}
## Composição automática dos bots, em ordem de entrada.
## Secundária de todas as classes, menos o Support. Energia típica de GBB (limite comum: 1,1 J).
const PISTOL := {"title": "Pistola", "gun": "GBB", "preset": "Pistola (GBB)", "letter": "P",
	"reload": 1.8, "spare": 3, "speed": 1.0, "shake": 1.0, "range": [0.0, 24.0], "limit": 99, "group": "50 cm a 20 m", "text": "Secundária para perto."}
const WEAPONS := ["assault", "dmr", "support", "sniper", "pistol"]
const FILL := ["assault", "support", "dmr", "assault", "sniper", "assault", "dmr", "assault", "assault", "sniper", "assault", "dmr"]
const NAMES := ["Gralha", "Pinhão", "Quati", "Jacu", "Graxaim", "Tatu", "Cutia", "Bugio", "Tucano", "Irara", "Puma", "Serelepe",
	"Curucaca", "Caninana", "Jaguar", "Ouriço", "Surucuá", "Veado", "Lontra", "Coruja", "Paca", "Urutu", "Gavião", "Tamanduá"]

## Nível da IA -> habilidade de cada bot (Bot.level). O jogo só usa a Realista; os outros três são a régua dela e servem aos testes. Realista: curva normal com média no Veterano;
## com esse desvio, uns 5% ficam abaixo do Recruta, 5% acima do Elite e metade perto do Veterano [arbitrado].
const LEVELS := {"Recruta": -1.0, "Veterano": 0.0, "Elite": 1.0}
const REAL_SD := 0.7
const REAL_MAX := 1.4            ## 2 desvios: ninguém passa disso

static func draw_level(skill: String) -> float:
	if skill != "Realista":
		return LEVELS.get(skill, 0.0)
	var x := randfn(0.0, REAL_SD)
	while absf(x) > REAL_MAX:        # sorteia de novo, para não amontoar gente nos extremos
		x = randfn(0.0, REAL_SD)
	return x

## Highlanders por time, só na Realista: 1 ou 2; time com menos de 4 bots tem no máximo 1.
static func draw_hard(skill: String, bots: int) -> int:
	return 0 if skill != "Realista" or bots < 1 else (1 if bots < 4 else randi_range(1, 2))

## Supressão [arbitrado]. k: força do raspão, de BBManager.graze. Sniper e DMR assustam mais por tiro.
## A M249 prende tanto quanto elas por raspão, mas o tranco na mira é o comum, porque são 15 por segundo.
const HEAVY := ["sniper", "dmr"]

static func supp_gain(k: float, w: String) -> float:
	return k * (0.60 if w in HEAVY or w == "support" else 0.30)

## Tranco na mira por raspão, em rad: até 26 mrad (1,5 grau), ou 40 mrad com Sniper e DMR.
static func flinch(k: float, w: String) -> float:
	return k * (0.040 if w in HEAVY else 0.026)

## Tiro em movimento: desvio-padrão extra da direção, em mrad por m/s, em cada eixo [arbitrado]. "shake" da arma multiplica.
const MOVE_SPREAD := 4.5
const SETTLE := 8.0              ## m/s²: depois de parar, a arma leva este ritmo para firmar

## unrest: velocidade recente de quem atira, m/s.
static func move_spread(w: String, unrest: float) -> float:
	return MOVE_SPREAD * info(w).shake * (unrest if unrest > 0.25 else 0.0) * 1e-3

## Tiro contínuo: "sustain" da arma (só a M249) é o desvio-padrão extra da direção, em mrad por eixo, depois de HEAT_UP s com o
## gatilho preso; cresce em linha reta até lá e volta devagar, em HEAT_DOWN s sem atirar [arbitrado].
const HEAT_UP := 4.0
const HEAT_DOWN := 6.0

## heat: 0 (arma descansada) a 1. gap: s desde o tiro anterior.
static func cool(heat: float, gap: float, cycle: float) -> float:
	return maxf(0.0, heat - maxf(0.0, gap - cycle * 1.6) / HEAT_DOWN)

static func heat_spread(w: String, heat: float) -> float:
	return info(w).get("sustain", 0.0) * heat * 1e-3

static func info(w: String) -> Dictionary:
	return PISTOL if w == "pistol" else CLASSES[w]

## BBs do próximo carregador, com `spare` extras ainda no colete (-1 = sem limite). O incompleto fica para o fim.
static func next_mag(w: String, spare: int) -> int:
	var full: int = PRESETS[info(w).preset].mag
	return info(w).get("last", full) if spare == 1 else full

## Todas as BBs da arma por vida, com o carregador que já vem nela.
static func total(w: String) -> int:
	var n: int = PRESETS[info(w).preset].mag
	for s in info(w).spare:
		n += next_mag(w, s + 1)
	return n

## O Support leva fumaça no lugar da secundária.
static func has_pistol(cls: String) -> bool:
	return cls != "support"

static func apply(l: Loadout, cls: String) -> void:
	var p: String = info(cls).preset
	l.med = info(cls).get("med", 0.0)
	l.name = p
	for k in PRESETS[p]:
		l.set(k, PRESETS[p][k])
	l.axis_tilt = 0.0

## Réplica pronta: hop e zero ajustados para o ar do dia.
static func make(cls: String, air: Air) -> Loadout:
	var l := Loadout.new()
	apply(l, cls)
	var calm := air.calm()
	l.set_hop(Solver.auto_hop(l, calm))
	l.zero_elev = Solver.elevation_for(l, calm, l.zero_dist)
	return l

static func of(preset: String) -> String:
	if preset == PISTOL.preset:
		return "pistol"
	for c in CLASSES:
		if CLASSES[c].preset == preset:
			return c
	return "sniper"

## Classes dos bots de um time que já tem `taken` (respeita o limite por classe).
static func squad(n: int, taken: Array) -> Array:
	var out := []
	var count := {}
	for c in taken:
		count[c] = count.get(c, 0) + 1
	var i := 0
	while out.size() < n:
		var c: String = FILL[i % FILL.size()]
		i += 1
		if count.get(c, 0) < CLASSES[c].limit:
			out.append(c)
			count[c] = count.get(c, 0) + 1
	return out
