class_name MB
## Construtor de malhas mescladas (cor, UV em metros e tipo de material em UV2).
enum {PLAIN, ASPHALT, SIDEWALK, HOUSE, COLONIAL, APART, GLASS, BRICK, ROOF, SHOP, LAMP, GROUND, CONCRETE, STONE, GRASS, PAINT}

var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var xf := Transform3D.IDENTITY
var lod := false          # versão distante: sem grades, frisos e peças miúdas
var occluders: Array = [] # caixas grandes (transformação, tamanho) que escondem o que está atrás

func at(x: float, y: float, z: float, yaw := 0.0) -> void:
	xf = Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))

func is_empty() -> bool:
	return v.is_empty()

func _vert(p: Vector3, nr: Vector3, col: Color, u: Vector2, m: int) -> void:
	v.append(xf * p)
	n.append(xf.basis * nr)
	c.append(col)
	uv.append(u)
	uv2.append(Vector2(m, 0))

## Pontos em sentido anti-horário vistos de fora.
func tri(a: Vector3, b: Vector3, d: Vector3, col: Color, m := PLAIN, ua := Vector2.ZERO, ub := Vector2.ZERO, ud := Vector2.ZERO) -> void:
	var nr := (b - a).cross(d - a).normalized()
	var l := col.srgb_to_linear()
	_vert(a, nr, l, ua, m)
	_vert(d, nr, l, ud, m)
	_vert(b, nr, l, ub, m)

func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color, m := PLAIN) -> void:
	var w := a.distance_to(b)
	var h := a.distance_to(e)
	tri(a, b, d, col, m, Vector2(0, 0), Vector2(w, 0), Vector2(w, h))
	tri(a, d, e, col, m, Vector2(0, 0), Vector2(w, h), Vector2(0, h))

## Caixa com base em y. side = material das laterais.
func box(x: float, y: float, z: float, w: float, h: float, d: float, col: Color, side := PLAIN, top := PLAIN) -> void:
	if lod and w + h + d - maxf(w, maxf(h, d)) - minf(w, minf(h, d)) < 0.7: return
	if w >= 5.0 and h >= 3.0 and d >= 5.0: occluders.append([xf * Transform3D(Basis.IDENTITY, Vector3(x, y + h / 2, z)), Vector3(w - 0.4, h - 0.3, d - 0.4)])
	var a := Vector3(x - w / 2, y, z - d / 2)
	var b := Vector3(x + w / 2, y + h, z + d / 2)
	quad(Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z), col, side)
	quad(Vector3(b.x, a.y, a.z), Vector3(a.x, a.y, a.z), Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), col, side)
	quad(Vector3(b.x, a.y, b.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), col, side)
	quad(Vector3(a.x, a.y, a.z), Vector3(a.x, a.y, b.z), Vector3(a.x, b.y, b.z), Vector3(a.x, b.y, a.z), col, side)
	quad(Vector3(a.x, b.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z), col, top)

func cyl(x: float, y: float, z: float, r0: float, r1: float, h: float, seg: int, col: Color, m := PLAIN, cap := true) -> void:
	if lod:
		if maxf(r0, r1) < 0.45: return
		seg = mini(seg, 5)
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var p0 := Vector3(x + sin(a0) * r0, y, z + cos(a0) * r0)
		var p1 := Vector3(x + sin(a1) * r0, y, z + cos(a1) * r0)
		var q0 := Vector3(x + sin(a0) * r1, y + h, z + cos(a0) * r1)
		var q1 := Vector3(x + sin(a1) * r1, y + h, z + cos(a1) * r1)
		if r0 > 0.0: tri(p0, p1, q1, col, m, Vector2(i, 0), Vector2(i + 1, 0), Vector2(i + 1, h))
		if r1 > 0.0: tri(p0, q1, q0, col, m, Vector2(i, 0), Vector2(i + 1, h), Vector2(i, h))
		if cap and r1 > 0.0: tri(Vector3(x, y + h, z), q0, q1, col, m)

## Telhado de quatro águas.
func hip(x: float, y: float, z: float, w: float, d: float, h: float, col: Color) -> void:
	var a := Vector3(x - w / 2, y, z + d / 2)
	var b := Vector3(x + w / 2, y, z + d / 2)
	var e := Vector3(x + w / 2, y, z - d / 2)
	var f := Vector3(x - w / 2, y, z - d / 2)
	var k := maxf(0.0, (w - d) / 2)
	var r0 := Vector3(x - k, y + h, z)
	var r1 := Vector3(x + k, y + h, z)
	quad(a, b, r1, r0, col, ROOF)
	quad(e, f, r0, r1, col, ROOF)
	tri(b, e, r1, col, ROOF, Vector2(0, 0), Vector2(d, 0), Vector2(d / 2, h * 1.5))
	tri(f, a, r0, col, ROOF, Vector2(0, 0), Vector2(d, 0), Vector2(d / 2, h * 1.5))

## Disco vertical voltado para +z (placas e lentes).
func disc(x: float, y: float, z: float, r: float, seg: int, col: Color, m := PLAIN) -> void:
	if lod and r < 0.7: return
	var off := PI / 8 if seg == 8 else (PI / 2 if seg == 4 else 0.0)
	for i in seg:
		var a0 := TAU * i / seg + off
		var a1 := TAU * (i + 1) / seg + off
		tri(Vector3(x, y, z), Vector3(x + cos(a0) * r, y + sin(a0) * r, z), Vector3(x + cos(a1) * r, y + sin(a1) * r, z), col, m)

## Telhado de duas águas (cumeeira em x) com as empenas na cor da parede.
func gable(x: float, y: float, z: float, w: float, d: float, h: float, col: Color, wall: Color, m := ROOF) -> void:
	var a := Vector3(x - w / 2, y, z + d / 2)
	var b := Vector3(x + w / 2, y, z + d / 2)
	var e := Vector3(x + w / 2, y, z - d / 2)
	var f := Vector3(x - w / 2, y, z - d / 2)
	var r0 := Vector3(x - w / 2, y + h, z)
	var r1 := Vector3(x + w / 2, y + h, z)
	quad(a, b, r1, r0, col, m)
	quad(e, f, r0, r1, col, m)
	tri(b, e, r1, wall)
	tri(f, a, r0, wall)

## Viga fina entre dois pontos (cabos, treliças).
func beam(a: Vector3, b: Vector3, r: float, col: Color, m := PLAIN) -> void:
	var dir := (b - a).normalized()
	var s := dir.cross(Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT).normalized() * r
	var t := dir.cross(s).normalized() * r
	var o := [s, t, -s, -t]
	for i in 4:
		var p: Vector3 = o[i]
		var q: Vector3 = o[(i + 1) % 4]
		quad(a + p, a + q, b + q, b + p, col, m)

func mesh(mat: Material) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	am.surface_set_material(0, mat)
	return am

func instance(mat: Material, parent: Node, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(mat)
	if not shadows: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Divide a malha em setores (pelo centro de cada triângulo), para o descarte por campo de visão.
func split(cell: float) -> Dictionary:
	var out: Dictionary = {}
	for i in range(0, v.size(), 3):
		var mid := (v[i] + v[i + 1] + v[i + 2]) / 3.0
		var k := Vector2i(floori(mid.x / cell), floori(mid.z / cell))
		var g: MB = out.get(k)
		if g == null:
			g = MB.new()
			out[k] = g
		for j in 3:
			g.v.append(v[i + j])
			g.n.append(n[i + j])
			g.c.append(c[i + j])
			g.uv.append(uv[i + j])
			g.uv2.append(uv2[i + j])
	return out
