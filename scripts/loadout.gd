class_name Loadout
extends RefCounted
## Réplica + munição. Tudo o que define o estado da BB na boca do cano.

## Ganho do hop (impulso angular): ajustado para que ~50% nivele 0,40 g a 2 J.
const HOP_GAIN := 102.0

var energy := 2.0            ## J na boca, com a BB em uso
var mass_g := 0.40
var diameter_mm := 5.95
var hop := 0.5               ## 0..1
var sight_height := 0.055    ## m entre eixo óptico e cano
var zero_dist := 50.0        ## m
var zero_elev := 0.0         ## mrad, elevação do cano em relação à luneta
# Dispersão (desvios-padrão)
var sd_speed := 0.6          ## m/s
var sd_hop := 0.015          ## fração
var sd_axis_deg := 0.8       ## inclinação do eixo de rotação
var sd_bore := 0.20          ## mrad
var sd_mass := 0.002         ## fração
var wake := 0.03             ## Cl eficaz (rms) da força lateral aleatória da esteira

var disp := 1.0              ## multiplicador geral da dispersão (0 = réplica perfeita)
# Operação
var name := "Sniper de ferrolho"
var fire_mode := "ferrolho"  ## ferrolho, semi, auto
var cycle := 1.25            ## s entre disparos
var mag := 30

func mass() -> float:
	return mass_g * 1e-3

func muzzle_speed() -> float:
	return sqrt(2.0 * energy / mass())

## Rotação (rad/s). O atrito da borracha aplica um torque durante o tempo de contato:
## w = F·r·t/I, com t ~ sqrt(m/E) e I ~ m, logo w ~ hop/sqrt(E·m).
## O limite é rolar sem deslizar na borracha (velocidade ali ~35% da de saída).
func spin(h := -1.0) -> float:
	var k := hop if h < 0.0 else h
	return minf(HOP_GAIN * k / sqrt(energy * mass()), 0.35 * muzzle_speed() / (diameter_mm * 0.5e-3))

func copy() -> Loadout:
	var l := Loadout.new()
	for p in ["energy","mass_g","diameter_mm","hop","sight_height","zero_dist","zero_elev",
			"sd_speed","sd_hop","sd_axis_deg","sd_bore","sd_mass","wake","disp","name","fire_mode","cycle","mag"]:
		l.set(p, get(p))
	return l
