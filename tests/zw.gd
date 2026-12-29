extends Node3D
func _ready():
	var env = Environment.new(); env.background_mode = 1; env.background_color = Color("6d7a70"); env.ambient_light_source = 2; env.ambient_light_color = Color.WHITE; env.ambient_light_energy = .7
	var we = WorldEnvironment.new(); we.environment = env; add_child(we)
	var sun = DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, 150, 0); add_child(sun)
	var a = OS.get_cmdline_user_args()
	var list = a[0].split(","); var i = 0
	for q in list:
		var p = q.split(":"); var n = Node3D.new(); add_child(n)
		var s = Kit.soldier(n, p[0], Match.COLORS[i % 2], p[1]); s.body.position.y = .84
		n.position = Vector3((i - (list.size() - 1) * .5) * .95, 0, 0); n.rotation.y = float(p[2]) if p.size() > 2 else .5
		i += 1
	var c = Camera3D.new(); c.fov = 30; c.position = Vector3(0, 1.0, -5.4); add_child(c); c.look_at(Vector3(0, .9, 0))
	for k in 6: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[1]); get_tree().quit()
