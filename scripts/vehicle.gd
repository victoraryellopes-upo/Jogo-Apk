class_name Vehicle
extends Node3D
## Veículo: carroceria gerada por perfil lateral, rodas que giram e esterçam, faróis e lanternas.
# nome, máx (m/s), aceleração, curva, comprimento, largura, vida, moto
const SPECS := {
	"hatch": {"name": "Hatch popular", "max": 27.0, "acc": 10.0, "turn": 2.2, "len": 3.9, "wid": 1.75, "hp": 100.0, "moto": false},
	"sedan": {"name": "Sedã", "max": 31.0, "acc": 11.0, "turn": 2.0, "len": 4.5, "wid": 1.8, "hp": 110.0, "moto": false},
	"picape": {"name": "Picape", "max": 29.0, "acc": 9.5, "turn": 1.8, "len": 5.0, "wid": 1.9, "hp": 150.0, "moto": false},
	"taxi": {"name": "Táxi", "max": 29.0, "acc": 10.5, "turn": 2.1, "len": 4.4, "wid": 1.8, "hp": 110.0, "moto": false},
	"viatura": {"name": "Viatura", "max": 33.0, "acc": 12.0, "turn": 2.2, "len": 4.7, "wid": 1.9, "hp": 160.0, "moto": false},
	"moto": {"name": "Moto 160", "max": 30.0, "acc": 13.0, "turn": 2.7, "len": 2.0, "wid": 0.7, "hp": 70.0, "moto": true},
	"mototaxi": {"name": "Mototáxi", "max": 28.0, "acc": 12.0, "turn": 2.7, "len": 2.0, "wid": 0.7, "hp": 70.0, "moto": true},
	"onibus": {"name": "Ônibus", "max": 20.0, "acc": 5.0, "turn": 1.2, "len": 10.5, "wid": 2.5, "hp": 320.0, "moto": false},
	"caminhao": {"name": "Caminhão", "max": 21.0, "acc": 5.5, "turn": 1.3, "len": 7.5, "wid": 2.4, "hp": 260.0, "moto": false},
}
const PAINTS := ["c62828", "f5f5f5", "1d1f22", "9aa0a6", "1565c0", "2e7d32", "f9a825", "6d1b1b", "00838f"]
static var cache: Dictionary = {}
static var mats: Dictionary = {}

var type := "hatch"
var color := "c62828"
var spec: Dictionary
var pos := Vector2.ZERO
var h := 0.0
var speed := 0.0
var slide := 0.0
var hp := 100.0
var fuel := 100.0
var ai := "parked"
var from := -1
var to := -1
var edge: Dictionary = {}
var t := 0.0
var stuck := 0.0
var honk := 0.0
var keep := false
var owned := false
var driver: Human = null
var wheels: Array = []
var front: Array = []
var body_root: Node3D
var brake_mat: StandardMaterial3D
var head_mat: StandardMaterial3D
var smoke: CPUParticles3D = null
var bar: Array = []
var _roll := 0.0
var _pitch := 0.0
var _last_speed := 0.0

static func paint_for(t_: String, i: int) -> String:
	if t_ == "viatura": return "e8e8e8"
	if t_ == "taxi": return "f5f5f5"
	if t_ == "onibus": return ["1e88e5", "43a047", "fb8c00"][i % 3]
	return PAINTS[i % PAINTS.size()]

static func _mat(key: String, color_: Color, metal := 0.0, rough := 0.7, emit := Color.BLACK) -> StandardMaterial3D:
	if not mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color_
		m.metallic = metal
		m.roughness = rough
		if emit != Color.BLACK:
			m.emission_enabled = true
			m.emission = emit
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mats[key] = m
	return mats[key]

## Extrusão do perfil lateral (z, y) com laterais chanfradas. taper estreita o topo.
static func _extrude(st: SurfaceTool, prof: PackedVector2Array, half: float, taper := 0.0, y0 := 0.0, y1 := 1.0) -> void:
	var w_at := func(y: float) -> float: return half - taper * clampf((y - y0) / maxf(0.01, y1 - y0), 0.0, 1.0)
	var idx := Geometry2D.triangulate_polygon(prof)
	var bev := 0.07
	var center := Vector2.ZERO
	for p in prof: center += p / prof.size()
	var inner := PackedVector2Array()
	for p in prof: inner.append(p + (center - p).normalized() * bev)
	for side: float in [-1.0, 1.0]:
		for k in idx:
			var p := inner[k]
			st.add_vertex(Vector3(side * w_at.call(p.y), p.y, p.x))
		for i in prof.size():
			var j := (i + 1) % prof.size()
			var a := Vector3(side * w_at.call(inner[i].y), inner[i].y, inner[i].x)
			var b := Vector3(side * w_at.call(inner[j].y), inner[j].y, inner[j].x)
			var c := Vector3(side * (w_at.call(prof[j].y) - bev), prof[j].y, prof[j].x)
			var d := Vector3(side * (w_at.call(prof[i].y) - bev), prof[i].y, prof[i].x)
			for v in [a, b, c, a, c, d]: st.add_vertex(v)
	for i in prof.size():
		var j := (i + 1) % prof.size()
		var wi: float = w_at.call(prof[i].y) - bev
		var wj: float = w_at.call(prof[j].y) - bev
		var a := Vector3(-wi, prof[i].y, prof[i].x)
		var b := Vector3(wi, prof[i].y, prof[i].x)
		var c := Vector3(wj, prof[j].y, prof[j].x)
		var d := Vector3(-wj, prof[j].y, prof[j].x)
		for v in [a, b, c, a, c, d]: st.add_vertex(v)

static func _box(st: SurfaceTool, c: Vector3, s: Vector3) -> void:
	var bm := BoxMesh.new()
	bm.size = s
	_add(st, bm, Transform3D(Basis.IDENTITY, c))

## Copia só as posições: não se pode misturar add_vertex com append_from.
static func _add(st: SurfaceTool, m: PrimitiveMesh, xf: Transform3D) -> void:
	var a := m.get_mesh_arrays()
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i: int in a[Mesh.ARRAY_INDEX]:
		st.add_vertex(xf * verts[i])

static func _commit(groups: Dictionary) -> ArrayMesh:
	var am := ArrayMesh.new()
	for key in groups:
		var st: SurfaceTool = groups[key][0]
		st.index()
		st.generate_normals()
		st.commit(am)
		am.surface_set_material(am.get_surface_count() - 1, groups[key][1])
	return am

static func _body(type_: String, col: String) -> ArrayMesh:
	var key := type_ + col
	if cache.has(key): return cache[key]
	var S: Dictionary = SPECS[type_]
	var L: float = S.len
	var W: float = S.wid / 2
	var groups: Dictionary = {}
	var add := func(name: String, mat: Material) -> SurfaceTool:
		if not groups.has(name):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_smooth_group(-1)
			groups[name] = [st, mat]
		return groups[name][0]
	var paint: SurfaceTool = add.call("paint", _mat("paint" + col, Color(col), 0.55, 0.28))
	var glass: SurfaceTool = add.call("glass", _mat("glass", Color("16232e"), 0.8, 0.08))
	var trim: SurfaceTool = add.call("trim", _mat("trim", Color("15171a"), 0.1, 0.6))
	var chrome: SurfaceTool = add.call("chrome", _mat("chrome", Color("c8ccd0"), 0.9, 0.22))
	var P := func(a: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in range(0, a.size(), 2): out.append(Vector2(a[i], a[i + 1]))
		return out
	var f := L / 2
	if S.moto:
		var red := paint
		_extrude(red, P.call([-0.1, 0.62, 0.32, 0.62, 0.45, 0.82, 0.25, 0.98, -0.05, 0.9]), 0.17)
		_extrude(red, P.call([-0.95, 0.72, -0.55, 0.66, -0.5, 0.84, -0.95, 0.9]), 0.12)
		_box(trim, Vector3(0, 0.84, -0.38), Vector3(0.26, 0.12, 0.72))
		_box(trim, Vector3(0, 0.46, 0.05), Vector3(0.24, 0.3, 0.45))
		_box(chrome, Vector3(0.16, 0.36, -0.45), Vector3(0.09, 0.09, 0.8))
		for x: float in [-0.1, 0.1]:
			var bm := CylinderMesh.new()
			bm.top_radius = 0.028
			bm.bottom_radius = 0.028
			bm.height = 0.85
			_add(chrome, bm, Transform3D(Basis(Vector3.RIGHT, -0.42), Vector3(x, 0.68, 0.54)))
		_box(trim, Vector3(0, 1.08, 0.36), Vector3(0.66, 0.045, 0.045))
		_box(red, Vector3(0, 0.96, 0.46), Vector3(0.24, 0.24, 0.18))
	elif type_ == "onibus":
		_extrude(paint, P.call([-f, 0.45, f, 0.45, f, 1.55, -f, 1.55]), W)
		_extrude(glass, P.call([-f + 0.05, 1.55, f - 0.02, 1.55, f - 0.15, 2.65, -f + 0.05, 2.65]), W - 0.02)
		_extrude(paint, P.call([-f, 2.65, f - 0.15, 2.65, f - 0.4, 3.15, -f + 0.2, 3.15]), W)
		var z := -f + 0.2
		while z < f:
			_box(paint, Vector3(0, 2.1, z), Vector3(W * 2 + 0.02, 1.15, 0.12))
			z += 1.35
		_box(trim, Vector3(W + 0.01, 1.5, f - 1.3), Vector3(0.04, 2.0, 1.0))
		_box(trim, Vector3(0, 0.5, f), Vector3(W * 2 + 0.06, 0.35, 0.12))
		_box(chrome, Vector3(0, 1.2, 0), Vector3(W * 2 + 0.03, 0.14, L - 0.3))
	elif type_ == "caminhao":
		_box(trim, Vector3(0, 0.75, -0.2), Vector3(1.2, 0.3, L - 0.6))
		_extrude(paint, P.call([f - 2.1, 0.75, f, 0.75, f, 1.75, f - 2.1, 1.75]), W)
		_extrude(glass, P.call([f - 2.0, 1.75, f - 0.02, 1.75, f - 0.3, 2.55, f - 2.0, 2.55]), W - 0.08)
		_box(paint, Vector3(0, 2.62, f - 1.2), Vector3(W * 2 - 0.1, 0.16, 1.9))
		_box(chrome, Vector3(0, 2.0, -1.15), Vector3(W * 2, 2.1, L - 2.8))
		var z := -f + 0.4
		while z < f - 2.6:
			_box(trim, Vector3(0, 2.0, z), Vector3(W * 2 + 0.04, 2.12, 0.06))
			z += 0.9
	else:
		var low: PackedVector2Array = P.call([-f, 0.42, -f + 0.15, 0.3, f - 0.15, 0.3, f, 0.45, f - 0.03, 0.72, f - 0.25, 0.82, f * 0.42, 0.93, -f + 0.1, 0.96, -f, 0.82])
		_extrude(paint, low, W)
		var cab: Array
		var roof: Array
		if type_ == "picape":
			cab = [-0.45, 0.93, f * 0.45, 0.91, f * 0.16, 1.5, -0.35, 1.52]
			roof = [-0.4, 1.49, f * 0.18, 1.47, f * 0.1, 1.57, -0.36, 1.58]
		elif type_ == "sedan" or type_ == "viatura" or type_ == "taxi":
			cab = [-f * 0.62, 0.94, f * 0.42, 0.91, f * 0.13, 1.42, -f * 0.33, 1.44]
			roof = [-f * 0.36, 1.41, f * 0.15, 1.39, f * 0.07, 1.49, -f * 0.3, 1.5]
		else:
			cab = [-f + 0.08, 0.94, f * 0.4, 0.91, f * 0.1, 1.46, -f + 0.3, 1.47]
			roof = [-f + 0.27, 1.44, f * 0.12, 1.43, f * 0.04, 1.53, -f + 0.37, 1.54]
		_extrude(glass, P.call(cab), W - 0.09, 0.14, 0.91, 1.5)
		_extrude(paint, P.call(roof), W - 0.22)
		var zm: float = (cab[4] + cab[6]) / 2
		_box(paint, Vector3(0, 1.18, zm), Vector3(W * 2 - 0.34, 0.54, 0.1))
		if type_ == "picape":
			_box(trim, Vector3(0, 0.99, -f * 0.6), Vector3(W * 2 - 0.3, 0.04, f * 0.65))
			for x: float in [-W + 0.08, W - 0.08]:
				_box(paint, Vector3(x, 1.08, -f * 0.6), Vector3(0.14, 0.26, f * 0.72))
			_box(paint, Vector3(0, 1.08, -f + 0.08), Vector3(W * 2 - 0.1, 0.26, 0.12))
		_box(trim, Vector3(0, 0.42, f - 0.02), Vector3(W * 2 - 0.1, 0.22, 0.14))
		_box(trim, Vector3(0, 0.45, -f + 0.02), Vector3(W * 2 - 0.1, 0.24, 0.14))
		_box(trim, Vector3(0, 0.66, f - 0.01), Vector3(W * 0.9, 0.16, 0.06))
		_box(chrome, Vector3(0, 0.67, f + 0.02), Vector3(W * 0.8, 0.03, 0.02))
		_box(chrome, Vector3(0, 0.56, -f - 0.01), Vector3(0.42, 0.14, 0.03))
		for x: float in [-1.0, 1.0]:
			_box(paint, Vector3(x * (W + 0.1), 1.0, f * 0.34), Vector3(0.2, 0.12, 0.1))
			_box(trim, Vector3(x * (W + 0.005), 0.62, zm), Vector3(0.01, 0.55, 0.025))
			_box(chrome, Vector3(x * (W + 0.012), 0.84, zm - 0.3), Vector3(0.02, 0.035, 0.18))
			_box(trim, Vector3(x * (W + 0.005), 0.34, 0), Vector3(0.05, 0.1, L * 0.5))
		if type_ == "taxi":
			_box(add.call("taxi", _mat("taxi", Color("fdd835"), 0.2, 0.4)), Vector3(0, 1.6, -0.2), Vector3(0.55, 0.18, 0.28))
			_box(add.call("taxi", _mat("taxi", Color("fdd835"))), Vector3(0, 0.74, 0), Vector3(W * 2 + 0.015, 0.1, L * 0.75))
		if type_ == "viatura":
			_box(add.call("pm", _mat("pm", Color("0d2b66"), 0.4, 0.4)), Vector3(0, 0.7, -0.1), Vector3(W * 2 + 0.015, 0.2, L * 0.8))
	var am := _commit(groups)
	cache[key] = am
	return am

static func _wheel(r: float, w: float) -> ArrayMesh:
	var key := "wheel%.2f_%.2f" % [r, w]
	if cache.has(key): return cache[key]
	var groups := {}
	var tire := SurfaceTool.new()
	tire.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := SurfaceTool.new()
	rim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := Basis(Vector3.FORWARD, PI / 2)
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = w
	c.radial_segments = 18
	c.rings = 1
	_add(tire, c, Transform3D(side, Vector3.ZERO))
	var d := CylinderMesh.new()
	d.top_radius = r * 0.62
	d.bottom_radius = r * 0.62
	d.height = w + 0.01
	d.radial_segments = 14
	d.rings = 1
	_add(rim, d, Transform3D(side, Vector3.ZERO))
	for i in 5:
		var bm := BoxMesh.new()
		bm.size = Vector3(w + 0.03, r * 1.15, r * 0.12)
		_add(tire, bm, Transform3D(Basis(Vector3.RIGHT, PI * i / 5.0), Vector3.ZERO))
	var hub := BoxMesh.new()
	hub.size = Vector3(w + 0.05, r * 0.3, r * 0.3)
	_add(rim, hub, Transform3D.IDENTITY)
	var am := ArrayMesh.new()
	tire.commit(am)
	am.surface_set_material(0, _mat("tire", Color("101113"), 0.0, 0.92))
	rim.commit(am)
	am.surface_set_material(1, _mat("rim", Color("b9bec4"), 0.85, 0.3))
	cache[key] = am
	return am

func setup(type_: String, color_: String, p: Vector2, heading := 0.0) -> Vehicle:
	type = type_
	color = color_
	spec = SPECS[type_]
	hp = spec.hp
	pos = p
	h = heading
	body_root = Node3D.new()
	add_child(body_root)
	var mi := MeshInstance3D.new()
	mi.mesh = _body(type, color)
	body_root.add_child(mi)
	var L: float = spec.len
	var W: float = spec.wid / 2
	var r := 0.33
	var places: Array
	if spec.moto:
		r = 0.31
		places = [Vector3(0, r, 0.72), Vector3(0, r, -0.72)]
	else:
		if type == "onibus" or type == "caminhao": r = 0.5
		var zf := L / 2 - L * 0.17
		places = [Vector3(W - 0.12, r, zf), Vector3(-W + 0.12, r, zf), Vector3(W - 0.12, r, -zf), Vector3(-W + 0.12, r, -zf)]
	for i in places.size():
		var pivot := Node3D.new()
		pivot.position = places[i]
		add_child(pivot)
		var wm := MeshInstance3D.new()
		wm.mesh = _wheel(r, 0.11 if spec.moto else 0.26)
		wm.visibility_range_end = 130.0
		pivot.add_child(wm)
		wheels.append(wm)
		if places[i].z > 0: front.append(pivot)
	brake_mat = StandardMaterial3D.new()
	brake_mat.albedo_color = Color("7a0c0c")
	brake_mat.emission_enabled = true
	brake_mat.emission = Color("ff1a10")
	brake_mat.emission_energy_multiplier = 0.2
	head_mat = _mat("head", Color("eef4ff"), 0.3, 0.15, Color("fff3cf"))
	var y := 0.72 if not spec.moto else 0.96
	for x: float in ([0.0] if spec.moto else [-W + 0.32, W - 0.32]):
		_light(Vector3(x, y, L / 2 + (0.0 if not spec.moto else -0.43)), Vector3(0.3 if not spec.moto else 0.16, 0.13, 0.08), head_mat)
		_light(Vector3(x, y + (0.08 if not spec.moto else -0.14), -L / 2 + (0.0 if not spec.moto else 0.03)), Vector3(0.28 if not spec.moto else 0.12, 0.13, 0.07), brake_mat)
	if type == "viatura":
		for i in 2:
			var m := StandardMaterial3D.new()
			m.albedo_color = Color("ff1020") if i == 0 else Color("1a50ff")
			m.emission_enabled = true
			m.emission = m.albedo_color
			_light(Vector3(-0.28 + i * 0.56, 1.58, -0.1), Vector3(0.5, 0.14, 0.3), m)
			bar.append(m)
	sync(0.0, 0.0)
	return self

func _light(p: Vector3, size: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = m
	mi.mesh = bm
	mi.position = p
	mi.visibility_range_end = 160.0
	body_root.add_child(mi)

func set_color(c: String) -> void:
	color = c
	(body_root.get_child(0) as MeshInstance3D).mesh = _body(type, c)

func set_driver(l: Dictionary) -> void:
	clear_driver()
	driver = Human.new().setup(l)
	add_child(driver)
	if spec.moto:
		driver.position = Vector3(0, 0.3, -0.28)
		driver.play("Driving", 0.4)
	else:
		driver.visible = false

func clear_driver() -> void:
	if driver:
		driver.queue_free()
		driver = null

## Posiciona o modelo; suspensão simulada por inclinação (mergulho na frenagem, rolagem nas curvas).
func sync(dt: float, steer: float) -> void:
	position = Vector3(pos.x, 0, pos.y)
	rotation.y = h
	if dt <= 0.0: return
	var acc := clampf((speed - _last_speed) / dt, -30.0, 30.0)
	_last_speed = speed
	var k := minf(1.0, dt * 6.0)
	if spec.moto:
		_roll = lerpf(_roll, steer * minf(0.45, absf(speed) / 40.0), k)
		rotation.z = _roll
	else:
		_pitch = lerpf(_pitch, -acc * 0.0028, k)
		_roll = lerpf(_roll, -steer * minf(1.0, absf(speed) / 20.0) * 0.045, k)
		body_root.rotation = Vector3(_pitch, 0, _roll)
	for w in wheels:
		w.rotate_x(speed * dt / 0.33)
	for f in front:
		f.rotation.y = lerpf(f.rotation.y, -steer * 0.45, k)
	brake_mat.emission_energy_multiplier = 2.6 if acc < -3.0 else 0.25
	if not bar.is_empty():
		var on := ai == "chase"
		var phase := int(Time.get_ticks_msec() / 180) % 2
		for i in 2:
			bar[i].emission_energy_multiplier = 4.0 if on and phase == i else 0.1
	var damaged: bool = hp < spec.hp * 0.45
	if damaged and smoke == null:
		smoke = CPUParticles3D.new()
		var q := SphereMesh.new()
		q.radius = 0.16
		q.height = 0.32
		q.radial_segments = 6
		q.rings = 3
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.25, 0.25, 0.25, 0.45)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		q.material = m
		smoke.mesh = q
		smoke.amount = 14
		smoke.lifetime = 1.4
		smoke.direction = Vector3.UP
		smoke.initial_velocity_min = 0.8
		smoke.initial_velocity_max = 1.8
		smoke.gravity = Vector3(0, 0.6, 0)
		smoke.scale_amount_max = 2.2
		smoke.position = Vector3(0, 0.9, spec.len / 2 - 0.5)
		add_child(smoke)
	if smoke: smoke.emitting = damaged
