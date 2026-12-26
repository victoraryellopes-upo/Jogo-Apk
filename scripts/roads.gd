class_name Roads
extends RefCounted
## Malha viária: emenda cruzamentos, detecta interseções e gera asfalto, sarjeta,
## meio-fio, calçada, pintura e mobiliário sem que nada invada a pista.

const CELL := 1.25          # resolução do contorno (m)
const WALK := 2.3           # largura da calçada
const Y_ROAD := 0.02
const Y_WALK := 0.10
const WHITE := Color("e4e4dc")
const YELLOW := Color("e3ab12")

var world: World
var junctions: Array = []    # {p, r, arms, signal, axis, major}
var jhash: Dictionary = {}
var seg_hash: Dictionary = {} # Vector2i(bloco) -> [[road, i]]
var bumps: Dictionary = {}    # lombadas: Vector2i(bloco 50 m) -> [[pos, dir, w]]
var signs: Dictionary = {}    # bloco -> [[pos, yaw, tipo, texto]]
var stats := {"cruzamentos": 0, "emendas": 0}

func _init(w: World) -> void:
	world = w

# ── 1. topologia ──
## Insere vértices onde as vias se cruzam e emenda pontas que quase se tocam.
func stitch(lines: Array, halves: Array) -> void:
	var canon: Dictionary = {}
	var snap := func(p: Vector2) -> Vector2:
		var k := Vector2i((p / 2.0).floor())
		for x in range(-1, 2):
			for y in range(-1, 2):
				for q: Vector2 in canon.get(k + Vector2i(x, y), []):
					if q.distance_to(p) < 1.6: return q
		if not canon.has(k): canon[k] = []
		canon[k].append(p)
		return p
	for li in lines.size():
		var pts: PackedVector2Array = lines[li]
		for i in pts.size():
			pts[i] = snap.call(pts[i])
		lines[li] = pts
	var grid: Dictionary = {}
	for li in lines.size():
		var pts: PackedVector2Array = lines[li]
		for i in range(1, pts.size()):
			var lo := ((pts[i - 1].min(pts[i]) - Vector2(12, 12)) / 60.0).floor()
			var hi := ((pts[i - 1].max(pts[i]) + Vector2(12, 12)) / 60.0).floor()
			for x in range(int(lo.x), int(hi.x) + 1):
				for y in range(int(lo.y), int(hi.y) + 1):
					var k := Vector2i(x, y)
					if not grid.has(k): grid[k] = []
					grid[k].append([li, i])
	var ins: Dictionary = {}
	var add := func(li: int, i: int, p: Vector2) -> void:
		var pts: PackedVector2Array = lines[li]
		if p == pts[i - 1] or p == pts[i]: return
		var k := Vector2i(li, i)
		if not ins.has(k): ins[k] = []
		if not ins[k].has(p):
			ins[k].append(p)
			stats.cruzamentos += 1
	# cruzamentos sem vértice comum
	var done: Dictionary = {}
	for cell in grid:
		var list: Array = grid[cell]
		for a in list.size():
			for b in range(a + 1, list.size()):
				var s: Array = list[a]
				var t: Array = list[b]
				if s[0] == t[0] and absi(s[1] - t[1]) < 2: continue
				var key := [s, t]
				if done.has(key): continue
				done[key] = true
				var p1: Vector2 = lines[s[0]][s[1] - 1]
				var p2: Vector2 = lines[s[0]][s[1]]
				var q1: Vector2 = lines[t[0]][t[1] - 1]
				var q2: Vector2 = lines[t[0]][t[1]]
				var x: Variant = Geometry2D.segment_intersects_segment(p1, p2, q1, q2)
				if x == null: continue
				var p: Vector2 = snap.call(x)
				add.call(s[0], s[1], p)
				add.call(t[0], t[1], p)
	# pontas soltas quase encostadas em outra via
	for li in lines.size():
		var pts: PackedVector2Array = lines[li]
		for end: int in [0, pts.size() - 1]:
			var p: Vector2 = pts[end]
			var best := 1e9
			var hit: Array = []
			for s: Array in grid.get(Vector2i((p / 60.0).floor()), []):
				if s[0] == li: continue
				var q := Geometry2D.get_closest_point_to_segment(p, lines[s[0]][s[1] - 1], lines[s[0]][s[1]])
				var d := p.distance_to(q)
				if d < best:
					best = d
					hit = [s, q]
			if hit.is_empty() or best < 0.01 or best > halves[hit[0][0]] + 6.0: continue
			var q: Vector2 = snap.call(hit[1])
			stats.emendas += 1
			add.call(hit[0][0], hit[0][1], q)
			if not ins.has(Vector2i(li, -end - 1)): ins[Vector2i(li, -end - 1)] = [q]
	for li in lines.size():
		var pts: PackedVector2Array = lines[li]
		var out := PackedVector2Array()
		var n := pts.size()
		if ins.has(Vector2i(li, -1)): out.append(ins[Vector2i(li, -1)][0])
		out.append(pts[0])
		for i in range(1, n):
			var extra: Array = ins.get(Vector2i(li, i), [])
			var a := pts[i - 1]
			extra.sort_custom(func(u, v): return a.distance_squared_to(u) < a.distance_squared_to(v))
			for e: Vector2 in extra:
				if e != out[out.size() - 1]: out.append(e)
			if pts[i] != out[out.size() - 1]: out.append(pts[i])
		if ins.has(Vector2i(li, -(n - 1) - 1)) and n > 1:
			var t: Vector2 = ins[Vector2i(li, -(n - 1) - 1)][0]
			if t != out[out.size() - 1]: out.append(t)
		lines[li] = out

## Cadastra segmentos e agrupa os nós de 3+ ramos em cruzamentos.
func build() -> void:
	var deg: Dictionary = {}
	for road in world.roads:
		var pts: PackedVector2Array = road.pts
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var b := pts[i]
			var pad: float = road.w / 2 + 8.0
			var lo := ((a.min(b) - Vector2(pad, pad)) / World.CH).floor()
			var hi := ((a.max(b) + Vector2(pad, pad)) / World.CH).floor()
			for x in range(int(lo.x), int(hi.x) + 1):
				for y in range(int(lo.y), int(hi.y) + 1):
					world._push(seg_hash, Vector2i(x, y), [road, i])
			for p: Vector2 in [a, b]:
				deg[p] = deg.get(p, 0) + 1
	var seeds: Array = deg.keys().filter(func(p): return deg[p] >= 3)
	var used: Dictionary = {}
	var shash: Dictionary = {}
	for p: Vector2 in seeds:
		world._push(shash, Vector2i((p / 14.0).floor()), p)
	for p: Vector2 in seeds:
		if used.has(p): continue
		used[p] = true
		var group: Array = [p]
		var k := 0
		while k < group.size():
			var c := Vector2i((group[k] / 14.0).floor())
			for x in range(-1, 2):
				for y in range(-1, 2):
					for q: Vector2 in shash.get(c + Vector2i(x, y), []):
						if not used.has(q) and q.distance_to(group[k]) < 13.0 and q.distance_to(p) < 24.0:
							used[q] = true
							group.append(q)
			k += 1
		_junction(group)
	# semáforos: cruzamentos de vias importantes, afastados entre si
	var lights: Array = []
	junctions.sort_custom(func(a, b): return a.score > b.score)
	for j: Dictionary in junctions:
		if not j.crossing or j.major < 2 or lights.any(func(p): return p.distance_to(j.p) < 75.0): continue
		if not j.arms.any(func(a): return a.inc and absf(a.dir.dot(j.axis)) <= 0.7): continue
		j.signal = true
		lights.append(j.p)

func _junction(group: Array) -> void:
	var c := Vector2.ZERO
	for p: Vector2 in group: c += p
	c /= group.size()
	var near: Array = []
	for s: Array in seg_hash.get(Vector2i((c / World.CH).floor()), []):
		if World.seg_dist(c, s[0].pts[s[1] - 1], s[0].pts[s[1]]) < 45.0: near.append(s)
	var r := 0.0
	var half := 0.0
	for p: Vector2 in group:
		var widths: Array = []
		for s: Array in near:
			if s[0].pts[s[1] - 1] == p or s[0].pts[s[1]] == p: widths.append(s[0].w / 2)
		widths.sort()
		var w: float = widths[widths.size() - 1] if not widths.is_empty() else 4.0
		half = maxf(half, w)
		r = maxf(r, p.distance_to(c) + w)
	r += 1.2
	var arms: Array = []
	for s: Array in near:
		var road: Dictionary = s[0]
		var a: Vector2 = road.pts[s[1] - 1]
		var b: Vector2 = road.pts[s[1]]
		var ina := a.distance_to(c) <= r
		var inb := b.distance_to(c) <= r
		if ina == inb: continue
		var from := a if ina else b
		var to := b if ina else a
		var t := Geometry2D.segment_intersects_circle(from, to, c, r)
		if t < 0.0: t = Geometry2D.segment_intersects_circle(to, from, c, r)
		if t < 0.0: continue
		var pos := from.lerp(to, t)
		var dir := (to - from).normalized()
		if dir.dot(pos - c) < 0.1: continue
		# mão única: chega ao cruzamento quando o sentido aponta para dentro
		var inc: bool = not road.oneway or inb
		if arms.any(func(o): return o.pos.distance_to(pos) < 3.5 and o.dir.dot(dir) > 0.9): continue
		arms.append({"pos": pos, "dir": dir, "w": road.w, "cls": road.cls, "inc": inc, "oneway": road.oneway, "name": road.name})
	if arms.size() < 3: return
	arms.sort_custom(func(a, b): return a.w > b.w)
	var axis: Vector2 = arms[0].dir
	var crossing: bool = arms.any(func(a): return absf(a.dir.dot(axis)) < 0.7)
	var major: int = arms.filter(func(a): return a.cls <= 1).size()
	var cross_major: bool = arms.any(func(a): return a.cls <= 1 and absf(a.dir.dot(axis)) < 0.7)
	var j := {"p": c, "r": r, "arms": arms, "signal": false, "axis": axis, "major": major if cross_major else mini(major, 1), "crossing": crossing, "score": major * 10 + arms.size()}
	junctions.append(j)
	var lo := ((c - Vector2(r + 8, r + 8)) / 50.0).floor()
	var hi := ((c + Vector2(r + 8, r + 8)) / 50.0).floor()
	for x in range(int(lo.x), int(hi.x) + 1):
		for y in range(int(lo.y), int(hi.y) + 1):
			world._push(jhash, Vector2i(x, y), j)

## Está dentro (ou a menos de `pad`) de algum cruzamento?
func in_junction(p: Vector2, pad := 0.0) -> bool:
	for j: Dictionary in jhash.get(Vector2i((p / 50.0).floor()), []):
		if p.distance_to(j.p) < j.r + pad: return true
	return false

# ── 2. geometria por bloco ──
func _clip(poly: PackedVector2Array, val: PackedFloat32Array, limit: float, below: bool) -> Array:
	var op := PackedVector2Array()
	var ov := PackedFloat32Array()
	var n := poly.size()
	for i in n:
		var a := val[i]
		var b := val[(i + 1) % n]
		var ina := a <= limit if below else a >= limit
		var inb := b <= limit if below else b >= limit
		if ina:
			op.append(poly[i])
			ov.append(a)
		if ina != inb:
			op.append(poly[i].lerp(poly[(i + 1) % n], (limit - a) / (b - a)))
			ov.append(limit)
	return [op, ov]

func _flat(g: MB, poly: PackedVector2Array, y: float, col: Color, m: int) -> void:
	for i in range(2, poly.size()):
		var a := Vector3(poly[0].x, y, poly[0].y)
		var b := Vector3(poly[i - 1].x, y, poly[i - 1].y)
		var c := Vector3(poly[i].x, y, poly[i].y)
		if (b - a).cross(c - a).y < 0.0:
			var t := b
			b = c
			c = t
		g.tri(a, b, c, col, m)

## Asfalto, sarjeta, meio-fio e calçada pelo campo de distância das vias do bloco.
func surface(g: MB, k: Vector2i) -> void:
	var segs: Array = seg_hash.get(k, [])
	if segs.is_empty(): return
	var n := int(World.CH / CELL)
	var W := n + 1
	var origin := Vector2(k) * World.CH
	var f := PackedFloat32Array()
	f.resize(W * W)
	f.fill(99.0)
	var f2 := f.duplicate()          # segunda via mais próxima (canteiro central)
	var owner := PackedInt32Array()
	owner.resize(W * W)
	owner.fill(-1)
	var per_road: Dictionary = {}
	for s: Array in segs:
		var id: int = s[0].id
		if not per_road.has(id): per_road[id] = []
		per_road[id].append(s)
	var junc := PackedByteArray()
	junc.resize(W * W)
	for j: Dictionary in junctions_in(origin, World.CH):
		var rr: float = j.r + 5.0
		for y in range(maxi(0, int((j.p.y - rr - origin.y) / CELL)), mini(n, int((j.p.y + rr - origin.y) / CELL) + 1) + 1):
			for x in range(maxi(0, int((j.p.x - rr - origin.x) / CELL)), mini(n, int((j.p.x + rr - origin.x) / CELL) + 1) + 1):
				junc[y * W + x] = 1
	var tmp := PackedFloat32Array()
	tmp.resize(W * W)
	tmp.fill(99.0)
	for id in per_road:
		var touched := PackedInt32Array()
		for s: Array in per_road[id]:
			var a: Vector2 = s[0].pts[s[1] - 1]
			var b: Vector2 = s[0].pts[s[1]]
			var half: float = s[0].w / 2
			var pad := half + WALK + 2.0
			var x0 := maxi(0, int((minf(a.x, b.x) - pad - origin.x) / CELL))
			var x1 := mini(n, int((maxf(a.x, b.x) + pad - origin.x) / CELL) + 1)
			var y0 := maxi(0, int((minf(a.y, b.y) - pad - origin.y) / CELL))
			var y1 := mini(n, int((maxf(a.y, b.y) + pad - origin.y) / CELL) + 1)
			var ab := b - a
			var l2 := maxf(0.01, ab.length_squared())
			for y in range(y0, y1 + 1):
				var py := origin.y + y * CELL
				for x in range(x0, x1 + 1):
					var px := origin.x + x * CELL - a.x
					var t := clampf((px * ab.x + (py - a.y) * ab.y) / l2, 0.0, 1.0)
					var dx := px - ab.x * t
					var dy := py - a.y - ab.y * t
					var d := sqrt(dx * dx + dy * dy) - half
					if d < 4.0:
						var i := y * W + x
						if tmp[i] == 99.0: touched.append(i)
						if d < tmp[i]: tmp[i] = d
		for i in touched:
			var d := tmp[i]
			tmp[i] = 99.0
			var cur := f[i]
			if d < cur:
				f2[i] = cur
				owner[i] = id
			else:
				f2[i] = minf(f2[i], d)
			var m := minf(cur, d)
			if junc[i] == 1 and cur < 90.0:   # raio de curva nos cantos
				var h := maxf(3.0 - absf(cur - d), 0.0) / 3.0
				m -= h * h * 0.75
			f[i] = m
	var asphalt := Color.WHITE
	var gutter := Color("9c9a94")
	var curb := Color("cfccc3")
	var tile := Color("e6e0d6")
	for y in n:
		var run := -1
		for x in n + 1:
			var i := y * W + x
			var full := x < n and f[i] < -0.4 and f[i + 1] < -0.4 and f[i + W] < -0.4 and f[i + W + 1] < -0.4
			if full:
				if run < 0: run = x
				continue
			if run >= 0:
				var p0 := origin + Vector2(run, y) * CELL
				var p1 := origin + Vector2(x, y + 1) * CELL
				_flat(g, PackedVector2Array([p0, Vector2(p1.x, p0.y), p1, Vector2(p0.x, p1.y)]), Y_ROAD, asphalt, MB.ASPHALT)
				run = -1
			if x == n: continue
			var val := PackedFloat32Array([f[i], f[i + 1], f[i + W + 1], f[i + W]])
			var lo := minf(minf(val[0], val[1]), minf(val[2], val[3]))
			if lo > WALK: continue
			var p := origin + Vector2(x, y) * CELL
			var sq := PackedVector2Array([p, p + Vector2(CELL, 0), p + Vector2(CELL, CELL), p + Vector2(0, CELL)])
			var mid := p + Vector2(CELL, CELL) / 2
			var over := world.river_dist(mid) < 6.0
			# pista
			var road := _clip(sq, val, 0.0, true)
			if road[0].size() > 2:
				var inner := _clip(road[0], road[1], -0.4, true)
				if inner[0].size() > 2: _flat(g, inner[0], Y_ROAD, asphalt, MB.ASPHALT)
				var edge := _clip(road[0], road[1], -0.4, false)
				if edge[0].size() > 2: _flat(g, edge[0], Y_ROAD, gutter, MB.CONCRETE)
			# meio-fio
			var out := _clip(sq, val, 0.0, false)
			var op: PackedVector2Array = out[0]
			var ov: PackedFloat32Array = out[1]
			if op.size() < 3: continue
			for e in op.size():
				var e2 := (e + 1) % op.size()
				if ov[e] != 0.0 or ov[e2] != 0.0: continue
				var a := Vector3(op[e].x, Y_ROAD, op[e].y)
				var b := Vector3(op[e2].x, Y_ROAD, op[e2].y)
				var col := YELLOW if in_junction((op[e] + op[e2]) / 2, 4.0) else curb
				var up := Vector3(0, Y_WALK + 0.03 - Y_ROAD, 0)
				g.quad(a, b, b + up, a + up, col, MB.CONCRETE)
			var lip := _clip(op, ov, 0.22, true)
			if lip[0].size() > 2:
				var col := YELLOW if in_junction(mid, 4.0) else curb
				_flat(g, lip[0], Y_WALK + 0.03, col, MB.CONCRETE)
			# calçada (ou canteiro central entre duas pistas)
			var walk := _clip(op, ov, 0.22, false)
			if walk[0].size() < 3: continue
			walk = _clip(walk[0], walk[1], WALK, true)
			if walk[0].size() < 3: continue
			var median := f2[i] < WALK + 0.6 and f[i] > 0.0 and f[i] < WALK
			var style: String = Geo.bairro(mid).style
			if median and not over:
				_flat(g, walk[0], Y_WALK, Color.WHITE, MB.GRASS)
			else:
				_flat(g, walk[0], Y_WALK, tile if style != "sul" and style != "timon" else Color("d2c6b4"), MB.STONE if style == "centro" else MB.SIDEWALK)

func junctions_in(origin: Vector2, size: float) -> Array:
	var seen: Dictionary = {}
	var out: Array = []
	for x in range(floori(origin.x / 50.0), floori((origin.x + size) / 50.0) + 1):
		for y in range(floori(origin.y / 50.0), floori((origin.y + size) / 50.0) + 1):
			for j: Dictionary in jhash.get(Vector2i(x, y), []):
				if not seen.has(j.p):
					seen[j.p] = true
					out.append(j)
	return out

# ── 3. pintura ──
func _paint(g: MB, c: Vector2, dir: Vector2, length: float, width: float, col: Color, y := 0.031) -> void:
	var u := dir * length / 2
	var s := Vector2(-dir.y, dir.x) * width / 2
	_flat(g, PackedVector2Array([c - u - s, c + u - s, c + u + s, c - u + s]), y, col, MB.PAINT)

## Outra via passa por cima deste ponto?
func _other_road(p: Vector2, id: int) -> bool:
	for s: Array in seg_hash.get(Vector2i((p / World.CH).floor()), []):
		if s[0].id != id and World.seg_dist(p, s[0].pts[s[1] - 1], s[0].pts[s[1]]) < s[0].w / 2 - 0.2: return true
	return false

func markings(g: MB, k: Vector2i) -> void:
	for road: Dictionary in world.roads:
		if not road.chunks.has(k): continue
		var pts: PackedVector2Array = road.pts
		var run := 0.0
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var l := a.distance_to(pts[i])
			if l < 0.05: continue
			var u := (pts[i] - a) / l
			var s := Vector2(-u.y, u.x)
			var t := 1.0 - fmod(run, 2.0)
			while t < l:
				var p := a + u * t
				var phase := int(floor((run + t) / 2.0))
				t += 2.0
				if Vector2i((p / World.CH).floor()) != k or in_junction(p, 4.5) or _other_road(p, road.id): continue
				var h: float = road.w / 2
				if not road.oneway:
					if road.cls <= 1:
						_paint(g, p, u, 2.0, 0.12, YELLOW)
						_paint(g, p + s * 0.24, u, 2.0, 0.12, YELLOW)
					elif phase % 3 != 2: _paint(g, p, u, 2.0, 0.14, YELLOW)
				elif phase % 4 < 2 and road.w >= 6.5:
					_paint(g, p, u, 2.0, 0.14, WHITE)
				if road.cls <= 1:
					for side: float in [-1.0, 1.0]:
						_paint(g, p + s * side * (h - 0.6), u, 2.0, 0.12, WHITE)
			run += l
	# faixas de pedestres e linhas de retenção
	for j: Dictionary in junctions_in(Vector2(k) * World.CH, World.CH):
		if Vector2i((j.p / World.CH).floor()) != k or (not j.signal and j.major == 0): continue
		for arm: Dictionary in j.arms:
			var d: Vector2 = arm.dir
			var s := Vector2(-d.y, d.x)
			var h: float = arm.w / 2
			var c: Vector2 = arm.pos + d * 1.8
			var x := -h + 0.75
			while x <= h - 0.7:
				var q: Vector2 = c + s * x
				if not _other_road_dir(q, d): _paint(g, q, d, 2.6, 0.5, WHITE, 0.034)
				x += 1.0
			if arm.inc:
				# metade direita de quem chega
				var right := Vector2(d.y, -d.x)
				var w: float = h - 0.4 if arm.oneway else h / 2 - 0.2
				var mid: Vector2 = arm.pos + d * 4.0 + (Vector2.ZERO if arm.oneway else right * (h / 2))
				if not _other_road_dir(mid, d): _paint(g, mid, s, w * (2.0 if arm.oneway else 2.0), 0.4, WHITE, 0.034)
	for b: Array in bumps.get(k, []):
		var u: Vector2 = b[1]
		var s := Vector2(-u.y, u.x)
		var x: float = -b[2] / 2 + 0.6
		var n := 0
		while x < b[2] / 2 - 0.5:
			var c: Vector2 = b[0] + s * x
			g.at(c.x, 0, c.y, atan2(u.x, u.y))
			g.box(0, 0, 0, 0.55, 0.09, 1.3, YELLOW if n % 2 == 0 else Color("242424"), MB.PAINT, MB.PAINT)
			x += 0.55
			n += 1
		g.at(0, 0, 0)

## Há uma via transversal neste ponto (não paralela ao braço)?
func _other_road_dir(p: Vector2, dir: Vector2) -> bool:
	for s: Array in seg_hash.get(Vector2i((p / World.CH).floor()), []):
		var a: Vector2 = s[0].pts[s[1] - 1]
		var b: Vector2 = s[0].pts[s[1]]
		if absf((b - a).normalized().dot(dir)) < 0.7 and World.seg_dist(p, a, b) < s[0].w / 2: return true
	return false

# ── 4. lombadas, placas e mobiliário urbano ──
func furnish() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for road: Dictionary in world.roads:
		var pts: PackedVector2Array = road.pts
		var run := 0.0
		var next_lamp := 8.0
		var next_tree := 17.0
		var next_stop := rng.randf_range(90, 200)
		var next_speed := rng.randf_range(40, 120)
		var next_bump := rng.randf_range(60, 260)
		var next_box := rng.randf_range(50, 180)
		var side := 1.0
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var l := a.distance_to(pts[i])
			if l < 0.05: continue
			var u := (pts[i] - a) / l
			var sv := Vector2(-u.y, u.x)
			var h: float = road.w / 2
			var yaw := atan2(u.x, u.y)
			while next_lamp < run + l:
				var p := a + u * (next_lamp - run) + sv * (h + 0.65) * side
				if not in_junction(p, 2.0) and world.prop_ok(p, 0.45, 2.0):
					world.add_lamp(p, atan2(-u.y, u.x) + (0.0 if side > 0 else PI))
				side = -side
				next_lamp += 24.0 if road.cls < 2 else 34.0
			while next_tree < run + l:
				var s := 1.0 if rng.randf() < 0.5 else -1.0
				var p := a + u * (next_tree - run) + sv * (h + 1.65) * s
				if not in_junction(p, 6.0) and world.prop_ok(p, 1.3, 3.5):
					world.add_tree(p, rng.randi() % 2, rng.randf_range(0.55, 0.8))
				next_tree += rng.randf_range(14, 30)
			while next_stop < run + l:
				# ponto de ônibus no lado direito do sentido da via
				var p := a + u * (next_stop - run) + sv * (h + 1.65)
				if road.cls <= 1 and not in_junction(p, 9.0) and world.prop_ok(p, 1.1, 3.0) and world.prop_ok(p + u * 1.4, 0.9, 0.5) and world.prop_ok(p - u * 1.4, 0.9, 0.5):
					world.add_prop(p, atan2(u.y, -u.x), "parada")
					var q := p + u * 2.4
					if world.prop_ok(q, 0.8, 0.8): world.add_prop(q, yaw, "lixeira")
					next_stop += rng.randf_range(200, 300)
				else:
					next_stop += 15.0
			while next_speed < run + l:
				var p := a + u * (next_speed - run) + sv * (h + 0.6)
				if road.cls <= 1 and not in_junction(p, 6.0) and world.prop_ok(p, 0.4, 2.0):
					_sign(p, atan2(-u.x, -u.y), "vel", "60" if road.cls == 0 else "40")
				next_speed += rng.randf_range(180, 300)
			while next_bump < run + l:
				var c := a + u * (next_bump - run)
				if road.cls == 2 and not in_junction(c, 14.0) and world.river_dist(c) > 12.0 and not _other_road(c, road.id):
					var list: Array = bumps.get_or_add(Vector2i((c / World.CH).floor()), [])
					list.append([c, u, road.w])
					var p := c - u * 7.0 + sv * (h + 0.6)
					if world.prop_ok(p, 0.4, 1.5): _sign(p, atan2(-u.x, -u.y), "lombada", "")
				next_bump += rng.randf_range(220, 420)
			while next_box < run + l:
				var s := 1.0 if rng.randf() < 0.5 else -1.0
				var p := a + u * (next_box - run) + sv * (h + 1.95) * s
				if not in_junction(p, 4.0) and world.prop_ok(p, 1.6, 2.0):
					world.add_prop(p, yaw, ["lixeira", "caixa", "banco", "orelhao"][rng.randi() % 4])
				next_box += rng.randf_range(70, 160)
			run += l
	# PARE nas vias menores e placas com o nome real das ruas
	for j: Dictionary in junctions:
		var named: Dictionary = {}
		for arm: Dictionary in j.arms:
			var d: Vector2 = arm.dir
			var right := Vector2(d.y, -d.x)
			var p: Vector2 = arm.pos + d * 5.2 + right * (arm.w / 2 + 0.6)
			if not j.signal and arm.inc and arm.cls == 2 and j.major >= 1 and world.prop_ok(p, 0.4, 1.0):
				_sign(p, atan2(d.x, d.y), "pare", "PARE")
			var q: Vector2 = arm.pos + d * 1.0 + right * (arm.w / 2 + 1.5)
			if arm.name != "" and not named.has(arm.name) and named.size() < 2 and world.prop_ok(q, 0.8, 1.0):
				named[arm.name] = true
				_sign(q, atan2(d.x, d.y), "rua", String(arm.name))

func _sign(p: Vector2, yaw: float, kind: String, text: String) -> void:
	var list: Array = signs.get_or_add(Vector2i((p / World.CH).floor()), [])
	list.append([p, yaw, kind, text])
	world.reserve(p, 1.0, 1.0)

func sign_geometry(g: MB, root: Node3D, k: Vector2i) -> void:
	for s: Array in signs.get(k, []):
		var p: Vector2 = s[0]
		var kind: String = s[2]
		g.at(p.x, 0, p.y, s[1])
		g.cyl(0, 0, 0, 0.045, 0.045, 2.5, 6, Color("8b8f93"))
		var text := ""
		var h := 2.55
		match kind:
			"pare":
				g.disc(0, 2.6, 0.06, 0.46, 8, Color("f0f0ec"))
				g.disc(0, 2.6, 0.07, 0.40, 8, Color("c4161c"))
				text = "PARE"
				h = 2.6
			"vel":
				g.disc(0, 2.6, 0.06, 0.40, 16, Color("c4161c"))
				g.disc(0, 2.6, 0.07, 0.31, 16, Color("f4f4f0"))
				text = s[3]
				h = 2.6
			"lombada":
				g.disc(0, 2.6, 0.06, 0.52, 4, Color("161616"))
				g.disc(0, 2.6, 0.07, 0.45, 4, Color("f4c20d"))
				g.box(0, 2.45, 0.085, 0.44, 0.1, 0.01, Color("161616"))
				g.disc(0, 2.53, 0.09, 0.12, 8, Color("161616"))
			"rua":
				text = String(s[3]).to_upper()
				g.box(0, 2.45, 0.06, clampf(text.length() * 0.085, 0.8, 2.6), 0.3, 0.04, Color("123f8f"))
				h = 2.6
		g.at(0, 0, 0)
		if text == "": continue
		var lb := Label3D.new()
		lb.text = text
		lb.shaded = false
		lb.double_sided = false
		lb.font_size = 48
		lb.outline_size = 0
		lb.modulate = Color("141414") if kind == "vel" else Color.WHITE
		lb.pixel_size = 0.0050 if kind != "rua" else minf(0.0036, 2.4 / maxf(1.0, text.length() * 30.0))
		var f := Vector3(sin(s[1]), 0, cos(s[1]))
		lb.position = Vector3(p.x, h, p.y) + f * 0.095
		lb.rotation.y = s[1]
		lb.visibility_range_end = 45.0
		root.add_child(lb)
