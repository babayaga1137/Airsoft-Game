class_name BBManager
extends Node3D
## Todas as BBs em voo: integra, colide com o mundo e com a folhagem, desenha.

signal impact(info: Dictionary)

const SUBSTEPS := 2              ## a 120 Hz -> dt = 4,2 ms
const LEAF_PATH := 0.9           ## m de folhagem percorridos, em média, até tocar numa folha
const LEAF_CELL := 4.0

var air: Air
var clock := 0.0
var shots: Array = []
var leaves := {}                 ## célula -> [Vector4(x,y,z,raio)]
var show_trail := true
var _mesh := SphereMesh.new()
var _mat := StandardMaterial3D.new()
var _trail := MeshInstance3D.new()
var _im := ImmediateMesh.new()
var _trail_pts := PackedVector3Array()

class Shot:
	var bb: BB
	var from: Node3D
	var is_player := false
	var node: MeshInstance3D
	var prev := Vector3.ZERO
	var muzzle := Vector3.ZERO
	var v0 := 0.0
	var e0 := 0.0
	var spin0 := 0.0
	var bounces := 0
	var near := false
	var rest := 0.0

func _ready() -> void:
	_mesh.radius = 0.5
	_mesh.height = 1.0
	_mesh.radial_segments = 8
	_mesh.rings = 4
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = Color(0.97, 0.98, 0.92)
	_mesh.material = _mat
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.albedo_color = Color(1.0, 0.75, 0.2, 0.55)
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail.mesh = _im
	_trail.material_override = tm
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail)

func clear() -> void:
	for s in shots:
		s.node.queue_free()
	shots.clear()
	leaves.clear()
	_trail_pts.clear()
	_im.clear_surfaces()

func add_leaf(c: Vector3, radius: float) -> void:
	var v := Vector4(c.x, c.y, c.z, radius)
	for i in range(floori((c.x - radius) / LEAF_CELL), floori((c.x + radius) / LEAF_CELL) + 1):
		for j in range(floori((c.z - radius) / LEAF_CELL), floori((c.z + radius) / LEAF_CELL) + 1):
			var k := Vector2i(i, j)
			if not leaves.has(k):
				leaves[k] = []
			leaves[k].append(v)

## Dispara uma BB. `barrel`: base cuja frente (-Z) é o eixo do cano.
func fire(l: Loadout, muzzle: Vector3, barrel: Basis, from: Node3D, player: bool, ground: float) -> Shot:
	var b := BB.new()
	b.setup(l.mass() * (1.0 + randfn(0.0, l.sd_mass * l.disp)), l.diameter_mm * 1e-3, air)
	b.wake = l.wake * minf(l.disp, 1.0)
	var right := barrel.x
	var up := barrel.y
	var dir := (-barrel.z + right * randfn(0.0, l.sd_bore * l.disp * 1e-3) + up * randfn(0.0, l.sd_bore * l.disp * 1e-3)).normalized()
	b.pos = muzzle
	b.vel = dir * (l.muzzle_speed() + randfn(0.0, l.sd_speed * l.disp))
	var axis := right.rotated(-barrel.z, deg_to_rad(randfn(0.0, l.sd_axis_deg * l.disp)))
	b.omega = axis * (l.spin() * (1.0 + randfn(0.0, l.sd_hop * l.disp)))
	b.ground_ref = ground
	var s := Shot.new()
	s.bb = b
	s.from = from
	s.is_player = player
	s.prev = muzzle
	s.muzzle = muzzle
	s.v0 = b.vel.length()
	s.e0 = b.energy()
	s.spin0 = b.omega.length()
	s.node = MeshInstance3D.new()
	s.node.mesh = _mesh
	s.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(s.node)
	s.node.global_position = muzzle
	shots.append(s)
	if player:
		_trail_pts = PackedVector3Array([muzzle])
	return s

func last_player_shot() -> Shot:
	for i in range(shots.size() - 1, -1, -1):
		if shots[i].is_player:
			return shots[i]
	return null

func _physics_process(dt: float) -> void:
	clock += dt
	var gust := air.gust_vector(clock)
	var space := get_world_3d().direct_space_state
	var newest := last_player_shot()
	for i in range(shots.size() - 1, -1, -1):
		var s: Shot = shots[i]
		var b := s.bb
		var p0 := b.pos
		var v0 := b.vel
		b.extra_wind = gust
		for k in SUBSTEPS:
			b.step(dt / SUBSTEPS)
		if not leaves.is_empty():
			_foliage(s, p0)
		var q := PhysicsRayQueryParameters3D.create(p0, b.pos)
		if is_instance_valid(s.from) and s.from is CollisionObject3D and s.bounces == 0:
			q.exclude = [s.from.get_rid()]
		var h := space.intersect_ray(q)
		var dead := false
		if not h.is_empty():
			var f := p0.distance_to(h.position) / maxf(p0.distance_to(b.pos), 1e-6)
			b.vel = v0.lerp(b.vel, f)
			b.time -= dt * (1.0 - f)
			dead = _hit(s, h)
		s.prev = p0
		if s == newest and s.bounces < 2:
			_trail_pts.append(b.pos)
		s.rest = s.rest + dt if b.vel.length_squared() < 1.0 else 0.0
		if dead or b.time > 12.0 or s.rest > 0.5 or b.pos.y < -60.0:
			s.node.queue_free()
			shots.remove_at(i)
	_draw_trail()

func _foliage(s: Shot, p0: Vector3) -> void:
	var b := s.bb
	var mid := (p0 + b.pos) * 0.5
	var cell: Variant = leaves.get(Vector2i(floori(mid.x / LEAF_CELL), floori(mid.z / LEAF_CELL)))
	if cell == null:
		return
	var seg := b.pos - p0
	var len := seg.length()
	if len < 1e-5:
		return
	var inside := 0.0
	for c: Vector4 in cell:
		inside += chord(p0, seg / len, len, c)
	if inside > 0.0 and randf() < 1.0 - exp(-inside / LEAF_PATH):
		# Toque em folha/galho fino: perde velocidade, desvia e perde parte da rotação.
		var keep := randf_range(0.35, 0.9)
		var j := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 0.14 * (1.1 - keep) / 0.5
		b.vel = (b.vel.normalized() + j).normalized() * b.vel.length() * keep
		b.omega *= randf_range(0.3, 0.9)
		if s.is_player:
			impact.emit({"kind": "folhagem", "shot": s, "pos": b.pos, "energy": 0.0, "node": null})

## Comprimento de um segmento dentro de uma esfera.
static func chord(p: Vector3, d: Vector3, len: float, c: Vector4) -> float:
	var o := p - Vector3(c.x, c.y, c.z)
	var bq := o.dot(d)
	var disc := bq * bq - o.length_squared() + c.w * c.w
	if disc <= 0.0:
		return 0.0
	var r := sqrt(disc)
	return maxf(0.0, minf(-bq + r, len) - maxf(-bq - r, 0.0))

## true = a BB para aqui.
func _hit(s: Shot, h: Dictionary) -> bool:
	var b := s.bb
	var col: Node = h.collider
	var kind: String = col.get_meta("kind", "chao")
	var info := {"kind": kind, "shot": s, "pos": h.position, "node": col, "energy": b.energy(),
		"speed": b.vel.length(), "time": b.time, "dir": b.vel.normalized()}
	if kind == "papel":
		if s.bounces == 0:
			impact.emit(info)
		b.pos = h.position + b.vel.normalized() * 0.02      # fura e segue
		b.vel *= 0.9
		return false
	var e := 0.3
	var fr := 0.5
	match kind:
		"aco": e = 0.55; fr = 0.15
		"madeira": e = 0.45; fr = 0.35
		"corpo": e = 0.12; fr = 0.6
		"chao": e = 0.22; fr = 0.6
	# velocidade maior = mais deformação plástica = menos quique
	e *= clampf(1.15 - 0.004 * absf(b.vel.dot(h.normal)), 0.5, 1.1)
	b.bounce(h.normal, e, fr)
	b.pos = h.position + h.normal * (b.r + 0.001)
	if s.bounces == 0 or kind == "corpo":
		impact.emit(info)
	s.bounces += 1
	return s.bounces > 6

func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# Tamanho real (6 mm), mas nunca menor que ~2 px, para enxergar a BB como em jogo.
	var px := 2.0 * tan(deg_to_rad(cam.fov) * 0.5) / get_viewport().get_visible_rect().size.y
	var frac := Engine.get_physics_interpolation_fraction()
	for s in shots:
		var p: Vector3 = s.prev.lerp(s.bb.pos, frac)
		s.node.global_position = p
		s.node.scale = Vector3.ONE * maxf(s.bb.r * 2.0, cam.global_position.distance_to(p) * px * 2.2)

func _draw_trail() -> void:
	_im.clear_surfaces()
	if not show_trail or _trail_pts.size() < 2:
		return
	_im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p in _trail_pts:
		_im.surface_add_vertex(p)
	_im.surface_end()
