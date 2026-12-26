extends SceneTree
## Auditoria geométrica independente: mede invasões de pista no mapa inteiro.
var w
var segs := {}
func gap(p: Vector2) -> float:
	var best := 99.0
	for s in segs.get(Vector2i((p / 40.0).floor()), []):
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, s[0], s[1])) - s[2])
	return best
var done := false
func _process(_d):
	if done: return true
	done = true
	Geo.setup()
	w = load("res://scripts/world.gd").new()
	root.add_child(w)
	var t = load("res://scripts/traffic.gd").new()
	root.add_child(t); t.setup(w)
	for r in w.roads:
		for i in range(1, r.pts.size()):
			var a: Vector2 = r.pts[i - 1]; var b: Vector2 = r.pts[i]
			var lo := ((a.min(b) - Vector2(16, 16)) / 40.0).floor(); var hi := ((a.max(b) + Vector2(16, 16)) / 40.0).floor()
			for x in range(int(lo.x), int(hi.x) + 1):
				for y in range(int(lo.y), int(hi.y) + 1):
					if not segs.has(Vector2i(x, y)): segs[Vector2i(x, y)] = []
					segs[Vector2i(x, y)].append([a, b, r.w / 2])
	var trees := 0; var tbad := 0; var tin := 0
	for k in w.trees:
		for tr in w.trees[k]:
			trees += 1
			if gap(tr[0]) < 0.8: tbad += 1
			if w.collide(tr[0], 0.3) != Vector2.ZERO: tin += 1
	var bld := 0; var bbad := 0
	for k in w.buildings:
		for b in w.buildings[k]:
			bld += 1
			var c := cos(b[3]); var s := sin(b[3]); var hit := false
			for i in 7:
				for j in 7:
					var lx: float = (i / 6.0 - 0.5) * b[1]; var lz: float = (j / 6.0 - 0.5) * b[2]
					if gap(b[0] + Vector2(lx * c + lz * s, -lx * s + lz * c)) < 1.2: hit = true
			if hit: bbad += 1
	var lamps := 0; var lbad := 0
	for k in w.lamps:
		for l in w.lamps[k]:
			lamps += 1
			if gap(l[0]) < 0.2: lbad += 1
	var poles: Array = []
	if "poles" in t: poles = t.poles
	else:
		for n in t.nodes:
			if not n.light: continue
			for e in n.adj.slice(0, 4):
				var d: Vector2 = (t.nodes[e.to].p - n.p) / e.len
				poles.append(n.p + d * minf(e.len, 7.0) + Vector2(-d.y, d.x) * (e.road.w / 2 + 1.0))
	var sbad := 0; var dup := 0
	for i in poles.size():
		if gap(poles[i]) < 0.2: sbad += 1
		for j in range(i + 1, poles.size()):
			if poles[i].distance_to(poles[j]) < 2.5: dup += 1
	var extra := 0; var ebad := 0
	if "props" in w:
		for k in w.props:
			for p in w.props[k]:
				extra += 1
				if gap(p[0]) < 0.2: ebad += 1
	print("AUDITORIA arvores=%d na_pista=%d dentro_de_predio=%d" % [trees, tbad, tin])
	print("AUDITORIA predios=%d invadindo_via_ou_calcada=%d" % [bld, bbad])
	print("AUDITORIA postes=%d na_pista=%d | semaforos=%d na_pista=%d duplicados=%d | mobiliario=%d na_pista=%d" % [lamps, lbad, poles.size(), sbad, dup, extra, ebad])
	quit()
	return true
