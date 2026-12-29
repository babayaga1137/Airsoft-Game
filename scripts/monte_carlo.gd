class_name MonteCarlo
extends RefCounted
## Séries de disparos com as variações da réplica, da BB e do vento, em várias threads.

class Result:
	var dist := 0.0
	var n := 0
	var hits := PackedVector2Array()      ## x (direita), y (altura em relação à boca do cano), m
	var speeds := PackedFloat32Array()
	var short := 0                        ## caíram antes do plano do alvo
	var paths: Array[PackedVector3Array] = []
	var mean := Vector2.ZERO
	var sd := Vector2.ZERO
	var mean_radius := 0.0
	var r50 := 0.0
	var spread := 0.0
	var v_mean := 0.0

	func summarize() -> void:
		n = hits.size() + short
		if hits.is_empty():
			return
		for h in hits:
			mean += h / hits.size()
		var r := PackedFloat32Array()
		var q := Vector2.ZERO
		for h in hits:
			var d := h - mean
			q += d * d
			r.append(d.length())
			mean_radius += d.length() / hits.size()
		sd = Vector2(sqrt(q.x / maxi(1, hits.size() - 1)), sqrt(q.y / maxi(1, hits.size() - 1)))
		r.sort()
		r50 = r[r.size() / 2]
		for i in hits.size():
			for j in range(i + 1, hits.size()):
				spread = maxf(spread, hits[i].distance_squared_to(hits[j]))
		spread = sqrt(spread)
		for v in speeds:
			v_mean += v / speeds.size()

	## Fração de acertos num alvo circular centrado no ponto médio, com IC 95% (Wilson).
	func hit_rate(diameter: float) -> Vector3:
		var k := 0.0
		for h in hits:
			if h.distance_to(mean) <= diameter * 0.5:
				k += 1
		if n == 0:
			return Vector3.ZERO
		var p := k / n
		var z := 1.96
		var den := 1.0 + z * z / n
		var c := (p + z * z / (2.0 * n)) / den
		var w := z * sqrt(p * (1.0 - p) / n + z * z / (4.0 * n * n)) / den
		return Vector3(p, maxf(0.0, c - w), minf(1.0, c + w))

## Um disparo. Devolve [chegou, x, y, velocidade, caminho].
static func shot(s: Scenario, dist: float, sd: int, keep: bool) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var t0 := rng.randf() * 600.0              # cada disparo pega o vento num instante diferente
	var b := s.fire(rng)
	var path := PackedVector3Array()
	var k := 0
	while b.time < 15.0 and b.pos.y > 0.0:
		b.extra_wind = s.air.fluct(b.pos, t0 + b.time)
		var p0 := b.pos
		var v0 := b.vel
		b.step(Scenario.DT)
		if keep and k % 6 == 0:
			path.append(p0)
		k += 1
		if -b.pos.z >= dist and -p0.z < dist:
			var f := (dist + p0.z) / (p0.z - b.pos.z)
			var p := p0.lerp(b.pos, f)
			path.append(p)
			return [p.y > 0.0, p.x, p.y - s.height, v0.lerp(b.vel, f).length(), path]
	path.append(b.pos)
	return [false, 0.0, 0.0, 0.0, path]

## Síncrono; chamar de uma thread. Usa o WorkerThreadPool para os disparos.
static func run(s: Scenario, n: int, dist: float, sd := 1) -> Result:
	var out := []
	out.resize(n)
	var job := func(i: int) -> void: out[i] = shot(s, dist, hash([sd, i]), i < 40)
	var g := WorkerThreadPool.add_group_task(job, n)
	WorkerThreadPool.wait_for_group_task_completion(g)
	return collect(out, dist)

## Versão sem threads (navegador): divide a série em fatias para não travar a tela.
static func run_sliced(s: Scenario, n: int, dist: float, sd: int, tree: SceneTree) -> Result:
	var out := []
	for i in n:
		out.append(shot(s, dist, hash([sd, i]), i < 40))
		if i % 6 == 5:
			await tree.process_frame
	return collect(out, dist)

static func collect(out: Array, dist: float) -> Result:
	var r := Result.new()
	r.dist = dist
	for o: Array in out:
		if o[0]:
			r.hits.append(Vector2(o[1], o[2]))
			r.speeds.append(o[3])
		else:
			r.short += 1
		if o[4].size() > 1 and r.paths.size() < 40:
			r.paths.append(o[4])
	r.summarize()
	return r
