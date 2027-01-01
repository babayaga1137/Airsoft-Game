extends Node
## Segunda primária de cada classe e drum mag. ARMAS_IMG=1 (com xvfb) grava imagens; ARMAS_SALA=1 só a sala.
var bad := 0
var m
func ok(c: bool, t: String) -> void:
	print(("ok  " if c else "FALHOU  ") + t)
	if not c: bad += 1
func w(n: int) -> void:
	# sem desenhar enquanto espera: precisa de --fixed-fps
	for i in n:
		RenderingServer.render_loop_enabled = i >= n - 4
		get_tree().paused = false
		await get_tree().physics_frame
func near(a: float, b: float, e := 0.02) -> bool: return absf(a / b - 1.0) <= e
## Até onde a BB fica a 15 cm da linha de mira, com o zero de cada uma, e onde toca o chão.
func reach(l: Loadout, air: Air) -> Array:
	var t = Solver.run(l, air, l.zero_elev, 140.0, 60.0)
	var d := 0.0
	for i in range(1, t.y.size()):
		if i > l.zero_dist and t.y[i] < -0.15:
			d = i - 1 + (-0.15 - t.y[i - 1]) / (t.y[i] - t.y[i - 1]); break
	return [d, Solver.run(l, air, l.zero_elev).land]
func settle(c: String, load: float) -> Array:
	var h = Heft.new()
	var far := 0.0
	for i in 12: h.tick(1 / 60.0, c, Vector2(0, deg_to_rad(40.0 / 12)), Vector3.ZERO, false, load); far = maxf(far, absf(h.lag.y))
	var t := 0.0; var last := 0.0
	while t < 4.0:
		h.tick(1 / 240.0, c, Vector2.ZERO, Vector3.ZERO, false, load); t += 1 / 240.0
		if h.lag.length() > far * 0.1: last = t
	return [rad_to_deg(far), last]
func run_out(cap: float) -> float:
	var s = Stamina.new(); s.cap = cap; var t := 0.0
	while s.can(): s.tick(0.01, true); t += 0.01
	return t
func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Parts.CFG))
	if OS.get_environment("ARMAS_IMG") != "": await pics(); get_tree().quit(); return
	var air = Air.new().calm()
	var g := {}
	for k in Roster.WEAPONS: g[k] = Roster.make(k, air)
	print("-- valores")
	ok(near(g.smg.energy, g.assault.energy * 0.7), "MP5: %.2f J contra %.2f" % [g.smg.energy, g.assault.energy])
	ok(near(run_out(1.3), 13.0, 0.01) and near(run_out(Roster.info("srs").stamina), 12.0, 0.01), "stamina: 13 s com a MP5 e 12 s com a SRS, contra %.1f" % run_out(1.0))
	var a = reach(g.dmr, air); var b = reach(g.svd, air)
	ok(near(b[0], a[0] * 1.15, 0.015) and near(b[1], a[1] * 1.15, 0.015), "Dragunov: reta até %.1f m contra %.1f (%+.1f%%); chão a %.1f contra %.1f (%+.1f%%)" % [b[0], a[0], (b[0] / a[0] - 1) * 100, b[1], a[1], (b[1] / a[1] - 1) * 100])
	ok(g.svd.energy == g.dmr.energy and is_equal_approx(g.svd.cycle, 0.8), "Dragunov: mesma energia, um tiro a cada 0,8 s")
	ok(near(g.support.cycle / g.pkm.cycle, 0.7) and g.pkm.mag == 300, "PKM: %.1f BBs/s contra %.1f, caixa de %d" % [1 / g.pkm.cycle, 1 / g.support.cycle, g.pkm.mag])
	ok(near(g.srs.cycle / g.sniper.cycle, 1.3), "SRS: ferrolho em %.1f s contra %.1f" % [g.srs.cycle, g.sniper.cycle])
	var h0 = settle("sniper", 1.0); var h1 = settle("srs", 0.7)
	ok(near(h1[0], h0[0] * 0.7, 0.05) and near(h1[1], h0[1] * 0.7, 0.05), "SRS: atraso %.1f graus contra %.1f, assenta em %.2f s contra %.2f" % [h1[0], h0[0], h1[1], h0[1]])
	h0 = settle("assault", 1.0); h1 = settle("assault", 1.3)
	ok(near(h1[0], h0[0] * 1.3, 0.05) and near(h1[1], h0[1] * 1.3, 0.12), "drum: atraso %.1f graus contra %.1f, assenta em %.2f s contra %.2f" % [h1[0], h0[0], h1[1], h0[1]])
	for k in Roster.WEAPONS:
		var d = Roster.class_of(k)
		ok(Roster.total(k) == Roster.total(d), "%s: %d BBs por vida, como a %s" % [Roster.info(k).gun, Roster.total(k), Roster.info(d).gun])
	var q = Roster.pack("assault", true)
	ok(q.mag == 75 and q.mag * q.spare + q.last == Roster.total("assault"), "drum: %s" % str(q))
	var l = Loadout.new(); Roster.apply(l, "assault"); l.disp = 2.0
	var d0 = Parts.stock("assault"); var d1 = Parts.stock("assault"); d1.pente = "drum"
	Parts.apply(l, "assault", d1); Parts.apply(l, "assault", d1)
	ok(l.mag == 75 and is_equal_approx(l.disp, 2.6), "drum posto duas vezes soma uma só")
	Parts.apply(l, "assault", d0); ok(l.mag == 50 and is_equal_approx(l.disp, 2.0), "tirado, volta ao que era")
	Roster.apply(l, "svd"); Roster.apply(l, "svd"); ok(is_equal_approx(l.k_cd, g.svd.k_cd), "hop-up da Dragunov uma vez só")
	Roster.apply(l, "sniper"); ok(is_equal_approx(l.k_cd, 1.0) and is_equal_approx(l.k_decay, 1.0), "e sai com ela")
	ok(Parts.clean_looks({"primaria": {"assault": "srs", "dmr": 7}}).primaria == {"assault": "assault", "dmr": "dmr", "support": "support", "sniper": "sniper"}, "arma de outra classe vinda da rede é recusada")
	print("-- na partida")
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5)
	if OS.get_environment("ARMAS_SALA") == "":
		for c in Roster.PRIMARY: Parts.take(Roster.PRIMARY[c][1])
		Parts.keep("smg", d1)
		var cc = m.setup.cfg.duplicate(); cc.merge({"allies": 2, "foes": 3, "cls": "assault", "map": "pequeno", "seed": 7, "mode": "dominio"}, true)
		m.start("mata", cc); await w(5)
		var p = m.player
		ok(p.wep == "smg" and p.cls == "assault" and p.ammo == 75 and p.spare == q.spare and is_equal_approx(p.stam.cap, 1.3) and is_equal_approx(p._load(), 1.3) and is_equal_approx(p.load_.disp, 1.3), "Assault entra com a MP5 e o drum")
		ok(m.game.units.all(func(u): return u is Player or u.main_gun() == u.cls), "bots com as de fábrica")
		p.swap(1); ok(p.wep == "pistol" and is_equal_approx(p.stam.cap, 1.3) and is_equal_approx(p._load(), 1.0), "pistola na mão: stamina continua, inércia do drum não"); p.swap(0)
		for c in ["dmr", "support", "sniper"]:
			p.become(c, ""); await w(3)
			var k = Roster.PRIMARY[c][1]
			ok(p.wep == k and p.cls == c and p.ammo == Roster.pack(k).mag and p.optic == ("none" if c == "support" else "scope"), "%s com %s" % [c, Roster.info(k).gun])
			p.active = true; p.stance = "em pé"; p.pitch = 0.5; p.cooldown = 0.0; p.shoot(); await w(2)
			ok(p.cooldown > p.load_.cycle - 0.1 and m.bbs.shots.any(func(s): return s.from == p and s.weapon == k and is_equal_approx(s.bb.k_cd, p.load_.k_cd)), "  atira")
			p.ammo = 1; var sp = p.spare; p._reload(); var t := 0.0
			while p.reload_t > 0.0 and t < 9.0: await w(1); t += 1 / 60.0
			ok(p.ammo == Roster.next_mag(k, sp) and p.spare == sp - 1, "  recarrega em %.1f s" % t + ("" if t < 9.0 else " pausa=%s vivo=%s" % [get_tree().paused, p.alive]))
			if c == "sniper": p.scoped = true; ok(p.scope_aim(), "  a luneta da SRS brilha")
		Parts.take("sniper"); ok(p.wep == "srs", "troca no meio da vida não muda a arma na mão")
		p.revive(p.p2()); ok(p.wep == "sniper" and p.ammo == 20, "e vale na vida seguinte")
		Parts.take("smg"); var b0 = m.game.units.filter(func(u): return u is Bot and u.cls == "assault" and u.team == p.team)
		if not b0.is_empty(): p.take_over(b0[0].state()); ok(p.wep == "smg" and p.spare <= q.spare and p.ammo <= 75, "assumir um bot: a sua arma, com as BBs dele (%d e %d)" % [p.ammo, p.spare])
		m._open_armory("smg", "menu"); await w(2)
		ok(m.armory._rows.pente[0].visible and m.armory._rows.primaria[1].item_count == 2, "tela de peças: arma e carregador")
		m.armory.show_gun("sniper"); m.armory._change("primaria", "srs"); ok(m.armory.wep == "srs" and Parts.primary("sniper") == "srs" and not m.armory._rows.pente[0].visible, "escolher ali já leva")
		for k in Roster.WEAPONS: m.armory.show_gun(k); await w(1)
		m._close_armory()
	m.queue_free(); await w(5)
	m = null
	await room()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Parts.CFG))
	print("RESULTADO: ", "tudo certo" if bad == 0 else "%d falhas" % bad)
	get_tree().quit(bad)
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

func make():
	var v = SubViewport.new()
	v.own_world_3d = true
	add_child(v)
	var x = load("res://main.tscn").instantiate()
	v.add_child(x)
	x.menu.visible = false
	return x

## Duas máquinas no mesmo processo, com um arquivo de peças só: cada uma lê o que está nele na hora.
func room() -> void:
	print("-- na sala")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Parts.CFG))
	var a = make(); var b = make(); await w(5)
	var pa = Pipe.new(); var pb = Pipe.new()
	pa.other = b.net; pa.mine = "host"; pb.other = a.net; pb.mine = "amigo"
	a.net._js = pa; b.net._js = pb
	var cc = a.setup.cfg.duplicate(); cc.merge({"allies": 1, "foes": 1, "cls": "assault", "map": "pequeno", "mode": "dominio"}, true)
	a.net.create("A", cc)
	var dd = Parts.stock("smg"); dd.pente = "drum"; Parts.keep("smg", dd); Parts.take("smg")
	b.net.cfg = cc.duplicate(); b.net.enter(a.net.code, "B"); b.net._event(["open", "host", ""]); await w(5)
	a._begin_net(a.net.launch(cc, a.air)); await w(30)
	var f = a.game.units[b.game.player.id]; var h = b.game.units[a.game.player.id]; var p = b.player
	ok(p.wep == "smg" and f.main_gun() == "smg" and Parts.has_drum(f.looks.smg) and h.main_gun() == "assault", "quem hospeda vê a MP5 com drum do amigo; o amigo vê a M4")
	p.cooldown = 0.0; p.shoot(); await w(6)
	ok(a.game.bbs.shots.any(func(s): return s.from == f and s.weapon == "smg"), "o tiro da MP5 chega a quem hospeda")
	p.ammo = 1; p._reload(); await w(40)
	ok(f.reloading and f._re.gun == "smg", "e a recarga aparece nele"); p.reload_t = 0.0
	Parts.take("assault"); b.net.send_looks(); await w(6)
	ok(f.main_gun() == "smg", "troca no meio da vida: nada muda ainda")
	a.game.apply_out(f); await w(3); a.game.respawn[f] = 0.01; await w(30)
	ok(f.alive and p.alive and p.wep == "assault" and f.main_gun() == "assault", "na volta os dois lados mostram a M4")
	a.queue_free(); b.queue_free(); await w(3)
func snap(vp: Viewport, n: String) -> void:
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png("/tmp/img/%s.png" % n)
func pics() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/img")
	var vp = SubViewport.new(); vp.size = Vector2i(1500, 560); vp.own_world_3d = true; vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; add_child(vp)
	var e = Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color("c9d0d4"); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color.WHITE; e.ambient_light_energy = 0.9
	var we = WorldEnvironment.new(); we.environment = e; vp.add_child(we)
	var sun = DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, 50, 0); sun.light_energy = 1.4; vp.add_child(sun)
	var cam = Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 0.46; vp.add_child(cam)
	for k in ["smg", "assault", "svd", "pkm", "srs"]:
		for drum in ([false, true] if Parts.GUNS[k].has("drum") else [false]):
			var look = Parts.stock(k)
			if drum: look.pente = "drum"
			var n = Kit.gun(k, false, look); vp.add_child(n)
			for s in [1.0, -1.0]:
				cam.position = Vector3(s * 2.0, 0.0, -0.25); cam.look_at(Vector3(0, 0.0, -0.25))
				await w(2); await snap(vp, "%s%s_%s" % [k, "_drum" if drum else "", "dir" if s > 0 else "esq"])
			n.queue_free()
	vp.queue_free()
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5)
	for c in Roster.PRIMARY: Parts.take(Roster.PRIMARY[c][1])
	var dd = Parts.stock("smg"); dd.pente = "drum"; Parts.keep("smg", dd)
	m._open_setup() if m.has_method("_open_setup") else null
	m.menu.visible = false; m.setup.visible = true; m.setup.pick("assault"); await w(10); await snap(get_viewport(), "menu")
	m.setup.visible = false
	m._open_armory("smg", "menu"); await w(10); await snap(get_viewport(), "pecas"); m._close_armory()
	var cc = m.setup.cfg.duplicate(); cc.merge({"allies": 0, "foes": 0, "cls": "assault", "map": "pequeno", "seed": 7, "mode": "dominio", "weather": "sol"}, true)
	m.start("mata", cc); await w(30); m.menu.visible = false; m.hud.visible = true
	var p = m.player
	for c in Roster.PRIMARY:
		p.become(c, ""); await w(40); await snap(get_viewport(), "mao_" + c)
		p.ammo = 1; p._reload()
		for f in 3: await w(int(p.reload_t * 60 / 4)); await snap(get_viewport(), "recarga_%s%d" % [c, f])
		await w(200); p.scoped = true; await w(40); await snap(get_viewport(), "mira_" + c)
