class_name Lod
## Versões leves de malhas, geradas na carga.

## Reduz para perto de "target" triângulos, levando junto pesos, UVs e cores.
static func simplify(mesh: Mesh, surface: int, target: int) -> ArrayMesh:
	var a := mesh.surface_get_arrays(surface)
	if a[Mesh.ARRAY_INDEX] == null:
		var st := SurfaceTool.new()
		st.create_from(mesh, surface)
		st.index()
		a = st.commit().surface_get_arrays(0)
	var flags := 0
	if a[Mesh.ARRAY_BONES] != null and a[Mesh.ARRAY_BONES].size() == a[Mesh.ARRAY_VERTEX].size() * 8:
		flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	a[Mesh.ARRAY_TANGENT] = null
	for c: int in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
		a[c] = null
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, null, "", flags)
	im.generate_lods(60.0, 60.0, [])
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in im.get_surface_lod_count(0):
		index = im.get_surface_lod_indices(0, i)
		if index.size() <= target * 3: break
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, compact(a, index), [], {}, flags)
	return am

## Mantém só os vértices usados pelo índice.
static func compact(a: Array, index: PackedInt32Array) -> Array:
	var remap: Dictionary = {}
	var used := PackedInt32Array()
	var idx := PackedInt32Array()
	idx.resize(index.size())
	for i in index.size():
		var v := index[i]
		if not remap.has(v):
			remap[v] = used.size()
			used.append(v)
		idx[i] = remap[v]
	var total: int = a[Mesh.ARRAY_VERTEX].size()
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	for k in Mesh.ARRAY_MAX:
		if k == Mesh.ARRAY_INDEX or a[k] == null: continue
		var src = a[k]
		var per: int = src.size() / total
		var dst = src.duplicate()
		dst.resize(used.size() * per)
		for i in used.size():
			for j in per:
				dst[i * per + j] = src[used[i] * per + j]
		out[k] = dst
	out[Mesh.ARRAY_INDEX] = idx
	return out

## Folhagem intermediária: fica um em cada "keep" cartões de folha, ampliado para cobrir a copa.
static func thin_leaves(a: Array, keep: int, grow: float) -> Array:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX].duplicate()
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var out := PackedInt32Array()
	var done: Dictionary = {}
	for t in range(0, index.size(), 6):
		if (t / 6) % keep != 0 or t + 6 > index.size(): continue
		var c := Vector3.ZERO
		for i in 6: c += v[index[t + i]]
		c /= 6.0
		for i in 6:
			var k := index[t + i]
			out.append(k)
			if not done.has(k):
				done[k] = true
				v[k] = c + (v[k] - c) * grow
	var b := a.duplicate()
	b[Mesh.ARRAY_VERTEX] = v
	return compact(b, out)
