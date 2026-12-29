class_name Loadout
extends RefCounted
## Réplica + munição. Tudo o que define o estado da BB na boca do cano.

const KEYS := ["name", "type", "fire_mode", "burst", "burst_gap", "cycle", "mag", "energy", "hold", "mass_g", "diameter_mm",
	"spin_mode", "hop", "rpm", "axis_tilt", "hop_gain", "sight_height", "zero_dist", "zero_elev", "med", "pen",
	"disp", "sd_speed", "sd_hop", "sd_axis_deg", "sd_bore", "sd_mass", "tol_d", "oval", "cg", "rough",
	"wake", "cd_fixed", "cd_value", "k_cd", "k_cl", "k_decay"]

var name := "Sniper (M24)"
var type := "Spring"
var fire_mode := "ferrolho"  ## ferrolho, semi, auto, burst
var burst := 0               ## BBs por acionamento no modo burst
var burst_gap := 0.0         ## pausa obrigatória entre bursts, s
var cycle := 1.25            ## s entre disparos
var mag := 30
# Saída
var energy := 2.0            ## J na boca, com a BB em uso
var hold := "energia"        ## o que fica constante ao trocar o peso: energia ou velocidade
var spin_mode := "hop"       ## hop (percentual) ou rpm (valor direto)
var hop := 0.5               ## 0..1
var rpm := 17000.0
var axis_tilt := 0.0         ## graus: 0 backspin, 90 sidespin p/ direita, 180 topspin, -90 p/ esquerda
var hop_gain := 102.0        ## [estimado] ganho do hop: ~50% nivela 0,40 g a 2 J
# BB
var mass_g := 0.40
var diameter_mm := 5.95
var tol_d := 0.005           ## mm, desvio-padrão do diâmetro
var oval := 0.01             ## mm, falta de esfericidade
var cg := 0.005              ## mm, distância entre centro de massa e centro geométrico
var rough := 0.0             ## µm
# Mira
var sight_height := 0.055    ## m entre eixo óptico e cano
var zero_dist := 50.0        ## m
var zero_elev := 0.0         ## mrad, elevação do cano em relação à luneta
# Dispersão (desvios-padrão)
var med := 0.0               ## distância mínima de tiro, m (regra de campo)
var pen := 1.0               ## penetração em folhagem: 1 = toca numa folha a cada 0,9 m (valor de jogo)
var disp := 1.0              ## multiplicador geral (0 = réplica perfeita)
var sd_speed := 0.6          ## m/s
var sd_hop := 0.015          ## fração
var sd_axis_deg := 0.8       ## graus
var sd_bore := 0.20          ## mrad
var sd_mass := 0.002         ## fração
var wake := 0.03             ## [estimado] Cl eficaz (rms) da força lateral aleatória da esteira
# Aerodinâmica / calibração
var cd_fixed := false
var cd_value := 0.47
var k_cd := 1.0
var k_cl := 1.0
var k_decay := 1.0

func mass() -> float:
	return mass_g * 1e-3

func muzzle_speed() -> float:
	return sqrt(2.0 * energy / mass())

func volume() -> float:
	return PI / 6.0 * pow(diameter_mm * 1e-3, 3)

## Rotação (rad/s). O atrito da borracha aplica um torque durante o tempo de contato:
## w = F·r·t/I, com t ~ sqrt(m/E) e I ~ m, logo w ~ hop/sqrt(E·m).
## O limite é rolar sem deslizar na borracha (velocidade ali ~35% da de saída).
func spin(h := -1.0) -> float:
	if h < 0.0 and spin_mode == "rpm":
		return rpm * TAU / 60.0
	var k := hop if h < 0.0 else h
	return minf(hop_gain * k / sqrt(energy * mass()), 0.35 * muzzle_speed() / (diameter_mm * 0.5e-3))

func set_hop(h: float) -> void:
	hop = h
	spin_mode = "hop"

## Cria a BB saindo do cano. Mesmo caminho para o jogo, o laboratório e o Monte Carlo.
## rng nulo = disparo nominal, sem dispersão.
func launch(air: Air, muzzle: Vector3, barrel: Basis, rng: RandomNumberGenerator = null, h := -1.0) -> BB:
	var b := BB.new()
	var s := disp if rng else 0.0
	var g := func(sd: float) -> float: return rng.randfn(0.0, sd * s) if s > 0.0 and sd > 0.0 else 0.0
	b.setup(mass() * (1.0 + g.call(sd_mass)), (diameter_mm + g.call(tol_d)) * 1e-3, air)
	b.k_cd = k_cd
	b.k_cl = k_cl
	b.k_decay = k_decay
	b.cd_const = cd_value if cd_fixed else 0.0
	if rough > 0.0:
		b.re_crit = BB.critical_re(rough * 1e-3 / diameter_mm)
	var right := barrel.x
	var up := barrel.y
	var fwd := -barrel.z
	var dir: Vector3 = (fwd + right * g.call(sd_bore * 1e-3) + up * g.call(sd_bore * 1e-3)).normalized()
	b.pos = muzzle
	b.vel = dir * (muzzle_speed() + g.call(sd_speed))
	var a := deg_to_rad(axis_tilt + g.call(sd_axis_deg))
	b.omega = (right * cos(a) - up * sin(a)) * (spin(h) * (1.0 + g.call(sd_hop)))
	if s > 0.0:
		b.rng = rng
		b.wake = minf(s, 1.0) * sqrt(wake * wake + pow(2.0 * oval / diameter_mm, 2))
		if cg > 0.0:
			# No cano a BB gira em torno do centro geométrico; ao sair, o centro de massa
			# leva a velocidade tangencial w x d que tinha naquele instante.
			var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized() * cg * 1e-3 * minf(s, 1.0)
			b.vel += b.omega.cross(d)
	return b

func copy() -> Loadout:
	var l := Loadout.new()
	for p in KEYS:
		l.set(p, get(p))
	return l
