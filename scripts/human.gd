class_name Human
extends Node3D
## Pessoa: esqueleto e animações CC0 (Universal Animation Library, Quaternius), roupa pintada por osso.
const SRC := "res://assets/anim/AnimationLibrary_Godot_Standard.gltf"
const LOOPS := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Driving", "Idle_Talking", "Pistol_Idle", "Sitting_Idle", "Pistol_Aim_Neutral", "Dance", "Walk_Formal"]
static var scene: PackedScene
static var cache: Dictionary = {}
static var cloth: StandardMaterial3D

var anim: AnimationPlayer
var body: MeshInstance3D
var extras: Array = []
var current := ""
var look: Dictionary

static func random_look(i: int) -> Dictionary:
	var skins := ["e0ac7e", "c68a5e", "a86f4b", "8d5a3b", "6e442d", "d9a077"]
	var shirts := ["e53935", "1e88e5", "43a047", "fdd835", "f5f5f5", "8e24aa", "fb8c00", "00897b", "37474f", "ec407a"]
	var pants := ["263e66", "424242", "6d5a3f", "1a2744", "9c8a62", "333a45"]
	var hair := ["14100c", "2b1a10", "4a2f1b", "0d0d0d", "7a5a3a", "9e9e9e"]
	var l := {"skin": skins[i % 6], "shirt": shirts[(i * 7) % 10], "pants": pants[(i * 5) % 6], "hair": hair[(i * 3) % 6], "shoes": ["222222", "eeeeee", "5d4037"][i % 3], "long": i % 5 == 1 or i % 7 == 3, "shorts": i % 4 == 2}
	if i % 6 == 4: l["cap"] = shirts[i % 10]
	return l

func setup(l: Dictionary) -> Human:
	if scene == null:
		scene = load(SRC)
		cloth = StandardMaterial3D.new()
		cloth.vertex_color_use_as_albedo = true
		cloth.roughness = 0.85
	var inst := scene.instantiate()
	add_child(inst)
	anim = inst.find_children("*", "AnimationPlayer", true, false)[0]
	body = inst.find_children("Mannequin", "MeshInstance3D", true, false)[0]
	for n in LOOPS:
		if anim.has_animation(n): anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	dress(l)
	play("Idle")
	return self

func dress(l: Dictionary) -> void:
	look = l
	var key := str(l)
	if not cache.has(key):
		cache[key] = _paint(body.mesh, body.skin, l)
	body.mesh = cache[key]
	for e in extras:
		e.queue_free()
	extras.clear()
	var skel: Skeleton3D = body.get_parent()
	var head := BoneAttachment3D.new()
	skel.add_child(head)
	head.bone_name = "DEF-head"
	extras.append(head)
	var inv := skel.get_bone_global_rest(skel.find_bone("DEF-head")).affine_inverse()
	var add := func(radius: float, height: float, pos: Vector3, color: Color) -> void:
		var mi := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = radius
		s.height = height
		s.radial_segments = 10
		s.rings = 5
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		s.material = m
		mi.mesh = s
		mi.transform = inv * Transform3D(Basis.IDENTITY, pos)
		mi.visibility_range_end = 60.0
		head.add_child(mi)
	var top := 1.83
	add.call(0.115, 0.13, Vector3(0, top - 0.055, -0.012), Color(l.get("cap", l.hair)))
	if l.get("cap") != null: add.call(0.07, 0.03, Vector3(0, top - 0.075, 0.105), Color(l.cap))
	if l.get("long", false): add.call(0.11, 0.3, Vector3(0, top - 0.17, -0.07), Color(l.hair))
	for x: float in [-0.033, 0.033]:
		add.call(0.012, 0.018, Vector3(x, top - 0.125, 0.092), Color("1c1410"))

static func _paint(mesh: Mesh, skin: Skin, l: Dictionary) -> ArrayMesh:
	var names: Array = []
	var skel_names := ["root", "DEF-hips"]
	for i in skin.get_bind_count():
		names.append(String(skin.get_bind_name(i)))
	var out := ImporterMesh.new()
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / verts.size()
		var colors := PackedColorArray()
		colors.resize(verts.size())
		for i in verts.size():
			var bw := 0.0
			var bi := 0
			for k in per:
				if weights[i * per + k] > bw:
					bw = weights[i * per + k]
					bi = bones[i * per + k]
			var bn: String = names[bi]
			var p := verts[i]
			var col: String = l.shirt
			if bn.contains("head"):
				col = l.hair if p.y > 1.76 or (p.z < -0.035 and p.y > 1.66) else l.skin
			elif bn.contains("neck") or bn.contains("hand") or bn.contains("f_") or bn.contains("thumb") or bn.contains("forearm"):
				col = l.skin
			elif bn.contains("upper_arm"):
				col = l.shirt if absf(p.x) < 0.36 else l.skin
			elif bn.contains("thigh") or bn.contains("hips"):
				col = l.pants if p.y < 1.04 else l.shirt
			elif bn.contains("shin"):
				col = l.skin if l.get("shorts", false) else l.pants
			elif bn.contains("foot") or bn.contains("toe"):
				col = l.shoes
			elif p.y < 1.04:
				col = l.pants
			colors[i] = Color(col)
		a[Mesh.ARRAY_COLOR] = colors
		a[Mesh.ARRAY_TANGENT] = null
		var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, cloth, "", flags)
	# níveis de detalhe: de longe a mesma pessoa usa muito menos triângulos
	out.generate_lods(30.0, 60.0, [])
	return out.get_mesh()

## Toca um clipe com transição suave.
func play(name: String, speed := 1.0, blend := 0.2) -> void:
	if current != name:
		current = name
		anim.play(name, blend)
	anim.speed_scale = speed

## Escolhe andar/trotar/correr e ajusta a cadência à velocidade (sem "patinar").
func locomotion(v: float) -> void:
	if v < 0.15: play("Idle")
	elif v < 2.4: play("Walk", v / 1.35)
	elif v < 5.2: play("Jog_Fwd", v / 3.4)
	else: play("Sprint", v / 6.2)

func set_active(on: bool) -> void:
	anim.active = on
