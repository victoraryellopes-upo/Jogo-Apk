extends Node3D
## NPC com rota, conversa e reação de medo quando há fogo por perto.

const Rig = preload("res://scripts/rig.gd")
var model_name := "aldea"
var title := ""
var lines: Array = []
var route: Array = []
var world: Node3D
var player: Node3D
var rig: Node3D
var leg := 0
var wait := 1.0
var talking := 0.0
var fear := 0.0
var line := 0

func _ready() -> void:
	add_to_group("npc")
	rig = Rig.new()
	add_child(rig)
	rig.setup(model_name)
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = 8
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.85
	body.add_child(col)
	add_child(body)

func talk() -> void:
	var text: String = lines[line % lines.size()]
	if "%s" in text:
		text = text % player.display_name()
	line += 1
	talking = 5.0
	player.hud.dialog(title, text)

func scare(at: Vector3) -> void:
	if not route.is_empty() and at.distance_to(global_position) < 5.0:
		fear = 3.0

func _face(to: Vector3, dt: float) -> void:
	rig.rotation.y = lerp_angle(rig.rotation.y, atan2(to.x, to.z), 1.0 - exp(-7 * dt))

func _physics_process(dt: float) -> void:
	if fear > 0:
		fear -= dt
		rig.play("Crouch")
		return
	if talking > 0:
		talking -= dt
		_face(player.global_position - global_position, dt)
		rig.play("Talk", 0.3)
		return
	if route.is_empty():
		if player.global_position.distance_to(global_position) < 5:
			_face(player.global_position - global_position, dt)
		rig.play("Idle", 0.3)
		return
	if wait > 0:
		wait -= dt
		rig.play("Idle", 0.3)
		return
	var goal := Vector3(route[leg].x, global_position.y, route[leg].y)
	var to := goal - global_position
	if to.length() < 0.15:
		leg = (leg + 1) % route.size()
		wait = 2.5
		return
	_face(to, dt)
	# espera se o jogador estiver no caminho
	var gap := player.global_position - global_position
	gap.y = 0
	if gap.length() < 1.0 and gap.normalized().dot(to.normalized()) > 0.3:
		rig.play("Idle", 0.25)
		return
	rig.play("Walk", 0.25)
	global_position += to.normalized() * 1.1 * dt
	global_position.y = world.height(global_position.x, global_position.z)
