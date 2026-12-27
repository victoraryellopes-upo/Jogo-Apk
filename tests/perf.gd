extends SceneTree
## Tempo de geração por bloco e tempo de carga da cidade.
var done := false
func _process(_d):
	if done: return true
	done = true
	Geo.setup()
	var t0 := Time.get_ticks_msec()
	var w: World = World.new()
	root.add_child(w)
	if w.roads.is_empty(): w._ready()
	print("PERF carga_cidade=%d ms" % (Time.get_ticks_msec() - t0))
	var worst := 0.0; var ws := 0.0; var total := 0.0; var n := 0
	for id in ["pedro2", "posto_frei", "lanche_dirceu", "ap_joquei"]:
		var k := Vector2i((Geo.pois[id].pos / World.CH).floor())
		var a := Time.get_ticks_usec()
		var h := w._heavy(k)
		var b := Time.get_ticks_usec()
		w._make_chunk(k, true)
		var c := Time.get_ticks_usec()
		ws = maxf(ws, (b - a) / 1000.0); worst = maxf(worst, (c - b) / 1000.0)
		for g: MB in h.road: total += g.v.size() / 3
		n += 1
	w._collect(true)
	print("PERF rua_por_bloco_pior=%.0f ms (em segundo plano) | thread_principal_pior=%.0f ms | tris_rua_media=%d" % [ws, worst, total / n])
	quit()
	return true
