class_name Landmarks
## Cartões-postais de Teresina (interpretações em baixo polígono, nas posições reais).

static func _label(w: World, text: String, pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 64
	l.pixel_size = 0.02
	l.outline_size = 18
	l.modulate = Color("ffe082")
	l.visibility_range_end = 170.0
	w.add_child(l)

## Acha terreno livre junto ao ponto real, reserva e devolve o centro.
static func _place(w: World, id: String, sx: float, sz: float, h: float) -> Vector2:
	var p: Dictionary = Geo.pois[id]
	var s := w.find_spot(p.pos, sx, sz)
	w.reserve(s, sx + 2, sz + 2)
	p.pos = s + Vector2(0, sz / 2 + 3)
	_label(w, p.name, Vector3(s.x, h + 3, s.y))
	return s

static func _bridge(w: World, pattern: String, center: Vector2, radius: float) -> Array:
	var segs: Array = []
	for r in w.roads:
		if r.name.contains(pattern):
			for i in range(1, r.pts.size()):
				if World.seg_dist(center, r.pts[i - 1], r.pts[i]) < radius:
					segs.append([r.pts[i - 1], r.pts[i], r.w])
	return segs

static func _v(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)

static func build(w: World) -> void:
	var g := MB.new()
	_estaiada(w, g)
	_metalica(w, g)
	_benedito(w, g)
	_karnak(w, g)
	_theatro(w, g)
	_mercado(w, g)
	_albertao(w, g)
	_pracas(w, g)
	_outros(w, g)
	g.instance(w.mat, w)

static func _estaiada(w: World, g: MB) -> void:
	var m := Geo.ll(-5.06985, -42.80222)
	var segs := _bridge(w, "Isidoro", Geo.ll(-5.0701, -42.803), 90)
	var deck := Geo.ll(-5.0701, -42.80295)
	var best := 1e9
	for s in segs:
		var mid: Vector2 = (s[0] + s[1]) / 2
		if mid.distance_to(m) < best:
			best = mid.distance_to(m)
			deck = mid
	var pos := m
	var found := false
	for r in range(0, 46):
		for a in 48:
			var q := m + Vector2.from_angle(TAU * a / 48.0) * r
			if not w.on_road(q) and w.collide(q, 6.0) == Vector2.ZERO:
				var clear := true
				for k in 16:
					if w.on_road(q + Vector2.from_angle(TAU * k / 16.0) * 5.0): clear = false
				if clear:
					pos = q
					found = true
					break
		if found: break
	w.reserve(pos, 60, 60)
	w.add_box(pos, 8, 8)
	var n := (pos - deck).normalized()
	g.at(pos.x, 0, pos.y)
	var concrete := Color("e4e0d6")
	g.cyl(0, -6, 0, 7.0, 5.8, 8, 12, Color("b9b4aa"))
	g.cyl(0, 2, 0, 4.4, 3.0, 30, 12, concrete)
	g.cyl(0, 32, 0, 3.0, 2.3, 38, 12, concrete)
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4
		g.beam(Vector3(cos(a) * 4.6, 2, sin(a) * 4.6), Vector3(cos(a) * 2.5, 68, sin(a) * 2.5), 0.3, Color("c9c4ba"))
	g.cyl(0, 68, 0, 2.5, 8.2, 2.5, 24, Color("c8c4bb"))
	g.cyl(0, 70.5, 0, 8.2, 8.8, 0.9, 24, Color("f0f0ee"))
	g.cyl(0, 71.4, 0, 7.6, 7.9, 4.0, 24, Color("9fd6ee"), MB.GLASS, false)
	g.cyl(0, 75.4, 0, 8.9, 8.0, 1.0, 24, Color("f0f0ee"))
	g.cyl(0, 76.4, 0, 6.0, 1.4, 2.4, 24, Color("8aa0ac"))
	g.cyl(0, 78.8, 0, 0.25, 0.08, 7, 6, Color("999999"))
	for i in 32:
		var a := TAU * i / 32.0
		g.box(cos(a) * 9.0, 70.6, sin(a) * 9.0, 0.45, 0.45, 0.45, Color("ffffff"), MB.LAMP, MB.LAMP)
	g.at(0, 0, 0)
	var u := Vector2(-n.y, n.x)
	if not segs.is_empty(): u = (segs[0][1] - segs[0][0]).normalized()
	for dir: float in [-1.0, 1.0]:
		for i in range(1, 13):
			var t := deck + u * dir * (8 + i * 5.8)
			var bd := 1e9
			var q := t
			for s in segs:
				var c := Geometry2D.get_closest_point_to_segment(t, s[0], s[1])
				if c.distance_to(t) < bd:
					bd = c.distance_to(t)
					q = c
			for side: float in [-1.0, 1.0]:
				var anchor := q + Vector2(-u.y, u.x) * side * 5.2
				var top := _v(pos, 36 + i * 2.6)
				g.beam(top, _v(anchor, 0.4), 0.09, Color("f6f6f6"))
				if i % 3 == 0 and side > 0:
					g.box(anchor.x, 0.3, anchor.y, 0.6, 0.5, 0.6, Color("ffd27a"), MB.LAMP, MB.LAMP)
	Geo.pois["estaiada"].pos = deck
	Geo.pois["mirante"].pos = pos + n * 7.5
	_label(w, "Ponte Estaiada João Isidoro França", _v(pos, 92))

static func _metalica(w: World, g: MB) -> void:
	var segs := _bridge(w, "João Luís Ferreira", Geo.ll(-5.0868, -42.8247), 80)
	g.at(0, 0, 0)
	var s := 0.0
	var col := Color("b7b9bb")
	for sg in segs:
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var l := a.distance_to(b)
		var side_v := Vector2(-(b.y - a.y), b.x - a.x) / l
		var n := maxi(1, roundi(l / 7.0))
		for i in n:
			var h0 := 5.5 + 6.5 * pow(absf(cos(s / 56.0 * PI)), 3)
			var h1 := 5.5 + 6.5 * pow(absf(cos((s + l / n) / 56.0 * PI)), 3)
			var p0 := a.lerp(b, float(i) / n)
			var p1 := a.lerp(b, float(i + 1) / n)
			for side: float in [-1.0, 1.0]:
				var o: Vector2 = side_v * side * (sg[2] / 2 + 2.3)
				g.beam(_v(p0 + o, h0), _v(p1 + o, h1), 0.28, col)
				g.beam(_v(p0 + o), _v(p0 + o, h0), 0.2, col)
				g.beam(_v(p0 + o), _v(p1 + o, h1), 0.14, col)
				g.beam(_v(p0 + o), _v(p1 + o), 0.3, col)
			var o2: Vector2 = side_v * (sg[2] / 2 + 2.3)
			g.beam(_v(p0 - o2, h0), _v(p0 + o2, h0), 0.14, col)
			s += l / n
	var p: Vector2 = Geo.pois["metalica"].pos
	_label(w, "Ponte Metálica João Luís Ferreira", _v(p, 18))

static func _benedito(w: World, g: MB) -> void:
	var s := _place(w, "benedito", 22, 34, 26)
	g.at(s.x, 0, s.y)
	var cream := Color("f0dfb8")
	var white := Color("faf6ec")
	for i in 4:
		g.box(0, i * 0.35, 4 - i * 0.6, 21 - i, 0.36, 26 - i, Color("eae6dc"), MB.PLAIN, MB.SIDEWALK)
	g.box(0, 1.4, -5, 12, 11, 20, cream)
	g.hip(0, 12.4, -5, 12.5, 20.5, 4, Color("b3502e"))
	g.box(0, 1.4, 6.5, 13, 13, 3, cream)
	g.tri(Vector3(-4, 14.4, 8.05), Vector3(4, 14.4, 8.05), Vector3(0, 19, 8.05), white)
	g.box(0, 19, 7.8, 0.25, 2.4, 0.25, white)
	g.box(0, 20.4, 7.8, 1.3, 0.25, 0.25, white)
	for x: float in [-5.4, 5.4]:
		g.box(x, 1.4, 6.6, 4.2, 17, 4, cream)
		g.box(x, 18.4, 6.6, 4.6, 0.5, 4.4, white)
		g.box(x, 14.6, 8.65, 1.2, 2.6, 0.1, Color("3a2e24"))
		g.cyl(x, 18.9, 6.6, 2.4, 0, 6.5, 8, white)
		g.box(x, 25.4, 6.6, 0.2, 1.6, 0.2, white)
		g.box(x, 26.2, 6.6, 0.9, 0.2, 0.2, white)
	for x: float in [-6.3, -3.2, 3.2, 6.3]:
		g.box(x, 1.4, 8.1, 0.6, 9, 0.4, white)
	g.box(0, 10.4, 8.1, 13.4, 0.6, 0.5, white)
	for x: float in [-2.6, 0.0, 2.6]:
		g.box(x, 1.4, 8.1, 1.7, 4.2, 0.2, Color("2e5d46"))
		g.cyl(x, 5.4, 8.15, 0.85, 0.0, 1.0, 10, Color("2e5d46"))
	w.add_box(s + Vector2(0, -2), 15, 22)

static func _karnak(w: World, g: MB) -> void:
	var s := _place(w, "karnak", 40, 24, 13)
	g.at(s.x, 0, s.y)
	var wh := Color("f6f5f0")
	g.box(0, 0, -5, 36, 9, 12, wh, MB.COLONIAL)
	g.box(0, 9, -5, 37, 0.8, 13, Color("e0ded6"))
	for i in 3:
		g.box(0, i * 0.3, 3.5 - i * 0.4, 17 - i, 0.3, 8 - i, Color("e7e4dc"), MB.PLAIN, MB.SIDEWALK)
	for x: float in [-6.5, -2.4, 2.4, 6.5]:
		g.cyl(x, 0.9, 5.4, 0.62, 0.52, 7.4, 12, wh)
		g.box(x, 8.3, 5.4, 1.5, 0.45, 1.4, wh)
	g.box(0, 8.75, 2.5, 15.5, 1.4, 7.4, wh)
	g.tri(Vector3(-7.8, 10.15, 6.2), Vector3(7.8, 10.15, 6.2), Vector3(0, 13, 6.2), wh)
	g.quad(Vector3(-7.8, 10.15, 6.2), Vector3(0, 13, 6.2), Vector3(0, 13, -1), Vector3(-7.8, 10.15, -1), Color("dedcd4"))
	g.quad(Vector3(0, 13, 6.2), Vector3(7.8, 10.15, 6.2), Vector3(7.8, 10.15, -1), Vector3(0, 13, -1), Color("dedcd4"))
	for x: float in [-18.0, -13.0, 13.0, 18.0]:
		w.add_tree(s + Vector2(x, 10), 2, 1.1)
	w.add_box(s + Vector2(0, -4), 36, 14)

static func _theatro(w: World, g: MB) -> void:
	var s := _place(w, "theatro", 24, 20, 13)
	g.at(s.x, 0, s.y)
	var pink := Color("e8a089")
	var wh := Color("fbf3e6")
	g.box(0, 0, -2, 20, 9, 14, pink, MB.COLONIAL)
	g.hip(0, 9, -2, 20.6, 14.6, 3, Color("a9482f"))
	g.box(0, 0, 5.4, 12, 10.5, 1.2, pink)
	g.tri(Vector3(-6, 10.5, 6.05), Vector3(6, 10.5, 6.05), Vector3(0, 13.4, 6.05), wh)
	for x: float in [-5.4, -1.8, 1.8, 5.4]:
		g.box(x, 0, 6.2, 0.5, 9.8, 0.4, wh)
	for x: float in [-3.6, 0.0, 3.6]:
		g.box(x, 0, 6.05, 2.0, 3.6, 0.15, Color("4a2c22"))
		g.box(x, 5.2, 6.05, 1.8, 2.8, 0.15, Color("31414c"))
		g.cyl(x, 8.0, 6.0, 0.9, 0, 0.8, 10, wh)
	g.box(0, 4.4, 6.1, 12.4, 0.35, 0.5, wh)
	g.box(0, 9.8, 6.1, 12.6, 0.7, 0.6, wh)
	w.add_box(s + Vector2(0, -1), 20, 15)

static func _mercado(w: World, g: MB) -> void:
	var s := _place(w, "mercado", 30, 22, 9)
	g.at(s.x, 0, s.y)
	var ocre := Color("e3b04b")
	g.box(0, 0, -2, 28, 5.5, 16, ocre, MB.COLONIAL)
	g.hip(0, 5.5, -2, 29, 17, 3.4, Color("b4532f"))
	g.box(0, 0, 6.2, 8, 7.4, 0.8, ocre)
	g.tri(Vector3(-4, 7.4, 6.62), Vector3(4, 7.4, 6.62), Vector3(0, 9.4, 6.62), Color("f4e3bd"))
	g.box(0, 0, 6.65, 3.4, 4, 0.15, Color("3b281c"))
	var cols := [Color("c62828"), Color("1565c0"), Color("2e7d32"), Color("f9a825")]
	for i in 6:
		var x := -12.5 + i * 5.0
		if absf(x) < 3: continue
		g.box(x, 1.0, 8.6, 3.0, 0.15, 1.6, Color("8d6e63"))
		for k in 8:
			g.cyl(x - 1.1 + (k % 4) * 0.7, 1.15, 8.2 + (k / 4) * 0.7, 0.28, 0.0, 0.35, 6, cols[(i + k) % 4])
		g.quad(Vector3(x - 1.8, 2.5, 9.9), Vector3(x + 1.8, 2.5, 9.9), Vector3(x + 1.8, 3.2, 7.6), Vector3(x - 1.8, 3.2, 7.6), cols[i % 4])
		g.box(x - 1.6, 0, 9.7, 0.1, 2.5, 0.1, Color("555555"))
		g.box(x + 1.6, 0, 9.7, 0.1, 2.5, 0.1, Color("555555"))
	w.add_box(s + Vector2(0, -1), 28, 16)

static func _albertao(w: World, g: MB) -> void:
	var s := _place(w, "albertao", 86, 70, 22)
	g.at(s.x, 0, s.y)
	var seg := 40
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var at := func(a: float, rx: float, rz: float, y: float) -> Vector3: return Vector3(cos(a) * rx, y, sin(a) * rz)
		if i % 10 != 5:
			g.quad(at.call(a1, 27, 20, 0.6), at.call(a0, 27, 20, 0.6), at.call(a0, 38, 31, 11), at.call(a1, 38, 31, 11), Color("c0392b") if (i / 5) % 2 == 0 else Color("d9d4c7"))
			g.quad(at.call(a0, 40, 33, 0), at.call(a1, 40, 33, 0), at.call(a1, 38, 31, 11), at.call(a0, 38, 31, 11), Color("bdb8ad"))
			g.beam(at.call(a0, 40.3, 33.3, 0), at.call(a0, 38.3, 31.3, 11.5), 0.4, Color("8f8a80"))
			var p0: Vector3 = at.call(a0, 39, 32, 0)
			w.add_box(s + Vector2(p0.x, p0.z), 5, 5)
	g.box(0, 0, 0, 40, 0.15, 27, Color("3c8c3a"), MB.PLAIN, MB.GROUND)
	for x: float in [-19.6, 0.0, 19.6]:
		g.box(x, 0.17, 0, 0.25, 0.03, 26, Color.WHITE)
	for z: float in [-13.0, 13.0]:
		g.box(0, 0.17, z, 39, 0.03, 0.25, Color.WHITE)
	for x: float in [-36.0, 36.0]:
		for z: float in [-29.0, 29.0]:
			g.cyl(x, 0, z, 0.5, 0.3, 22, 8, Color("999999"))
			g.box(x, 22, z, 4, 2.4, 0.6, Color("fffbe0"), MB.LAMP, MB.LAMP)

static func _pracas(w: World, g: MB) -> void:
	# Praça Pedro II: piso, coreto, chafariz e bancos
	var s := _place(w, "pedro2", 34, 26, 8)
	g.at(s.x, 0, s.y)
	g.box(0, 0, 0, 34, 0.14, 26, Color("c9b79c"), MB.PLAIN, MB.SIDEWALK)
	g.cyl(-8, 0, 0, 4.2, 4.2, 0.9, 8, Color("d8d2c4"))
	for i in 8:
		var a := TAU * i / 8.0
		g.cyl(-8 + cos(a) * 3.6, 0.9, sin(a) * 3.6, 0.16, 0.16, 3.2, 8, Color.WHITE)
	g.cyl(-8, 4.1, 0, 4.6, 0.2, 2.2, 8, Color("2e6b4f"))
	g.cyl(8, 0.1, 0, 4.4, 4.4, 0.6, 16, Color("cfc8ba"))
	g.cyl(8, 0.72, 0, 4.0, 4.0, 0.02, 16, Color("3f9ec4"))
	g.cyl(8, 0.7, 0, 0.6, 0.25, 2.4, 10, Color("e8e2d4"))
	g.cyl(8, 3.1, 0, 0.2, 1.2, 0.3, 10, Color("e8e2d4"))
	for x: float in [-14.0, -2.0, 2.0, 14.0]:
		for z: float in [-10.0, 10.0]:
			g.box(x, 0.5, z, 2.2, 0.12, 0.6, Color("8d5a34"))
			g.box(x, 0.62, z - 0.28, 2.2, 0.6, 0.08, Color("8d5a34"))
			g.box(x - 0.9, 0, z, 0.12, 0.5, 0.5, Color("333333"))
			g.box(x + 0.9, 0, z, 0.12, 0.5, 0.5, Color("333333"))
	for x: float in [-16.0, 0.0, 16.0]:
		for z: float in [-12.0, 12.0]:
			w.add_tree(s + Vector2(x, z), 2, 0.9)
	# Potycabana: quadra, pista e quiosques
	s = _place(w, "potycabana", 40, 30, 6)
	g.at(s.x, 0, s.y)
	g.box(0, 0, 0, 40, 0.1, 30, Color("5e9440"), MB.PLAIN, MB.GROUND)
	for i in 40:
		var a := TAU * i / 40.0
		var b := TAU * (i + 1) / 40.0
		g.quad(Vector3(cos(a) * 18, 0.14, sin(a) * 13), Vector3(cos(a) * 15, 0.14, sin(a) * 10.5), Vector3(cos(b) * 15, 0.14, sin(b) * 10.5), Vector3(cos(b) * 18, 0.14, sin(b) * 13), Color("b4523a"), MB.ASPHALT)
	g.box(0, 0.1, 0, 16, 0.08, 9, Color("2f6fb0"))
	g.box(0, 0.19, 0, 0.15, 0.02, 9, Color.WHITE)
	for x: float in [-8.5, 8.5]:
		g.cyl(x, 0, 0, 0.12, 0.12, 3.2, 8, Color("444444"))
		g.box(x, 3.0, 0, 0.1, 1.1, 1.6, Color.WHITE)
	for x: float in [-17.0, 17.0]:
		g.box(x, 0, -12, 4, 2.6, 3, Color("f4d35e"), MB.HOUSE)
		g.hip(x, 2.6, -12, 5, 4, 1.4, Color("8a5a2b"))
		w.add_tree(s + Vector2(x, 12), 2, 1.2)
		w.add_box(s + Vector2(x, -12), 4, 3)

static func _outros(w: World, g: MB) -> void:
	# Encontro dos Rios: mirante e a estátua do Cabeça de Cuia
	var s := _place(w, "encontro", 16, 14, 8)
	g.at(s.x, 0, s.y)
	g.box(0, 0, 0, 16, 0.3, 14, Color("9c7a52"), MB.PLAIN, MB.SIDEWALK)
	g.cyl(0, 0.3, 0, 1.6, 1.3, 1.2, 10, Color("8a8178"))
	g.cyl(0, 1.5, 0, 0.8, 0.5, 2.2, 10, Color("6b4f33"))
	g.cyl(0, 3.7, 0, 0.45, 1.25, 1.0, 12, Color("5b3f28"))
	g.cyl(0, 4.7, 0, 1.25, 0.9, 0.7, 12, Color("5b3f28"))
	for x: float in [-6.0, 6.0]:
		for z: float in [-5.0, 0.0]:
			g.cyl(x, 0, z, 0.18, 0.18, 2.8, 8, Color("7a5a38"))
		g.hip(x, 2.8, -2.5, 4.5, 7, 2.0, Color("a5824a"))
	w.add_box(s, 3, 3)
	# Polo Cerâmico: fornos e potes
	s = _place(w, "poty", 22, 14, 7)
	g.at(s.x, 0, s.y)
	g.box(-4, 0, -2, 11, 3.6, 8, Color("d6a06a"), MB.BRICK)
	g.hip(-4, 3.6, -2, 12, 9, 2, Color("a9512f"))
	for x: float in [4.5, 8.5]:
		g.cyl(x, 0, -3, 1.8, 1.5, 2.2, 12, Color("b4673f"), MB.BRICK)
		g.cyl(x, 2.2, -3, 1.5, 0.3, 1.2, 12, Color("9a5232"))
		g.cyl(x, 3.3, -3, 0.35, 0.3, 1.6, 8, Color("6b4030"))
	for i in 14:
		var x := -9.0 + i * 1.3
		g.cyl(x, 0, 4.4, 0.25, 0.48, 0.45, 9, Color("b5562f"))
		g.cyl(x, 0.45, 4.4, 0.48, 0.2, 0.55, 9, Color("c9673a"))
	w.add_box(s + Vector2(-4, -2), 11, 8)
	# Shoppings, aeroporto, estação, UFPI e Troca-Troca
	for d in [["tshopping", 46.0, 30.0, 10.0, "e7e1d6", "c2185b"], ["riverside", 38.0, 26.0, 11.0, "d7dde2", "1565c0"], ["aero", 56.0, 20.0, 8.0, "eceff1", "00695c"], ["estacao", 26.0, 12.0, 6.0, "e9c46a", "7b3f00"], ["ufpi", 40.0, 16.0, 9.0, "d9cdb8", "1b5e20"], ["troca", 20.0, 12.0, 4.0, "cfc3ad", "ef6c00"]]:
		s = _place(w, d[0], d[1], d[2], d[3])
		g.at(s.x, 0, s.y)
		g.box(0, 0, 0, d[1] - 2, d[3], d[2] - 4, Color(d[4]), MB.APART if d[0] != "troca" else MB.SHOP)
		g.box(0, d[3], 0, d[1] - 1.4, 0.5, d[2] - 3.4, Color("9e9e9e"))
		g.box(0, 0, d[2] / 2 - 1.5, d[1] * 0.35, d[3] * 0.75, 1.2, Color(d[5]))
		g.box(0, 0, d[2] / 2 - 0.85, d[1] * 0.25, 2.6, 0.1, Color("263238"), MB.GLASS)
		w.add_box(s, d[1] - 2, d[2] - 4)
	# Parques
	for id in ["cidadania", "lagoas", "zoo"]:
		var p: Dictionary = Geo.pois[id]
		var c := w.find_spot(p.pos, 30, 24)
		w.reserve(c, 34, 28)
		p.pos = c + Vector2(0, 14)
		_label(w, p.name, _v(c, 9))
		g.at(c.x, 0, c.y)
		g.box(0, 0, 0, 30, 0.1, 24, Color("4f8a38"), MB.PLAIN, MB.GROUND)
		g.box(0, 0.1, 0, 30, 0.04, 2.4, Color("c8b48c"), MB.PLAIN, MB.SIDEWALK)
		g.box(0, 0.1, 0, 2.4, 0.05, 24, Color("c8b48c"), MB.PLAIN, MB.SIDEWALK)
		if id == "lagoas":
			g.cyl(8, 0.1, -6, 6, 6, 0.08, 24, Color("2f7a8c"))
			g.box(8, 0.2, -1, 2, 0.15, 5, Color("8d6e45"))
		for x: float in [-13.0, -7.0, 7.0, 13.0]:
			for z: float in [-10.0, 10.0]:
				w.add_tree(c + Vector2(x, z), absi(int(x)) % 3, 1.1)
