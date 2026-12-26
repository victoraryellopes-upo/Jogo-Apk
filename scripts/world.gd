class_name World
extends Node3D
## Cidade: vias e rios reais, construções por bairro, colisão e carregamento por blocos.
const CH := 200.0
const OC := 3.0
const SHOP_NAMES := ["MERCADINHO SÃO JOSÉ", "FARMÁCIA DO POVO", "PADARIA PÃO QUENTE", "ARMARINHO CENTRAL", "CAJUÍNA DA DONA ROSA", "AÇOUGUE BOI BOM", "SORVETERIA CALOR", "ÓTICA VISÃO", "CALÇADOS PIAUÍ", "MOTO PEÇAS PARNAÍBA", "LANCHONETE DO POTI", "MÓVEIS TERESINA", "CELULAR & CIA", "DEPÓSITO BOM PREÇO", "SALÃO BELEZA PURA", "PANELADA DA HORA"]
var OW := int(ceil((Geo.MAX.x - Geo.MIN.x) / OC))
var OH := int(ceil((Geo.MAX.y - Geo.MIN.y) / OC))

var mat: ShaderMaterial
var pool_mat: StandardMaterial3D
var roads: Array = []
var rivers: Array = []
var occ := PackedByteArray()
var boxes: Dictionary = {}
var buildings: Dictionary = {}
var trees: Dictionary = {}
var lamps: Dictionary = {}
var road_segs: Dictionary = {}
var road_hash: Dictionary = {}
var river_hash: Dictionary = {}
var chunks: Dictionary = {}
var tree_meshes: Array = []
var far_meshes: Array = []
var rng := RandomNumberGenerator.new()
var view_dist := 380.0

func _ready() -> void:
	rng.seed = 91
	_materials()
	_load_map()
	occ.resize(OW * OH)
	_mark_base()
	Landmarks.build(self)
	_place_buildings()
	_load_trees()
	_build_ground()

func _materials() -> void:
	mat = ShaderMaterial.new()
	mat.shader = load("res://scripts/city.gdshader")
	var noise := FastNoiseLite.new()
	noise.frequency = 0.09
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	mat.set_shader_parameter("grain", tex)
	pool_mat = StandardMaterial3D.new()
	pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pool_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 0.75, 0.4, 0.55), Color(1, 0.6, 0.25, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	pool_mat.albedo_texture = gt

func _load_map() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/mapdata.json"))
	for r in data.rivers:
		var pts := _flat(r[1])
		var half := 22.0 if int(r[0]) == 1 else 36.0
		rivers.append({"pts": pts, "half": half})
		for i in range(1, pts.size()):
			_hash_seg(river_hash, 100.0, pts[i - 1], pts[i], half + 14.0, [pts[i - 1], pts[i], half])
	for r in data.roads:
		var cls := int(r[1])
		var ow := int(r[2]) == 1
		var pts := _densify(_flat(r[3]), 40.0)
		var w: float = (8.0 if ow else 11.0) if cls == 0 else ((7.0 if ow else 9.5) if cls == 1 else (5.5 if ow else 7.5))
		var road := {"name": data.names[int(r[0])], "cls": cls, "oneway": ow, "pts": pts, "w": w}
		roads.append(road)
		for i in range(1, pts.size()):
			var mid := (pts[i - 1] + pts[i]) / 2.0
			_push(road_segs, Vector2i((mid / CH).floor()), [road, i])
			_hash_seg(road_hash, 24.0, pts[i - 1], pts[i], w / 2 + 2.5, [pts[i - 1], pts[i], w])

func _flat(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, a.size(), 2):
		out.append(Vector2(a[i], a[i + 1]))
	return out

func _densify(pts: PackedVector2Array, maxl: float) -> PackedVector2Array:
	var out := PackedVector2Array([pts[0]])
	for i in range(1, pts.size()):
		var n := int(ceil(pts[i - 1].distance_to(pts[i]) / maxl))
		for k in range(1, n):
			out.append(pts[i - 1].lerp(pts[i], float(k) / n))
		out.append(pts[i])
	return out

func _push(d: Dictionary, k: Vector2i, item: Variant) -> void:
	if not d.has(k): d[k] = []
	d[k].append(item)

func _hash_seg(d: Dictionary, size: float, a: Vector2, b: Vector2, pad: float, item: Variant) -> void:
	var lo := ((a.min(b) - Vector2(pad, pad)) / size).floor()
	var hi := ((a.max(b) + Vector2(pad, pad)) / size).floor()
	for x in range(int(lo.x), int(hi.x) + 1):
		for y in range(int(lo.y), int(hi.y) + 1):
			_push(d, Vector2i(x, y), item)

static func seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))

## Distância até a margem (negativa = dentro do rio).
func river_dist(p: Vector2) -> float:
	var best := 1e9
	for s in river_hash.get(Vector2i((p / 100.0).floor()), []):
		best = minf(best, seg_dist(p, s[0], s[1]) - s[2])
	return best

func on_road(p: Vector2) -> bool:
	for s in road_hash.get(Vector2i((p / 24.0).floor()), []):
		if seg_dist(p, s[0], s[1]) < s[2] / 2 + 2.0: return true
	return false

func in_water(p: Vector2) -> bool:
	return river_dist(p) < -1.0 and not on_road(p)

# ── grade de ocupação (3 m) ──
func _idx(x: float, y: float) -> int:
	var i := int(floor((x - Geo.MIN.x) / OC))
	var j := int(floor((y - Geo.MIN.y) / OC))
	return -1 if i < 0 or j < 0 or i >= OW or j >= OH else j * OW + i

func _disc(p: Vector2, r: float, value: int) -> void:
	var o := -r
	while o <= r:
		var q := -r
		while q <= r:
			if o * o + q * q <= r * r:
				var k := _idx(p.x + o, p.y + q)
				if k >= 0: occ[k] = value
			q += OC
		o += OC

func _mark_base() -> void:
	for r in rivers:
		var pts: PackedVector2Array = r.pts
		for i in range(1, pts.size()):
			var l := pts[i - 1].distance_to(pts[i])
			var t := 0.0
			while t <= l:
				_disc(pts[i - 1].lerp(pts[i], t / maxf(l, 0.01)), r.half + 7.0, 2)
				t += 12.0
	for r in roads:
		var pts: PackedVector2Array = r.pts
		for i in range(1, pts.size()):
			var l := pts[i - 1].distance_to(pts[i])
			var t := 0.0
			while t <= l:
				_disc(pts[i - 1].lerp(pts[i], t / maxf(l, 0.01)), r.w / 2 + 2.6, 1)
				t += 2.4
	for p in Geo.pois.values():
		if p.kind != "landmark" and p.kind != "mirante": reserve(p.pos, 10, 10)

## Percorre as células de um retângulo girado. Retorna false se alguma estiver ocupada.
func _rect(p: Vector2, w: float, d: float, yaw: float, write: bool) -> bool:
	var c := cos(yaw)
	var s := sin(yaw)
	var nx := int(ceil(w / OC)) + 1
	var nz := int(ceil(d / OC)) + 1
	for a in nx + 1:
		var lx := (float(a) / nx - 0.5) * w
		for b in nz + 1:
			var lz := (float(b) / nz - 0.5) * d
			var k := _idx(p.x + lx * c + lz * s, p.y - lx * s + lz * c)
			if write:
				if k >= 0 and occ[k] == 0: occ[k] = 3
			elif k < 0 or occ[k] != 0:
				return false
	return true

func is_free(p: Vector2, w: float, d: float, yaw := 0.0) -> bool:
	return _rect(p, w, d, yaw, false)

func reserve(p: Vector2, w: float, d: float, yaw := 0.0) -> void:
	_rect(p, w, d, yaw, true)

func find_spot(p: Vector2, w: float, d: float, maxr := 90) -> Vector2:
	for r in range(0, maxr + 1, 3):
		for a in range(0, maxi(1, r), 2):
			var q := p + Vector2.from_angle(TAU * a / maxi(1, r)) * r
			if is_free(q, w, d): return q
	return p

func add_box(p: Vector2, w: float, d: float, yaw := 0.0) -> void:
	var b := [p, w / 2, d / 2, cos(yaw), sin(yaw)]
	var r := Vector2(w / 2, d / 2).length()
	var lo := ((p - Vector2(r, r)) / 24.0).floor()
	var hi := ((p + Vector2(r, r)) / 24.0).floor()
	for x in range(int(lo.x), int(hi.x) + 1):
		for y in range(int(lo.y), int(hi.y) + 1):
			_push(boxes, Vector2i(x, y), b)

## Correção para tirar um círculo de dentro das construções.
func collide(p: Vector2, r: float) -> Vector2:
	var total := Vector2.ZERO
	for b in boxes.get(Vector2i((p / 24.0).floor()), []):
		var d: Vector2 = p + total - b[0]
		var lx: float = d.x * b[3] - d.y * b[4]
		var lz: float = d.x * b[4] + d.y * b[3]
		var ox: float = b[1] + r - absf(lx)
		var oz: float = b[2] + r - absf(lz)
		if ox <= 0 or oz <= 0: continue
		var px := 0.0
		var pz := 0.0
		if ox < oz: px = -ox if lx < 0 else ox
		else: pz = -oz if lz < 0 else oz
		total += Vector2(px * b[3] + pz * b[4], -px * b[4] + pz * b[3])
	return total

func blocked(p: Vector2) -> bool:
	return collide(p, 0.2) != Vector2.ZERO

func add_tree(p: Vector2, kind: int, s := 1.0) -> void:
	_push(trees, Vector2i((p / CH).floor()), [p, kind, s])

func _place_buildings() -> void:
	for row in 3:
		for r in roads:
			var pts: PackedVector2Array = r.pts
			for i in range(1, pts.size()):
				var a := pts[i - 1]
				var l := a.distance_to(pts[i])
				if l < 4.0: continue
				var u := (pts[i] - a) / l
				var side_v := Vector2(-u.y, u.x)
				var yaw := atan2(-u.y, u.x)
				var t := 4.0
				while t < l - 2.0:
					for side: float in [-1.0, 1.0]:
						var style: String = Geo.bairro(a + u * t).style
						var w := rng.randf_range(7, 10)
						var d := 9.0 if style == "centro" else rng.randf_range(7, 10)
						var off: float = r.w / 2 + 3.6 + d / 2 + row * 13.5 + (rng.randf() * 3 if row > 0 else 0.0)
						var p := a + u * t + side_v * off * side
						if row == 2 and rng.randf() < 0.25:
							add_tree(p, rng.randi() % 3, rng.randf_range(0.8, 1.3))
						else:
							var by := yaw + (PI if side > 0 else 0.0)
							if is_free(p, w + 1, d + 1, by):
								reserve(p, w, d, by)
								_push(buildings, Vector2i((p / CH).floor()), [p, w, d, by, style, rng.randi()])
								add_box(p, w, d, by)
					t += rng.randf_range(10.5, 13.5)
				if row != 0: continue
				t = 9.0
				while t < l:
					var side: float = -1.0 if rng.randf() < 0.5 else 1.0
					var p: Vector2 = a + u * t + side_v * (r.w / 2 + 1.8) * side
					if river_dist(p) > 4.0:
						if rng.randf() < 0.45:
							add_tree(p, 2 if r.cls == 0 and rng.randf() < 0.6 else rng.randi() % 2, rng.randf_range(0.7, 1.0))
						elif r.cls < 2:
							_push(lamps, Vector2i((p / CH).floor()), [p, yaw + (0.0 if side > 0 else PI)])
					t += 26.0
	for r in rivers:
		var pts: PackedVector2Array = r.pts
		for i in range(1, pts.size()):
			var l := pts[i - 1].distance_to(pts[i])
			var u := (pts[i] - pts[i - 1]) / maxf(l, 0.01)
			var t := 0.0
			while t < l:
				var p: Vector2 = pts[i - 1] + u * t + Vector2(-u.y, u.x) * (r.half + 4 + rng.randf() * 24) * (-1.0 if rng.randf() < 0.5 else 1.0)
				var k := _idx(p.x, p.y)
				if k >= 0 and occ[k] != 1 and occ[k] != 3 and river_dist(p) > 2: add_tree(p, rng.randi() % 3, rng.randf_range(0.9, 1.6))
				t += 5.0
	for n in 4500:
		var p := Vector2(rng.randf_range(Geo.MIN.x, Geo.MAX.x), rng.randf_range(Geo.MIN.y, Geo.MAX.y))
		if is_free(p, 4, 4): add_tree(p, rng.randi() % 3, rng.randf_range(0.8, 1.5))

# ── árvores: modelos CC0 (Quaternius) e carnaúba própria ──
func _load_trees() -> void:
	for path in ["res://assets/trees/CommonTree_1.gltf", "res://assets/trees/CommonTree_3.gltf"]:
		var scene: Node = load(path).instantiate()
		var found := scene.find_children("*", "MeshInstance3D", true, false)
		var m: Mesh = found[0].mesh
		for s in m.get_surface_count():
			var sm := m.surface_get_material(s) as BaseMaterial3D
			if sm and sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				sm.alpha_scissor_threshold = 0.4
				sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		var h := m.get_aabb().size.y
		tree_meshes.append([m, 7.0 / maxf(h, 0.1)])
		scene.free()
	var g := MB.new()
	var y := 0.0
	for i in 7:
		g.cyl(i * i * 0.012, y, 0, 0.3 - i * 0.015, 0.29 - i * 0.015, 1.05, 7, Color("8d7b64") if i % 2 == 0 else Color("7b6a55"), 0, false)
		y += 1.05
	var top := Vector3(0.45, y, 0)
	for i in 11:
		var a := TAU * i / 11.0
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a))
		var mid := top + dir * 1.7 + Vector3(0, 0.9 - (i % 3) * 0.35, 0)
		var tip := top + dir * 3.3 + Vector3(0, -0.5 - (i % 3) * 0.4, 0)
		var col := Color("4f8f34") if i % 2 == 0 else Color("62983a")
		g.tri(top, mid + side * 0.6, mid - side * 0.6, col)
		g.tri(mid - side * 0.6, mid + side * 0.6, tip, col)
	tree_meshes.append([g.mesh(mat), 1.0])
	for col in [Color("4f8a2e"), Color("639a38")]:
		var t := MB.new()
		t.cyl(0, 0, 0, 0.28, 0.2, 2.6, 4, Color("6d4c33"), 0, false)
		t.cyl(0, 2.2, 0, 1.0, 2.6, 1.7, 6, col.darkened(0.15), 0, false)
		t.cyl(0, 3.9, 0, 2.6, 0.2, 2.4, 6, col, 0, false)
		far_meshes.append(t.mesh(mat))

func _build_ground() -> void:
	var size := 100.0
	var blocks: Dictionary = {}
	for gx in range(int(floor(Geo.MIN.x / size)) - 4, int(ceil(Geo.MAX.x / size)) + 4):
		for gz in range(int(floor(Geo.MIN.y / size)) - 4, int(ceil(Geo.MAX.y / size)) + 4):
			var wetb: bool = river_hash.has(Vector2i(gx, gz))
			var n := 16 if wetb else 2
			var key := Vector2i(floori(gx / 6.0), floori(gz / 6.0))
			if not blocks.has(key): blocks[key] = MB.new()
			var g: MB = blocks[key]
			var pts: Array = []
			var cols: Array = []
			for j in n + 1:
				for i in n + 1:
					var p := Vector2((gx + float(i) / n) * size, (gz + float(j) / n) * size)
					var d := river_dist(p) if wetb else 1e9
					var st: String = Geo.bairro(p).style
					var col := Color("9b9486") if st == "centro" else Color("7e9155") if st == "leste" else Color("ad855c") if st == "timon" else Color("76904a") if st == "norte" or st == "poty" else Color("a98d60")
					var y := -0.05
					if d < 10: col = Color("8c7a55") if d < 1 else Color("4f8434")
					if d < 1: y = maxf(-5.0, -0.05 + (d - 1.0) * 0.6)
					pts.append(Vector3(p.x, y, p.y))
					cols.append(col.srgb_to_linear())
			for j in n:
				for i in n:
					var a := j * (n + 1) + i
					for k: int in [a, a + 1, a + n + 2, a, a + n + 2, a + n + 1]:
						g.v.append(pts[k])
						g.n.append(Vector3.UP)
						g.c.append(cols[k])
						g.uv.append(Vector2.ZERO)
						g.uv2.append(Vector2(MB.GROUND, 0))
	for g in blocks.values():
		(g as MB).instance(mat, self, false)
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(9000, 9000)
	water.mesh = pm
	var wm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform sampler2D grain : repeat_enable;
varying vec3 w;
void vertex(){ w = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment(){
	float a = texture(grain, w.xz * 0.02 + TIME * vec2(0.012, 0.006)).r;
	float b = texture(grain, w.xz * 0.047 - TIME * vec2(0.015, 0.011)).r;
	ALBEDO = mix(vec3(0.045, 0.11, 0.09), vec3(0.11, 0.19, 0.13), a);
	ROUGHNESS = 0.08; METALLIC = 0.25; SPECULAR = 0.8;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4((a - 0.5) * 0.7, 0.0, (b - 0.5) * 0.7, 0.0)).xyz);
}"""
	wm.shader = sh
	wm.set_shader_parameter("grain", mat.get_shader_parameter("grain"))
	water.material_override = wm
	water.position.y = -1.6
	add_child(water)

func _road_geometry(g: MB, segs: Array) -> void:
	for seg in segs:
		var r: Dictionary = seg[0]
		var i: int = seg[1]
		var a: Vector2 = r.pts[i - 1]
		var b: Vector2 = r.pts[i]
		var l := a.distance_to(b)
		if l < 0.1: continue
		var u := (b - a) / l
		g.at(a.x, 0, a.y, atan2(-u.y, u.x))
		var h: float = r.w / 2
		var y: float = 0.03 + (2 - r.cls) * 0.012 + (i % 3) * 0.002
		var strip := func(x0: float, x1: float, z: float, w: float, yy: float, col: Color, m: int) -> void:
			g.quad(Vector3(x0, yy, z + w / 2), Vector3(x1, yy, z + w / 2), Vector3(x1, yy, z - w / 2), Vector3(x0, yy, z - w / 2), col, m)
		strip.call(-h * 0.45, l + h * 0.45, 0.0, r.w, y, Color("4a4a50") if r.cls < 2 else Color("5c5b5c"), MB.ASPHALT)
		var t := 3.0
		if r.oneway:
			while t < l - 3:
				strip.call(t, t + 3, 0.0, 0.16, y + 0.012, Color("d8d8d0"), MB.PLAIN)
				t += 8
		else:
			while t < l - 3:
				strip.call(t, t + 3, 0.0, 0.2, y + 0.012, Color("e0ac18"), MB.PLAIN)
				t += 5
		for side: float in [-1.0, 1.0]:
			strip.call(1.0, l - 1.0, side * (h - 0.35), 0.12, y + 0.012, Color("cfcfc8"), MB.PLAIN)
		var steps := int(ceil(l / 8.0))
		for s in steps:
			var t0 := l * s / steps
			var t1 := l * (s + 1) / steps
			var tm := (t0 + t1) / 2
			var rd := river_dist(a + u * tm)
			for side: float in [-1.0, 1.0]:
				if rd < 8:
					g.box(tm, -0.9, side * (h + 1.1), t1 - t0, 0.95, 2.2, Color("b9b6b0"), MB.PLAIN, MB.SIDEWALK)
					g.box(tm, 0.9, side * (h + 2.1), t1 - t0, 0.14, 0.14, Color("e8e8e8"))
					g.box(t0, 0, side * (h + 2.1), 0.18, 1.0, 0.18, Color("d8d8d8"))
				elif t0 > 2 and t1 < l - 2 and occ[maxi(0, _idx(a.x + u.x * tm - u.y * side * (h + 1), a.y + u.y * tm + u.x * side * (h + 1)))] == 1:
					g.box(tm, -0.05, side * (h + 0.95), t1 - t0, 0.17, 1.7, Color("b4ada0"), MB.PLAIN, MB.SIDEWALK)
		if river_dist(a + u * l / 2) < 2:
			g.box(l / 2, -0.9, 0, l, 0.9, r.w, Color("8e8c88"))
			g.cyl(l / 2, -6, 0, 1.3, 1.3, 5.2, 10, Color("a8a49c"))

func _building(g: MB, b: Array) -> bool:
	var shop := false
	var R := RandomNumberGenerator.new()
	R.seed = b[5]
	var w: float = b[1]
	var d: float = b[2]
	var style: String = b[4]
	g.at(b[0].x, 0, b[0].y, b[3])
	var pick := func(a: Array) -> Color: return Color(a[R.randi() % a.size()])
	var commerce: float = {"centro": 0.75, "sudeste": 0.55, "leste": 0.25, "norte": 0.25, "sul": 0.3, "poty": 0.5, "timon": 0.35}[style]
	var tower := 0.14 if style == "leste" else (0.05 if style == "centro" else 0.0)
	var roll := R.randf()
	var trim := Color("ece8df")
	if roll < tower:
		var h := 18.0 + (R.randi() % 6) * 3.2
		var glass := R.randf() < 0.3
		var col: Color = Color.WHITE if glass else pick.call(["f5f0e6", "d7ccc8", "cfd8dc", "ffe0b2", "bcaaa4"])
		g.box(0, 0, 0, w, h, d, col, MB.GLASS if glass else MB.APART)
		g.box(0, h, 0, w + 0.3, 0.4, d + 0.3, trim)
		g.box(0, h + 0.4, 0, w * 0.4, 2.0, d * 0.4, Color("a8b4ba"))
		g.box(w * 0.3, h + 0.4, d * 0.3, 0.1, 3.0, 0.1, Color("555555"))
		if not glass:
			var y := 3.2
			while y < h - 1:
				g.box(0, y, d / 2 + 0.45, w * 0.7, 0.12, 0.9, trim)
				g.box(0, y + 0.12, d / 2 + 0.86, w * 0.7, 0.85, 0.05, Color("5b6a72"))
				y += 3.2
		g.box(0, 3.0, d / 2 + 0.8, w * 0.5, 0.25, 1.6, Color("6d6d6d"))
	elif roll < tower + commerce:
		shop = true
		var two := R.randf() < 0.45
		var h := 7.6 if two else 4.2
		var col: Color = pick.call(["ffcc80", "ef9a9a", "90caf9", "fff59d", "a5d6a7", "f8bbd0", "eeeeee"])
		g.box(0, 0, 0, w, h, d, col, MB.COLONIAL if style == "centro" else MB.APART)
		g.quad(Vector3(-w / 2, 0, d / 2 + 0.04), Vector3(w / 2, 0, d / 2 + 0.04), Vector3(w / 2, 3.9, d / 2 + 0.04), Vector3(-w / 2, 3.9, d / 2 + 0.04), col, MB.SHOP)
		var aw: Color = pick.call(["c62828", "1e88e5", "f9a825", "2e7d32", "757575"])
		var za := d / 2
		g.quad(Vector3(-w * 0.48, 2.65, za + 1.35), Vector3(w * 0.48, 2.65, za + 1.35), Vector3(w * 0.48, 3.0, za), Vector3(-w * 0.48, 3.0, za), aw)
		g.box(0, h, d / 2 - 0.1, w + 0.15, 0.7, 0.35, col.darkened(0.1))
		g.box(0, h + 0.7, d / 2 - 0.1, w + 0.3, 0.14, 0.5, trim)
		g.box(0, h, -0.3, w - 0.5, 0.1, d - 0.8, Color("7d756c"))
		if two: g.box(0, 3.95, d / 2 + 0.15, w, 0.18, 0.3, trim)
		g.box(R.randf_range(-w / 3, w / 3), h + 0.1, -d / 4, 0.9, 0.6, 0.7, Color("c9ced1"))
	else:
		var h := 6.4 if style == "leste" and R.randf() < 0.4 else 3.3
		var col: Color = pick.call(["fff3e0", "ffe082", "80cbc4", "ffab91", "b39ddb", "c5e1a5", "81d4fa", "fafafa", "e6b8a2"])
		var hw := w * 0.92
		var hd := d * 0.68
		var cz := -(d - hd) / 2
		var brick := (style == "sul" or style == "timon" or style == "norte") and R.randf() < 0.14
		g.box(0, 0, cz, hw, h, hd, col, MB.BRICK if brick else MB.HOUSE)
		g.hip(0, h, cz, hw + 0.8, hd + 0.8, 1.7, pick.call(["c1532f", "b34a2a", "d0704a", "9e4a32"]))
		var front := cz + hd / 2
		g.box(-hw * 0.22, 0, front + 0.06, 1.1, 2.2, 0.1, pick.call(["5d4037", "2e5d46", "37474f", "8d5524"]))
		g.box(0, 0, front + 0.6, hw, 0.12, 1.2, Color("9a948a"), MB.PLAIN, MB.SIDEWALK)
		if (style == "sul" or style == "leste" or R.randf() < 0.3) and d > 7.5:
			var z := d / 2 - 0.15
			g.box(-w * 0.3, 0, z, w * 0.4, 2.1, 0.18, col.darkened(0.12))
			g.box(w * 0.42, 0, z, w * 0.16, 2.1, 0.18, col.darkened(0.12))
			var x := -w * 0.1
			while x < w * 0.34:
				g.box(x, 0.1, z, 0.07, 1.9, 0.07, Color("30343a"))
				x += 0.22
			g.box(w * 0.12, 1.95, z, w * 0.46, 0.08, 0.1, Color("30343a"))
		if R.randf() < 0.35:
			g.cyl(hw * 0.25, h + 0.7, cz - 1.0, 0.65, 0.78, 1.1, 10, Color("1e6fd0"))
	if style == "poty" and R.randf() < 0.6:
		for i in 3:
			var x := -w / 3 + i * w / 3
			g.cyl(x, 0, d / 2 + 0.9, 0.25, 0.5, 0.5, 9, Color("b5562f"))
			g.cyl(x, 0.5, d / 2 + 0.9, 0.5, 0.18, 0.6, 9, Color("c9673a"))
	return shop

func _make_chunk(k: Vector2i) -> void:
	var root := Node3D.new()
	var main := MB.new()
	var rd := MB.new()
	_road_geometry(rd, road_segs.get(k, []))
	for b in buildings.get(k, []):
		if _building(main, b): _sign(root, b, b[5])
	var detail := MB.new()
	var pools := PackedVector3Array()
	for l in lamps.get(k, []):
		detail.at(l[0].x, 0, l[0].y, l[1])
		detail.cyl(0, 0, 0, 0.14, 0.09, 6.0, 6, Color("77797c"))
		detail.box(0, 5.95, -0.7, 0.1, 0.1, 1.5, Color("77797c"))
		detail.box(0, 5.8, -1.45, 0.4, 0.2, 0.7, Color("fff0c0"), MB.LAMP, MB.PLAIN)
		pools.append(detail.xf * Vector3(0, 0.16, -2.0))
	if not main.is_empty(): main.instance(mat, root)
	if not rd.is_empty(): rd.instance(mat, root, false)
	if not detail.is_empty():
		var mi := detail.instance(mat, root, false)
		mi.visibility_range_end = 260.0
	if not pools.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var q := PlaneMesh.new()
		q.size = Vector2(11, 11)
		q.material = pool_mat
		mm.mesh = q
		mm.instance_count = pools.size()
		for i in pools.size():
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pools[i]))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.add_to_group("pools")
		mi.visible = pool_mat.albedo_color.a > 0.02
		mi.visibility_range_end = 200.0
		root.add_child(mi)
	var cells: Dictionary = {}
	for t in trees.get(k, []):
		_push(cells, Vector2i((t[0] / 66.7).floor()), t)
	for cell in cells:
		var center := (Vector2(cell) + Vector2(0.5, 0.5)) * 66.7
		for kind in 3:
			var list: Array = cells[cell].filter(func(t): return t[1] == kind)
			if list.is_empty(): continue
			if kind == 2:
				_tree_batch(root, tree_meshes[2][0], 1.0, list, center, 0.0, view_dist)
			else:
				_tree_batch(root, tree_meshes[kind][0], tree_meshes[kind][1], list, center, 0.0, 75.0)
				_tree_batch(root, far_meshes[kind], 1.0, list, center, 75.0, view_dist)
	add_child(root)
	chunks[k] = root

func _tree_batch(root: Node3D, mesh: Mesh, base: float, list: Array, center: Vector2, begin: float, end: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	var origin := Vector3(center.x, 0, center.y)
	for i in list.size():
		var t: Array = list[i]
		var s: float = t[2] * base
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, t[0].x * 7.0).scaled(Vector3(s, s, s)), Vector3(t[0].x, 0, t[0].y) - origin))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = origin
	mi.visibility_range_begin = begin
	mi.visibility_range_end = end
	if begin > 0.0: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

## Letreiro legível nas lojas (visível só de perto).
func _sign(root: Node3D, b: Array, R: int) -> void:
	var l := Label3D.new()
	l.text = SHOP_NAMES[R % SHOP_NAMES.size()]
	var front := Vector3(sin(b[3]), 0, cos(b[3]))
	l.position = Vector3(b[0].x, 3.38, b[0].y) + front * (b[2] / 2 + 0.12)
	l.rotation.y = b[3]
	l.font_size = 56
	l.pixel_size = minf(0.009, b[1] / maxf(1.0, l.text.length() * 34.0))
	l.outline_size = 8
	l.shaded = false
	l.double_sided = false
	l.visibility_range_end = 45.0
	root.add_child(l)

## Carrega blocos perto do jogador e libera os distantes.
func stream(p: Vector2, budget := 1) -> void:
	var c := Vector2i((p / CH).floor())
	var n := int(ceil(view_dist / CH))
	var missing: Array = []
	for i in range(c.x - n, c.x + n + 1):
		for j in range(c.y - n, c.y + n + 1):
			var k := Vector2i(i, j)
			var d := ((Vector2(k) + Vector2(0.5, 0.5)) * CH).distance_to(p)
			if d < view_dist + CH * 0.5 and not chunks.has(k): missing.append([d, k])
	missing.sort_custom(func(a, b): return a[0] < b[0])
	for m in missing.slice(0, budget):
		_make_chunk(m[1])
	for k in chunks.keys():
		if ((Vector2(k) + Vector2(0.5, 0.5)) * CH).distance_to(p) > view_dist + CH * 1.3:
			chunks[k].queue_free()
			chunks.erase(k)
