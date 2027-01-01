class_name Stamina
extends RefCounted
## Fôlego para correr, de 0 a 1. Correndo, acaba em RUN segundos. Parado, andando ou agachado, volta em REFILL segundos,
## mas só depois de WAIT sem correr; cada raspão recomeça essa espera.

const RUN := 10.0
const REFILL := 10.0
const WAIT := 3.0
const JUMP := 0.25               ## cada pulo; com menos que isto não se pula
const GASP := 0.25               ## com isto ou menos fica ofegante
const CALM := 0.30               ## e só para quando volta até aqui
const AGAIN := 0.1               ## depois de zerar, só corre de novo com isto: sem ele, quem segura Shift correria aos trancos [arbitrado]

var left := 1.0
var cap := 1.0                   ## quanto a barra rende: 1.3 = 30% mais corrida e pulos mais baratos (SMG)
var wait := 0.0                  ## s até começar a voltar
var tired := false               ## zerou e ainda não pode correr
var winded := false              ## ofegante: a mira oscila
var lack := 0.0                  ## s de aviso na barra: quis pular sem ter com quê

func can() -> bool:
	return not tired

## Paga um pulo, se houver com quê.
func jump() -> bool:
	if left < JUMP / cap - 1e-4:
		lack = 0.6
		return false
	left = maxf(0.0, left - JUMP / cap)
	wait = WAIT
	tired = tired or left <= 1e-4
	_gasp()
	return true

func _gasp() -> void:
	winded = left <= GASP + 1e-4 or winded and left < CALM - 1e-4

func tick(dt: float, running: bool) -> void:
	lack = maxf(0.0, lack - dt)
	if running:
		wait = WAIT
		left = maxf(0.0, left - dt / (RUN * cap))
		if left <= 0.0:
			tired = true
		_gasp()
		return
	var t := dt - wait               # o que sobra deste quadro depois da espera
	wait = maxf(0.0, wait - dt)
	if t > 0.0:
		left = minf(1.0, left + t / REFILL)
	if left >= AGAIN:
		tired = false
	_gasp()

## Suprimido: a volta espera de novo.
func scare() -> void:
	wait = WAIT

func fill(k := 1.0) -> void:
	left = clampf(k, 0.0, 1.0)
	wait = 0.0
	tired = left < AGAIN
	winded = false
	_gasp()
