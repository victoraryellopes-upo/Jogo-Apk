extends SceneTree
## Capturas de perto: cruzamentos, semáforo, lombada, ponto de ônibus, ponte e vista de cima.
var f := 0
var main: Node
var i := -1
var views: Array = []
var out := OS.get_environment("SHOTS")
func _initialize():
	main = load("res://main.tscn").instantiate(); root.add_child(main)
func _plan(g):
	var rn = g.world.roadnet
	var near = func(id): 
		var c: Vector2 = Geo.pois[id].pos
		var l: Array = rn.junctions.filter(func(j): return j.signal)
		l.sort_custom(func(a, b): return a.p.distance_to(c) < b.p.distance_to(c))
		return l[0]
	for id in ["posto_frei", "lanche_dirceu"]:
		var j = near.call(id)
		var a = j.arms.filter(func(x): return x.inc)[0]
		var right := Vector2(a.dir.y, -a.dir.x)
		var p: Vector2 = a.pos + a.dir * 14 + right * 2.0
		views.append(["semaforo_" + id, Vector3(p.x, 3.2, p.y), Vector3(j.p.x, 2.5, j.p.y)])
		views.append(["topo_" + id, Vector3(j.p.x, 48, j.p.y + 6), Vector3(j.p.x, 0, j.p.y)])
	var st: Array = []
	for k in g.world.props:
		st.append_array(g.world.props[k].filter(func(x): return x[2] == "parada"))
	var c: Vector2 = Geo.pois["posto_frei"].pos
	st.sort_custom(func(a, b): return a[0].distance_to(c) < b[0].distance_to(c))
	var s = st[0]
	var fw := Vector2(sin(s[1]), cos(s[1]))
	var q: Vector2 = s[0] + fw * 8 + Vector2(fw.y, -fw.x) * 5
	views.append(["parada", Vector3(q.x, 3.0, q.y), Vector3(s[0].x, 1.2, s[0].y)])
	var bl: Array = []
	for k in rn.bumps: bl.append_array(rn.bumps[k])
	bl.sort_custom(func(a, b): return a[0].distance_to(c) < b[0].distance_to(c))
	var b = bl[0]
	var e: Vector2 = b[0] - b[1] * 13
	views.append(["lombada", Vector3(e.x, 3.0, e.y), Vector3(b[0].x, 0.3, b[0].y)])
	var es: Vector2 = Geo.pois["estaiada"].pos
	views.append(["estaiada", Vector3(es.x - 90, 30, es.y + 90), Vector3(es.x, 18, es.y)])
func _process(_d):
	f += 1
	var k := (f - 40) % 12
	RenderingServer.render_loop_enabled = f >= 40 and k >= 7
	if f == 10: main._start(true)
	if f < 40: return false
	var g = main.game
	if f == 40:
		_plan(g)
	if k == 0:
		i += 1
		if i >= views.size(): quit(); return true
		var v = views[i]
		g.dialog = []; g.set_process(false); main.hud.visible = false; g.human.visible = false
		g.s.hour = 10.0; g._environment_update(0.01)
		var p := Vector2(v[2].x, v[2].z)
		g.pos = p; g.world.stream(p, 99)
		g.cam.position = v[1]; g.cam.look_at(v[2])
		g.traffic.update(0.016, 3.0, 10.0, p, null, 0.0)
	if k == 11:
		root.get_texture().get_image().save_png("%s/%s.png" % [out, views[i][0]])
		print("PERF %s draw=%d tris=%d" % [views[i][0], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	return false
