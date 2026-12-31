extends Node
## BBs por carregador e no total de cada classe, na pessoa e no bot, gastando tudo.
## Conferência: godot --headless --path . --fixed-fps 60 tests/municao.tscn
const WANT := {"assault": [50, 840], "dmr": [35, 600], "support": [1200, 3600], "sniper": [20, 196], "pistol": [24, 96]}
var m
var bad := 0
func w(n): for i in n: await get_tree().physics_frame
func ok(c, t):
	if not c: bad += 1
	print("OK     " if c else "FALHA  ", t)
func _ready():
	m = load("res://main.tscn").instantiate(); add_child(m); await w(5); m.menu.visible = false
	var cc = m.setup.cfg.duplicate(); cc.merge({"allies": 4, "foes": 5, "cls": "assault", "map": "medio", "seed": 7, "mode": "dominio"}, true); m.start("mata", cc); await w(5)
	var bots = m.game.units.filter(func(u): return u is Bot)
	for b in bots: b.set_physics_process(false)
	m.game._quiet = -1e9
	var p = m.player
	for c in WANT:
		if c == "pistol": p.become("assault", ""); p.swap(1)
		else: p.become(c, "")
		var first = p.ammo; var sum = p.ammo; var mags = 1
		while p.spare > 0 and mags < 40:
			p.ammo = 0; p._reload(); p.reload_t = 0.001; await w(2); sum += p.ammo; mags += 1
		ok(first == WANT[c][0] and sum == WANT[c][1] and Roster.total(c) == sum, "%s: %d no carregador, %d no total, em %d carregadores" % [c, first, sum, mags])
		p.ammo = 0; p._reload(); ok(p.reload_t <= 0.0, "  sem extras, não recarrega")
	p.become("dmr", ""); p.spare = 1; p.ammo = 6; p._reload(); ok(p.reload_t <= 0.0, "não troca 6 BBs pelo último carregador, de 5")
	p.ammo = 4; p._reload(); ok(p.reload_t > 0.0, "com 4, troca"); p.reload_t = 0.0
	for c in Roster.ORDER:
		var got = bots.filter(func(b): return b.cls == c)
		if got.is_empty(): ok(false, "faltou bot " + c); continue
		var b = got[0]; var sum = b.ammo; var first = b.ammo; var n = 0
		while b.spare > 0 and n < 40:
			b.ammo = 0; b.reload_t = 0.001; b._physics_process(1.0 / 60.0); sum += b.ammo; n += 1
		ok(first == WANT[c][0] and sum == WANT[c][1], "bot %s: %d no carregador, %d no total" % [c, first, sum])
	print("FIM, falhas: ", bad); get_tree().quit(1 if bad else 0)
