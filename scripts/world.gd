class_name World
extends Node3D
## Cidade: vias e rios reais, construções por bairro, colisão e carregamento por blocos.
const CH := 200.0
const CELL := 100.0       # setor de desenho (prédios e ruas)
const NEAR := 130.0       # até aqui (do centro do setor) os prédios têm todos os detalhes
const BUDGET_US := 3000   # tempo por quadro gasto montando blocos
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
var mid_meshes: Array = []
var rng := RandomNumberGenerator.new()
var roadnet: Roads
var props: Dictionary = {}
var spots: Dictionary = {}
var pending: Dictionary = {}
var view_dist := 380.0
var jobs: Array = []      # etapas de montagem pendentes: [bloco, função]
var use_occluders := true

func _ready() -> void:
	rng.seed = 91
	roadnet = Roads.new(self)
	_materials()
	_load_map()
	roadnet.build()
	occ.resize(OW * OH)
	_mark_base()
	Landmarks.build(self)
	_place_buildings()
	roadnet.furnish()
	_place_vegetation()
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
	mat.set_shader_parameter("albedo_tex", load("res://assets/pbr/albedo.png"))
	mat.set_shader_parameter("normal_tex", load("res://assets/pbr/normal.png"))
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
	var lines: Array = []
	var halves: Array = []
	for r in data.roads:
		var cls := int(r[1])
		var ow := int(r[2]) == 1
		var w: float = (8.0 if ow else 11.0) if cls == 0 else ((7.0 if ow else 9.5) if cls == 1 else (5.5 if ow else 7.5))
		lines.append(_flat(r[3]))
		halves.append(w / 2)
		roads.append({"name": data.names[int(r[0])], "cls": cls, "oneway": ow, "w": w, "id": roads.size(), "chunks": {}})
	roadnet.stitch(lines, halves)
	for li in roads.size():
		var road: Dictionary = roads[li]
		var pts := _densify(lines[li], 40.0)
		road.pts = pts
		var w: float = road.w
		for i in range(1, pts.size()):
			var mid := (pts[i - 1] + pts[i]) / 2.0
			road.chunks[Vector2i((mid / CH).floor())] = true
			road.chunks[Vector2i((pts[i - 1] / CH).floor())] = true
			road.chunks[Vector2i((pts[i] / CH).floor())] = true
			_push(road_segs, Vector2i((mid / CH).floor()), [road, i])
			_hash_seg(road_hash, 24.0, pts[i - 1], pts[i], w / 2 + 6.0, [pts[i - 1], pts[i], w])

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

## Folga até a pista mais próxima (negativa = sobre o asfalto).
func road_gap(p: Vector2) -> float:
	var best := 99.0
	for s in road_hash.get(Vector2i((p / 24.0).floor()), []):
		best = minf(best, seg_dist(p, s[0], s[1]) - s[2] / 2)
	return best

## Lugar válido para um objeto: fora da pista, fora de prédios e rios, sem empilhar.
func prop_ok(p: Vector2, clear: float, space: float) -> bool:
	if road_gap(p) < clear - 0.01 or river_dist(p) < 4.0: return false
	if collide(p, minf(clear, 1.0)) != Vector2.ZERO: return false
	var c := Vector2i((p / 10.0).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for q: Vector2 in spots.get(c + Vector2i(x, y), []):
				if q.distance_to(p) < minf(space, 9.0): return false
	return true

func _take(p: Vector2) -> void:
	_push(spots, Vector2i((p / 10.0).floor()), p)

func add_lamp(p: Vector2, yaw: float) -> void:
	_take(p)
	_push(lamps, Vector2i((p / CH).floor()), [p, yaw])

func add_prop(p: Vector2, yaw: float, kind: String) -> void:
	_take(p)
	reserve(p, 1.5, 1.5)
	_push(props, Vector2i((p / CH).floor()), [p, yaw, kind])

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
	if road_gap(p) < 1.25 or collide(p, 1.0) != Vector2.ZERO: return
	_take(p)
	_push(trees, Vector2i((p / CH).floor()), [p, kind, s])

## O lote não pode encostar em nenhuma calçada.
func _lot_clear(p: Vector2, w: float, d: float, yaw: float) -> bool:
	var c := cos(yaw)
	var s := sin(yaw)
	for i in 4:
		for j in 4:
			var lx := (i / 3.0 - 0.5) * w
			var lz := (j / 3.0 - 0.5) * d
			if road_gap(p + Vector2(lx * c + lz * s, -lx * s + lz * c)) < 1.6: return false
	return true

func _place_buildings() -> void:
	for row in 4:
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
						# fundos de quadra: quintais arborizados entre as casas
						if (row == 2 and rng.randf() < 0.3) or (row == 3 and rng.randf() < 0.55):
							if is_free(p, 4, 4):
								add_tree(p, rng.randi() % 2, rng.randf_range(0.8, 1.3))
								reserve(p, 3, 3)
						else:
							var by := yaw + (PI if side > 0 else 0.0)
							if is_free(p, w + 1, d + 1, by) and _lot_clear(p, w, d, by):
								reserve(p, w, d, by)
								# alguns lotes viram estacionamento aberto (sem colisão)
								var parking: bool = row == 0 and r.cls < 2 and rng.randf() < 0.025
								_push(buildings, Vector2i((p / CH).floor()), [p, w, d, by, "estac" if parking else style, rng.randi()])
								if not parking: add_box(p, w, d, by)
					t += rng.randf_range(10.5, 13.5)

func _place_vegetation() -> void:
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
		mid_meshes.append(_mid_tree(m))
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

## Árvore de meia distância: metade do tronco e um terço das folhas (um pouco maiores).
func _mid_tree(m: Mesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in m.get_surface_count():
		var sm := m.surface_get_material(s) as BaseMaterial3D
		var leaves := sm != null and sm.resource_name.begins_with("Leaves") # o tronco também vem como transparente
		var a: Array
		if leaves:
			a = Lod.thin_leaves(m.surface_get_arrays(s), 3, 1.6)
			a[Mesh.ARRAY_TANGENT] = null
		else:
			a = Lod.simplify(m, s, 700).surface_get_arrays(0)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(s, sm)
	return out

## Cobertura do solo por região: r = grama, g = capim seco, b = piso/cimentado.
func _soil(p: Vector2) -> Color:
	var total := Color(0, 0, 0)
	for o: Vector2 in [Vector2.ZERO, Vector2(70, 0), Vector2(-70, 0), Vector2(0, 70), Vector2(0, -70)]:
		var st: String = Geo.bairro(p + o).style
		total += Color(0.12, 0.1, 0.65) if st == "centro" else Color(0.55, 0.3, 0.12) if st == "leste" else Color(0.5, 0.45, 0.0) if st == "norte" or st == "poty" else Color(0.1, 0.25, 0.0) if st == "timon" else Color(0.2, 0.45, 0.05)
	return Color(total.r / 5, total.g / 5, total.b / 5)

func _build_ground() -> void:
	var size := 100.0
	var blocks: Dictionary = {}
	for gx in range(int(floor(Geo.MIN.x / size)) - 4, int(ceil(Geo.MAX.x / size)) + 4):
		for gz in range(int(floor(Geo.MIN.y / size)) - 4, int(ceil(Geo.MAX.y / size)) + 4):
			var wetb: bool = river_hash.has(Vector2i(gx, gz))
			var n := 16 if wetb else 8
			var key := Vector2i(floori(gx / 6.0), floori(gz / 6.0))
			if not blocks.has(key): blocks[key] = MB.new()
			var g: MB = blocks[key]
			var pts: Array = []
			var cols: Array = []
			var corner: Array = []
			for j in 3:
				for i in 3:
					corner.append(_soil(Vector2((gx + i / 2.0) * size, (gz + j / 2.0) * size)))
			for j in n + 1:
				for i in n + 1:
					var p := Vector2((gx + float(i) / n) * size, (gz + float(j) / n) * size)
					var d := river_dist(p) if wetb else 1e9
					var fx := 2.0 * i / n
					var fz := 2.0 * j / n
					var ix := mini(1, int(fx))
					var iz := mini(1, int(fz))
					var k0: int = iz * 3 + ix
					var col: Color = (corner[k0] as Color).lerp(corner[k0 + 1], fx - ix).lerp((corner[k0 + 3] as Color).lerp(corner[k0 + 4], fx - ix), fz - iz)
					var y := -0.05
					if d < 14: col = col.lerp(Color(1, 0, 0), clampf((14.0 - d) / 8.0, 0.0, 1.0))
					if d < 1:
						y = maxf(-5.0, -0.05 + (d - 1.0) * 0.6)
						col = Color(0.3, 0, 0)
					pts.append(Vector3(p.x, y, p.y))
					cols.append(col)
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

## Tabuleiro, guarda-corpo e pilares onde a via cruza o rio.
func _bridge_geometry(g: MB, segs: Array) -> void:
	for seg in segs:
		var r: Dictionary = seg[0]
		var i: int = seg[1]
		var a: Vector2 = r.pts[i - 1]
		var b: Vector2 = r.pts[i]
		var l := a.distance_to(b)
		if l < 0.1: continue
		var u := (b - a) / l
		var sv := Vector2(-u.y, u.x)
		g.at(a.x, 0, a.y, atan2(-u.y, u.x))
		var h: float = r.w / 2 + Roads.WALK
		var steps := int(ceil(l / 4.0))
		for s in steps:
			var t0 := l * s / steps
			var t1 := l * (s + 1) / steps
			var tm := (t0 + t1) / 2
			if river_dist(a + u * tm) >= 8: continue
			for side: float in [-1.0, 1.0]:
				if road_gap(a + u * tm + sv * side * h) < 0.5: continue
				g.box(tm, -0.9, side * h, t1 - t0, 1.0, 0.3, Color("b9b6b0"), MB.CONCRETE, MB.CONCRETE)
				g.box(tm, 1.0, side * h, t1 - t0, 0.12, 0.14, Color("e8e8e8"))
				g.box(t0, 0, side * h, 0.14, 1.05, 0.14, Color("d8d8d8"))
		if river_dist(a + u * l / 2) < 2:
			g.box(l / 2, -0.9, 0, l, 0.88, h * 2, Color("8e8c88"), MB.CONCRETE, MB.CONCRETE)
			g.cyl(l / 2, -6, 0, 1.3, 1.3, 5.2, 10, Color("a8a49c"), MB.CONCRETE)

## Constrói um imóvel dentro do lote e devolve o letreiro (vazio se não tiver).
func _building(g: MB, b: Array) -> String:
	var R := RandomNumberGenerator.new()
	R.seed = b[5]
	var w: float = b[1]
	var d: float = b[2]
	var style: String = b[4]
	g.at(b[0].x, 0, b[0].y, b[3])
	var pick := func(a: Array) -> Color: return Color(a[R.randi() % a.size()])
	var paint := ["e8e0d0", "d9c7a3", "c9b79c", "e3d3b0", "b7c4c2", "a9bfae", "d8a48f", "c98b6b", "e6e2da", "b9c3cf", "d6b36a", "f0ebe0"]
	var roofs := ["b5653f", "a4553a", "c0734a", "8f4f38", "9c6b52"]
	var doors := ["5d4037", "2e5d46", "37474f", "7a4a26", "455a64"]
	var iron := Color("33373c")
	var trim := Color("e9e5dc")
	var commerce: float = {"centro": 0.72, "sudeste": 0.4, "leste": 0.22, "norte": 0.2, "sul": 0.22, "poty": 0.35, "timon": 0.28}.get(style, 0.0)
	var tower := 0.14 if style == "leste" else (0.05 if style == "centro" else 0.004)
	var roll := R.randf()
	var front := d / 2
	var lot := R.randf()

	if style == "estac":
		g.box(0, 0, 0, w, 0.04, d, Color.WHITE, MB.ASPHALT, MB.ASPHALT)
		var x := -w / 2 + 0.3
		while x <= w / 2 - 0.2:
			g.box(x, 0.04, -d * 0.18, 0.1, 0.008, d * 0.55, Color("e4e4dc"), MB.PAINT, MB.PAINT)
			x += 2.45
		g.box(0, 0.04, -d * 0.45, w - 0.4, 0.008, 0.1, Color("e4e4dc"), MB.PAINT, MB.PAINT)
		return ""
	if lot < 0.035 and style != "centro":
		var obra := lot < 0.015
		# terreno murado; em obra, alvenaria inacabada, areia e tijolos
		var mc := Color("2d6a8f") if obra else Color("c3b7a3")
		var mm := MB.PLAIN
		for sx: float in [-1.0, 1.0]:
			g.box(sx * (w / 2 - 0.09), 0, 0, 0.18, 1.9, d, mc, mm)
		g.box(0, 0, -d / 2 + 0.09, w, 1.9, 0.18, mc, mm)
		g.box(-w * 0.28, 0, front - 0.09, w * 0.44, 1.9, 0.18, mc, mm)
		g.box(w * 0.28, 0, front - 0.09, w * 0.44, 1.9, 0.18, mc, mm)
		g.box(0, 0, front - 0.09, w * 0.12, 1.8, 0.08, Color("5d6469"))
		if obra:
			for x: float in [-w * 0.3, 0.0, w * 0.3]:
				for z: float in [-d * 0.28, d * 0.05]:
					g.box(x, 0, z, 0.25, 3.3, 0.25, Color("b9b4ab"), MB.CONCRETE, MB.CONCRETE)
			g.box(0, 3.3, -d * 0.115, w * 0.66, 0.22, d * 0.4, Color("b9b4ab"), MB.CONCRETE, MB.CONCRETE)
			g.box(-w * 0.15, 0, -d * 0.28, w * 0.3, 2.2, 0.16, Color.WHITE, MB.BRICK, MB.BRICK)
			g.cyl(w * 0.2, 0, d * 0.28, 1.3, 0.0, 0.9, 9, Color("d9b878"))
			g.box(-w * 0.22, 0, d * 0.28, 1.4, 0.7, 0.9, Color.WHITE, MB.BRICK, MB.BRICK)
		else:
			for i in 9:
				var x := R.randf_range(-w * 0.35, w * 0.35)
				var z := R.randf_range(-d * 0.35, d * 0.3)
				g.cyl(x, 0, z, R.randf_range(0.3, 0.8), 0.05, R.randf_range(0.3, 0.9), 6, Color("6f7f3a"))
		return ""

	if roll < tower:
		var h := 15.2 + (R.randi() % 6) * 3.2
		var glass := R.randf() < 0.22
		var col: Color = Color.WHITE if glass else pick.call(["e6e0d4", "cdbfae", "bfc8cc", "d9c3a0", "b4a49a"])
		var accent: Color = pick.call(["7a3b2e", "35546b", "8a7a5c", "55605a"])
		g.box(0, 0, 0, w, 3.6, d, accent, MB.COLONIAL)
		g.box(0, 3.6, 0, w - 0.4, h - 3.6, d - 0.8, col, MB.GLASS if glass else MB.APART)
		g.box(0, h, 0, w, 0.5, d - 0.4, trim)
		g.box(0, h + 0.5, 0, w * 0.4, 2.0, d * 0.4, col.darkened(0.15))
		g.box(w * 0.3, h + 0.5, d * 0.25, 0.1, 3.0, 0.1, iron)
		g.box(-w * 0.36, 0, 0, 0.5, h, d - 0.5, accent)
		if not glass:
			var y := 6.4
			while y < h - 1:
				g.box(w * 0.1, y, front - 0.1, w * 0.55, 0.14, 0.9, trim)
				g.box(w * 0.1, y + 0.14, front + 0.31, w * 0.55, 0.85, 0.06, Color("6b7a80"))
				y += 3.2
		g.box(0, 2.9, front + 0.5, w * 0.45, 0.2, 1.2, iron)
		return ""

	if roll < tower + 0.012:
		# escola / prédio público: bloco de dois pavimentos, pórtico e bandeira
		var col: Color = pick.call(["e8ddc4", "d3e0d8", "e4c9a8"])
		var band: Color = pick.call(["1f5f8b", "2e6b3f", "a33b2a"])
		g.box(0, 0, -0.8, w, 6.6, d - 1.8, col, MB.APART)
		g.box(0, 0, -0.8, w + 0.06, 1.1, d - 1.74, band)
		g.hip(0, 6.6, -0.8, w + 0.6, d - 1.2, 1.5, pick.call(roofs))
		for x: float in [-1.6, -0.55, 0.55, 1.6]:
			g.box(x, 0, front - 1.0, 0.25, 3.2, 0.25, trim)
		g.box(0, 3.2, front - 1.15, 4.0, 0.5, 1.3, band)
		g.cyl(w * 0.42, 0, front - 0.6, 0.05, 0.04, 6.0, 6, Color("b0b4b8"))
		g.box(w * 0.42 - 0.55, 5.2, front - 0.6, 1.1, 0.7, 0.04, Color("1e8a3c"))
		return ["ESCOLA MUNICIPAL", "UNIDADE DE SAÚDE", "CRECHE MUNICIPAL"][R.randi() % 3]

	if roll < tower + 0.02 and style != "centro":
		# igreja de bairro
		var col: Color = pick.call(["f2ede0", "cfdde8", "f0dfae"])
		g.box(0, 0, -0.9, w * 0.62, 4.8, d - 2.0, col, MB.HOUSE)
		g.at(b[0].x, 0, b[0].y, b[3] + PI / 2)
		g.gable(0.9, 4.8, 0, d - 1.8, w * 0.7, 2.0, pick.call(roofs), col)
		g.at(b[0].x, 0, b[0].y, b[3])
		g.box(0, 0, front - 1.3, 2.2, 8.4, 2.0, col)
		g.hip(0, 8.4, front - 1.3, 2.5, 2.3, 1.6, pick.call(roofs))
		g.box(0, 10.0, front - 1.3, 0.12, 1.0, 0.12, iron)
		g.box(0, 10.6, front - 1.3, 0.55, 0.12, 0.12, iron)
		g.box(0, 0, front - 0.28, 1.2, 2.6, 0.08, pick.call(doors))
		g.disc(0, 5.6, front - 0.28, 0.55, 12, Color("274b63"))
		return ""

	if roll < tower + 0.02 + commerce:
		var kind := R.randf()
		if kind < 0.16:
			# oficina / depósito: galpão com telhado metálico e porta de enrolar
			var col: Color = pick.call(["c8c2b4", "aeb7bd", "d6c29a"])
			g.box(0, 0, -0.6, w, 4.2, d - 1.2, col, MB.PLAIN)
			g.gable(0, 4.2, -0.6, w + 0.3, d - 0.9, 1.3, Color("9aa3a8"), col, MB.PLAIN)
			g.box(-w * 0.14, 0, front - 1.15, w * 0.55, 3.2, 0.1, Color("71797f"))
			var y := 0.2
			while y < 3.1:
				g.box(-w * 0.14, y, front - 1.09, w * 0.55, 0.04, 0.03, Color("565d62"))
				y += 0.24
			g.box(w * 0.34, 0, front - 1.15, 1.0, 2.2, 0.1, pick.call(doors))
			g.box(0, 3.3, front - 1.12, w * 0.9, 0.62, 0.08, pick.call(["15396b", "7a1f1f", "1d5c35"]))
			for i in 3:
				g.cyl(w * 0.34, i * 0.22, front - 0.5, 0.36, 0.36, 0.2, 10, Color("202022"))
			var n: String = ["OFICINA DO ZÉ", "BORRACHARIA 24H", "DEPÓSITO BOM PREÇO", "MOTO PEÇAS PARNAÍBA"][R.randi() % 4]
			return n
		var two := R.randf() < (0.6 if style == "centro" else 0.3)
		var h := 7.6 if two else 4.2
		var col: Color = pick.call(paint)
		g.box(0, 0, -0.25, w, h, d - 0.5, col, MB.COLONIAL if style == "centro" else MB.APART)
		g.quad(Vector3(-w / 2, 0, front + 0.02), Vector3(w / 2, 0, front + 0.02), Vector3(w / 2, 3.9, front + 0.02), Vector3(-w / 2, 3.9, front + 0.02), col, MB.SHOP)
		var aw: Color = pick.call(["9e2b25", "1f5f8b", "c98a1b", "2e6b3f", "5f6468"])
		g.quad(Vector3(-w * 0.47, 2.62, front + 1.1), Vector3(w * 0.47, 2.62, front + 1.1), Vector3(w * 0.47, 2.98, front), Vector3(-w * 0.47, 2.98, front), aw)
		g.box(0, h, front - 0.1, w + 0.1, 0.75, 0.3, col.darkened(0.08))
		g.box(0, h + 0.75, front - 0.1, w + 0.25, 0.12, 0.45, trim)
		for sx: float in [-1.0, 1.0]:
			g.box(sx * (w / 2 - 0.1), h, -0.25, 0.2, 0.45, d - 0.5, col.darkened(0.08))
		g.box(0, h, -0.3, w - 0.4, 0.08, d - 0.7, Color("8a8378"), MB.CONCRETE, MB.CONCRETE)
		if two:
			g.box(0, 3.95, front + 0.1, w, 0.16, 0.35, trim)
			if R.randf() < 0.45:
				g.box(0, 4.1, front + 0.55, w * 0.8, 0.1, 0.9, trim)
				var x := -w * 0.4
				while x <= w * 0.4:
					g.box(x, 4.2, front + 0.96, 0.05, 0.8, 0.05, iron)
					x += 0.3
				g.box(0, 5.0, front + 0.96, w * 0.8, 0.06, 0.08, iron)
		g.box(R.randf_range(-w / 3, w / 3), h + 0.08, -d / 4, 0.9, 0.55, 0.7, Color("c9ced1"))
		if kind > 0.82:
			# restaurante com mesas na frente
			for x: float in [-w * 0.3, w * 0.3]:
				g.cyl(x, 0, front + 0.75, 0.04, 0.04, 0.75, 5, iron)
				g.cyl(x, 0.75, front + 0.75, 0.42, 0.42, 0.05, 9, Color("d9d4c8"))
				for o: float in [-0.65, 0.65]:
					g.box(x + o, 0, front + 0.75, 0.36, 0.45, 0.36, Color("b23a2e"))
			return ["LANCHONETE DO POTI", "PANELADA DA HORA", "SORVETERIA CALOR", "PADARIA PÃO QUENTE"][R.randi() % 4]
		return SHOP_NAMES[R.randi() % SHOP_NAMES.size()]

	# ── residências ──
	var col: Color = pick.call(paint)
	var type := R.randf()
	var rich := style == "leste"
	var brick := (style == "sul" or style == "timon" or style == "norte") and R.randf() < 0.14
	var wall := MB.BRICK if brick else MB.HOUSE
	var hw := w - 0.9
	var hd := d - 3.0
	var cz := -(d - hd) / 2 + 0.3
	var hf := cz + hd / 2
	var h := 3.3
	var door_x := -hw * 0.22
	if type < (0.3 if rich else 0.08):
		# casa moderna: platibanda, pedra na fachada e garagem
		h = 3.6
		g.box(0, 0, cz, hw, h, hd, col, wall)
		g.box(0, h, cz, hw + 0.2, 0.7, hd + 0.2, col.darkened(0.06))
		g.box(-hw * 0.28, 0, hf + 0.03, hw * 0.3, h, 0.08, Color("cfc4b2"), MB.STONE)
		g.box(hw * 0.25, 0, hf + 0.05, hw * 0.42, 2.4, 0.08, Color("6b6f73"))
		door_x = -hw * 0.05
	elif type < (0.55 if rich else 0.2):
		# sobrado com sacada
		h = 6.4
		g.box(0, 0, cz, hw, h, hd, col, wall)
		g.hip(0, h, cz, hw + 0.7, hd + 0.7, 1.6, pick.call(roofs))
		g.box(0, 3.2, hf + 0.45, hw * 0.75, 0.14, 0.9, trim)
		var x := -hw * 0.37
		while x <= hw * 0.37:
			g.box(x, 3.34, hf + 0.86, 0.05, 0.85, 0.05, iron)
			x += 0.3
		g.box(0, 4.16, hf + 0.86, hw * 0.75, 0.06, 0.08, iron)
	elif type < 0.62:
		# casa popular de duas águas
		g.box(0, 0, cz, hw, h, hd, col, wall)
		if R.randf() < 0.5:
			g.gable(0, h, cz, hw + 0.5, hd + 0.8, 1.6, pick.call(roofs), col)
		else:
			g.at(b[0].x, 0, b[0].y, b[3] + PI / 2)
			g.gable(-cz, h, 0, hd + 0.6, hw + 0.6, 1.7, pick.call(roofs), col)
			g.at(b[0].x, 0, b[0].y, b[3])
	else:
		# casa com varanda
		hd -= 1.3
		cz -= 0.65
		hf = cz + hd / 2
		g.box(0, 0, cz, hw, h, hd, col, wall)
		g.hip(0, h, cz, hw + 0.8, hd + 0.8, 1.7, pick.call(roofs))
		g.quad(Vector3(-hw / 2, 2.6, hf + 1.5), Vector3(hw / 2, 2.6, hf + 1.5), Vector3(hw / 2, 3.15, hf), Vector3(-hw / 2, 3.15, hf), pick.call(roofs), MB.ROOF)
		for x: float in [-hw / 2 + 0.15, 0.0, hw / 2 - 0.15]:
			g.box(x, 0, hf + 1.4, 0.18, 2.62, 0.18, trim)
		g.box(0, 0, hf + 0.75, hw, 0.14, 1.5, Color("b08a6a"), MB.STONE, MB.STONE)
	g.box(door_x, 0, hf + 0.06, 1.05, 2.25, 0.08, pick.call(doors))
	g.box(door_x, 2.25, hf + 0.06, 1.25, 0.1, 0.12, trim)
	if R.randf() < 0.4:
		g.box(hw / 2 + 0.06, 0.9, cz, 0.3, 0.45, 0.7, Color("cfd3d6"))
	if R.randf() < 0.35:
		g.cyl(hw * 0.25, h + 0.7, cz - 1.0, 0.65, 0.78, 1.1, 10, Color("2a6fb8"))
	if type >= 0.3 and R.randf() < 0.7 or rich:
		# muro com portão
		var z := front - 0.12
		var mh := 2.3 if rich else 1.8
		var mc := col.darkened(0.1) if not brick else Color("b0705a")
		g.box(-w * 0.33, 0, z, w * 0.34, mh, 0.18, mc, wall if brick else MB.PLAIN)
		g.box(w * 0.42, 0, z, w * 0.16, mh, 0.18, mc, wall if brick else MB.PLAIN)
		g.box(-w / 2 + 0.09, 0, (hf + z) / 2, 0.18, mh, z - hf, mc)
		var x := -w * 0.14
		while x < w * 0.33:
			g.box(x, 0.12, z, 0.06, mh - 0.3, 0.06, iron)
			x += 0.2
		g.box(w * 0.09, mh - 0.2, z, w * 0.5, 0.08, 0.09, iron)
		g.box(w * 0.09, 0.12, z, w * 0.5, 0.08, 0.09, iron)
	if style == "poty" and R.randf() < 0.5:
		for i in 3:
			var x := -w / 3 + i * w / 3
			g.cyl(x, 0, front - 0.6, 0.25, 0.45, 0.45, 9, Color("b5562f"))
			g.cyl(x, 0.45, front - 0.6, 0.45, 0.18, 0.55, 9, Color("c9673a"))
	return ""

## Parte pesada do bloco (só dados): pode rodar fora da thread principal.
func _heavy(k: Vector2i) -> Dictionary:
	var bridge := MB.new()
	_bridge_geometry(bridge, road_segs.get(k, []))
	var cells: Dictionary = {}
	for b in buildings.get(k, []):
		_push(cells, Vector2i((b[0] / CELL).floor()), b)
	var blocks: Array = []
	for cell in cells:
		var near := MB.new()
		var far := MB.new()
		far.lod = true
		var names: Array = []
		for b in cells[cell]:
			var n := _building(near, b)
			_building(far, b)
			if n != "": names.append([b, n])
		blocks.append({"near": near, "far": far, "names": names})
	var road := MB.new()
	roadnet.surface(road, k)
	var paint := MB.new()
	roadnet.markings(paint, k)
	return {"blocks": blocks, "road": road.split(CELL).values(), "paint": paint.split(CELL).values(), "bridge": bridge}

func _ranged(g: MB, root: Node3D, shadows: bool, begin := 0.0, end := 0.0) -> void:
	if g.is_empty(): return
	var mi := g.instance(mat, root, shadows)
	mi.visibility_range_begin = begin
	mi.visibility_range_end = end

func _occluder(g: MB, root: Node3D) -> void:
	# só em quadras densas: fora delas o teste custa mais do que economiza
	if not use_occluders or g.occluders.size() < 6: return
	var verts := PackedVector3Array()
	var index := PackedInt32Array()
	for o in g.occluders:
		var t: Transform3D = o[0]
		var h: Vector3 = o[1] / 2
		var base := verts.size()
		for i in 8:
			verts.append(t * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
		for i: int in [0, 1, 3, 0, 3, 2, 4, 6, 7, 4, 7, 5, 0, 4, 5, 0, 5, 1, 2, 3, 7, 2, 7, 6, 0, 2, 6, 0, 6, 4, 1, 5, 7, 1, 7, 3]:
			index.append(base + i)
	var occ3 := ArrayOccluder3D.new()
	occ3.set_arrays(verts, index)
	var node := OccluderInstance3D.new()
	node.occluder = occ3
	root.add_child(node)

## Coloca o bloco na fila em pedaços pequenos, para não travar um quadro inteiro.
func _attach(k: Vector2i, root: Node3D, h: Dictionary) -> void:
	for g: MB in h.road:
		jobs.append([k, func(): _ranged(g, root, false)])
	for b: Dictionary in h.blocks:
		jobs.append([k, func():
			_ranged(b.near, root, true, 0.0, NEAR)
			_occluder(b.near, root)
			for n in b.names: _sign(root, n[0], n[1])])
		jobs.append([k, func(): _ranged(b.far, root, false, NEAR, 0.0)])
	for g: MB in h.paint:
		jobs.append([k, func(): _ranged(g, root, false, 0.0, 190.0)])
	jobs.append([k, func(): _ranged(h.bridge, root, false)])

func _run_jobs(all: bool) -> void:
	var t0 := Time.get_ticks_usec()
	while not jobs.is_empty() and (all or Time.get_ticks_usec() - t0 < BUDGET_US):
		var j: Array = jobs.pop_front()
		if chunks.has(j[0]): j[1].call()

func _make_chunk(k: Vector2i, threaded := false) -> void:
	var root := Node3D.new()
	add_child(root)
	chunks[k] = root
	var detail := func() -> void:
		var g := MB.new()
		var pools := PackedVector3Array()
		for l in lamps.get(k, []):
			g.at(l[0].x, 0, l[0].y, l[1])
			g.cyl(0, 0, 0, 0.14, 0.09, 6.0, 6, Color("77797c"))
			g.box(0, 5.95, -0.7, 0.1, 0.1, 1.5, Color("77797c"))
			g.box(0, 5.8, -1.45, 0.4, 0.2, 0.7, Color("fff0c0"), MB.LAMP, MB.PLAIN)
			pools.append(g.xf * Vector3(0, 0.16, -2.0))
		roadnet.sign_geometry(g, root, k)
		for pr in props.get(k, []):
			_prop(g, pr)
		_ranged(g, root, false, 0.0, 230.0)
		if pools.is_empty(): return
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
	if threaded:
		var box: Array = []
		var id := WorkerThreadPool.add_task(func(): box.append(_heavy(k)))
		pending[k] = [id, box]
	else:
		_attach(k, root, _heavy(k))
	jobs.append([k, detail])
	var cells: Dictionary = {}
	for t in trees.get(k, []):
		_push(cells, Vector2i((t[0] / 66.7).floor()), t)
	for cell in cells:
		jobs.append([k, _tree_cell.bind(root, cell, cells[cell])])
	if not threaded: _run_jobs(true)

func _tree_cell(root: Node3D, cell: Vector2i, all: Array) -> void:
	var center := (Vector2(cell) + Vector2(0.5, 0.5)) * 66.7
	for kind in 3:
		var list: Array = all.filter(func(t): return t[1] == kind)
		if list.is_empty(): continue
		if kind == 2:
			_tree_batch(root, tree_meshes[2][0], 1.0, list, center, 0.0, view_dist)
		else:
			_tree_batch(root, tree_meshes[kind][0], tree_meshes[kind][1], list, center, 0.0, 50.0)
			_tree_batch(root, mid_meshes[kind], tree_meshes[kind][1], list, center, 50.0, 95.0)
			_tree_batch(root, far_meshes[kind], 1.0, list, center, 95.0, view_dist)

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
	if begin > 0.0 or mesh == tree_meshes[2][0] and list.size() < 3: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

func _prop(g: MB, pr: Array) -> void:
	g.at(pr[0].x, 0, pr[0].y, pr[1])
	var y := Roads.Y_WALK
	match pr[2]:
		"parada":
			# abrigo aberto para o lado da pista (+z local)
			for x: float in [-1.4, 1.4]:
				g.cyl(x, y, -0.35, 0.05, 0.05, 2.45, 6, Color("5d6469"))
			g.box(0, 2.5, -0.05, 3.3, 0.1, 1.3, Color("1f5f8b"))
			g.box(0, 0.75, -0.42, 2.8, 1.35, 0.05, Color("9fc3d4"))
			g.box(0, 0.48, -0.15, 2.3, 0.08, 0.4, Color("8a5a36"))
			for x: float in [-0.9, 0.9]:
				g.box(x, y, -0.15, 0.08, 0.4, 0.3, Color("3a3d40"))
			g.cyl(1.75, y, 0.1, 0.035, 0.035, 2.3, 6, Color("8b8f93"))
			g.box(1.75, 2.3, 0.1, 0.45, 0.45, 0.05, Color("f2c200"))
		"lixeira":
			g.cyl(0, y, 0, 0.05, 0.05, 0.6, 6, Color("555a5e"))
			g.cyl(0, y + 0.4, 0, 0.22, 0.27, 0.6, 9, Color("2e6b3f"))
		"caixa":
			g.box(0, y, 0, 0.7, 1.1, 0.45, Color("8d949a"), MB.CONCRETE, MB.CONCRETE)
			g.box(0, y + 1.1, 0, 0.78, 0.07, 0.52, Color("6f757a"))
		"banco":
			g.box(0, y + 0.4, 0, 1.6, 0.07, 0.45, Color("8a5a36"))
			g.box(0, y + 0.5, -0.22, 1.6, 0.4, 0.06, Color("8a5a36"))
			for x: float in [-0.65, 0.65]:
				g.box(x, y, 0, 0.1, 0.4, 0.4, Color("3a3d40"))
		"orelhao":
			g.cyl(0, y, 0, 0.05, 0.05, 1.3, 6, Color("8b8f93"))
			g.cyl(0, y + 1.25, 0, 0.3, 0.52, 0.45, 10, Color("e85d04"))
			g.cyl(0, y + 1.7, 0, 0.52, 0.12, 0.4, 10, Color("e85d04"))

## Letreiro legível nas lojas (visível só de perto).
func _sign(root: Node3D, b: Array, text: String) -> void:
	var l := Label3D.new()
	l.text = text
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

func _collect(wait := false) -> void:
	for k in pending.keys():
		var t: Array = pending[k]
		if not wait and not WorkerThreadPool.is_task_completed(t[0]): continue
		WorkerThreadPool.wait_for_task_completion(t[0])
		pending.erase(k)
		if chunks.has(k): _attach(k, chunks[k], t[1][0])

func _exit_tree() -> void:
	_collect(true)

## Carrega blocos perto do jogador (e à frente, conforme a velocidade) e libera os distantes.
## budget > 4 monta tudo na hora (carga inicial, teleporte).
func stream(p: Vector2, budget := 1, vel := Vector2.ZERO) -> void:
	var now := budget > 4
	_collect(now)
	var ahead := p + (vel * 4.0).limit_length(CH)
	var c := Vector2i((p / CH).floor())
	var n := int(ceil(view_dist / CH)) + 1
	var missing: Array = []
	for i in range(c.x - n, c.x + n + 1):
		for j in range(c.y - n, c.y + n + 1):
			var k := Vector2i(i, j)
			var mid := (Vector2(k) + Vector2(0.5, 0.5)) * CH
			var d := mid.distance_to(p)
			if (d < view_dist + CH * 0.5 or mid.distance_to(ahead) < view_dist + CH * 0.5) and not chunks.has(k):
				missing.append([mid.distance_to(ahead), k, d])
	missing.sort_custom(func(a, b): return a[0] < b[0])
	# um bloco em segundo plano por vez
	if now or (pending.is_empty() and jobs.size() < 8):
		for m in missing.slice(0, budget):
			_make_chunk(m[1], not now and m[2] > 120.0)
	_run_jobs(now)
	for k in chunks.keys():
		var mid := (Vector2(k) + Vector2(0.5, 0.5)) * CH
		if mid.distance_to(p) > view_dist + CH * 1.3 and not pending.has(k):
			chunks[k].queue_free()
			chunks.erase(k)
			jobs = jobs.filter(func(j): return j[0] != k)
