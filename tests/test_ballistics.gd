extends SceneTree
## Verificação da física. Rodar:  godot --headless --path . -s tests/test_ballistics.gd
func _init() -> void:
	var v := Validation.new().run()
	for r in v.rows:
		print("%s  %s  %s" % ["OK   " if r[0] else "FALHA", r[1], r[2]])
	print("RESULTADO: ", "tudo certo" if v.fails() == 0 else "%d falha(s)" % v.fails())
	quit(v.fails())
