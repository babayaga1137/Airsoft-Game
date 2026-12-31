extends "res://tests/zn.gd"
## Sala na cidade: quem cria escolhe o cenário e o amigo recebe o mesmo mapa.
## godot --headless --path . tests/zr.tscn
func _ready():
	var a = make(); var b = make(); await w(5)
	var pa = Pipe.new(); var pb = Pipe.new(); pa.other = b.net; pa.mine = "host"; pb.other = a.net; pb.mine = "amigo"; a.net._js = pa; b.net._js = pb
	var cc = a.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"allies": 2, "foes": 3, "place": OS.get_environment("ZR_PLACE") if OS.get_environment("ZR_PLACE") != "" else "cidade", "map": "medio"}, true)
	a.net.create("A", cc); b.net.cfg = b.setup.cfg.duplicate(); b.net.enter(a.net.code, "B"); b.net._event(["open", "host", ""]); await w(5)
	ok(b.setup.cfg.place == cc.place and b.setup._wood.visible == (cc.place == "mata"), "o saguão do amigo mostra o cenário: %s" % cc.place)
	a._begin_net(a.net.launch(cc, a.air)); await w(60)
	var f = func(m): return [m.world.clima.kind, m.world.clima.sun_dir, m.world.place, m.world.half, m.world.flags.map(func(q): return [q.name, q.pos]), m.world.obstacles.map(func(o): return [o.c, o.get("half", 0)]), m.world.builds.map(func(q): return [q.c, q.kind])]
	ok((a.world.city != null) == (cc.place != "mata") and f.call(a) == f.call(b), "mesmo mapa nos dois lados: %d construções, %d obstáculos" % [b.world.builds.size(), b.world.obstacles.size()])
	await w(300); var worst = 0.0
	for i in a.game.units.size(): if a.game.units[i] is Bot and b.game.units[i] is Bot and not a.game.units[i].puppet: worst = maxf(worst, a.game.units[i].global_position.distance_to(b.game.units[i].global_position))
	ok(worst < 2.5, "bots no mesmo lugar nas duas máquinas (diferença máxima %.1f m, com o atraso)" % worst); get_tree().quit()
