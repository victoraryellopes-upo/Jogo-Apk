class_name Human
extends Node3D
## Pessoa: corpo e cabelos com textura (Universal Base Characters, Quaternius, CC0),
## animações da Universal Animation Library (CC0) e roupa feita por shader.
const DIR := "res://assets/chars/"
const LOOPS := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Driving", "Idle_Talking", "Pistol_Idle", "Sitting_Idle", "Pistol_Aim_Neutral", "Dance", "Walk_Formal", "Jump"]
const SKIN_REF := {false: Color(0.61, 0.43, 0.31), true: Color(0.64, 0.45, 0.31)}
static var library: AnimationLibrary
static var meshes: Dictionary = {}
static var looks: Dictionary = {}
static var hairs: Dictionary = {}
static var flat: Dictionary = {}
static var far_bodies: Dictionary = {}
static var far_hairs: Dictionary = {}
const NEAR := 20.0   # além disto: corpo e cabelo leves, sem olhos

var far_body: MeshInstance3D
var anim_acc := 0.0

var anim: AnimationPlayer
var body: MeshInstance3D
var skel: Skeleton3D
var extras: Array = []
var current := ""
var look: Dictionary
var fem := false
var riding := false

static func random_look(i: int) -> Dictionary:
	var skins := ["d9a67c", "c28a62", "a8714e", "8c5a3c", "6b442f", "cf9a70", "b57d57", "9a6644"]
	var shirts := ["b23a36", "2a6db0", "3d8b4a", "e0b52e", "e8e6e0", "6d4b8e", "d97a28", "1f7a72", "3a434d", "c4577d", "23262b", "8db4d6"]
	var pants := ["2b4468", "33373d", "6d5a3f", "1d2b48", "8f805c", "3c4350", "54749c"]
	var hair := ["15100d", "241710", "3d2717", "0e0e0e", "6b4a2c", "15100d", "8d8d8d"]
	var girl := i % 2 == 1
	var l := {"fem": girl, "skin": skins[(i * 5) % 8], "shirt": shirts[(i * 7) % 12], "pants": pants[(i * 3) % 7],
		"hair": hair[(i * 3) % 7], "shoes": ["26282c", "e8e8e8", "5d4037", "7a2430"][i % 4],
		"shorts": i % 5 == 2, "pattern": [0, 0, 1, 2, 0, 3, 4, 0][(i * 3) % 8],
		"style": (["long", "buns", "curto", "long"] if girl else ["parted", "buzzed", "parted", "buzzed"])[(i / 2) % 4],
		"beard": not girl and i % 6 == 4, "sleeve": i % 7 == 3}
	if i % 8 == 6: l["cap"] = shirts[i % 12]
	return l

## Monta na carga as variações de corpo, para não engasgar durante o jogo.
static func prewarm() -> void:
	for i in 8:
		var l := random_look(0)
		l.fem = i & 1 == 1
		l.shorts = i & 2 == 2
		l.sleeve = i & 4 == 4
		Human.new().setup(l).free()
	for girl in [false, true]:
		for style in ["long", "buns", "parted", "buzzed", "curto"]:
			var l := random_look(1 if girl else 0)
			l.style = style
			l.beard = not girl
			Human.new().setup(l).free()

static func _setup_library() -> void:
	var src: Node = load(DIR + "ual.glb").instantiate()
	var from: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
	library = AnimationLibrary.new()
	for n in from.get_animation_list():
		var a: Animation = from.get_animation(n).duplicate()
		# só a bacia se desloca: as outras posições deformariam corpos com proporções diferentes
		for t in range(a.get_track_count() - 1, -1, -1):
			var path := String(a.track_get_path(t))
			var type := a.track_get_type(t)
			if type == Animation.TYPE_SCALE_3D or (type == Animation.TYPE_POSITION_3D and not path.ends_with(":pelvis") and not path.ends_with(":root")):
				a.remove_track(t)
		if n in LOOPS: a.loop_mode = Animation.LOOP_LINEAR
		library.add_animation(n, a)
	src.free()

func setup(l: Dictionary) -> Human:
	if library == null: _setup_library()
	fem = l.get("fem", l.get("long", false))
	var inst: Node = load(DIR + "Superhero_%s_FullBody.gltf" % ("Female" if fem else "Male")).instantiate()
	add_child(inst)
	skel = inst.find_children("*", "Skeleton3D", true, false)[0]
	for m: MeshInstance3D in skel.find_children("*", "MeshInstance3D", false, false):
		if String(m.name).begins_with("Super"): body = m
	anim = AnimationPlayer.new()
	inst.add_child(anim)
	anim.add_animation_library("", library)
	dress(l)
	play("Idle")
	return self

static func _flat_mat(key: String, color: Color, tex: Texture2D = null, rough := 0.8) -> StandardMaterial3D:
	if not flat.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.albedo_texture = tex
		m.roughness = rough
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		flat[key] = m
	return flat[key]

func dress(l: Dictionary) -> void:
	look = l
	var shorts: bool = l.get("shorts", false)
	var long_sleeve: bool = l.get("sleeve", false)
	var hand_x := 0.64 if fem else 0.71
	var shoulder := 0.15 if fem else 0.21
	var sleeve := hand_x - 0.05 if long_sleeve else shoulder + 0.17
	var leg := 0.53 if shorts else 0.11
	var mkey := "%s%s%s" % [fem, shorts, long_sleeve]
	if not meshes.has(mkey):
		if not body.has_meta("original"): body.set_meta("original", body.mesh)
		meshes[mkey] = _tailor(body.get_meta("original"), shoulder, sleeve, leg, 1.02 if fem else 1.03)
	if not body.has_meta("original"): body.set_meta("original", body.mesh)
	var key := str(l)
	if not looks.has(key):
		var src := (body.get_meta("original") as Mesh).surface_get_material(0) as BaseMaterial3D
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/cloth.gdshader")
		m.set_shader_parameter("skin_tex", src.albedo_texture)
		var tone := Color(l.skin)
		var ref: Color = SKIN_REF[fem]
		var t := tone.srgb_to_linear()
		var r := ref.srgb_to_linear()
		# razão atenuada: tons claros não estouram
		m.set_shader_parameter("skin_mul", Vector3(pow(t.r / r.r, 0.55), pow(t.g / r.g, 0.55), pow(t.b / r.b, 0.55)))
		var shirt := Color(l.shirt)
		m.set_shader_parameter("shirt", shirt)
		m.set_shader_parameter("pants", Color(l.pants))
		m.set_shader_parameter("shoes", Color(l.shoes))
		m.set_shader_parameter("accent", Color("20242a") if shirt.get_luminance() > 0.55 else Color("ecebe6"))
		m.set_shader_parameter("pattern", int(l.get("pattern", 0)))
		m.set_shader_parameter("neck_y", 1.48 if fem else 1.52)
		m.set_shader_parameter("shoulder_x", shoulder)
		m.set_shader_parameter("waist_y", 1.02 if fem else 1.03)
		m.set_shader_parameter("sleeve_x", sleeve)
		m.set_shader_parameter("leg_y", leg)
		looks[key] = m
	body.mesh = meshes[mkey]
	body.set_surface_override_material(0, looks[key])
	body.visibility_range_end = NEAR
	if not far_bodies.has(mkey): far_bodies[mkey] = Lod.simplify(meshes[mkey], 0, 1800)
	if far_body == null:
		far_body = MeshInstance3D.new()
		far_body.skin = body.skin
		body.get_parent().add_child(far_body)
		far_body.skeleton = NodePath("..")
		far_body.visibility_range_begin = NEAR
		far_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far_body.mesh = far_bodies[mkey]
	far_body.set_surface_override_material(0, looks[key])
	_head(l)

func _head(l: Dictionary) -> void:
	for e in extras:
		e.queue_free()
	extras.clear()
	var hair := Color(l.hair)
	var tint := Color(minf(1.0, hair.r * 1.7 + 0.02), minf(1.0, hair.g * 1.7 + 0.02), minf(1.0, hair.b * 1.7 + 0.02))
	for m: MeshInstance3D in skel.find_children("*", "MeshInstance3D", false, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if m != body else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if m.name == &"Eyebrows":
			var src := m.mesh.surface_get_material(0) as BaseMaterial3D
			m.set_surface_override_material(0, _flat_mat("brow" + l.hair, tint.darkened(0.25), src.albedo_texture))
			m.visibility_range_end = NEAR
		elif m.name == &"Eyes":
			m.visibility_range_end = NEAR
	var cap := String(l.get("cap", ""))
	var style: String = l.get("style", "long" if l.get("long", false) else "parted")
	if cap != "" and not fem: style = "buzzed"
	var files := {"long": "Hair_Long", "buns": "Hair_Buns", "parted": "Hair_SimpleParted", "buzzed": "Hair_Buzzed", "curto": "Hair_BuzzedFemale"}
	_wear(files.get(style, "Hair_SimpleParted"), l.hair, tint)
	if l.get("beard", false): _wear("Hair_Beard", l.hair, tint)
	if cap != "":
		var at := BoneAttachment3D.new()
		skel.add_child(at)
		at.bone_name = "Head"
		extras.append(at)
		var inv := skel.get_bone_global_rest(skel.find_bone("Head")).affine_inverse()
		var top := 1.775 if fem else 1.825
		var add := func(mesh: Mesh, pos: Vector3, size: Vector3) -> void:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = _flat_mat("cap" + cap, Color(cap))
			mi.transform = inv * Transform3D(Basis.from_scale(size), pos)
			mi.visibility_range_end = 60.0
			at.add_child(mi)
		var dome := SphereMesh.new()
		dome.radius = 0.5
		dome.height = 0.5
		dome.is_hemisphere = true
		dome.radial_segments = 16
		dome.rings = 6
		add.call(dome, Vector3(0, top - 0.085, -0.005), Vector3(0.205, 0.2, 0.235))
		var brim := CylinderMesh.new()
		brim.top_radius = 0.5
		brim.bottom_radius = 0.5
		brim.height = 1.0
		brim.radial_segments = 16
		add.call(brim, Vector3(0, top - 0.078, 0.105), Vector3(0.15, 0.012, 0.13))

## Prende um cabelo (com os próprios pesos) ao esqueleto do corpo.
func _wear(file: String, key: String, tint: Color) -> void:
	if not hairs.has(file):
		var src: Node = load(DIR + file + ".gltf").instantiate()
		var m: MeshInstance3D = src.find_children("*", "MeshInstance3D", true, false)[0]
		hairs[file] = [m.mesh, m.skin, (m.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture]
		src.free()
	if not far_hairs.has(file): far_hairs[file] = Lod.simplify(hairs[file][0], 0, 250)
	for far in [false, true]:
		var mi := MeshInstance3D.new()
		mi.mesh = far_hairs[file] if far else hairs[file][0]
		mi.skin = hairs[file][1]
		mi.set_surface_override_material(0, _flat_mat(file + key, tint, hairs[file][2], 0.6))
		mi.visibility_range_begin = NEAR if far else 0.0
		mi.visibility_range_end = 70.0 if far else NEAR
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		skel.add_child(mi)
		mi.skeleton = NodePath("..")
		extras.append(mi)

## Alisa a musculatura sob a roupa e dá folga de tecido; guarda a posição de repouso.
static func _tailor(mesh: Mesh, shoulder: float, sleeve: float, leg: float, waist: float) -> ArrayMesh:
	var a := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var n := verts.size()
	var ids: Dictionary = {}
	var weld := PackedInt32Array()
	weld.resize(n)
	var pos := PackedVector3Array()
	for i in n:
		var key := Vector3i((verts[i] * 2000.0).round())
		if not ids.has(key):
			ids[key] = pos.size()
			pos.append(verts[i])
		weld[i] = ids[key]
	var near: Array = []
	near.resize(pos.size())
	for i in pos.size(): near[i] = {}
	for t in range(0, index.size(), 3):
		for e in 3:
			var p := weld[index[t + e]]
			var q := weld[index[t + (e + 1) % 3]]
			near[p][q] = true
			near[q][p] = true
	# 0 = pele, 1 = camisa, 2 = calça, 3 = sapato
	var part := PackedByteArray()
	part.resize(pos.size())
	for i in pos.size():
		var p := pos[i]
		var ax := absf(p.x)
		if p.y < 0.11 and ax < 0.34: part[i] = 3
		elif ax > shoulder - 0.01 and p.y > 1.21: part[i] = 1 if ax < sleeve else 0
		elif p.y > waist and p.y < 1.46: part[i] = 1
		elif p.y <= waist and p.y > leg and ax < 0.34: part[i] = 2
	var smooth := pos.duplicate()
	for it in 6:
		var next := smooth.duplicate()
		for i in smooth.size():
			if part[i] == 0 or near[i].is_empty() or (it >= 3 and part[i] != 3): continue
			var c := Vector3.ZERO
			for q: int in near[i]: c += smooth[q]
			next[i] = smooth[i].lerp(c / near[i].size(), 0.6)
		smooth = next
	var nrm := PackedVector3Array()
	nrm.resize(pos.size())
	for t in range(0, index.size(), 3):
		var p := weld[index[t]]
		var q := weld[index[t + 1]]
		var r := weld[index[t + 2]]
		var f := (smooth[r] - smooth[p]).cross(smooth[q] - smooth[p])
		nrm[p] += f
		nrm[q] += f
		nrm[r] += f
	var out := verts.duplicate()
	var out_n := normals.duplicate()
	# repouso: x e y em UV2, z no vermelho da cor do vértice
	var rest := PackedVector2Array()
	rest.resize(n)
	var depth := PackedColorArray()
	depth.resize(n)
	for i in n:
		var w := weld[i]
		rest[i] = Vector2(verts[i].x, verts[i].y)
		depth[i] = Color(verts[i].z * 2.0 + 0.5, 0, 0)
		if part[w] == 0: continue
		var nn := nrm[w].normalized()
		if nn.dot(normals[i]) < 0.0: nn = -nn
		var puff: float = [0.0, 0.016, 0.01, 0.02][part[w]]
		out[i] = smooth[w] + nn * puff
		out_n[i] = nn
	var axis := Vector2(1.42, -0.05) if waist < 1.025 else Vector2(1.46, -0.07)
	for i in n:
		var ax := absf(out[i].x)
		if ax <= shoulder or out[i].y < 1.21: continue
		var k := 1.0 - 0.13 * smoothstep(shoulder, shoulder + 0.1, ax) * (1.0 - smoothstep(shoulder + 0.36, shoulder + 0.46, ax))
		out[i].y = axis.x + (out[i].y - axis.x) * k
		out[i].z = axis.y + (out[i].z - axis.y) * k
	a[Mesh.ARRAY_VERTEX] = out
	a[Mesh.ARRAY_NORMAL] = out_n
	a[Mesh.ARRAY_TANGENT] = null
	for c: int in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
		a[c] = null
	a[Mesh.ARRAY_TEX_UV2] = rest
	a[Mesh.ARRAY_COLOR] = depth
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, null, "")
	im.generate_lods(30.0, 60.0, [])
	return im.get_mesh()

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
	anim.active = on and not riding

## Avança a animação só de tempos em tempos (0 = todo quadro; negativo = parada, fora de vista).
func animate(dt: float, every: float) -> void:
	if anim.callback_mode_process != AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	anim_acc = minf(anim_acc + dt, 0.5)
	if every < 0.0 or anim_acc < every or not anim.active: return
	anim.advance(anim_acc)
	anim_acc = 0.0

# ── pilotagem de moto ──
static var ride_poses: Dictionary = {}

## Senta na moto: mãos nas manoplas, pés nas pedaleiras, tronco inclinado.
## A pose é calculada uma vez por tipo de corpo e fica parada (sem custo de animação).
func ride() -> void:
	position = Vector3.ZERO
	anim.active = false
	riding = true
	if not ride_poses.has(fem):
		# dedos fechados: copia a primeira pose de dirigir
		var a: Animation = library.get_animation("Driving")
		for t in a.get_track_count():
			var path := String(a.track_get_path(t))
			var bone := skel.find_bone(path.get_slice(":", 1))
			if bone >= 0 and a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				skel.set_bone_pose_rotation(bone, a.rotation_track_interpolate(t, 0.0))
		_solve_ride()
		var pose: Array = []
		for i in skel.get_bone_count():
			pose.append([skel.get_bone_pose_position(i), skel.get_bone_pose_rotation(i)])
		ride_poses[fem] = pose
	for i in ride_poses[fem].size():
		skel.set_bone_pose_position(i, ride_poses[fem][i][0])
		skel.set_bone_pose_rotation(i, ride_poses[fem][i][1])

func _bone(n: String) -> int:
	return skel.find_bone(n)

## Pose no espaço do esqueleto, somada osso a osso (vale mesmo antes de entrar na cena).
func _global(i: int) -> Transform3D:
	var t := skel.get_bone_pose(i)
	var parent := skel.get_bone_parent(i)
	return t if parent < 0 else _global(parent) * t

func _at(n: String) -> Vector3:
	return _global(_bone(n)).origin

## Gira um osso (no espaço do esqueleto) sem mexer nos pais.
func _turn(n: String, q: Quaternion) -> void:
	var i := _bone(n)
	var parent := _global(skel.get_bone_parent(i)).basis.orthonormalized()
	var now := _global(i).basis.orthonormalized()
	skel.set_bone_pose_rotation(i, (parent.inverse() * (Basis(q) * now)).orthonormalized().get_rotation_quaternion())

func _aim(n: String, child: String, dir: Vector3) -> void:
	_turn(n, Quaternion((_at(child) - _at(n)).normalized(), dir.normalized()))

## Cinemática inversa de braço ou perna: "bend" diz para onde vai o cotovelo ou joelho.
func _reach(top: String, mid: String, end: String, target: Vector3, bend: Vector3) -> void:
	var a := _at(top)
	var l1 := a.distance_to(_at(mid))
	var l2 := _at(mid).distance_to(_at(end))
	var d := clampf(a.distance_to(target), absf(l1 - l2) + 0.01, l1 + l2 - 0.005)
	var dir := (target - a).normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var side := (bend - dir * bend.dot(dir)).normalized()
	_aim(top, mid, dir * cos_a + side * sqrt(1.0 - cos_a * cos_a))
	_aim(mid, end, target - _at(mid))

func _solve_ride() -> void:
	# coordenadas do piloto = coordenadas da moto
	var to_skel := Transform3D.IDENTITY
	var node: Node3D = skel
	while node != self:
		to_skel = node.transform * to_skel
		node = node.get_parent()
	to_skel = to_skel.affine_inverse()
	var p := func(x: float, y: float, z: float) -> Vector3: return to_skel * Vector3(x, y, z)
	var d := func(x: float, y: float, z: float) -> Vector3: return (to_skel.basis * Vector3(x, y, z)).normalized()
	for n in ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head", "clavicle_l", "clavicle_r"]:
		skel.set_bone_pose_rotation(_bone(n), skel.get_bone_rest(_bone(n)).basis.get_rotation_quaternion())
	var hips := _bone("pelvis")
	var parent := _global(skel.get_bone_parent(hips))
	skel.set_bone_pose_position(hips, parent.affine_inverse() * p.call(0.0, 0.99, -0.31))
	var right: Vector3 = d.call(1.0, 0.0, 0.0)
	# inclinação para a frente, distribuída pela coluna; a cabeça volta a olhar a rua
	for item: Array in [["pelvis", 0.14], ["spine_01", 0.17], ["spine_02", 0.17], ["spine_03", 0.1], ["neck_01", -0.24], ["Head", -0.28]]:
		_turn(item[0], Quaternion(right, item[1]))
	for side: String in ["l", "r"]:
		var s := signf((to_skel.affine_inverse() * _at("thigh_" + side)).x)
		_reach("thigh_" + side, "calf_" + side, "foot_" + side, p.call(s * 0.19, 0.47, -0.02), d.call(s * 0.22, 0.35, 1.0))
		_aim("foot_" + side, "ball_" + side, d.call(s * 0.12, -0.35, 1.0))
		_reach("upperarm_" + side, "lowerarm_" + side, "hand_" + side, p.call(s * 0.285, 1.155, 0.205), d.call(s * 1.0, -0.55, -0.25))
		_aim("hand_" + side, "middle_01_" + side, d.call(-s * 0.12, -0.3, 1.0))
		# palma para baixo: o polegar fica para o lado de dentro
		var axis := (_at("middle_01_" + side) - _at("hand_" + side)).normalized()
		var across := _at("index_01_" + side) - _at("pinky_01_" + side)
		var want: Vector3 = d.call(-s, 0.0, 0.0)
		across -= axis * across.dot(axis)
		want -= axis * want.dot(axis)
		_turn("hand_" + side, Quaternion(axis, across.signed_angle_to(want, axis)))
