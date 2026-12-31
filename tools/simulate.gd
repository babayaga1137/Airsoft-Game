extends SceneTree
## Partida só de bots, sem tela: mede comportamento da IA e custo de processamento.
## godot --headless --path . -s tools/simulate.gd -- modo n nivel segundos semente [mapa] [mata] [cenário] [clima]
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	root.add_child(load("res://tools/sim_node.gd").new(a))
