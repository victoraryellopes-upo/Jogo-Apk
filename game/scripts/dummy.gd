extends Node3D
## Poste de treino: recebe dano, balança, mostra números, tomba e se recompõe.

var hp := 100.0
var model: Node3D

func _ready() -> void:
	add_to_group("target")
	model = load("res://assets/props/dummy.glb").instantiate()
	add_child(model)
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var s := CylinderShape3D.new()
	s.radius = 0.25
	s.height = 1.8
	col.shape = s
	col.position.y = 0.9
	body.add_child(col)
	body.collision_layer = 4
	add_child(body)

func alive() -> bool:
	return hp > 0

func damage(amount: float, dir: Vector3) -> void:
	if not alive():
		return
	hp -= amount
	var label := Label3D.new()
	label.text = str(int(amount))
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 72
	label.outline_size = 16
	label.pixel_size = 0.004
	label.modulate = Color(1, .82, .4)
	add_child(label)
	label.position = Vector3(randf_range(-.3, .3), 1.9, 0)
	var tl := label.create_tween()
	tl.tween_property(label, "position:y", 2.7, 0.8)
	tl.parallel().tween_property(label, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tl.tween_callback(label.queue_free)
	var axis := Vector3(dir.z, 0, -dir.x).normalized()
	var tw := create_tween()
	if hp <= 0:
		tw.tween_property(model, "quaternion", Quaternion(axis, 1.45), 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_interval(3.0)
		tw.tween_property(model, "quaternion", Quaternion.IDENTITY, 0.8)
		tw.tween_callback(func(): hp = 100.0)
	else:
		tw.tween_property(model, "quaternion", Quaternion(axis, 0.22), 0.07)
		tw.tween_property(model, "quaternion", Quaternion.IDENTITY, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
