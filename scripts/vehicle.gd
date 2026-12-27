class_name Vehicle
extends Node3D
## Veículo: carroceria gerada por perfil lateral, rodas que giram e esterçam, faróis e lanternas.
# nome, máx (m/s), aceleração, curva, comprimento, largura, vida, moto
const SPECS := {
	"hatch": {"name": "Hatch popular", "max": 27.0, "acc": 10.0, "turn": 2.2, "len": 3.9, "wid": 1.75, "hp": 100.0, "moto": false},
	"sedan": {"name": "Sedã", "max": 31.0, "acc": 11.0, "turn": 2.0, "len": 4.5, "wid": 1.8, "hp": 110.0, "moto": false},
	"suv": {"name": "SUV", "max": 30.0, "acc": 10.5, "turn": 1.95, "len": 4.35, "wid": 1.85, "hp": 130.0, "moto": false},
	"picape": {"name": "Picape", "max": 29.0, "acc": 9.5, "turn": 1.8, "len": 5.1, "wid": 1.9, "hp": 150.0, "moto": false},
	"taxi": {"name": "Táxi", "max": 29.0, "acc": 10.5, "turn": 2.1, "len": 4.5, "wid": 1.8, "hp": 110.0, "moto": false},
	"viatura": {"name": "Viatura", "max": 33.0, "acc": 12.0, "turn": 2.2, "len": 4.35, "wid": 1.85, "hp": 160.0, "moto": false},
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
var brake: MeshInstance3D
var far_mesh: MeshInstance3D
var wait := 0.0 # tempo acumulado quando a lógica roda menos vezes
const NEAR := 40.0  # além disto o carro vira uma malha única e leve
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

# ── carroceria: seções transversais suaves (loft) ──
static func _bucket(g: Dictionary, k: String) -> Array:
	if not g.has(k): g[k] = [PackedVector3Array(), PackedVector3Array()]
	return g[k]

## Curva suave (Catmull-Rom) por pontos [z, valor] em ordem crescente de z.
static func _curve(keys: Array, z: float) -> float:
	var n := keys.size()
	if z <= keys[0][0]: return keys[0][1]
	if z >= keys[n - 1][0]: return keys[n - 1][1]
	var i := 0
	while z > keys[i + 1][0]: i += 1
	var t: float = (z - keys[i][0]) / (keys[i + 1][0] - keys[i][0])
	var p0: float = keys[maxi(0, i - 1)][1]
	var p1: float = keys[i][1]
	var p2: float = keys[i + 1][1]
	var p3: float = keys[mini(n - 1, i + 2)][1]
	var v := 0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t)
	return clampf(v, minf(p1, p2), maxf(p1, p2))

## Liga anéis de pontos com normais suaves. mat.call(i, j) escolhe o material da faixa.
static func _loft(g: Dictionary, rings: Array, mat: Callable, caps := true, cap_mat := "paint") -> void:
	var R := rings.size()
	var M: int = rings[0].size()
	var nrm: Array = []
	for i in R:
		var list := PackedVector3Array()
		list.resize(M)
		nrm.append(list)
	for i in R - 1:
		for j in M:
			var j2 := (j + 1) % M
			var a: Vector3 = rings[i][j]
			var b: Vector3 = rings[i + 1][j]
			var c: Vector3 = rings[i + 1][j2]
			var d: Vector3 = rings[i][j2]
			var n := (c - a).cross(d - b)
			for v: Array in [[i, j], [i + 1, j], [i + 1, j2], [i, j2]]:
				nrm[v[0]][v[1]] += n
	# garante normais para fora
	var mid := Vector3.ZERO
	for p: Vector3 in rings[R / 2]: mid += p / M
	var sum := 0.0
	for j in M: sum += (nrm[R / 2][j] as Vector3).normalized().dot((rings[R / 2][j] as Vector3) - mid)
	var sgn := 1.0 if sum > 0.0 else -1.0
	for i in R - 1:
		for j in M:
			var j2 := (j + 1) % M
			var bk := _bucket(g, mat.call(i, j))
			for v: Array in [[i, j], [i + 1, j], [i + 1, j2], [i, j], [i + 1, j2], [i, j2]]:
				bk[0].append(rings[v[0]][v[1]])
				bk[1].append((nrm[v[0]][v[1]] as Vector3).normalized() * sgn)
	if not caps: return
	for e: int in [0, R - 1]:
		var c := Vector3.ZERO
		for p: Vector3 in rings[e]: c += p / M
		var n := Vector3(0, 0, -1 if (rings[e][0] as Vector3).z < mid.z else 1)
		var bk := _bucket(g, cap_mat)
		for j in M:
			for p: Vector3 in [c, rings[e][j], rings[e][(j + 1) % M]]:
				bk[0].append(p)
				bk[1].append(n)

## Meio anel (x >= 0, de baixo para cima) espelhado num anel completo.
static func _ring(half: Array, z: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p: Vector2 in half: out.append(Vector3(p.x, p.y, z))
	for i in range(half.size() - 2, 0, -1):
		var p: Vector2 = half[i]
		out.append(Vector3(-p.x, p.y, z))
	return out

## Elipsoide (faróis, retrovisores, tanque, banco).
static func _blob(g: Dictionary, k: String, c: Vector3, r: Vector3, basis := Basis.IDENTITY, seg := 12, rings_ := 7) -> void:
	var bk := _bucket(g, k)
	var pt := func(i: int, j: int) -> Array:
		var a := PI * i / rings_ - PI / 2
		var b := TAU * j / seg
		var u := Vector3(cos(a) * cos(b), sin(a), cos(a) * sin(b))
		return [c + basis * (u * r), (basis * (u / r)).normalized()]
	for i in rings_:
		for j in seg:
			for v: Array in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]:
				var p: Array = pt.call(v[0], v[1])
				bk[0].append(p[0])
				bk[1].append(p[1])

## Tubo entre dois pontos (garfos, guidão, escapamento).
static func _tube(g: Dictionary, k: String, a: Vector3, b: Vector3, r: float, seg := 8) -> void:
	var dir := (b - a).normalized()
	var s := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
	var t := dir.cross(s)
	var rings: Array = []
	for p: Vector3 in [a, b]:
		var ring := PackedVector3Array()
		for j in seg:
			ring.append(p + (s * cos(TAU * j / seg) + t * sin(TAU * j / seg)) * r)
		rings.append(ring)
	_loft(g, rings, func(_i, _j): return k, true, k)

## Caixa de cantos arredondados, alongada em z.
static func _round_box(g: Dictionary, k: String, c: Vector3, s: Vector3, r: float) -> void:
	var rings: Array = []
	var hz := s.z / 2
	for st: Array in [[-hz, 1.0], [-hz + r * 0.3, 0.45], [-hz + r, 0.0], [hz - r, 0.0], [hz - r * 0.3, 0.45], [hz, 1.0]]:
		var inset: float = st[1] * r * 0.8
		var w := s.x / 2 - inset
		var h := s.y / 2 - inset
		var ring := PackedVector3Array()
		for q in 4:
			var cx := (w - r) * (1.0 if q == 0 or q == 3 else -1.0)
			var cy := (h - r) * (1.0 if q < 2 else -1.0)
			for n in 4:
				var a := PI / 2 * (q + n / 3.0)
				ring.append(c + Vector3(cx + cos(a) * r, cy + sin(a) * r, st[0]))
		rings.append(ring)
	_loft(g, rings, func(_i, _j): return k, true, k)

static func _commit(groups: Dictionary, col: String) -> ArrayMesh:
	# cor, metal e rugosidade vão no vértice: a peça inteira é um único desenho
	var look := {
		"paint": [Color(col), 0.35, 0.22], "glass": [Color("1a2a36"), 0.6, 0.06], "trim": [Color("17191c"), 0.1, 0.55],
		"chrome": [Color("d2d6da"), 0.9, 0.2], "white": [Color("eeeeea"), 0.2, 0.3], "blue": [Color("0d2b66"), 0.4, 0.35],
		"yellow": [Color("fdd835"), 0.25, 0.35], "lamp": [Color("f4f7ff"), 0.6, 0.08], "red": [Color("8d0f14"), 0.4, 0.15],
		"amber": [Color("f29a16"), 0.3, 0.2], "seat": [Color("1d1b1a"), 0.0, 0.85], "metal": [Color("6d7278"), 0.85, 0.35],
	}
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	for key in groups:
		var count: int = groups[key][0].size()
		var colors := PackedColorArray()
		colors.resize(count)
		colors.fill(look[key][0])
		var mr := PackedVector2Array()
		mr.resize(count)
		mr.fill(Vector2(look[key][1], look[key][2]))
		v.append_array(groups[key][0])
		n.append_array(groups[key][1])
		c.append_array(colors)
		uv.append_array(mr)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = uv
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	am.surface_set_material(0, _paint_material())
	return am

static func _paint_material() -> ShaderMaterial:
	if not mats.has("vertex"):
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode cull_disabled;
void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	METALLIC = UV.x;
	ROUGHNESS = UV.y;
	NORMAL *= FRONT_FACING ? 1.0 : -1.0;
}"""
		var m := ShaderMaterial.new()
		m.shader = sh
		mats["vertex"] = m
	return mats["vertex"]

## Versão distante: carroceria e rodas numa malha só, simplificada.
static func _far(type_: String, col: String) -> ArrayMesh:
	var key := "far" + type_ + col
	if cache.has(key): return cache[key]
	if not cache.has("fargeo" + type_):
		var axles := _axles(type_)
		var st := SurfaceTool.new()
		st.append_from(_body(type_, "ff00ff"), 0, Transform3D.IDENTITY)
		# tudo sem índice: misturar malha indexada apagaria a carroceria
		var loose := SurfaceTool.new()
		loose.create_from(Lod.simplify(_wheel(axles[1], axles[2]), 0, 90), 0)
		loose.deindex()
		var wheel := loose.commit()
		for p: Vector3 in axles[0]:
			st.append_from(wheel, 0, Transform3D(Basis.IDENTITY, p))
		st.index()
		cache["fargeo" + type_] = _paintable(Lod.simplify(st.commit(), 0, 1500))
	cache[key] = _tint(cache["fargeo" + type_], col)
	return cache[key]

## Os dois faróis (ou as duas lanternas) numa malha só.
static func _lamps(key: String, spots: Array, size: Vector3, m: Material) -> ArrayMesh:
	if cache.has(key): return cache[key]
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 8
	sm.rings = 4
	var st := SurfaceTool.new()
	for p: Vector3 in spots:
		st.append_from(sm, 0, Transform3D(Basis.from_scale(size), p))
	var am := st.commit()
	am.surface_set_material(0, m)
	cache[key] = am
	return am

## Formas inspiradas em carros comuns no Brasil. Valores em metros; z positivo é a frente.
## top: linha do capô/cintura. roof: teto, do vidro traseiro ao para-brisa.
static func _shape(type_: String) -> Dictionary:
	match type_:
		"hatch": return {"L": 3.9, "W": 0.86, "r": 0.32, "axle": [1.24, -1.22], "floor": 0.24,
			"top": [[-1.95, 0.97], [-1.7, 0.99], [-0.9, 0.99], [0.3, 0.94], [0.95, 0.90], [1.55, 0.86], [1.95, 0.76]],
			"roof": [[-1.86, 0.99], [-1.55, 1.40], [-1.0, 1.50], [-0.3, 1.51], [0.2, 1.45], [0.98, 0.93]],
			"rear": -1.55, "front": 0.2, "pillars": [-1.22, -0.22]}
		"suv": return {"L": 4.35, "W": 0.92, "r": 0.37, "axle": [1.38, -1.34], "floor": 0.34,
			"top": [[-2.18, 1.12], [-1.9, 1.14], [-0.9, 1.14], [0.4, 1.10], [1.1, 1.05], [1.75, 1.03], [2.18, 0.92]],
			"roof": [[-2.1, 1.14], [-1.85, 1.66], [-1.2, 1.74], [-0.2, 1.74], [0.35, 1.66], [1.1, 1.09]],
			"rear": -1.85, "front": 0.35, "pillars": [-1.35, -0.3]}
		"picape": return {"L": 5.1, "W": 0.93, "r": 0.39, "axle": [1.62, -1.55], "floor": 0.40,
			"top": [[-2.55, 1.02], [-2.2, 1.08], [-0.6, 1.10], [0.7, 1.12], [1.5, 1.08], [2.2, 1.06], [2.55, 0.96]],
			"roof": [[-0.62, 1.11], [-0.48, 1.72], [0.0, 1.80], [0.55, 1.78], [0.85, 1.68], [1.55, 1.10]],
			"rear": -0.48, "front": 0.85, "pillars": [0.2], "bed": true}
		_: return {"L": 4.5, "W": 0.89, "r": 0.33, "axle": [1.42, -1.36], "floor": 0.24,
			"top": [[-2.25, 0.98], [-2.0, 1.03], [-1.35, 1.05], [-0.5, 0.98], [0.6, 0.93], [1.1, 0.90], [1.8, 0.85], [2.25, 0.74]],
			"roof": [[-1.6, 1.04], [-0.95, 1.40], [-0.35, 1.48], [0.2, 1.47], [0.55, 1.39], [1.3, 0.91]],
			"rear": -0.95, "front": 0.55, "pillars": [-0.2]}

## Encolhimento arredondado perto das pontas.
static func _nose(z: float, hl: float, len_: float) -> float:
	var t := clampf((absf(z) - (hl - len_)) / len_, 0.0, 1.0)
	return 1.0 - sqrt(maxf(0.0, 1.0 - t * t * 0.985))

static func _car(g: Dictionary, type_: String) -> void:
	var S := _shape("suv" if type_ == "viatura" else type_)
	var hl: float = S.L / 2
	var W: float = S.W
	var r: float = S.r
	var zs: Array = []
	for i in 49:
		var t := -1.0 + i / 24.0
		zs.append(hl * signf(t) * (1.0 - pow(1.0 - absf(t), 1.35)))
	for ax: float in S.axle:
		for d: float in [-1.0, -0.82, -0.45, 0.0, 0.45, 0.82, 1.0]:
			zs.append(ax + d * (r + 0.07))
	zs.sort()
	var clean: Array = []
	for z: float in zs:
		if clean.is_empty() or z - clean[-1] > 0.025: clean.append(z)
	zs = clean
	var rings: Array = []
	var tops: Array = []
	var halfw: Array = []
	for z: float in zs:
		var k := _nose(z, hl, 0.45)
		var w := W * (1.0 - 0.14 * k) * (1.0 - 0.05 * pow(z / hl, 2))
		var top := _curve(S.top, z) - 0.07 * k
		var yb: float = S.floor + 0.08 * _nose(z, hl, 0.4)
		var arch := yb
		for ax: float in S.axle:
			var dz := absf(z - ax)
			if dz < r + 0.07: arch = maxf(yb, r + sqrt(maxf(0.0, pow(r + 0.07, 2) - dz * dz)))
		var sill := maxf(arch, yb + 0.1)
		var waist := maxf(arch + 0.02, lerpf(yb, top, 0.52))
		rings.append(_ring([Vector2(0, yb), Vector2(w * 0.62, yb), Vector2(w * 0.93, arch), Vector2(w * 0.985, sill + 0.03),
			Vector2(w, waist), Vector2(w * 0.985, maxf(waist + 0.03, top - 0.16)), Vector2(w * 0.945, top - 0.055),
			Vector2(w * 0.86, top - 0.005), Vector2(w * 0.55, top + 0.028), Vector2(0, top + 0.045)], z))
		tops.append(top)
		halfw.append(w)
	var M: int = rings[0].size()
	var H := M / 2 + 1
	_loft(g, rings, func(i, j):
		var q: int = j if j < H - 1 else M - 1 - j   # faixa 0 (baixo) a 8 (topo)
		var z: float = (zs[i] + zs[i + 1]) / 2
		if q <= 2: return "trim"
		if type_ == "viatura" and q >= 3 and q <= 4 and absf(z) < 1.3: return "blue"
		if type_ == "taxi" and q == 4: return "yellow"
		return "paint", true, "trim")
	# cabine envidraçada com colunas e teto
	var roof: Array = S.roof
	var z0: float = roof[0][0]
	var z1: float = roof[-1][0]
	var cz: Array = []
	for i in 33: cz.append(lerpf(z0, z1, i / 32.0))
	for p: float in S.pillars + [S.rear, S.front]:
		cz.append(p - 0.04)
		cz.append(p + 0.04)
	cz.sort()
	var cab: Array = []
	for z: float in cz:
		var base := _curve(S.top, z) - 0.02
		var h := maxf(base + 0.005, _curve(roof, z))
		var w := W * (1.0 - 0.05 * pow(z / hl, 2)) * 0.9
		var rise := h - base
		var wr := lerpf(w, w * 0.74, clampf(rise / 0.5, 0.0, 1.0))
		cab.append(_ring([Vector2(w, base), Vector2(lerpf(w, wr, 0.3), base + rise * 0.45), Vector2(lerpf(w, wr, 0.75), base + rise * 0.82),
			Vector2(wr, h - minf(0.04, rise * 0.2)), Vector2(wr * 0.78, h + 0.012), Vector2(wr * 0.4, h + 0.035), Vector2(0, h + 0.042)], z))
	var CM: int = cab[0].size()
	_loft(g, cab, func(i, j):
		var q: int = j if j < CM / 2 else CM - 1 - j
		var z: float = (cz[i] + cz[i + 1]) / 2
		var side := q < 3
		for p: float in S.pillars:
			if side and absf(z - p) < 0.042: return "trim"
		if z > S.front or z < S.rear:           # para-brisa e vidro traseiro
			if q == 2: return "paint"
			return "glass"
		return "glass" if side else "paint", false)
	# caçamba da picape
	if S.get("bed", false):
		for x: float in [-1.0, 1.0]:
			_round_box(g, "paint", Vector3(x * (W - 0.11), 1.2, -1.6), Vector3(0.14, 0.24, 1.8), 0.05)
		_round_box(g, "paint", Vector3(0, 1.2, -hl + 0.14), Vector3(W * 2 - 0.16, 0.24, 0.12), 0.05)
		_round_box(g, "trim", Vector3(0, 1.13, -1.55), Vector3(W * 2 - 0.34, 0.05, 1.75), 0.02)
	# frente: faróis, grade, para-choque e placa
	var zf := hl - 0.04
	var fy := _curve(S.top, hl - 0.1) - 0.17
	for x: float in [-1.0, 1.0]:
		_blob(g, "trim", Vector3(x * W * 0.62, fy, zf), Vector3(0.2, 0.09, 0.1), Basis(Vector3.UP, x * 0.35))
		_blob(g, "lamp", Vector3(x * W * 0.63, fy + 0.005, zf + 0.04), Vector3(0.15, 0.058, 0.09), Basis(Vector3.UP, x * 0.35))
		_blob(g, "amber", Vector3(x * W * 0.79, fy - 0.01, zf - 0.02), Vector3(0.05, 0.04, 0.06))
		_blob(g, "trim", Vector3(x * W * 0.6, S.floor + 0.2, hl - 0.02), Vector3(0.13, 0.055, 0.08))
		_round_box(g, "red", Vector3(x * W * 0.6, _curve(S.top, -hl + 0.2) - 0.15, -hl + 0.005), Vector3(0.34, 0.16, 0.05), 0.06)
		# retrovisores, maçanetas e frisos das portas
		var zm: float = _curve(roof, z1) * 0.0 + z1 - 0.18
		var my := _curve(S.top, zm) + 0.09
		_tube(g, "trim", Vector3(x * (W - 0.07), my - 0.08, zm), Vector3(x * (W + 0.1), my - 0.02, zm - 0.02), 0.022, 6)
		_blob(g, "paint", Vector3(x * (W + 0.14), my + 0.01, zm - 0.03), Vector3(0.11, 0.075, 0.065))
		for p: float in S.pillars:
			_blob(g, "chrome", Vector3(x * (W + 0.002), _curve(S.top, p) - 0.17, p + 0.17), Vector3(0.015, 0.022, 0.085), Basis.IDENTITY, 8, 4)
		for p: float in S.pillars + [z1 - 0.12]:
			_tube(g, "trim", Vector3(x * (W * (1.0 - 0.05 * pow(p / hl, 2)) - 0.004), S.floor + 0.2, p), Vector3(x * (W * (1.0 - 0.05 * pow(p / hl, 2)) - 0.014), _curve(S.top, p) - 0.12, p), 0.007, 4)
	_round_box(g, "trim", Vector3(0, fy - 0.03, hl), Vector3(W * 0.7, 0.16, 0.07), 0.035)
	for i in 3:
		_round_box(g, "chrome", Vector3(0, fy - 0.08 + i * 0.05, hl + 0.035), Vector3(W * 0.58, 0.014, 0.03), 0.005)
	_round_box(g, "trim", Vector3(0, S.floor + 0.18, hl - 0.01), Vector3(W * 1.1, 0.13, 0.1), 0.045)
	for z: float in [hl + 0.05, -hl - 0.012]:
		var y: float = S.floor + 0.3 if z > 0 else _curve(S.top, -hl + 0.2) - 0.28
		_round_box(g, "white", Vector3(0, y, z), Vector3(0.4, 0.13, 0.015), 0.006)
		_round_box(g, "blue", Vector3(0, y + 0.05, z * 1.001), Vector3(0.4, 0.035, 0.016), 0.006)
	# caixas de roda escuras
	for ax: float in S.axle:
		_round_box(g, "trim", Vector3(0, r + 0.08, ax), Vector3(W * 2 - 0.55, r * 1.5, r * 2.0), 0.08)
	if type_ == "taxi":
		_round_box(g, "yellow", Vector3(0, _curve(roof, -0.15) + 0.14, -0.15), Vector3(0.5, 0.17, 0.26), 0.07)

static func _bus(g: Dictionary) -> void:
	var hl := 5.25
	var zs: Array = [-hl, -hl + 0.08, -hl + 0.3]
	var z := -hl + 0.6
	var cuts: Array = []
	while z < hl - 1.1:
		zs.append(z)
		zs.append(z + 0.14)
		cuts.append(z + 0.07)
		z += 1.3
	zs.append_array([hl - 0.55, hl - 0.25, hl - 0.08, hl])
	zs.sort()
	var rings: Array = []
	for zz: float in zs:
		var k := _nose(zz, hl, 0.35)
		var w := 1.25 - 0.18 * k
		rings.append(_ring([Vector2(0, 0.42), Vector2(w - 0.15, 0.42), Vector2(w, 0.56), Vector2(w, 1.0), Vector2(w, 1.48), Vector2(w - 0.01, 1.58),
			Vector2(w - 0.04 - 0.12 * k, 2.66), Vector2(w - 0.07 - 0.14 * k, 2.8), Vector2(w - 0.3, 3.1 - 0.12 * k), Vector2(0, 3.18 - 0.12 * k)], zz))
	var M: int = rings[0].size()
	_loft(g, rings, func(i, j):
		var q: int = j if j < M / 2 else M - 1 - j
		var mid: float = (zs[i] + zs[i + 1]) / 2
		if q <= 1: return "trim"
		if q == 3: return "white"
		if q == 5:
			for c: float in cuts:
				if absf(mid - c) < 0.08: return "paint"
			return "glass"
		return "paint", true, "paint")
	_round_box(g, "glass", Vector3(0, 2.06, hl - 0.03), Vector3(2.0, 1.2, 0.1), 0.2)
	_round_box(g, "trim", Vector3(0, 2.82, hl - 0.04), Vector3(1.5, 0.24, 0.1), 0.06)
	for zz: float in [hl - 1.0, -0.2]:
		_round_box(g, "trim", Vector3(1.245, 1.52, zz), Vector3(0.05, 2.1, 1.0), 0.02)
		for d: float in [-0.23, 0.23]:
			_round_box(g, "glass", Vector3(1.27, 1.75, zz + d), Vector3(0.03, 1.45, 0.38), 0.012)
	for x: float in [-0.85, 0.85]:
		_blob(g, "lamp", Vector3(x, 0.9, hl - 0.02), Vector3(0.16, 0.11, 0.07))
		_blob(g, "red", Vector3(x, 1.1, -hl + 0.02), Vector3(0.13, 0.2, 0.06))
		_tube(g, "trim", Vector3(x * 1.4, 2.5, hl - 0.3), Vector3(x * 1.62, 2.35, hl + 0.05), 0.035, 6)
		_blob(g, "trim", Vector3(x * 1.63, 2.18, hl + 0.05), Vector3(0.08, 0.2, 0.07))
	_round_box(g, "trim", Vector3(0, 0.55, hl - 0.02), Vector3(2.3, 0.28, 0.16), 0.08)
	_round_box(g, "trim", Vector3(0, 0.55, -hl + 0.02), Vector3(2.3, 0.28, 0.16), 0.08)
	_round_box(g, "white", Vector3(0, 3.22, -1.0), Vector3(1.5, 0.16, 2.6), 0.07)

static func _truck(g: Dictionary) -> void:
	var hl := 3.75
	var zs := [1.55, 1.63, 2.0, 2.6, 3.1, 3.4, 3.58, 3.68, 3.75]
	var rings: Array = []
	for z: float in zs:
		var k := _nose(z, hl, 0.45) if z > 2.0 else 0.0
		var w := 1.17 - 0.2 * k
		var top := _curve([[1.55, 2.78], [2.9, 2.8], [3.25, 2.6], [3.45, 2.1], [3.75, 1.55]], z)
		var belt := minf(1.75, top - 0.2)
		rings.append(_ring([Vector2(0, 0.7), Vector2(w - 0.12, 0.7), Vector2(w, 0.82), Vector2(w, 1.2), Vector2(w, belt),
			Vector2(w - 0.07, maxf(belt + 0.05, top - 0.5)), Vector2(w - 0.13, top - 0.14), Vector2(w - 0.3, top), Vector2(0, top + 0.04)], z))
	var M: int = rings[0].size()
	_loft(g, rings, func(i, j):
		var q: int = j if j < M / 2 else M - 1 - j
		if q <= 1: return "trim"
		if (q == 4 or q == 5) and i >= 2: return "glass"
		if i >= 4 and q >= 4: return "glass"
		return "paint", true, "paint")
	_round_box(g, "trim", Vector3(0, 0.72, -0.2), Vector3(1.1, 0.28, 6.6), 0.05)
	_round_box(g, "white", Vector3(0, 2.1, -1.15), Vector3(2.38, 2.25, 4.9), 0.09)
	var z := -3.2
	while z < 1.1:
		_round_box(g, "chrome", Vector3(0, 2.1, z), Vector3(2.4, 2.1, 0.04), 0.015)
		z += 0.75
	for x: float in [-0.82, 0.82]:
		_blob(g, "lamp", Vector3(x, 1.05, hl - 0.04), Vector3(0.18, 0.11, 0.08))
		_blob(g, "red", Vector3(x, 0.9, -3.62), Vector3(0.14, 0.09, 0.05))
		_tube(g, "trim", Vector3(x * 1.3, 2.0, 3.2), Vector3(x * 1.55, 1.95, 3.35), 0.03, 6)
		_blob(g, "trim", Vector3(x * 1.57, 1.95, 3.35), Vector3(0.07, 0.22, 0.07))
		for az: float in [2.48, -2.48]:
			_round_box(g, "trim", Vector3(x * 1.3, 1.06, az), Vector3(0.34, 0.08, 1.25), 0.035)
	_round_box(g, "trim", Vector3(0, 0.78, hl - 0.05), Vector3(2.1, 0.3, 0.18), 0.09)
	_round_box(g, "chrome", Vector3(0, 1.35, hl - 0.02), Vector3(1.1, 0.28, 0.04), 0.015)

## Moto urbana de 160 cc.
static func _moto(g: Dictionary) -> void:
	# tanque, aletas, rabeta e banco
	var rings: Array = []
	for s: Array in [[-0.06, 0.05, 0.8, 0.9], [0.04, 0.13, 0.76, 0.98], [0.18, 0.165, 0.74, 1.03], [0.32, 0.15, 0.73, 1.02], [0.42, 0.1, 0.74, 0.95], [0.47, 0.04, 0.78, 0.9]]:
		var ym: float = (s[2] + s[3]) / 2
		rings.append(_ring([Vector2(0, s[2]), Vector2(s[1] * 0.7, s[2] + 0.02), Vector2(s[1], ym), Vector2(s[1] * 0.75, s[3] - 0.03), Vector2(0, s[3])], s[0]))
	_loft(g, rings, func(_i, _j): return "paint")
	rings = []
	for s: Array in [[-0.98, 0.025, 0.86, 0.91], [-0.82, 0.09, 0.78, 0.9], [-0.55, 0.13, 0.67, 0.83], [-0.3, 0.1, 0.62, 0.78]]:
		var ym: float = (s[2] + s[3]) / 2
		rings.append(_ring([Vector2(0, s[2]), Vector2(s[1] * 0.7, s[2] + 0.015), Vector2(s[1], ym), Vector2(s[1] * 0.75, s[3] - 0.02), Vector2(0, s[3])], s[0]))
	_loft(g, rings, func(_i, _j): return "paint")
	rings = []
	for s: Array in [[-0.86, 0.04, 0.88, 0.93], [-0.66, 0.12, 0.84, 0.93], [-0.36, 0.13, 0.79, 0.87], [-0.14, 0.1, 0.8, 0.88], [-0.02, 0.05, 0.84, 0.93]]:
		rings.append(_ring([Vector2(0, s[2]), Vector2(s[1], s[2] + 0.01), Vector2(s[1] * 0.9, s[3] - 0.015), Vector2(0, s[3])], s[0]))
	_loft(g, rings, func(_i, _j): return "seat", true, "seat")
	# pedaleiras
	for x: float in [-1.0, 1.0]:
		_tube(g, "trim", Vector3(x * 0.1, 0.38, 0.02), Vector3(x * 0.23, 0.37, 0.02), 0.022, 6)
	# motor com aletas, escapamento e quadro
	_blob(g, "metal", Vector3(0, 0.42, 0.04), Vector3(0.13, 0.15, 0.2))
	for i in 5:
		_round_box(g, "chrome", Vector3(0, 0.5 + i * 0.035, 0.18), Vector3(0.2 - i * 0.012, 0.012, 0.16), 0.005)
	_tube(g, "trim", Vector3(0, 0.46, 0.22), Vector3(0, 0.88, 0.44), 0.03)
	_tube(g, "trim", Vector3(0, 0.46, 0.04), Vector3(0, 0.75, -0.5), 0.03)
	_tube(g, "chrome", Vector3(0.08, 0.4, 0.24), Vector3(0.15, 0.3, -0.1), 0.026)
	_tube(g, "chrome", Vector3(0.15, 0.3, -0.1), Vector3(0.16, 0.38, -0.55), 0.028)
	_tube(g, "metal", Vector3(0.16, 0.38, -0.5), Vector3(0.17, 0.47, -0.98), 0.055, 10)
	for x: float in [-0.09, 0.09]:
		_tube(g, "trim", Vector3(x, 0.4, -0.12), Vector3(x, 0.31, -0.68), 0.028)
		_tube(g, "chrome", Vector3(x, 0.76, -0.52), Vector3(x * 1.1, 0.36, -0.68), 0.022)
		# garfo dianteiro, guidão, manoplas e retrovisores
		_tube(g, "chrome", Vector3(x, 0.31, 0.68), Vector3(x, 0.72, 0.53), 0.022)
		_tube(g, "trim", Vector3(x, 0.7, 0.54), Vector3(x, 1.02, 0.43), 0.032)
		var s := signf(x)
		_tube(g, "trim", Vector3(x * 0.3, 1.05, 0.42), Vector3(s * 0.34, 1.135, 0.27), 0.016, 6)
		_tube(g, "seat", Vector3(s * 0.24, 1.12, 0.29), Vector3(s * 0.38, 1.14, 0.26), 0.026, 8)
		_tube(g, "trim", Vector3(s * 0.22, 1.12, 0.31), Vector3(s * 0.33, 1.29, 0.33), 0.008, 4)
		_blob(g, "trim", Vector3(s * 0.34, 1.31, 0.33), Vector3(0.065, 0.042, 0.022))
		_blob(g, "amber", Vector3(x * 1.9, 0.9, 0.54), Vector3(0.035, 0.028, 0.045))
		_blob(g, "amber", Vector3(x * 1.3, 0.78, -0.95), Vector3(0.028, 0.025, 0.04))
	# farol com carenagem, painel, para-lamas e placa
	_blob(g, "paint", Vector3(0, 0.95, 0.52), Vector3(0.13, 0.13, 0.11))
	_blob(g, "lamp", Vector3(0, 0.95, 0.605), Vector3(0.085, 0.08, 0.04))
	_blob(g, "trim", Vector3(0, 1.09, 0.45), Vector3(0.09, 0.03, 0.06))
	for f: Array in [[0.72, 0.31, 0.36, -0.35, 1.25, "paint"], [-0.72, 0.31, 0.38, 1.55, 2.75, "trim"]]:
		rings = []
		for i in 9:
			var a: float = lerpf(f[3], f[4], i / 8.0)
			var c := Vector3(0, f[1] + sin(a) * f[2], f[0] + cos(a) * f[2])
			var out := Vector3(0, sin(a), cos(a))
			rings.append(PackedVector3Array([c + Vector3(-0.085, 0, 0), c + out * 0.035 + Vector3(-0.05, 0, 0), c + out * 0.045, c + out * 0.035 + Vector3(0.05, 0, 0), c + Vector3(0.085, 0, 0), c + out * 0.012]))
		_loft(g, rings, func(_i, _j): return f[5], false)
	_round_box(g, "white", Vector3(0, 0.68, -1.04), Vector3(0.2, 0.15, 0.012), 0.005)
	_round_box(g, "blue", Vector3(0, 0.74, -1.042), Vector3(0.2, 0.035, 0.012), 0.005)

static func _body(type_: String, col: String) -> ArrayMesh:
	var key := type_ + col
	if cache.has(key): return cache[key]
	if not cache.has("geo" + type_):
		var g: Dictionary = {}
		if SPECS[type_].moto: _moto(g)
		elif type_ == "onibus": _bus(g)
		elif type_ == "caminhao": _truck(g)
		else: _car(g, type_)
		cache["geo" + type_] = _paintable(_commit(g, "ff00ff"))
	cache[key] = _tint(cache["geo" + type_], col)
	return cache[key]

## Guarda a geometria e quais vértices são de lataria, para repintar sem gerar de novo.
static func _paintable(mesh: ArrayMesh) -> Array:
	var a := mesh.surface_get_arrays(0)
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var paint := PackedInt32Array()
	for i in uv.size():
		if absf(uv[i].x - 0.35) < 0.01 and absf(uv[i].y - 0.22) < 0.01: paint.append(i)
	return [a, paint]

static func _tint(base: Array, col: String) -> ArrayMesh:
	var a: Array = base[0].duplicate()
	var colors: PackedColorArray = a[Mesh.ARRAY_COLOR].duplicate()
	var c := Color(col)
	for i: int in base[1]: colors[i] = c
	a[Mesh.ARRAY_COLOR] = colors
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	am.surface_set_material(0, _paint_material())
	return am

## Posição das rodas, raio e largura do pneu.
static func _axles(type_: String) -> Array:
	if SPECS[type_].moto:
		return [[Vector3(0, 0.31, 0.68), Vector3(0, 0.31, -0.68)], 0.31, 0.11]
	var x := 1.12 if type_ == "onibus" else 1.06
	var zf := 3.6 if type_ == "onibus" else 2.48
	var zr := -3.1 if type_ == "onibus" else -2.48
	var r := 0.5
	var ww := 0.3
	if type_ != "onibus" and type_ != "caminhao":
		var S := _shape("suv" if type_ == "viatura" else type_)
		r = S.r
		ww = 0.23
		x = S.W - 0.11
		zf = S.axle[0]
		zr = S.axle[1]
	return [[Vector3(x, r, zf), Vector3(-x, r, zf), Vector3(x, r, zr), Vector3(-x, r, zr)], r, ww]

## Gera na carga todos os modelos, para não engasgar quando um veículo aparece.
static func prewarm() -> void:
	for t: String in SPECS:
		_far(t, "ffffff")

## Roda: pneu de ombros arredondados e roda de liga (ou raiada, na moto).
static func _wheel(r: float, w: float) -> ArrayMesh:
	var key := "wheel%.2f_%.2f" % [r, w]
	if cache.has(key): return cache[key]
	var g: Dictionary = {}
	var moto := w < 0.2
	var hw := w / 2
	var lathe := func(k: String, prof: Array, seg: int) -> void:
		var rings: Array = []
		for p: Vector2 in prof:
			var ring := PackedVector3Array()
			for j in seg:
				var a := TAU * j / seg
				ring.append(Vector3(p.x, sin(a) * p.y, cos(a) * p.y))
			rings.append(ring)
		_loft(g, rings, func(_i, _j): return k, false)
	var ri := r * (0.76 if moto else 0.66)
	lathe.call("trim", [Vector2(-hw * 0.7, ri), Vector2(-hw, ri + (r - ri) * 0.35), Vector2(-hw * 0.92, r * 0.95), Vector2(-hw * 0.6, r), Vector2(hw * 0.6, r), Vector2(hw * 0.92, r * 0.95), Vector2(hw, ri + (r - ri) * 0.35), Vector2(hw * 0.7, ri)], 24)
	lathe.call("chrome", [Vector2(-hw * 0.72, ri * 0.86), Vector2(-hw * 0.8, ri), Vector2(-hw * 0.62, ri * 1.02), Vector2(hw * 0.62, ri * 1.02), Vector2(hw * 0.8, ri), Vector2(hw * 0.72, ri * 0.86)], 20)
	if not moto: lathe.call("seat", [Vector2(-hw * 0.3, 0.02), Vector2(-hw * 0.3, ri * 0.88), Vector2(hw * 0.3, ri * 0.88), Vector2(hw * 0.3, 0.02)], 14)
	for side: float in [-1.0, 1.0]:
		var x := side * (hw * (0.25 if moto else 0.62))
		var n := 6 if moto else 5
		for i in n:
			var a := TAU * i / n + (0.3 if side > 0 else 0.0)
			_tube(g, "chrome" if not moto else "metal", Vector3(x, sin(a) * r * 0.08, cos(a) * r * 0.08), Vector3(x * (0.4 if moto else 1.05), sin(a) * ri * 0.92, cos(a) * ri * 0.92), r * (0.022 if moto else 0.085), 5)
		_blob(g, "metal", Vector3(x, 0, 0), Vector3(hw * 0.28, r * 0.17, r * 0.17), Basis.IDENTITY, 10, 5)
	var am := _commit(g, "000000")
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
	mi.visibility_range_end = NEAR
	body_root.add_child(mi)
	var L: float = spec.len
	var W: float = spec.wid / 2
	var axles := _axles(type)
	var places: Array = axles[0]
	var r: float = axles[1]
	var ww: float = axles[2]
	for i in places.size():
		var pivot := Node3D.new()
		pivot.position = places[i]
		add_child(pivot)
		var wm := MeshInstance3D.new()
		wm.mesh = _wheel(r, ww)
		wm.visibility_range_end = NEAR
		wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(wm)
		wheels.append(wm)
		if places[i].z > 0: front.append(pivot)
	far_mesh = MeshInstance3D.new()
	far_mesh.mesh = _far(type, color)
	far_mesh.visibility_range_begin = NEAR
	far_mesh.visibility_range_end = 260.0
	far_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(far_mesh)
	var head_mat := _mat("head", Color("eef4ff"), 0.3, 0.15, Color("fff3cf"))
	var brake_mat := _mat("brake", Color("ff2a20"), 0.0, 0.3, Color("ff1a10"))
	var heads: Array
	var tails: Array
	var head_size := Vector3(0.2, 0.07, 0.08)
	var tail_size := Vector3(0.24, 0.07, 0.03)
	if spec.moto:
		heads = [Vector3(0, 0.95, 0.63)]
		head_size = Vector3(0.1, 0.09, 0.05)
		tails = [Vector3(0, 0.84, -0.98)]
		tail_size = Vector3(0.12, 0.07, 0.05)
	else:
		var hl := L / 2
		var fy := 0.9
		var ry := 1.1
		var fx: float = W * 0.56
		if type != "onibus" and type != "caminhao":
			var S := _shape("suv" if type == "viatura" else type)
			fy = _curve(S.top, hl - 0.1) - 0.165
			ry = _curve(S.top, -hl + 0.2) - 0.14
			fx = S.W * 0.63
		heads = [Vector3(-fx, fy, hl + 0.03), Vector3(fx, fy, hl + 0.03)]
		tails = [Vector3(-fx * 1.07, ry, -hl - 0.02), Vector3(fx * 1.07, ry, -hl - 0.02)]
	_light_mesh(_lamps("head" + type, heads, head_size, head_mat))
	brake = _light_mesh(_lamps("tail" + type, tails, tail_size * 1.08, brake_mat))
	brake.visible = false # parada, a lente vermelha da carroceria basta
	if type == "viatura":
		for i in 2:
			var m := StandardMaterial3D.new()
			m.albedo_color = Color("ff1020") if i == 0 else Color("1a50ff")
			m.emission_enabled = true
			m.emission = m.albedo_color
			_light(Vector3(-0.28 + i * 0.56, 1.84, -0.2), Vector3(0.5, 0.14, 0.3), m)
			bar.append(m)
	sync(0.0, 0.0)
	return self

func _light_mesh(mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.visibility_range_end = NEAR
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_root.add_child(mi)
	return mi

func _light(p: Vector3, size: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.5
	bm.height = 1.0
	bm.radial_segments = 10
	bm.rings = 5
	bm.material = m
	mi.mesh = bm
	mi.scale = size
	mi.position = p
	mi.visibility_range_end = 160.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_root.add_child(mi)

func set_color(c: String) -> void:
	color = c
	(body_root.get_child(0) as MeshInstance3D).mesh = _body(type, c)
	far_mesh.mesh = _far(type, c)

func set_driver(l: Dictionary) -> void:
	clear_driver()
	driver = Human.new().setup(l)
	add_child(driver)
	if spec.moto:
		driver.ride()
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
	brake.visible = acc < -3.0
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
