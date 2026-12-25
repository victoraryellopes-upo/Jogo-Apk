extends Node3D
## Modelo humano animado (GLB gerado por tools/make_characters.py).

const LOOPS = ["Idle", "Walk", "Run", "Sprint", "JumpAir", "Talk", "Guard", "Crouch"]
var anim: AnimationPlayer
var skel: Skeleton3D
var current := ""

func setup(model_name: String) -> void:
	for c in get_children():
		c.queue_free()
	var m: Node = load("res://assets/chars/%s.glb" % model_name).instantiate()
	add_child(m)
	anim = m.find_children("*", "AnimationPlayer", true, false)[0]
	skel = m.find_children("*", "Skeleton3D", true, false)[0]
	for n in anim.get_animation_list():
		if n in LOOPS:
			anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	current = ""
	play("Idle")

func play(name: String, blend := 0.18, speed := 1.0) -> void:
	if not anim.has_animation(name):
		push_warning("Animação ausente: " + name)
		return
	anim.speed_scale = speed
	if current != name:
		current = name
		anim.play(name, blend)

func restart(name: String, speed := 1.0, blend := 0.08) -> void:
	current = ""
	anim.stop(true)
	play(name, blend, speed)

func length(name: String) -> float:
	return anim.get_animation(name).length if anim.has_animation(name) else 0.5

func bone_pos(bone: String) -> Vector3:
	var i := skel.find_bone(bone)
	return skel.global_transform * skel.get_bone_global_pose(i).origin
