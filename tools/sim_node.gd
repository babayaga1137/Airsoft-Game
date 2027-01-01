extends Node
var a: PackedStringArray
var g: Match
var trace := {}
var ev := []
var tasks := {}
var cov := 0
var n := 0
var post := 0                    ## amostras em janela, parapeito ou trincheira
var high := 0                    ## amostras num andar ou plataforma
var stuck := {}
var ms := 0.0
var msmax := 0.0
var frames := 0
var w0: World
var peak := 0
var booms := 0
var falls := 0                   ## abatidos, socorridos e sem socorro
var saves := 0
var bleeds := 0
var pulls := {}
var near := [0, 0.0, 0, 0, 0.0]        ## amostras, m até o companheiro mais próximo, a até 15 m; e do esquadrão: amostras em grupo, setor vigiado em graus
var turns := {}                        ## maleta: vezes que cada coisa aconteceu
var hot_t := [0.0, 0.0]                ## s com a maleta dentro da própria zona
var zt := [0.0, 0.0, 0.0, 0.0]         ## Zona única: s com cada time pontuando, em empate e vazia
var zin := [0.0, 0.0]
var zl := -1
var zswap := 0
var zd := [INF, 0.0]
var first := -1                        ## time que a pegou primeiro
var own_t := [0.0, 0.0, 0.0]           ## s com cada time e no chão
var mates := [0, 0, 0.0]               ## do esquadrão: amostras, a até 20 m do centro dele, distância
var tries := {}                        ## idas de socorro: [quem, abatido, vez] -> caiu no caminho ou aplicando
var went := {}                         ## quem -> [última vez indo socorrer, chave da ida]
var late := {}                         ## idas em que o socorrista caiu durante ou até 5 s depois
var crawls := {}                       ## abatidos que se arrastaram
var lie := {}                          ## abatido e vez -> [caiu à vista de quem o derrubou, saiu da vista antes de alguém o puxar, amostras no chão, delas à vista de algum adversário, s até sair, s de contagem]
var aid := {}                          ## socorrista -> [abatido, vez, fase]: a ida em curso
var side := [[0, 0, 0, 0, 0], [0, 0, 0, 0, 0]]      ## por time: quedas, socorros, idas, idas em que o socorrista caiu, quedas até 8 s depois do torniquete
var fears := {}
var fate := [{}, {}]
var ends := {}                         ## como cada ida acabou -> vezes
var whys := {}                         ## por que o mais próximo do esquadrão não foi (Bot.aid_why) -> s
var alone := [0, 0]                    ## sem socorro: sem ninguém de pé a até 40 m ao cair; nunca teve socorrista
var had := {}                          ## abatido e vez -> [m até o companheiro mais próximo ao cair, teve socorrista]
var healed := {}                       ## socorrido e quem socorreu -> [s, caso]
var relapse := [0, 0]                  ## socorridos e socorristas que caíram até 8 s depois do torniquete
var close := 0                         ## caíram a até 8 m de um companheiro abatido
var tiers := [[0, 0, 0, 0], [0, 0, 0, 0]]      ## por time: amostras em abrigo, por nível (Nav.TIERS)
var where := {}                        ## time, tarefa e situação -> [s perto do adversário, s à vista dele]
var state := {}                        ## unidade -> tarefa e situação há até 0,1 s
var lost := {}                         ## time, tarefa e situação em que foi atingido -> vezes
var move := {}                         ## time -> [amostras andando com adversário a até 60 m, à vista dele, sem companheiro a até 15 m, com alguém abrigado cobrindo, m à vista, s]
var pal := [0, 0, 0, 0.0]              ## atirando sem ver: amostras, palpite a até 3 m e a até 8 m de um adversário de pé, soma da distância
var press := {}                        ## time -> [amostras de gente de pé, delas com supressão acima de 0,3, soma da supressão, amostras com o foco do esquadrão conhecido, delas atirando sem ver]
var denies := 0                         ## hits que highlanders não acusaram, pelo menos um grito cada
var graves := [[], []]
var again := [[0, 0], [0, 0]]          ## por time: quedas, e quantas a até 13 m de duas ou mais dos seus nos 90 s anteriores
var was := {}                          ## esquadrão -> onde estava cada um há 3 s
var moods := {}                        ## força real e decisão do esquadrão -> [amostras, foi para cima, recuou]
var open := [[0, 0.0, 0.0, 0.0, 0, 0.0], [0, 0.0, 0.0, 0.0, 0, 0.0]]      ## por time, esquadrões com adversário a até 60 m: amostras, m até o centro, m até o mais próximo, graus vigiados pelo esquadrão, amostras de gente, delas em abrigo
var pairs := [[0, 0.0, 0, 0.0], [0, 0.0, 0, 0.0]]      ## por time, dois esquadrões perto dos mesmos adversários: amostras, ângulo entre eles visto de lá, com mais de 50 graus, m entre eles
var shock := [[0, 0, 0], [0, 0, 0]]    ## por time de quem acertou: hits, de lado ou por trás (mais de 60 graus de para onde o outro olhava), de quem o time do outro não conhecia
var judge := {}                        ## time -> por força real (0 inferior, 1 igual, 2 superior): [amostras, foi para cima, recuou, perdeu alguém, com alguém isolado (nenhum dos seus a até 15 m), uns para a frente e outros para trás]
var told := [0, 0]
var fob := [[0, 0, 0, 0, 0], [0, 0, 0, 0, 0]]      ## por time: FOBs montadas, tiros levados, destruídas, voltas nela, voltas na base
var own := 0                           ## socorros feitos por gente do esquadrão
func _init(args := PackedStringArray()) -> void: a = args
func _ready() -> void:
	seed(int(a[4]))
	var air := Air.new(); air.shelter = 0.35; air.refresh()
	var bbs := BBManager.new(); bbs.air = air; add_child(bbs)
	var sfx := Sfx.new(); add_child(sfx)
	var w := World.new(); add_child(w); w0 = w; w.build("mata", bbs, int(a[4]), {"map": a[5] if a.size() > 5 else "", "wood": a[6] if a.size() > 6 else "", "place": a[7] if a.size() > 7 else "", "weather": a[8] if a.size() > 8 else "nublado", "mode": a[0]})
	g = Match.new(); add_child(g)
	g.setup(w, bbs, sfx, air, null, {"mode": a[0], "allies": int(a[1]), "foes": int(a[1]), "skill": a[2], "minutes": float(a[3]) / 60.0 if a[0] in ["posse", "zona", "sequencia"] else 30.0})
	if g.flagged(): w.add_flags()
	bbs.units = g.units
	bbs.impact.connect(func(i):
		if i.kind == "corpo" and i.shot.bounces == 0: g.body_hit(i.node, i.shot.from, i.shot.muzzle.distance_to(i.pos), i.energy, i.shot.med, i.shot.weapon))
	bbs.impact.connect(func(i):
		if i.shot.bounces == 0 and i.node and i.node.has_meta("fob"):
			var f = i.node.get_meta("fob")
			if i.shot.from.team != f.team: fob[f.team][1] += 1
			g.fob_shot(f, i.shot.from, i.shot.weapon))
	g.fob_placed.connect(func(u, p, t): fob[u.team][0] += 1; ev.append("%5.0fs FOB %s, a %.0f m da outra base" % [t, Match.TEAMS[u.team], Vector2(p.x, p.z).distance_to(g.base(1 - u.team))]))
	g.fob_known.connect(func(t): told[t] += 1)
	g.fob_broken.connect(func(_t, _by): fob[_t][2] += 1)
	g.revived.connect(func(u, p): fob[u.team][3 if g.fobs[u.team] and g.fobs[u.team].p2().distance_to(p) < 9.0 else 4] += 1)
	g.feed.connect(func(t, k): ev.append("%5.0fs %s: %s" % [g.clock, Match.TEAMS[k], t]))
	g.nade_burst.connect(func(_n, _p, _s): booms += 1)
	g.hit_called.connect(func(x, by, _d, _e, _w):
		if healed.has(x) and g.clock - healed[x][0] < 8.0:
			var c = g.squads[x.team].contacts.get(by)
			print("RECAIDA %s %.1f %.1f %.0f %s %s %s %s %s" % ["quem socorreu" if healed[x][1] else "socorrido", g.clock - healed[x][0], x.p2().distance_to(healed[x][2]), x.p2().distance_to(by.p2()), "conhecido" if c and healed[x][0] - c.t < 10.0 else "novo", "vendo" if x.seen else "-", x.task, "abrigo" if x.cov_k != null else "-", x.stance])
		falls += 1
		if by != null and by.team != x.team:
			var to: Vector2 = by.p2() - x.p2()
			var kn = x.squad.contacts.get(by)
			shock[by.team][0] += 1
			shock[by.team][1] += int(absf(angle_difference(x.yaw, atan2(-to.x, -to.y))) > PI / 3)
			shock[by.team][2] += int(kn == null or g.clock - kn.t > 5.0)
		side[x.team][0] += 1
		if aid.has(x): side[x.team][3] += 1
		if healed.has(x) and g.clock - healed[x][0] < 8.0: side[x.team][4] += 1
		if aid.has(x): _end(x, "atingido " + aid[x][2])
		if healed.has(x) and g.clock - healed[x][0] < 8.0: relapse[healed[x][1]] += 1
		if state.has(x): lost["%d %s" % [x.team, state[x]]] = lost.get("%d %s" % [x.team, state[x]], 0) + 1
		if went.has(x) and g.clock - went[x][0] < 5.0: late[went[x][1]] = true
		again[x.team][0] += 1
		again[x.team][1] += int(graves[x.team].filter(func(q): return g.clock - q[1] < 90.0 and q[0].distance_to(x.p2()) < 13.0).size() >= 2)
		graves[x.team].append([x.p2(), g.clock])
		if going(x): tries[[x, x.rescue, x.rescue.deaths]] = true
		if g.downed.keys().any(func(d): return d.team == x.team and d.p2().distance_to(x.p2()) < 8.0): close += 1)
	g.saved.connect(func(x, y): side[x.team][1] += 1; _end(y, "socorreu"); healed[x] = [g.clock, 0, x.p2()]; healed[y] = [g.clock, 1, y.p2()]; saves += 1; own += int(x.cell == y.cell))
	g.denied.connect(func(_x, _y): denies += 1)
	g.bled.connect(func(x):
		bleeds += 1
		for u in aid.keys():
			if aid[u][0] == x: _end(u, "não deu tempo " + aid[u][2])
		var h: Array = had.get([x, x.deaths], [0.0, false])
		alone[0] += int(h[0] > 40.0); alone[1] += int(not h[1]))
	g.ended.connect(func(x, y): ev.append("%5.0fs FIM vencedor %s (%s)" % [g.clock, x, y]))
	g.case_moved.connect(func(k, x, _p): turns[k] = turns.get(k, 0) + 1; ev.append("%5.0fs maleta %s %s placar %.0f %.0f" % [g.clock, k, x.nick if x else "", g.points[0], g.points[1]]))
	for u in g.units: trace[u] = []
	set_meta("bbs", bbs)
func _physics_process(_d: float) -> void:
	frames += 1
	if g.maleta: own_t[g.case_team()] += _d; first = g.case_team() if first < 0 else first
	if g.mode == "zona":
		var zo := g.zone_team()
		zt[zo if zo >= 0 else (2 if g.inside[0] > 0 else 3)] += _d
		for t in 2: zin[t] += g.inside[t] * _d
		if g.hot.lead != zl: zl = g.hot.lead; zswap += 1
		var zb := g.hot.at[0].distance_to(g.base(0)); zd = [minf(zd[0], zb), maxf(zd[1], zb)]
	if g.maleta and g.scoring(): hot_t[g.case_team()] += _d
	var bbs: BBManager = get_meta("bbs")
	peak = maxi(peak, bbs.shots.size())
	if frames > 5:
		var m := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		ms += m; msmax = maxf(msmax, m)
	for d in g.downed:
		if g.downed[d].puller == null and d.speed > 0.1: crawls[[d, d.deaths]] = true
		if g.downed[d].puller != null: pulls[[d, d.deaths]] = true
	if frames % 12 == 0: _lying()
	if frames % 3 == 0: _aids()
	if frames % 180 == 0: _moves()
	if frames % 6 == 0:
		for u in g.units:
			if not u.alive or u.gone: continue
			var pr: Array = press.get_or_add(u.team, [0, 0, 0.0, 0, 0])
			pr[0] += 1; pr[1] += int(u.supp > 0.3); pr[2] += u.supp
			if "guess" in u and not u.seen and u.guess != Vector3.INF and u._cool > 0.0 and u._blind_fire() and u.out:
				var l: float = u.foe.units.filter(func(o): return o.alive).map(func(o): return o.p2().distance_to(Vector2(u.guess.x, u.guess.z))).reduce(func(x, y): return minf(x, y), 99.0)
				pal[0] += 1; pal[1] += int(l < 3.0); pal[2] += int(l < 8.0); pal[3] += l
		for u in g.units:
			if u.alive: state[u] = u.task + (" abrigado" if u._in_cover() else (" andando" if u.speed > 1.0 else " parado"))
		for u in g.units:
			if u.alive and going(u): went[u] = [g.clock, [u, u.rescue, u.rescue.deaths]]
			if u.alive and going(u) and not tries.has([u, u.rescue, u.rescue.deaths]): tries[[u, u.rescue, u.rescue.deaths]] = false
	if frames % 30 == 0:
		_groups()
		for u in g.units:
			if u.alive:
				_expose(u)
				trace[u].append([u.p2().x, u.p2().y, u.task, u.seen, u.supp > 0.3])
				n += 1
				tasks[u.task] = tasks.get(u.task, 0) + 1
				if u._in_cover():
					cov += 1
					tiers[u.team][u.cov_k.tier] += 1
					if u.cov.has("post"): post += 1
				var up: bool = u.global_position.y > g.world.height(u.p2().x, u.p2().y) + 1.5
				if up: high += 1
				# parado há 12 s com destino marcado e fora do abrigo: preso
				var q: Array = stuck.get(u, [u.p2(), 0, 0])
				if u.p2().distance_to(q[0]) > 0.5 or u._in_cover() or u.dest == Vector2.INF: q = [u.p2(), 0, q[2]]
				else: q[1] += 1
				if q[1] == 24: q[2] += 1; ev.append("PRESO %s em %s destino %s tarefa %s caminho %s/%d perch %s socorrendo %s agindo %d" % [u.nick, u.global_position, u.dest, u.task, u._pi, u.path.size(), u._perch, u.rescue, u.act])
				stuck[u] = q
	if g.over or g.clock > float(a[3]):
		for e in ev: print(e)
		print("em posto de construção %.1f%%, no alto %.1f%%, presos %d" % [100.0 * post / maxi(n, 1), 100.0 * high / maxi(n, 1), stuck.values().reduce(func(x, q): return x + q[2], 0)])
		print("tarefas ", tasks, "  em abrigo %d%%" % (100 * cov / maxi(n, 1)))
		for q in g.squads: print(Match.TEAMS[q.id], " ", q.stats, " pontos ", g.points[q.id])
		var k := {}
		for u in g.units: k[u.cls] = k.get(u.cls, 0) + u.kills
		print("hits por classe ", k)
		print("granadas %d, hits de granada %d" % [booms, ev.filter(func(x): return "granada" in x).size()])
		print("abatidos %d, socorridos %d, sem socorro %d, puxados %d" % [falls, saves, bleeds, pulls.size()])
		var li := lie.values()
		var ex: Array = li.filter(func(x): return x[0])
		var ok: Array = ex.filter(func(x): return x[1])
		var sm: int = li.reduce(func(x, q): return x + q[2], 0)
		print("caidos expostos %d de %d, saíram da vista sozinhos %d, em média em %.1f s; tempo no chão à vista de algum adversário %.1f%%" % [ex.size(), li.size(), ok.size(), ok.reduce(func(x, q): return x + q[4], 0.0) / maxi(ok.size(), 1), 100.0 * li.reduce(func(x, q): return x + q[3], 0) / maxi(sm, 1)])
		for t in Match.BLEED: print("  contagem de %d s: %d expostos, saíram sozinhos %d" % [t, ex.filter(func(x): return x[5] == t).size(), ok.filter(func(x): return x[5] == t).size()])
		print("LADOS ", JSON.stringify({"s": side, "e": fate, "p": g.points, "h": g.squads.map(func(q): return q.units.reduce(func(x, u): return x + u.kills, 0)), "ia": [OS.get_environment("IA0"), OS.get_environment("IA1")]}))
		print("IDAS ", JSON.stringify(ends))
		print("LARGOU ", JSON.stringify(fears))
		print("PORQUE ", JSON.stringify(whys))
		print("DEPOIS sem socorro %d, ninguém perto %d, sem socorrista %d, recaídas %d, socorrista logo depois %d" % [bleeds, alone[0], alone[1], relapse[0], relapse[1]])
		print("arrastaram-se %d" % crawls.size())
		print("idas de socorro %d, socorristas atingidos %d, ou até 5 s depois %d, atingidos junto de um abatido %d" % [tries.size(), tries.values().count(true), late.size(), close])
		print("perto: companheiro mais próximo a %.1f m, com alguém a até 15 m %d%%, setor vigiado pelo grupo %d graus" % [near[1] / maxi(near[0], 1), 100 * near[2] / maxi(near[0], 1), near[4] / maxi(near[3], 1)])
		print("esquadrão: a até 20 m do centro %d%%, distância média %.1f m, socorros do próprio esquadrão %d de %d" % [100 * mates[1] / maxi(mates[0], 1), mates[2] / maxi(mates[0], 1), own, saves])
		var h := [0, 0]
		for u in g.units: h[u.team] += u.kills
		print("fob (montadas, tiros levados, destruídas, voltas nela, voltas na base): ", fob, " sabidas ", told, " s de esquadrão na deles e na nossa ", g.squads.map(func(q): return [q.stats.na_fob, q.stats.pela_fob]))
		print("placar %.0f %.0f hits %d %d" % [g.points[0], g.points[1], h[0], h[1]])
		if g.mode == "zona": print("zona: pontuando %.0f e %.0f s, empate com gente %.0f s, vazia %.0f s; trocas de dono %d; gente dentro em média %.1f e %.1f; andou de %.0f a %.0f m do spawn azul, spawns a %.0f m" % [zt[0], zt[1], zt[2], zt[3], zswap, zin[0] / g.clock, zin[1] / g.clock, zd[0], zd[1], g.base(0).distance_to(g.base(1))])
		if g.maleta: print("maleta: %s, com Azul %.0f s, com Amarelo %.0f s, no chão %.0f s, na zona %.0f e %.0f s, pegou primeiro %d, pisos %s" % [turns, own_t[0], own_t[1], own_t[2], hot_t[0], hot_t[1], first, g.floors])
		print("abrigo por nível: construção %d%%, objeto firme %d%%, palete e natureza %d%%" % range(1, 4).map(func(x): return 100 * (tiers[0][x] + tiers[1][x]) / maxi(cov, 1)))
		if pal[0] > 0: print("atirando sem ver: %d amostras, palpite a até 3 m de um adversário em %d%%, a até 8 m em %d%%, em média a %.1f m" % [pal[0], 100 * pal[1] / pal[0], 100 * pal[2] / pal[0], pal[3] / pal[0]])
		for t in press: print("%s sob supressão acima de 0,3: %.1f%% do tempo de pé" % [Match.TEAMS[t], 100.0 * press[t][1] / press[t][0]])
		for t in move:
			var v: Array = move[t]
			print("andando perto do adversário %s: à vista %.1f%%, sozinho %.1f%%, coberto por alguém abrigado %.1f%%; exposto %.1f s por minuto de jogo perto dele" % [Match.TEAMS[t], 100.0 * v[1] / maxi(v[0], 1), 100.0 * v[2] / maxi(v[0], 1), 100.0 * v[3] / maxi(v[0], 1), 60.0 * v[4] / maxf(v[5], 1.0)])
		if a[2] == "Realista":
			var hs: Array = g.units.filter(func(u): return u.hard)
			print("highlanders %d: gritos %d, caíram %d; os outros %d caíram %d" % [hs.size(), denies, hs.reduce(func(x, u): return x + u.deaths, 0), g.units.size() - hs.size(), g.units.reduce(func(x, u): return x + (0 if u.hard else u.deaths), 0)])
			print("REAL ", JSON.stringify(g.units.map(func(u): return [snappedf(u.level, 0.01), int(u.hard), u.kills, u.deaths])))
		print("DADOS ", JSON.stringify({"tiers": tiers, "move": move, "pts": g.points, "hits": h, "falls": falls, "saves": saves, "clock": g.clock, "fis": ms / frames, "cov": cov, "n": n, "where": where, "judge": judge, "open": open, "pairs": pairs, "shock": shock, "moods": moods, "again": again, "press": press, "pal": pal, "lost": lost, "alive": trace.keys().map(func(u): return [u.team, trace[u].size()]), "stats": g.squads.map(func(q): return q.stats)}))
		print("mapa meia largura %.0f  mata %.1f  pontos %s" % [g.world.half, g.world.wood, g.world.flags.map(func(f): return f.name)])
		print("clock %.0f  fisica media %.2f ms  max %.1f ms  pico de BBs %d" % [g.clock, ms / frames, msmax, peak])
		var f := FileAccess.open("/tmp/trace.json", FileAccess.WRITE)
		f.store_string(JSON.stringify({"u": g.units.map(func(u): return {"t": u.team, "c": u.cls, "p": trace[u]}), "ob": g.world.obstacles.map(func(o): return [o.c.x, o.c.y, o.half.x if o.has("half") else o.r, o.n.x if o.has("half") else 0, o.n.y if o.has("half") else 0])}))
		f.close()
		set_physics_process(false)
		get_tree().quit()

func _end(u, how: String) -> void:
	if aid.has(u):
		ends[how] = ends.get(how, 0) + 1
		fate[u.team][how] = fate[u.team].get(how, 0) + 1
		aid.erase(u)

## Acompanha cada ida de socorro, do começo ao fim, e por que ninguém foi.
func _aids() -> void:
	for u in g.units:
		var d = u.rescue
		if u.alive and is_instance_valid(d) and d.down:
			if not aid.has(u): side[u.team][2] += 1
			if not aid.has(u): aid[u] = [d, d.deaths, "indo"]
			aid[u][2] = ["indo", "aplicando", "puxando"][u.act]
		elif aid.has(u) and u.alive:
			var dd: float = u.p2().distance_to(aid[u][0].p2())
			var key := "%s, %s" % [u.aid_fear if "aid_fear" in u else "", "a até 5 m" if dd < 5.0 else ("5 a 15 m" if dd < 15.0 else "mais de 15 m")]
			fears[key] = fears.get(key, 0) + 1
			_end(u, "desistiu " + aid[u][2])
	for d in g.downed:
		var id := [d, d.deaths]
		var pals: Array = g.squads[d.team].units.filter(func(u): return u.alive)
		pals.sort_custom(func(x, y): return x.p2().distance_to(d.p2()) < y.p2().distance_to(d.p2()))
		if not had.has(id): had[id] = [pals[0].p2().distance_to(d.p2()) if not pals.is_empty() else 99.0, false]
		if pals.any(func(u): return u.rescue == d): had[id][1] = true
		elif not pals.is_empty() and "aid_why" in pals[0]:
			var y: String = "ninguém a até 40 m" if pals[0].p2().distance_to(d.p2()) > 40.0 else pals[0].aid_why.get(d, "ainda não avaliou")
			whys[y] = whys.get(y, 0.0) + 0.05

## Quanto os abatidos ficam à vista, e se saem dela sozinhos.
func _lying() -> void:
	var sp: PhysicsDirectSpaceState3D = g.get_world_3d().direct_space_state
	var sees := func(e: Vector3, d) -> bool: return sp.intersect_ray(PhysicsRayQueryParameters3D.create(e, d.global_position + Vector3.UP * 0.8, 1)).is_empty()
	for d in g.downed:
		var k: Dictionary = g.downed[d]
		var id := [d, d.deaths]
		var by: bool = sees.call(Vector3(k.from.x, k.from_y + 1.4, k.from.y), d)
		if not lie.has(id): lie[id] = [by and k.by != d, false, 0, 0, 0.0, k.total]
		var l: Array = lie[id]
		if l[0] and not l[1] and not by and k.puller == null and not pulls.has(id):
			l[1] = true; l[4] = g.clock - k.at
		l[2] += 1
		l[3] += int(g.enemies_of(d.team).any(func(e): return e.alive and e.p2().distance_to(d.p2()) < 60.0 and sees.call(e.global_position + Vector3.UP * 1.5, d)))

## Indo até o abatido, puxando ou aplicando.
func going(u) -> bool:
	return u.rescue != null and is_instance_valid(u.rescue) and u.rescue.down and (u.act != 0 or u.dest != Vector2.INF and u._goal.distance_to(u.rescue.p2()) < 2.5)

## Exposição real, pelos olhos dos adversários de pé, saiba o bot deles ou não.
func _expose(u) -> void:
	var foes: Array = u.foe.units.filter(func(o): return o.alive and o.p2().distance_to(u.p2()) < 60.0)
	if foes.is_empty(): return
	var v: Array = move.get_or_add(u.team, [0, 0, 0, 0, 0.0, 0.0])
	var seen: bool = u.aid_seen(u.global_position + Vector3.UP * u.eye * 0.75, foes.map(func(o): return o.global_position + Vector3.UP * o.eye)) > 0
	v[5] += 0.5
	var w: Array = where.get_or_add("%d %s%s" % [u.team, u.task, " abrigado" if u._in_cover() else (" andando" if u.speed > 1.0 else " parado")], [0.0, 0.0])
	w[0] += 0.5
	if seen:
		v[4] += 0.5
		w[1] += 0.5
	if u.speed < 1.0 or u._in_cover(): return
	v[0] += 1
	v[1] += int(seen)
	var up: Array = u.squad.units.filter(func(o): return o != u and o.alive)
	v[2] += int(not up.any(func(o): return o.p2().distance_to(u.p2()) < 15.0))
	v[3] += int(up.any(func(o): return o._in_cover() and o.p2().distance_to(u.p2()) < 25.0))

func _groups() -> void:
	for q in g.squads:
		var up: Array = q.alive()
		for u in up:
			var d := INF
			for o in up: if o != u: d = minf(d, u.p2().distance_to(o.p2()))
			if d < INF:
				near[0] += 1; near[1] += d; near[2] += int(d < 15.0)
		for k in q.cells:
			var m: Array = k.bots.filter(func(u): return is_instance_valid(u) and u.alive)
			if m.size() < 2: continue
			var c := Vector2.ZERO
			for u in m: c += u.p2() / m.size()
			for u in m:
				mates[0] += 1; mates[1] += int(u.p2().distance_to(c) < 20.0); mates[2] += u.p2().distance_to(c)
			if m.size() < 3 or m.any(func(u): return u.p2().distance_to(c) > 20.0): continue
			near[3] += 1                     # graus do horizonte dentro dos 45 graus de cada lado de alguém
			for a in range(0, 360, 10):
				if m.any(func(u): return absf(angle_difference(u.yaw, deg_to_rad(a))) < PI / 4): near[4] += 10.0

## A cada 3 s: com adversários de verdade a até 50 m, o esquadrão foi para cima deles ou recuou? Separa por quem tinha mais gente ali.
func _moves() -> void:
	for sq in g.squads:
		var foes0: Array = g.squads[1 - sq.id].units.filter(func(u): return is_instance_valid(u) and u.alive).map(func(u): return u.p2())
		var mid := []
		for q in sq.cells:
			var up: Array = q.men.filter(func(u): return is_instance_valid(u) and u.alive and not u.gone)
			if up.size() < 2: continue
			var m: Vector2 = up.map(func(u): return u.p2()).reduce(func(x, y): return x + y, Vector2.ZERO) / up.size()
			up = up.filter(func(u): return u.p2().distance_to(m) < 45.0)
			if up.size() < 2: continue
			m = up.map(func(u): return u.p2()).reduce(func(x, y): return x + y, Vector2.ZERO) / up.size()
			var hot := foes0.filter(func(p): return p.distance_to(m) < 60.0)
			if hot.is_empty(): continue
			mid.append([m, hot.reduce(func(x, y): return x + y, Vector2.ZERO) / hot.size()])
			var o: Array = open[sq.id]
			o[0] += 1
			o[1] += up.map(func(u): return u.p2().distance_to(m)).reduce(func(x, y): return x + y, 0.0) / up.size()
			o[2] += up.map(func(u): return up.filter(func(v): return v != u).map(func(v): return v.p2().distance_to(u.p2())).min()).reduce(func(x, y): return x + y, 0.0) / up.size()
			for i in range(0, 360, 10):
				if up.any(func(u): return absf(angle_difference(u.yaw, deg_to_rad(i))) < PI / 4): o[3] += 10.0
			o[4] += up.size(); o[5] += up.filter(func(u): return u._in_cover()).size()
		for i in mid.size():
			for j in i:
				if mid[i][1].distance_to(mid[j][1]) > 25.0: continue
				var e: Vector2 = (mid[i][1] + mid[j][1]) / 2.0
				var an := absf((mid[i][0] - e).angle_to(mid[j][0] - e))
				var pr: Array = pairs[sq.id]
				pr[0] += 1; pr[1] += rad_to_deg(an); pr[2] += int(an > deg_to_rad(50)); pr[3] += mid[i][0].distance_to(mid[j][0])
		for q in sq.cells:
			var old: Dictionary = was.get(q, {})
			var here := {}
			for u in q.men: if is_instance_valid(u) and u.alive and not u.gone: here[u] = u.p2()
			was[q] = here
			if old.is_empty(): continue
			var c: Vector2 = old.values().reduce(func(x, y): return x + y, Vector2.ZERO) / old.size()
			var foes: Array = g.squads[1 - sq.id].units.filter(func(u): return is_instance_valid(u) and u.alive and u.p2().distance_to(c) < 50.0)
			var same: Array = old.keys().filter(func(u): return here.has(u))
			if foes.is_empty() or same.is_empty(): continue
			var us: int = sq.units.filter(func(u): return is_instance_valid(u) and u.alive and u.p2().distance_to(c) < 35.0).size()
			var e: Vector2 = foes.map(func(u): return u.p2()).reduce(func(x, y): return x + y, Vector2.ZERO) / foes.size()
			var v: float = same.map(func(u): return (here[u] - old[u]).dot((e - old[u]).normalized())).reduce(func(x, y): return x + y, 0.0) / same.size()
			var k := 0 if us * 3 <= foes.size() * 2 else (2 if us * 2 >= foes.size() * 3 else 1)
			var j: Array = judge.get_or_add(sq.id, [[0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]])
			if "mood" in q:
				var kk := "%d %s" % [k, q.mood if q.focus != Vector2.INF else ("sem contato" if not q.led_by_human() else "pessoa")]
				var mj: Array = moods.get_or_add(kk, [0, 0, 0]); mj[0] += 1; mj[1] += int(v > 1.5); mj[2] += int(v < -1.5)
			j[k][0] += 1; j[k][1] += int(v > 1.5); j[k][2] += int(v < -1.5); j[k][3] += int(same.size() < old.size())
			var near: Array = here.keys().filter(func(u): return u.p2().distance_to(c) < 45.0)      # sem quem ainda volta do spawn
			var step: Array = same.map(func(u): return (here[u] - old[u]).dot((e - c).normalized()))
			j[k][4] += int(here.size() > 1 and near.any(func(u): return not here.keys().any(func(o): return o != u and o.p2().distance_to(u.p2()) < 15.0)))
			j[k][5] += int(step.min() < -3.0 and step.max() > 3.0)
