extends Node3D
## Projétil de fogo com colisão por segmento e explosão no impacto.

const Fire = preload("res://scripts/fire.gd")
var dir := Vector3.FORWARD
var dmg := 10.0
var size := 1.0
var life := 0.0
var parts: Array = []

func start() -> void:
	var core := Fire.particles(self, global_position, int(26 + 16 * size), 0.26, 0.62 * size, Fire.flame_mat(), Fire.HOT)
	core.initial_velocity_max = 0.5
	var sparks := Fire.particles(self, global_position, 14, 0.5, 0.05, Fire.soft_mat(true), [Color(1, .8, .3), Color(1, .3, 0), Color(.5, 0, 0, 0)])
	sparks.initial_velocity_max = 1.6
	sparks.gravity = Vector3(0, -3, 0)
	parts = [core, sparks]
	var l := OmniLight3D.new()
	l.light_color = Color(1, .45, .12)
	l.light_energy = 2.5 * size
	l.omni_range = 4.0 * size
	add_child(l)

func _physics_process(dt: float) -> void:
	life += dt
	var nxt := global_position + dir * 13.0 * dt
	for n in get_tree().get_nodes_in_group("target"):
		var c: Vector3 = n.global_position + Vector3(0, 1.0, 0)
		var close := Geometry3D.get_closest_point_to_segment(c, global_position, nxt)
		if n.alive() and close.distance_to(c) < 0.45 + 0.25 * size:
			n.damage(dmg, dir)
			_explode(close)
			return
	var q := PhysicsRayQueryParameters3D.create(global_position, nxt, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		if hit.normal.y > 0.7:
			Fire.scorch(get_parent(), hit.position, size * 1.4)
		_explode(hit.position)
		return
	global_position = nxt
	for p in parts:
		p.global_position = nxt
	if life > 1.1:
		queue_free()

func _explode(at: Vector3) -> void:
	Fire.burst(get_parent(), at, 0.7 * size)
	get_tree().call_group("npc", "scare", at)
	queue_free()
