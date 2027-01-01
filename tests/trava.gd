extends Node
## Explosão sem travar: a nuvem de gás reaproveita o que a placa de vídeo já preparou, a preparação do começo da partida
## some sozinha e as 50 BBs se dividem entre dois passos. Sozinho e em sala (duas máquinas no mesmo processo).
## godot --headless --path . --fixed-fps 60 tests/trava.tscn
class Pipe:
	extends RefCounted
	var other: Net
	var mine := ""
	func send(_to, data, _rel): other._event.call_deferred(["msg", mine, data])
	func host(_c): pass
	func join(_c): pass
	func close(): pass
	func people(_a, _b): pass
	func place(_s): return "0"

var bad := 0
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)
func make():
	var v = SubViewport.new(); v.own_world_3d = true; v.size = Vector2i(320, 200); add_child(v)
	var m = load("res://main.tscn").instantiate(); v.add_child(m); m.menu.visible = false
	return m
func puffs(n): return n.find_children("*", "CPUParticles3D", true, false)
func smokes(n): return n.find_children("*", "Smoke", true, false).size()

func _ready():
	var a = make(); var b = make(); await w(5)
	var pa = Pipe.new(); var pb = Pipe.new()
	pa.other = b.net; pa.mine = "host"; pb.other = a.net; pb.mine = "amigo"; a.net._js = pa; b.net._js = pb
	var cc = a.setup.cfg.duplicate()
	cc.merge({"allies": 1, "foes": 2, "cls": "assault", "place": "mata", "map": "pequeno", "mode": "dominio"}, true)
	a.net.create("A", cc); b.net.cfg = cc.duplicate(); b.net.enter(a.net.code, "B"); b.net._event(["open", "host", ""]); await w(5)
	a._begin_net(a.net.launch(cc, a.air)); await w(3)
	ok(b.game != null and b.game.client, "partida nos dois lados")
	for u in a.game.units: if u is Bot and not u.puppet: u.set_physics_process(false)
	for x in [a, b]:
		ok(puffs(x.player.cam).size() == 1 and puffs(x.player.cam)[0].color.a == 0.0 and smokes(x.player.cam) == 1, "no começo prepara nuvem e fumaça, invisíveis")
	await w(20)
	a.bbs.shots.clear(); b.bbs.shots.clear()
	var mt = Nade._gas.material.get_rid()
	var p = a.player
	for i in 3:
		p.nades = 2; p._throw_t = 0.0
		var c0 = a.bbs.shots.size()
		p.throw_nade()
		var n = 0
		while b.bbs.shots.is_empty() and n < 600: await w(1); n += 1
		ok(c0 == 0 and a.bbs.shots.size() > 40 and b.bbs.shots.size() == 50, "granada %d: as BBs saem nos dois lados" % (i + 1))
		for x in [b]:
			var half = x.bbs.shots.filter(func(s): return s.phase == 0).size()
			ok(half == 25, "%d andam num passo e %d no outro" % [half, 50 - half])
			ok(puffs(x.game).size() == 1 and puffs(x.game)[0].mesh.material.get_rid() == mt, "mesma nuvem, material reaproveitado")
		await get_tree().create_timer(1.5).timeout
		ok(puffs(a.game).is_empty() and puffs(b.game).is_empty(), "a nuvem some")
		a.bbs.shots.clear(); b.bbs.shots.clear()
	ok(puffs(b.player.cam).is_empty() and smokes(b.player.cam) == 0, "a preparação sumiu")
	print("FIM, falhas: ", bad)
	get_tree().quit(1 if bad else 0)
