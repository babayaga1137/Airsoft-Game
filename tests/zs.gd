extends Node
var m
func shot(n): 
	for i in 3: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/s_%s.png" % n)
func w(n): for i in n: await get_tree().physics_frame
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(10)
	m._open_setup(); await w(20); await shot("setup"); m.setup.pick("sniper"); await w(20); await shot("setup2")
	var cc = m.setup.cfg.duplicate(); cc.skill = "Veterano"; cc.merge({"map": "medio", "wood": "media", "seed": 11, "allies": 7, "foes": 8, "cls": "assault"}, true)
	m._begin(cc); await w(20); var g = m.game; var p = m.player
	for u in g.units: if u is Bot: u.set_physics_process(false)
	await w(5); await shot("inicio")
	p.place(g.flags[0].pos + g.world.axis * 16); p.yaw = atan2(g.world.axis.x, g.world.axis.y); 
	var k = 0
	for u in g.squads[0].units.slice(1, 6): u.global_position = Vector3(0, 0, 0) + Vector3(g.flags[0].pos.x, 0, g.flags[0].pos.y) + Vector3(k * 1.6 - 3, 0, 0).rotated(Vector3.UP, p.yaw); u.global_position.y = g.world.height(u.global_position.x, u.global_position.z); u.yaw = p.yaw + PI + .5; k += 1
	for u in g.units: if u is Bot: u._animate(0.1); u.lean = 1.0 if u.id % 2 else 0.0; u._animate(0.1)
	await w(10); await shot("ponto")
	var b = g.base(1); var d = b.normalized(); p.place(b - d * 27); p.yaw = atan2(-d.x, -d.y); await w(50); await shot("zona")
	p.place(b - d * 40); await w(5); m._toggle_hop(); await w(5); await shot("hop"); m._toggle_hop()
	var c = Camera3D.new(); c.projection = 1; c.size = g.world.half * 2 + 8; c.position = Vector3(0, 90, 0); c.rotation.x = -PI / 2; c.far = 200; add_child(c); c.make_current(); m.hud.visible = false
	p.process_mode = 4; m.process_mode = 4; c.make_current(); await shot("mapa"); get_tree().quit()
