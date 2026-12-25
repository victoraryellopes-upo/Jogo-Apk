extends Node3D
## Vale de Aruna: terreno, céu, sol, vila, vegetação e colisões.

var noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
var sun: DirectionalLight3D
var env: Environment
var grass_nodes: Array = []
const SIZE := 150.0
const SEG := 150
const CHUNKS := 5
var _foliage: Shader

const TERRAIN = """
shader_type spatial;
uniform sampler2D grass : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grass_n : hint_normal, repeat_enable;
uniform sampler2D dirt : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D cobble : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 wp;
varying vec3 wn;
void vertex() { wp = VERTEX; wn = NORMAL; }
void fragment() {
	vec3 g = texture(grass, wp.xz * 0.16).rgb * texture(grass, wp.xz * 0.019).g * 2.1;
	g *= vec3(0.86, 1.0, 0.62);
	float wob = texture(rock, wp.xz * 0.07).r - 0.3;
	float road = 1.0 - smoothstep(1.3, 2.8, abs(wp.x + sin(wp.z * 0.11) * 1.2) + wob * 2.5);
	float yard = 1.0 - smoothstep(4.0, 6.5, distance(wp.xz, vec2(5.0, -2.0)) + wob * 4.0);
	vec3 c = mix(g, texture(dirt, wp.xz * 0.3).rgb * 1.05, max(road, yard));
	float square = 1.0 - smoothstep(4.2, 4.8, distance(wp.xz, vec2(0.0, -6.0)) + wob);
	c = mix(c, texture(cobble, wp.xz * 0.35).rgb, square);
	vec3 rk = mix(texture(rock, wp.xy * 0.09).rgb, texture(rock, wp.zy * 0.09).rgb, step(0.7, abs(wn.x)));
	float steep = max(smoothstep(0.08, 0.3, 1.0 - wn.y), smoothstep(8.0, 14.0, wp.y));
	float woods = smoothstep(0.35, 0.6, texture(rock, wp.xz * 0.012).r + wob * 0.6) * (1.0 - smoothstep(0.1, 0.35, 1.0 - wn.y));
	c = mix(c, rk * vec3(0.82, 0.76, 0.68), steep);
	c = mix(c, g * 0.6, woods * smoothstep(4.0, 9.0, wp.y));
	c = mix(c, vec3(0.82, 0.85, 0.9), smoothstep(24.0, 31.0, wp.y + wob * 8.0));
	ALBEDO = c;
	NORMAL_MAP = texture(grass_n, wp.xz * 0.16).rgb;
	ROUGHNESS = 0.96;
	SPECULAR = 0.15;
}
"""

const FOLIAGE = """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D albedo : source_color, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float s = sin(TIME * 1.6 + w.x * 0.7 + w.z * 0.5) + 0.4 * sin(TIME * 4.1 + w.y * 3.0 + w.x * 2.0);
	VERTEX.x += s * 0.035;
	VERTEX.z += s * 0.022;
}
void fragment() {
	vec4 c = texture(albedo, UV);
	ALBEDO = c.rgb * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.55));
	ROUGHNESS = 0.9;
	BACKLIGHT = c.rgb * 0.45;
}
"""

const GRASS = """
shader_type spatial;
render_mode cull_disabled;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = UV.y * UV.y;
	VERTEX.x += (sin(TIME * 1.8 + w.x * 0.5 + w.z * 0.3) * 0.11 + 0.05) * bend;
	VERTEX.z += sin(TIME * 2.3 + w.z * 0.8) * 0.06 * bend;
}
void fragment() {
	ALBEDO = mix(vec3(0.045, 0.075, 0.016), vec3(0.27, 0.34, 0.085), UV.y) * COLOR.rgb;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	BACKLIGHT = vec3(0.1, 0.14, 0.03);
}
"""

func height(x: float, z: float) -> float:
	var r := Vector2(x, z * 0.85).length()
	var rim := smoothstep(27.0, 68.0, r)
	var peaks: float = abs(noise.get_noise_2d(x * 1.7, z * 1.7))
	var flat := smoothstep(13.0, 24.0, r)
	return noise.get_noise_2d(x * 2.5, z * 2.5) * 1.4 * flat + rim * rim * (10.0 + peaks * 19.0)

func _ready() -> void:
	noise.seed = 7
	noise.frequency = 0.014
	rng.seed = 21
	_sky()
	_terrain()
	_village()
	_nature()
	_grass()

func _sky() -> void:
	env = Environment.new()
	var sky := Sky.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load("res://assets/sky.hdr")
	sky.sky_material = pano
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.8)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 2.2
	env.tonemap_exposure = 0.92
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.04
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.74, 0.78)
	env.fog_density = 0.0065
	env.fog_sky_affect = 0.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.84, 0.62)
	sun.light_energy = 1.35
	sun.rotation_degrees = Vector3(-34, 48, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)

func _terrain() -> void:
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = TERRAIN
	m.shader = sh
	for p in [["grass", "grass_diff"], ["grass_n", "grass_nor"], ["dirt", "path_diff"], ["rock", "rock_diff"], ["cobble", "cobble_diff"]]:
		m.set_shader_parameter(p[0], load("res://assets/tex/%s.jpg" % p[1]))
	# em blocos: cada um recebe só as luzes próximas e sai do desenho quando fora da câmera
	var per := SEG / CHUNKS
	for cj in CHUNKS:
		for ci in CHUNKS:
			_terrain_chunk(ci * per, cj * per, per, m)

func _terrain_chunk(i0: int, j0: int, n: int, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := SIZE / SEG
	for j in n + 1:
		for i in n + 1:
			var x := -SIZE / 2 + (i0 + i) * step
			var z := -SIZE / 2 + (j0 + j) * step
			# normal calculada pela função de altura, igual nas bordas de blocos vizinhos
			st.set_normal(Vector3(height(x - step, z) - height(x + step, z), 2.0 * step, height(x, z - step) - height(x, z + step)).normalized())
			st.set_uv(Vector2(x, z))
			st.add_vertex(Vector3(x, height(x, z), z))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			for k in [a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1]:
				st.add_index(k)
	st.generate_tangents()
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	body.add_child(col)
	add_child(body)

func _box(pos: Vector3, size: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	col.shape = b
	body.add_child(col)
	add_child(body)
	body.position = pos + Vector3(0, size.y / 2, 0)
	body.rotation.y = yaw

func _place(path: String, x: float, z: float, yaw := 0.0, s := 1.0, sink := 0.0) -> Node3D:
	var n: Node3D = load(path).instantiate()
	add_child(n)
	n.position = Vector3(x, height(x, z) - sink, z)
	n.rotation.y = yaw
	n.scale = Vector3.ONE * s
	return n

func _village() -> void:
	# a frente das casas aponta para +Z no modelo
	var houses := [["house_b", 0.0, -17.0, 0.0, Vector2(7.1, 5.3)], ["house_a", -10.5, -8.0, 1.25, Vector2(5.7, 4.7)],
		["house_a", -11.0, 4.5, 1.7, Vector2(5.7, 4.7)], ["house_a", 14.0, -10.0, -0.9, Vector2(5.7, 4.7)],
		["house_b", 14.5, 6.0, -1.75, Vector2(7.1, 5.3)], ["house_a", -8.0, -20.0, 0.45, Vector2(5.7, 4.7)]]
	for h in houses:
		_place("res://assets/props/%s.glb" % h[0], h[1], h[2], h[3])
		_box(Vector3(h[1], height(h[1], h[2]), h[2]), Vector3(h[4].x, 5.0, h[4].y), h[3])
	_place("res://assets/props/gate.glb", 0, 8.0)
	for x in [-2.7, 2.7]:
		_box(Vector3(x, 0, 8), Vector3(.8, 4, .8), 0)
	for x in [-6.6, -12.4, 6.6, 12.4]:
		_place("res://assets/props/wall.glb", x, 9.6 if abs(x) > 8 else 8.6, -0.17 * sign(x) if abs(x) > 8 else 0.0)
		_box(Vector3(x, height(x, 9), 9.6 if abs(x) > 8 else 8.6), Vector3(6, 2, .7), -0.17 * sign(x) if abs(x) > 8 else 0.0)
	for p in [[-3.4, 6.0, 0.0], [3.4, 6.0, PI], [-4.8, -5.0, 0.0], [4.6, -9.5, PI], [-3.0, -12.0, 0.0], [3.0, 17.0, PI]]:
		_place("res://assets/props/lantern.glb", p[0], p[1], p[2])
		var l := OmniLight3D.new()
		l.light_color = Color(1, .55, .2)
		l.light_energy = 0.9
		l.omni_range = 3.5
		add_child(l)
		l.position = Vector3(p[0] + 0.55 * cos(p[2]), height(p[0], p[1]) + 1.9, p[1])

func _tree(path: String, x: float, z: float, tint: Color) -> void:
	var t := _place(path, x, z, rng.randf() * TAU, rng.randf_range(0.8, 1.2), 0.1)
	for mi in t.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src: BaseMaterial3D = mi.mesh.surface_get_material(i)
			if src and src.resource_name.begins_with("leaf"):
				var sm := ShaderMaterial.new()
				if _foliage == null:
					_foliage = Shader.new()
					_foliage.code = FOLIAGE
				sm.shader = _foliage   # um só shader: carrega mais rápido
				sm.set_shader_parameter("albedo", src.albedo_texture)
				sm.set_shader_parameter("tint", tint)
				mi.set_surface_override_material(i, sm)
	_box(Vector3(x, height(x, z), z), Vector3(.7, 3, .7) * t.scale.x, 0)   # tronco sólido

func _nature() -> void:
	var tints := [Color(1.25, 1.2, .8), Color(1.0, 1.15, .85), Color(1.7, 1.05, .55)]
	for p in [[-7, 1], [-15, -2], [9, -17], [7, 13], [-8, 15], [19, -3], [-18, 12], [6, -23], [-16, -15], [21, 14]]:
		_tree("res://assets/props/tree_%s.glb" % ("a" if rng.randf() < 0.6 else "b"), p[0], p[1], tints[rng.randi() % 3])
	var i := 0
	while i < 46:
		var a := rng.randf() * TAU
		var r := rng.randf_range(23, 48)
		var x := cos(a) * r
		var z := sin(a) * r
		_tree("res://assets/props/tree_%s.glb" % ("a" if i % 3 else "b"), x, z, tints[rng.randi() % 3])
		i += 1
	_scatter("res://assets/nature/rock_moss_set_01.glb", 16, 10, 40, 1.2, 3.0, true)
	_scatter("res://assets/nature/rock_07.glb", 24, 7, 30, 1.0, 3.0, false)
	_scatter("res://assets/nature/fern_02.glb", 40, 7, 30, 0.7, 1.4, true)
	_scatter("res://assets/nature/shrub_02.glb", 18, 9, 30, 0.6, 1.1, true)
	_scatter("res://assets/nature/shrub_04.glb", 14, 8, 30, 0.8, 1.4, false)
	_solid(_place("res://assets/nature/tree_stump_01.glb", 9.5, 3.5))
	for p in [[-3.4, 6.0], [3.4, 6.0], [-4.8, -5.0], [4.6, -9.5], [-3.0, -12.0], [3.0, 17.0]]:
		_box(Vector3(p[0], height(p[0], p[1]), p[1]), Vector3(.45, 2.0, .45), 0)   # lanternas

func _free_spot(x: float, z: float) -> bool:
	if abs(x) < 3.6 or Vector2(x - 5, z + 2).length() < 6.0 or Vector2(x, z + 6).length() < 6.0:
		return false
	for h in [Vector2(0, -17), Vector2(-10.5, -8), Vector2(-11, 4.5), Vector2(14, -10), Vector2(14.5, 6), Vector2(-8, -20)]:
		if h.distance_to(Vector2(x, z)) < 4.5:
			return false
	return true

func _scatter(path: String, count: int, r0: float, r1: float, s0: float, s1: float, pick_one: bool) -> void:
	var done := 0
	while done < count:
		var a := rng.randf() * TAU
		var r := rng.randf_range(r0, r1)
		var x := cos(a) * r
		var z := sin(a) * r
		if not _free_spot(x, z):
			continue
		done += 1
		var n := _place(path, x, z, rng.randf() * TAU, rng.randf_range(s0, s1), 0.04)
		if pick_one:  # o arquivo traz um conjunto de pedras: mantém só uma
			var meshes := n.find_children("*", "MeshInstance3D", true, false)
			var keep: MeshInstance3D = meshes[rng.randi() % meshes.size()]
			for m in meshes:
				if m != keep:
					m.queue_free()
			keep.position = Vector3.ZERO
		if "rock" in path:
			_solid(n)

# colisão com o contorno de cada malha visível do objeto
func _solid(n: Node3D) -> void:
	for m in n.find_children("*", "MeshInstance3D", true, false):
		if not m.is_queued_for_deletion():
			var body := StaticBody3D.new()
			var col := CollisionShape3D.new()
			col.shape = m.mesh.create_convex_shape(true, true)
			body.add_child(col)
			m.add_child(body)

func _grass() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in 9:
		var o := Vector3(rng.randf_range(-.22, .22), 0, rng.randf_range(-.22, .22))
		var a := rng.randf() * TAU
		var side := Vector3(cos(a), 0, sin(a)) * 0.018
		var lean := Vector3(-sin(a), 0, cos(a)) * rng.randf_range(.04, .14)
		var h := rng.randf_range(.2, .46)
		var mid := o + lean * 0.35 + Vector3(0, h * .6, 0)
		var tip := o + lean + Vector3(0, h, 0)
		for v in [[o - side, 0], [o + side, 0], [mid + side * .7, .6], [o - side, 0], [mid + side * .7, .6], [mid - side * .7, .6], [mid - side * .7, .6], [mid + side * .7, .6], [tip, 1]]:
			st.set_uv(Vector2(0, v[1]))
			st.add_vertex(v[0])
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = GRASS
	mat.shader = sh
	mesh.surface_set_material(0, mat)
	# blocos separados para o motor descartar o que está fora da câmera
	for cx in range(-3, 3):
		for cz in range(-3, 3):
			var list: Array[Transform3D] = []
			var cols: Array[Color] = []
			for k in 420:
				var x := (cx + rng.randf()) * 10.0
				var z := (cz + rng.randf()) * 10.0
				var road: float = abs(x + sin(z * 0.11) * 1.2)
				if road < 2.6 or Vector2(x - 5, z + 2).length() < 6.0 or Vector2(x, z + 6).length() < 4.9 or not _clear_of_houses(x, z):
					continue
				var s := rng.randf_range(.7, 1.25)
				list.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, height(x, z) - .02, z)))
				var v := rng.randf_range(.8, 1.2)
				cols.append(Color(v * rng.randf_range(.95, 1.25), v, v * .8))
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = mesh
			mm.instance_count = list.size()
			for k in list.size():
				mm.set_instance_transform(k, list[k])
				mm.set_instance_color(k, cols[k])
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 38.0
			add_child(mi)
			grass_nodes.append(mi)

func _clear_of_houses(x: float, z: float) -> bool:
	for h in [Vector2(0, -17), Vector2(-10.5, -8), Vector2(-11, 4.5), Vector2(14, -10), Vector2(14.5, 6), Vector2(-8, -20)]:
		if h.distance_to(Vector2(x, z)) < 3.6:
			return false
	return true

func set_quality(high: bool) -> void:
	sun.shadow_enabled = high
	env.glow_enabled = high
	for g in grass_nodes:
		g.visible = high
	get_viewport().msaa_3d = Viewport.MSAA_2X if high else Viewport.MSAA_DISABLED
	get_viewport().scaling_3d_scale = 1.0 if high else 0.7
