class_name Sfx
extends Node3D
## Sons sintetizados. O atraso do som (340 m/s) é aplicado pela distância.

var _s := {}

func _ready() -> void:
	_s["mola"] = _make(0.16, func(t: float) -> float: return (randf() * 2 - 1) * exp(-t * 55) * 0.7 + sin(t * 900) * exp(-t * 40) * 0.5)
	_s["aeg"] = _make(0.09, func(t: float) -> float: return (randf() * 2 - 1) * exp(-t * 60) * 0.6 + sin(t * 2600) * exp(-t * 35) * 0.25)
	_s["ferrolho"] = _make(0.4, func(t: float) -> float: return (randf() * 2 - 1) * (exp(-absf(t - 0.05) * 90) + exp(-absf(t - 0.3) * 90)) * 0.4)
	_s["aco"] = _make(0.7, func(t: float) -> float: return (sin(t * 13800) + 0.6 * sin(t * 21400) + 0.4 * sin(t * 8200)) * exp(-t * 9) * 0.35)
	_s["papel"] = _make(0.05, func(t: float) -> float: return (randf() * 2 - 1) * exp(-t * 110) * 0.6)
	_s["madeira"] = _make(0.08, func(t: float) -> float: return sin(t * 3900) * exp(-t * 70) * 0.8)
	_s["corpo"] = _make(0.09, func(t: float) -> float: return sin(t * 900) * exp(-t * 50) * 0.9)
	_s["zunido"] = _make(0.14, func(t: float) -> float: return (randf() * 2 - 1) * exp(-pow((t - 0.05) * 30, 2)) * 0.5)
	_s["hit"] = _make(0.5, func(t: float) -> float: return signf(sin(t * TAU * (210 - 60 * t))) * exp(-pow((t - 0.2) * 5, 2)) * 0.25)

func _make(dur: float, f: Callable) -> AudioStreamWAV:
	var n := int(dur * 22050)
	var d := PackedByteArray()
	d.resize(n * 2)
	for i in n:
		d.encode_s16(i * 2, int(clampf(f.call(i / 22050.0), -1, 1) * 32000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = d
	return w

func play(id: String, pos: Vector3, vol := 0.0) -> void:
	if not _s.has(id):
		return
	var cam := get_viewport().get_camera_3d()
	var delay := cam.global_position.distance_to(pos) / 340.0 if cam else 0.0
	if delay > 0.01:
		await get_tree().create_timer(delay).timeout
	var p := AudioStreamPlayer3D.new()
	p.stream = _s[id]
	p.volume_db = vol
	p.unit_size = 14.0
	p.max_distance = 220.0
	add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
