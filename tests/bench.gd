extends SceneTree
## Benchmark repetível: mesmos pontos e mesmo trajeto. Qualidade via Q (0, 1, 2).
## Contagens de desenho valem em qualquer aparelho; os tempos só servem para comparar antes/depois.
const SPOTS := ["pedro2", "posto_frei", "ap_joquei", "lanche_dirceu"]
const SETTLE := 150 # quadros para o trânsito e as pessoas aparecerem
var f := 0
var main: Node
var spot := 0
var t := 0
var rows: Array = []
var tick_us: Array = []
var drive_us: Array = []
var frame_ms: Array = []
var last := 0
var path: PackedVector2Array
var walked := 0.0

func _initialize():
	seed(7)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _pct(a: Array, p: float) -> float:
	var b := a.duplicate(); b.sort()
	return b[mini(b.size() - 1, int(b.size() * p))] if not b.is_empty() else 0.0

func _process(_d):
	f += 1
	RenderingServer.render_loop_enabled = false
	if f == 10:
		main.quality = int(OS.get_environment("Q")) if OS.get_environment("Q") != "" else 1
		main._start(true)
	if f < 20: return false
	var g = main.game
	g.set_process(false)
	g.dialog = []
	g.s.hour = 12.0
	g.rain = 0.0; g.rain_target = 0.0
	g.s.health = 100.0
	if spot < SPOTS.size():
		if t == 0:
			var c: Array = g.curb_spot(Geo.pois[SPOTS[spot]].pos)
			g.pos = c[0]; g.safe = c[0]; g.heading = c[1]; g.cam_yaw = c[1] + PI
			g.world.stream(g.pos, 99)
		t += 1
		var a := Time.get_ticks_usec()
		g.tick(1.0 / 30.0)
		g._camera(1.0 / 30.0)
		if t > 30: tick_us.append(Time.get_ticks_usec() - a)
		if main.hud: main.hud.queue_redraw()
		if t > SETTLE:
			RenderingServer.render_loop_enabled = true
			var now := Time.get_ticks_usec()
			if t > SETTLE + 2: frame_ms.append((now - last) / 1000.0)
			last = now
		if t == SETTLE + 8:
			var near := 0
			for p in g.traffic.peds:
				if p.pos.distance_to(g.pos) < 90.0: near += 1
			rows.append({"spot": SPOTS[spot],
				"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				"tris": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
				"objs": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
				"vram": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
				"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
				"cars": g.traffic.cars.size(), "peds": near, "ms": _pct(frame_ms, 0.5)})
			var out := OS.get_environment("SHOTS")
			if out != "": root.get_texture().get_image().save_png("%s/%s.png" % [out, SPOTS[spot]])
			frame_ms.clear()
			spot += 1; t = 0
		return false
	# trajeto dirigido: 700 m pela Frei Serafim, medindo os engasgos de carregamento
	if path.is_empty():
		var a: Vector2 = Geo.pois["pedro2"].pos
		var b: Vector2 = Geo.pois["ap_joquei"].pos
		path = g.traffic.route(a, b)
		g.pos = path[0]; g.world.stream(g.pos, 99)
		t = 0
	t += 1
	walked += 25.0 / 30.0
	var left := walked
	var p := path[0]
	var dir := Vector2.ZERO
	for i in range(1, path.size()):
		var l := path[i - 1].distance_to(path[i])
		if left <= l:
			dir = (path[i] - path[i - 1]) / maxf(l, 0.001)
			p = path[i - 1] + dir * left
			break
		left -= l
	g.pos = p; g.safe = p
	if dir != Vector2.ZERO: g.heading = atan2(dir.x, dir.y); g.cam_yaw = g.heading + PI
	var a := Time.get_ticks_usec()
	g.tick(1.0 / 30.0)
	g._camera(1.0 / 30.0)
	g.world.stream(g.pos, 1)
	drive_us.append(Time.get_ticks_usec() - a)
	OS.delay_msec(14) # tempo real por quadro, para o carregamento em segundo plano valer como no jogo
	if t >= 1200 or dir == Vector2.ZERO:
		print("BENCH qualidade=%d" % g.quality)
		print("BENCH %-14s %7s %9s %7s %7s %6s %5s %5s %9s" % ["ponto", "draws", "tris", "objs", "vramMB", "nos", "carros", "pess", "quadro_ms"])
		var sums := {"draws": 0.0, "tris": 0.0, "objs": 0.0, "ms": 0.0}
		for r in rows:
			print("BENCH %-14s %7d %9d %7d %7.0f %6d %5d %5d %9.0f" % [r.spot, r.draws, r.tris, r.objs, r.vram, r.nodes, r.cars, r.peds, r.ms])
			for k in sums: sums[k] += r[k] / rows.size()
		print("BENCH %-14s %7d %9d %7d %34s %9.0f" % ["MEDIA", sums.draws, sums.tris, sums.objs, "", sums.ms])
		print("BENCH logica_ms mediana=%.2f p95=%.2f" % [_pct(tick_us, 0.5) / 1000.0, _pct(tick_us, 0.95) / 1000.0])
		print("BENCH dirigindo_ms mediana=%.2f p95=%.2f p99=%.2f pior=%.1f acima_de_16ms=%d/%d" % [_pct(drive_us, 0.5) / 1000.0, _pct(drive_us, 0.95) / 1000.0, _pct(drive_us, 0.99) / 1000.0, _pct(drive_us, 1.0) / 1000.0, drive_us.filter(func(x): return x > 16000).size(), drive_us.size()])
		return true
	return false
