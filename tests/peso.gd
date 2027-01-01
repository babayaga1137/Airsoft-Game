extends Node
## Peso da arma por classe: atraso no giro, tempo para assentar, arranque do corpo, tempo de mirar e direção da BB.
## godot --headless --path . --fixed-fps 60 tests/peso.tscn (PESO_IMG=1, com xvfb, grava imagens em /tmp)
const KS := ["assault", "dmr", "sniper", "support"]
var m

func ok(c, t): print("OK     " if c else "FALHA  ", t)
func deg(v): return rad_to_deg(v)

## Giro de `a` graus em 0,15 s a `fps`: [maior atraso, tempo até ficar abaixo de 0,1 grau, o quanto passou do ponto].
func flick(w, a, fps):
	var h = Heft.new(); var top = 0.0; var t = 0.0; var late = 0.0; var over = 0.0
	for i in fps * 2:
		var dt = 1.0 / fps; var b = clampf(0.15 - t, 0.0, dt) / 0.15; t += dt
		h.tick(dt, w, Vector2(0, deg_to_rad(a) * b), Vector3.ZERO, false)
		top = maxf(top, -h.lag.y)
		if t > 0.15: over = maxf(over, h.lag.y)
		if absf(deg(h.lag.y)) > 0.1: late = t - 0.15
	return [deg(top), late, deg(over)]

func rising(r, i): return range(1, r.size()).all(func(j): return r[j][i] > r[j - 1][i])

func snap(n):
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/peso-%s.png" % n)

func _ready():
	for a in [2.0, 40.0]:
		var r = KS.map(func(w): return flick(w, a, 60))
		for i in 4: print("  giro de %d graus, %s: atraso %.2f graus, assenta em %.2f s, passa %.2f graus" % [a, KS[i], r[i][0], r[i][1], r[i][2]])
		ok(rising(r, 0) and rising(r, 1) and rising(r, 2), "giro de %d graus: cresce de Assault a DMR, Sniper e Support nos três" % a)
	for w in KS:
		var x = flick(w, 40.0, 30); var y = flick(w, 40.0, 144)
		ok(absf(x[0] - y[0]) < 0.3 and absf(x[2] - y[2]) < 0.1, "%s: igual a 30 e a 144 quadros/s (atraso %.2f e %.2f graus, passa %.2f e %.2f)" % [w, x[0], y[0], x[2], y[2]])
	m = load("res://main.tscn").instantiate(); add_child(m)
	for i in 5: await get_tree().physics_frame
	m.menu.visible = false
	var img = OS.get_environment("PESO_IMG") != ""; var aims = []; var steps = []
	for w in KS:
		var cc = m.setup.cfg.duplicate(); cc.merge({"allies": 1, "foes": 1, "cls": w, "seed": 7, "mode": "dominio"}, true); m.start("mata", cc)
		for i in 5: await get_tree().physics_frame
		for u in m.game.units: if u is Bot: u.set_physics_process(false); u.collision_layer = 0
		var p = m.player; p.set_process(false); p.set_physics_process(false); p.raised = false; p._raise = 0.0; p.velocity = Vector3.ZERO; p._vel = Vector3.ZERO
		for i in 240: p._aim(1.0 / 60)
		ok(p.hold.transform.is_equal_approx(Transform3D()) and p.aim_dir().angle_to(-p.cam.global_basis.z) < 1e-4, "%s parada: aponta para o centro da tela" % w)
		# arranque de lado: a arma fica para trás
		p.velocity = p.cam.global_basis.x * p.SPEED["em pé"]; var side = 0.0
		for i in 40: p._aim(1.0 / 60); side = minf(side, p.hold.position.x)
		p.velocity = Vector3.ZERO
		for i in 240: p._aim(1.0 / 60)
		steps.append([-side])
		p.scoped = true
		if w == "support": ok(not p.scoped, "Support segue sem mirar")
		else:
			var n = 0
			while p.gun.position.distance_to(p.aim_pos()) > 0.012 and n < 120: p._aim(1.0 / 60); n += 1
			aims.append([n / 60.0])
			for i in 60: p._aim(1.0 / 60)
		for i in 5: p.yaw -= 0.02; p._aim(1.0 / 60)
		var d = -p.barrel().z; var g = p.aim_dir(); var far = g.angle_to(-p.cam.global_basis.z)
		ok(far > 0.01 and (-p._level().z).angle_to(g) < 1e-4 and d.angle_to(g) < 0.02 and d.angle_to(g) < far, "%s girando: arma a %.2f graus do olhar, e a BB segue a arma (%.2f graus, zero e altura da mira)" % [w, deg(far), deg(d.angle_to(g))])
		if p.lens: ok((-p.lens_cam.global_basis.z).angle_to(g) < 1e-4 and p.cam.unproject_position(p.lens.global_position).distance_to(p.aim_px()) < 1.0, "%s: lente, retículo e arma no mesmo eixo" % w)
		if img: await snap(w)
		p.yaw += 2.5; p._aim(1.0 / 60); ok(p.heft.lag == Vector2.ZERO, "%s: posto em outro lugar, sem atraso" % w)
	print("  arranque de lado, m: ", steps, "   tempo de mirar, s: ", aims)
	ok(rising(steps, 0), "arranque: quanto mais pesada, mais fica para trás")
	ok(rising(aims, 0), "levar ao olho: Assault, DMR e Sniper, do mais rápido ao mais lento")
	print("FIM"); get_tree().quit()
