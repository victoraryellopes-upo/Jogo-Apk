extends RefCounted
## Efeitos de fogo: línguas de chama com ruído, fagulhas, fumaça, luz e marcas no chão.

const FLAME = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D noise : repeat_enable;
varying float seed;
void vertex() {
	seed = fract(float(INSTANCE_ID) * 0.6180339);
	mat4 m = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = m * mat4(vec4(s,0,0,0), vec4(0,s,0,0), vec4(0,0,s,0), vec4(0,0,0,1));
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n = texture(noise, UV * 0.9 + vec2(seed * 3.1, TIME * 0.9 + seed)).r;
	float n2 = texture(noise, UV * 2.1 + vec2(seed, TIME * 1.7)).r;
	p += (vec2(n, n2) - 0.5) * 0.85;
	float d = 1.0 - smoothstep(0.15, 0.95, length(p));
	float a = smoothstep(0.12, 0.75, d * (n * 1.1 + n2 * 0.5));
	float heat = a * COLOR.a;
	vec3 col = mix(vec3(0.75, 0.07, 0.01), vec3(1.0, 0.42, 0.03), smoothstep(0.1, 0.6, heat));
	col = mix(col, vec3(1.0, 0.86, 0.45), smoothstep(0.65, 1.0, heat));
	ALBEDO = col * COLOR.rgb * 1.25;
	ALPHA = clamp(a * COLOR.a, 0.0, 1.0);
}
"""

static var _flame: ShaderMaterial
static var _soft: StandardMaterial3D

static func flame_mat() -> ShaderMaterial:
	if _flame == null:
		var sh := Shader.new()
		sh.code = FLAME
		var n := FastNoiseLite.new()
		n.frequency = 0.025
		n.fractal_octaves = 4
		var tex := NoiseTexture2D.new()
		tex.seamless = true
		tex.noise = n
		tex.normalize = true
		_flame = ShaderMaterial.new()
		_flame.shader = sh
		_flame.set_shader_parameter("noise", tex)
	return _flame

static func soft_mat(add: bool) -> StandardMaterial3D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, .45), Color(1, 1, 1, 0)])
	var tx := GradientTexture2D.new()
	tx.gradient = g
	tx.fill = GradientTexture2D.FILL_RADIAL
	tx.fill_from = Vector2(.5, .5)
	tx.fill_to = Vector2(.5, 0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tx
	return m

static func _ramp(a: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray(a)
	return g

static func particles(parent: Node, pos: Vector3, amount: int, life: float, size: float, mat: Material, ramp: Array) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = mat
	p.mesh = q
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.color_ramp = _ramp(ramp)
	p.direction = Vector3.UP
	p.spread = 180
	p.gravity = Vector3(0, 1.6, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var c := Curve.new()
	c.add_point(Vector2(0, 0.5))
	c.add_point(Vector2(0.3, 1.0))
	c.add_point(Vector2(1, 0.15))
	p.scale_amount_curve = c
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * 0.15
	parent.add_child(p)
	p.global_position = pos
	return p

const HOT = [Color(1, 1, 1, 1), Color(1, .75, .6, .8), Color(.5, .2, .15, 0)]

static func _free_later(n: Node, secs: float) -> void:
	n.get_tree().create_timer(secs, false).timeout.connect(n.queue_free)

static func light(parent: Node, pos: Vector3, energy: float, rng: float, secs: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.45, 0.12)
	l.light_energy = energy
	l.omni_range = rng
	parent.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, secs)
	tw.tween_callback(l.queue_free)

static func glow(parent: Node, pos: Vector3, size: float) -> void:
	var p := particles(parent, pos, 7, 0.3, size * 1.6, flame_mat(), HOT)
	p.one_shot = true
	p.explosiveness = 0.6
	p.initial_velocity_max = 0.35
	light(parent, pos, size * 4.0, 2.5, 0.25)
	_free_later(p, 0.6)

static func burst(parent: Node, pos: Vector3, power: float) -> void:
	var f := particles(parent, pos, int(24 + 22 * power), 0.55, 1.05 * power, flame_mat(), HOT)
	var e := particles(parent, pos, int(18 + 14 * power), 0.9, 0.07, soft_mat(true), [Color(1, .8, .3), Color(1, .35, .05), Color(.6, .1, 0, 0)])
	var s := particles(parent, pos, 8, 1.3, 1.0 * power, soft_mat(false), [Color(.08, .06, .05, 0), Color(.14, .11, .09, .16), Color(.2, .18, .16, 0)])
	for p in [f, e, s]:
		p.one_shot = true
		p.explosiveness = 0.92
		p.initial_velocity_min = 0.6
		p.initial_velocity_max = 2.6 * power
		p.damping_min = 2.0
		p.damping_max = 4.0
		_free_later(p, 2.2)
	e.initial_velocity_max = 6.0 * power
	e.gravity = Vector3(0, -6, 0)
	s.initial_velocity_max = 1.0
	light(parent, pos, 5.0 * power, 6.0 * power, 0.5)

static func bolt(parent: Node, from: Vector3, dir: Vector3, dmg: float, size: float) -> void:
	var b = load("res://scripts/firebolt.gd").new()
	b.dir = dir
	b.dmg = dmg
	b.size = size
	parent.add_child(b)
	b.global_position = from + dir * 0.2
	b.start()
	burst(parent, from + dir * 0.15, 0.3 * size)

static func arc(parent: Node, center: Vector3, facing: float, radius: float, width: float) -> void:
	var n := 18
	for i in n:
		var a := facing - width * 0.5 + width * i / (n - 1.0)
		var d := Vector3(sin(a), 0, cos(a))
		var p := particles(parent, center + d * radius * 0.45, 9, 0.45, 0.75, flame_mat(), HOT)
		p.one_shot = true
		p.explosiveness = 0.8
		p.spread = 14
		p.direction = d
		p.initial_velocity_min = radius * 0.8
		p.initial_velocity_max = radius * 2.0
		p.damping_min = 3.0
		p.damping_max = 5.0
		p.speed_scale = 1.0 - i * 0.012
		_free_later(p, 1.2)
	light(parent, center + Vector3(sin(facing), 0, cos(facing)) * 1.5, 7.0, 8.0, 0.6)

static func wave(parent: Node, at: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.0
	ring.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(1, .4, .08, .6)
	ring.material_override = m
	ring.scale = Vector3(.4, .15, .4)
	parent.add_child(ring)
	ring.global_position = at + Vector3(0, .12, 0)
	var tw := ring.create_tween()
	tw.tween_property(ring, "scale", Vector3(4.6, .15, 4.6), 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.45)
	tw.tween_callback(ring.queue_free)
	scorch(parent, at, 3.2)

static func scorch(parent: Node, at: Vector3, size: float) -> void:
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	var m := soft_mat(false)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	m.vertex_color_use_as_albedo = false
	m.albedo_color = Color(.02, .012, .008, .7)
	mi.material_override = m
	parent.add_child(mi)
	mi.global_position = at + Vector3(0, .04, 0)
	var tw := mi.create_tween()
	tw.tween_interval(5.0)
	tw.tween_property(m, "albedo_color:a", 0.0, 3.0)
	tw.tween_callback(mi.queue_free)
