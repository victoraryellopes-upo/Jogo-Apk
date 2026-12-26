extends SceneTree
## Percorre todas as vias (as duas faixas e as duas calçadas) atrás de obstáculos,
## depois simula o trânsito em vários pontos e conta veículos presos.
var done := false
func _process(_d):
	if done: return true
	done = true
	Geo.setup()
	var w: World = World.new()
	root.add_child(w)
	if w.roads.is_empty(): w._ready()
	var lane := 0; var lane_bad := 0; var walk := 0; var walk_bad := 0; var km := 0.0
	var where := {}
	for r in w.roads:
		for i in range(1, r.pts.size()):
			var a: Vector2 = r.pts[i - 1]; var b: Vector2 = r.pts[i]
			var l := a.distance_to(b); km += l
			if l < 0.1: continue
			var u := (b - a) / l; var s := Vector2(-u.y, u.x)
			var t := 0.0
			while t < l:
				var p := a + u * t
				for side in [-1.0, 1.0]:
					lane += 1
					if w.collide(p + s * side * r.w * (0.1 if r.oneway else 0.26), 1.0) != Vector2.ZERO or w.in_water(p):
						lane_bad += 1; where[Vector2i((p / 40.0).floor())] = [p, r.name]
					var q: Vector2 = p + s * side * (r.w / 2 + 1.1)
					walk += 1
					if w.road_gap(q) > 0.0 and w.collide(q, 0.35) != Vector2.ZERO: walk_bad += 1
				t += 2.0
	print("PERCURSO vias=%d extensao=%.1f km(jogo) pontos_de_faixa=%d bloqueados=%d | calcada=%d bloqueados=%d" % [w.roads.size(), km / 1000.0, lane, lane_bad, walk, walk_bad])
	for k in where.keys().slice(0, 12): print("  bloqueio em ", where[k][0], " ", where[k][1])
	print("CRUZAMENTOS agrupados=%d com_semaforo=%d intersecoes_costuradas=%d pontas_emendadas=%d" % [w.roadnet.junctions.size(), w.roadnet.junctions.filter(func(j): return j.signal).size(), w.roadnet.stats.cruzamentos, w.roadnet.stats.emendas])
	var tr := Traffic.new(); root.add_child(tr); tr.setup(w)
	tr.on_horn = func(_p): pass
	var total := 0; var stuck := 0; var moved := 0.0
	for id in ["posto_frei", "lanche_dirceu", "pedro2", "ap_joquei", "poty", "armas_sul"]:
		var c: Vector2 = Geo.pois[id].pos
		for k in range(1, 400):
			var q: Vector2 = Geo.pois[id].pos + Vector2.from_angle(k * 2.4) * (k * 0.15)
			if w.road_gap(q) > 5.0: c = q; break
		for car in tr.cars.duplicate(): tr.remove_car(car)
		var time := 0.0
		for n in 3600:
			time += 1.0 / 30.0
			tr.update(1.0 / 30.0, time, 12.0, c, null, 0.0)
		var list := tr.cars.filter(func(x): return x.ai == "traffic")
		var st := list.filter(func(x): return x.stuck > 14.0).size()
		total += list.size(); stuck += st
		for x in list:
			if x.stuck <= 14.0: continue
			var f := Vector2(sin(x.h), cos(x.h))
			var near := tr.cars.filter(func(o): return o != x and o.pos.distance_to(x.pos) < 14.0).map(func(o): return "%s d=%.1f frente=%.1f lado=%.1f dir=%.1f v=%.1f st=%.0f" % [o.type, o.pos.distance_to(x.pos), (o.pos - x.pos).dot(f), (o.pos - x.pos).cross(f), cos(o.h - x.h), o.speed, o.stuck])
			var sig := []
			for k in tr.signal_hash:
				for sg in tr.signal_hash[k]:
					if sg.stop.distance_to(x.pos) < 20.0 and f.dot(-sg.dir) > 0.75: sig.append([(sg.stop - x.pos).dot(f), tr.light_state(time, sg.group)])
			print("  TRANSITO preso ", x.type, " t=", x.stuck, " dist_jogador=", x.pos.distance_to(c), " folga_pista_jogador=", w.road_gap(c), " pedestres_perto=", tr.peds.filter(func(q): return q.pos.distance_to(x.pos) < 10.0).size(), " sinal=", sig, " perto=", near.slice(0, 3))
		print("TRANSITO %s carros=%d presos=%d" % [id, list.size(), st])
	print("TRANSITO total=%d presos=%d" % [total, stuck])
	quit()
	return true
