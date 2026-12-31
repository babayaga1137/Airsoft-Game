extends Node
## Quem começou a subir termina a subida: ordem nova, lance e líder afastado não a cancelam; fogo e adversário à vista, sim.
## godot --headless --path . --fixed-fps 60 tests/escadas.tscn
var g: Match
var bad := 0
func ok(c: bool, t: String) -> void:
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)
func _ready() -> void:
	seed(3)
	var air := Air.new(); air.refresh(); var bbs := BBManager.new(); bbs.air = air; add_child(bbs)
	var sfx := Sfx.new(); add_child(sfx); var w := World.new(); add_child(w)
	w.build("mata", bbs, 3, {"map": "medio", "wood": "", "place": "cidade", "weather": "nublado", "mode": "dominio"})
	g = Match.new(); add_child(g)
	g.setup(w, bbs, sfx, air, null, {"mode": "dominio", "allies": 4, "foes": 1, "skill": "Veterano", "minutes": 30.0}); w.add_flags()
	g.set_physics_process(false)
	for u in g.units: u.set_physics_process(false)
	for i in 5: await get_tree().physics_frame
	var k: Dictionary = g.nav.covers.filter(func(q: Dictionary) -> bool: return q.has("post") and not q.way.is_empty() and q.y > w.height(q.c.x, q.c.y) + 1.5 and q.c.length() < 45.0)[0]
	for what in ["nada", "ordem de avançar", "lance", "líder longe", "fogo", "adversário à vista", "esquadrão recua", "20 s sem chegar"]:
		var u: Bot = g.squads[0].units[0]
		var st := g.nav.free_near(Vector2(k.way[0].x, k.way[0].z) + Vector2(12, 0))
		u._leave_cover(); u._perch = []; u.stam.fill(); u.supp = 0.0; u.seen = false; u.target = null; u._hop = 0.0
		u.global_position = Vector3(st.x, w.height(st.x, st.y), st.y)
		u.cell.lead = u; u.task = "segurar"; u._arrived = true; u.post = k.c; u.face = k.c + k.n * 40.0
		u._take(k, Nav.spot(k, u.face))
		for i in 60: u._move(1.0 / 60)
		match what:
			"ordem de avançar": u.order("avançar", st + Vector2(30, 0), u.face)
			"lance": u.bound(null, {}, st + Vector2(10, 0), u.face)
			"líder longe":
				u.task = "seguir"
				var o: Bot = g.squads[0].units[1]
				var far: Vector2 = k.c + (k.c - u.p2()).normalized() * 28.0; o.global_position = Vector3(far.x, 0, far.y); u.cell.lead = o
			"fogo": u.supp = 0.9; u.bound(null, {}, st, u.face)
			"adversário à vista": u.seen = true; u.bound(null, {}, st, u.face)
			"esquadrão recua": u.cell.mood = "recuar"; u.bound(null, {}, st, u.face); u.cell.mood = ""
			"20 s sem chegar": u._climb_t -= 30.0; u.bound(null, {}, st, u.face)
		var got := false
		for i in 1500:
			if i % 12 == 0 and what in ["nada", "ordem de avançar", "lance", "líder longe"]: u._decide(0.2)
			u._move(1.0 / 60)
			if u._in_cover() and u.global_position.y > k.y - 0.3: got = true; break
		if what in ["nada", "ordem de avançar", "lance", "líder longe"]: ok(got, "%s: chega ao posto de cima" % what)
		else: ok(not got and u.global_position.y < k.y - 1.0, "%s: larga a subida" % what)
	print("FIM, falhas: ", bad); get_tree().quit()
