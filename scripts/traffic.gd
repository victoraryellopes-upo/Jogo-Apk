class_name Traffic
extends Node3D
## Grafo viário real, semáforos, trânsito e pedestres (com reaproveitamento de objetos).
var world: World
var nodes: Array = []          # {p, out, adj, light}
var node_hash: Dictionary = {}
var astar := AStar2D.new()
var cars: Array = []
var peds: Array = []
var pool: Array = []
var max_cars := 16
var max_peds := 14
var acc := 0.0
var serial := 0
var light_mats: Array = []
var signal_hash: Dictionary = {}
var poles: Array = []
var on_horn: Callable
var rng := RandomNumberGenerator.new()
var cam: Camera3D          # para saber o que está fora de vista
var frame := 0

class Ped:
	var human: Human
	var pos := Vector2.ZERO
	var h := 0.0
	var state := "walk"
	var from := 0
	var to := 0
	var off := 0.0
	var timer := 0.0
	var speed := 1.35
	var spot := -1
	var wait := 0.0     # tempo acumulado de quem está longe
	var look_at := Vector2.ZERO

const SPOTS := ["pedro2", "potycabana", "troca", "encontro", "lanche_dirceu", "lanche_leste", "lanche_centro", "mercado", "poty", "benedito", "tshopping", "lagoas"]

func setup(w: World) -> void:
	world = w
	var ids: Dictionary = {}
	var id := func(p: Vector2) -> int:
		if not ids.has(p):
			ids[p] = nodes.size()
			nodes.append({"p": p, "out": [], "adj": [], "light": false})
		return ids[p]
	for r in world.roads:
		for i in range(1, r.pts.size()):
			var a: int = id.call(r.pts[i - 1])
			var b: int = id.call(r.pts[i])
			if a == b: continue
			var l: float = nodes[a].p.distance_to(nodes[b].p)
			nodes[a].out.append({"to": b, "len": l, "road": r})
			if not r.oneway: nodes[b].out.append({"to": a, "len": l, "road": r})
			nodes[a].adj.append({"to": b, "len": l, "road": r})
			nodes[b].adj.append({"to": a, "len": l, "road": r})
	for i in nodes.size():
		astar.add_point(i, nodes[i].p)
		world._push(node_hash, Vector2i((nodes[i].p / 100.0).floor()), i)
	for i in nodes.size():
		for e in nodes[i].adj:
			if not astar.are_points_connected(i, e.to): astar.connect_points(i, e.to)
	_build_lights()

## Um semáforo por aproximação que chega ao cruzamento, na calçada à direita,
## com as lentes viradas para quem vem.
func _build_lights() -> void:
	var pole := MB.new()
	var lens: Array = []
	var colors := [Color("ff2a20"), Color("ffc400"), Color("00e05a")]
	for g in 2:
		for c in 3:
			var m := StandardMaterial3D.new()
			m.albedo_color = colors[c]
			m.emission = colors[c]
			m.emission_energy_multiplier = 2.2
			light_mats.append(m)
			lens.append(MB.new())
	var dark := Color("26292d")
	for j: Dictionary in world.roadnet.junctions:
		if not j.signal: continue
		for arm: Dictionary in j.arms:
			if not arm.inc: continue
			var d: Vector2 = arm.dir
			var right := Vector2(d.y, -d.x)
			var spot := Vector2.INF
			for back: float in [4.4, 3.4, 5.6, 7.0]:
				for off: float in [0.6, 1.1, 1.7]:
					var p: Vector2 = arm.pos + d * back + right * (arm.w / 2 + off)
					if spot == Vector2.INF and world.road_gap(p) >= 0.4 and world.collide(p, 0.3) == Vector2.ZERO and not poles.any(func(q): return q.distance_to(p) < 3.0):
						spot = p
			if spot == Vector2.INF: continue
			var group := 0 if absf(d.dot(j.axis)) > 0.7 else 1
			var yaw := atan2(d.x, d.y)
			poles.append(spot)
			var stop: Vector2 = arm.pos + d * 4.0 + (Vector2.ZERO if arm.oneway else right * arm.w / 4)
			world._push(signal_hash, Vector2i((stop / 50.0).floor()), {"stop": stop, "dir": d, "w": arm.w if arm.oneway else arm.w / 2, "group": group})
			pole.at(spot.x, 0, spot.y, yaw)
			pole.cyl(0, 0, 0, 0.12, 0.09, 5.6, 8, Color("3b3f45"))
			# braço sobre a pista (+x local = esquerda de quem chega)
			var over: float = arm.w / 4 + (spot - arm.pos).dot(right) - arm.w / 2 + 0.4
			var side := signf(Vector3(-right.x, 0, -right.y).dot(Basis(Vector3.UP, yaw).x))
			pole.box(side * over / 2, 5.45, 0, over, 0.1, 0.1, Color("3b3f45"))
			for head: Vector2 in [Vector2(0, 3.55), Vector2(side * over, 4.45)]:
				pole.box(head.x, head.y, 0.02, 0.36, 1.02, 0.22, dark)
				for c in 3:
					var y: float = head.y + 0.83 - c * 0.32
					pole.box(head.x, y + 0.13, 0.16, 0.34, 0.04, 0.14, dark)
					pole.disc(head.x, y, 0.133, 0.125, 10, Color("14100e"))
					var m: MB = lens[group * 3 + c]
					m.xf = pole.xf
					m.disc(head.x, y, 0.138, 0.12, 10, colors[c])
	if not pole.is_empty(): pole.instance(world.mat, self, false)
	var off_mat := StandardMaterial3D.new()
	off_mat.albedo_color = Color("2a2220")
	for i in 6:
		if lens[i].is_empty(): continue
		var mi: MeshInstance3D = lens[i].instance(light_mats[i], self, false)
		mi.set_meta("off", off_mat)
		mi.add_to_group("lens%d" % i)
		light_mats[i].set_meta("mesh", mi)

func light_state(time: float, group: int) -> String:
	var t := fmod(time + group * 12.0, 24.0)
	return "g" if t < 9.0 else ("y" if t < 11.0 else "r")

func nodes_near(p: Vector2, r: float) -> Array:
	var out: Array = []
	for i in range(floori((p.x - r) / 100.0), floori((p.x + r) / 100.0) + 1):
		for j in range(floori((p.y - r) / 100.0), floori((p.y + r) / 100.0) + 1):
			for n in node_hash.get(Vector2i(i, j), []):
				if nodes[n].p.distance_to(p) <= r: out.append(n)
	return out

func nearest_node(p: Vector2) -> int:
	return astar.get_closest_point(p)

func route(a: Vector2, b: Vector2) -> PackedVector2Array:
	var path := astar.get_point_path(nearest_node(a), nearest_node(b), true)
	path.insert(0, a)
	path.append(b)
	return path

func density(hour: float) -> float:
	var peak := func(x: float) -> float: return maxf(0.0, 1.0 - absf(hour - x) / 1.6)
	if hour < 5.0 or hour > 23.0: return 0.3
	return minf(1.3, 0.65 + maxf(peak.call(7.3), maxf(peak.call(12.3), peak.call(18.0))) * 0.65) * (0.7 if hour > 20.0 else 1.0)

func pick_edge(node: int, prev: int) -> Dictionary:
	var n: Dictionary = nodes[node]
	var opts: Array = n.out.filter(func(e): return e.to != prev)
	if opts.is_empty(): opts = n.out
	if opts.is_empty(): return {}
	var back: Vector2 = nodes[prev].p if prev >= 0 else n.p
	var inv: Vector2 = (n.p - back).normalized()
	var weights: Array = []
	var total := 0.0
	for e in opts:
		var w := maxf(0.02, pow(inv.dot((nodes[e.to].p - n.p).normalized()) + 1.0, 3)) * (1.5 if e.road.cls == 0 else 1.0)
		weights.append(w)
		total += w
	var r := rng.randf() * total
	for i in opts.size():
		r -= weights[i]
		if r <= 0.0: return opts[i]
	return opts[0]

func lane_point(c: Vehicle) -> Array:
	var a: Vector2 = nodes[c.from].p
	var d: Vector2 = (nodes[c.to].p - a) / c.edge.len
	var r: Dictionary = c.edge.road
	var off: float = r.w * 0.09 + 0.4 if c.spec.moto else r.w * (0.08 if r.oneway else 0.26)
	return [a + d * c.t + Vector2(-d.y, d.x) * off, atan2(d.x, d.y)]

func make_car(type: String, color: String, p: Vector2, h := 0.0) -> Vehicle:
	var c := Vehicle.new()
	add_child(c)
	c.setup(type, color, p, h)
	cars.append(c)
	return c

func remove_car(c: Vehicle) -> void:
	cars.erase(c)
	c.queue_free()

func spawn_car(p: Vector2, minr: float, maxr: float, forced := "") -> Vehicle:
	var cand: Array = nodes_near(p, maxr).filter(func(i): return not nodes[i].out.is_empty() and nodes[i].p.distance_to(p) > minr)
	if cand.is_empty(): return null
	var from: int = cand[rng.randi() % cand.size()]
	var e := pick_edge(from, -1)
	var style: String = Geo.bairro(nodes[from].p).style
	var r := rng.randf()
	var type := forced
	if type == "":
		type = "hatch" if r < 0.22 else "sedan" if r < 0.33 else "suv" if r < 0.39 else "picape" if r < 0.44 else "moto" if r < (0.66 if style in ["centro", "leste"] else 0.72) else "mototaxi" if r < 0.79 else "onibus" if r < 0.87 else "taxi" if r < 0.93 else "caminhao"
	var t: float = rng.randf() * e.len
	var at: Vector2 = nodes[from].p.lerp(nodes[e.to].p, t / e.len)
	for o in cars:
		if o.pos.distance_to(at) < 12.0: return null
	serial += 1
	var c := make_car(type, Vehicle.paint_for(type, serial), at)
	c.from = from
	c.to = e.to
	c.edge = e
	c.t = t
	var lp := lane_point(c)
	c.pos = lp[0]
	c.h = lp[1]
	c.ai = "traffic"
	c.speed = 6.0
	if c.spec.moto:
		var l := Human.random_look(rng.randi() % 24)
		l["cap"] = "f9a825" if type == "mototaxi" else "222222"
		if type == "mototaxi": l["shirt"] = "f9a825"
		c.set_driver(l)
	c.sync(0.0, 0.0)
	return c

func add_ped(p: Vector2, state := "stand") -> Ped:
	var ped: Ped
	if pool.is_empty():
		ped = Ped.new()
		ped.human = Human.new().setup(Human.random_look(rng.randi() % 24))
		add_child(ped.human)
	else:
		ped = pool.pop_back()
		ped.human.visible = true
		ped.human.set_active(true)
	ped.pos = p
	ped.state = state
	ped.h = rng.randf() * TAU
	ped.timer = 0.0
	ped.spot = -1
	ped.from = 0
	ped.to = 0
	ped.off = 0.0
	ped.speed = rng.randf_range(1.1, 1.7)
	ped.human.position = Vector3(p.x, 0, p.y)
	peds.append(ped)
	return ped

func remove_ped(p: Ped) -> void:
	peds.erase(p)
	p.human.visible = false
	p.human.set_active(false)
	p.wait = 0.0
	pool.append(p)

func _spawn_walker(player: Vector2, minr: float) -> void:
	var cand: Array = nodes_near(player, 80.0).filter(func(i): return nodes[i].p.distance_to(player) > minr and not nodes[i].adj.is_empty())
	if cand.is_empty(): return
	var from: int = cand[rng.randi() % cand.size()]
	var e: Dictionary = nodes[from].adj[rng.randi() % nodes[from].adj.size()]
	var off: float = (e.road.w / 2 + 1.1) * (1.0 if rng.randf() < 0.5 else -1.0)
	var d: Vector2 = (nodes[e.to].p - nodes[from].p) / e.len
	var p := add_ped(nodes[from].p.lerp(nodes[e.to].p, rng.randf()) + Vector2(-d.y, d.x) * off, "walk")
	p.from = from
	p.to = e.to
	p.off = off

func scare(at: Vector2, r: float) -> void:
	for p in peds:
		if p.state != "dead" and p.pos.distance_to(at) < r:
			p.state = "flee"
			p.timer = 7.0
			var d: Vector2 = p.pos - at
			p.h = atan2(d.x, d.y) + rng.randf_range(-0.5, 0.5)

## Acidente: quem está por perto para e olha.
func gawk(at: Vector2) -> void:
	for p in peds:
		var d: float = p.pos.distance_to(at)
		if (p.state == "walk" or p.state == "stand") and d < 25.0 and d > 3.0 and world.road_gap(p.pos) > 0.3:
			p.state = "gawk"
			p.timer = rng.randf_range(4, 8)
			p.look_at = at

func update(dt: float, time: float, hour: float, player: Vector2, player_car: Vehicle, rain: float) -> void:
	var dens := density(hour)
	for g in 2:
		var on: int = {"r": 0, "y": 1, "g": 2}[light_state(time, g)]
		for c in 3:
			var m: StandardMaterial3D = light_mats[g * 3 + c]
			m.emission_enabled = c == on
			m.albedo_color = m.emission if c == on else Color(m.emission, 1.0).darkened(0.8)
	acc += dt
	if acc > 0.3:
		acc = 0.0
		var n := cars.filter(func(c): return c.ai == "traffic").size()
		if n < max_cars * dens: spawn_car(player, 30.0 if n < 6 else 110.0, 230.0)
		var walkers := peds.filter(func(p): return p.spot < 0).size()
		if walkers < max_peds * minf(1.0, dens) * (0.4 if rain > 0.3 else 1.0): _spawn_walker(player, 10.0 if walkers < 6 else 40.0)
		for s in SPOTS.size():
			var sp: Vector2 = Geo.pois[SPOTS[s]].pos
			if sp.distance_to(player) < 70.0 and hour > 6.0 and hour < 23.0 and not peds.any(func(p): return p.spot == s):
				for i in mini(4, max_peds / 3):
					var q := sp + Vector2.from_angle(TAU * (i / 2) / 3.0 + s) * 4.0 + Vector2((i % 2) * 1.1, 0)
					if not world.blocked(q) and world.road_gap(q) > 0.8:
						var p := add_ped(q, "talk")
						p.spot = s
						p.h = PI / 2 if i % 2 == 0 else -PI / 2
		for p in peds.duplicate():
			if p.pos.distance_to(player) > 115.0 or (p.state == "dead" and p.timer < 0.0): remove_ped(p)
		for c in cars.duplicate():
			var d: float = c.pos.distance_to(player)
			if not c.keep and not c.owned and c != player_car and (d > 270.0 or (c.stuck > 14.0 and d > 60.0)): remove_car(c)
	frame += 1
	# longe do jogador a lógica roda menos vezes, com o tempo acumulado; missão, dono e polícia sempre em dia
	for i in cars.size():
		var c: Vehicle = cars[i]
		if c == player_car: continue
		var d: float = c.pos.distance_squared_to(player)
		var every := 1
		if not c.keep and not c.owned and c.ai == "traffic": every = 6 if d > 160.0 * 160.0 else (3 if d > 90.0 * 90.0 else 1)
		elif c.ai == "parked" and c.speed == 0.0 and d > 60.0 * 60.0: every = 30
		c.wait += dt
		if (frame + i) % every != 0: continue
		var step := minf(c.wait, 0.25)
		c.wait = 0.0
		_drive(c, step, time, player, player_car, rain)
	for i in peds.size():
		var p: Ped = peds[i]
		var d := p.pos.distance_squared_to(player)
		p.wait += dt
		if d > 45.0 * 45.0 and (frame + i) % (8 if d > 80.0 * 80.0 else 4) != 0: continue
		var step := minf(p.wait, 0.3)
		p.wait = 0.0
		_walk(p, step, player)
	_animate(dt)

## Animação conforme distância e campo de visão.
func _animate(dt: float) -> void:
	var from := Vector2.ZERO
	var fwd := Vector2.ZERO
	if cam:
		from = Vector2(cam.global_position.x, cam.global_position.z)
		var f := -cam.global_basis.z
		fwd = Vector2(f.x, f.z).normalized()
	for p in peds:
		var to: Vector2 = p.pos - from
		var d: float = to.length()
		var seen: bool = cam == null or d < 6.0 or to.dot(fwd) > d * 0.35
		p.human.animate(dt, -1.0 if not seen else (0.0 if d < 14.0 else (0.05 if d < 28.0 else 0.11)))

func _drive(c: Vehicle, dt: float, time: float, player: Vector2, player_car: Vehicle, rain: float) -> void:
	c.honk -= dt
	var steer := 0.0
	if c.ai == "traffic" and not c.edge.is_empty():
		var e: Dictionary = c.edge
		var target: float = (14.0 if e.road.cls == 0 else 11.5 if e.road.cls == 1 else 8.5) * (1.18 if c.spec.moto else 1.0)
		if c.type in ["onibus", "caminhao"]: target *= 0.75
		if rain > 0.3: target *= 0.75
		var f := Vector2(sin(c.h), cos(c.h))
		# semáforo: parar na linha de retenção
		var cell := Vector2i((c.pos / 50.0).floor())
		for x in range(-1, 2):
			for y in range(-1, 2):
				for sg: Dictionary in signal_hash.get(cell + Vector2i(x, y), []):
					if f.dot(-sg.dir) < 0.75: continue
					var rel: Vector2 = sg.stop - c.pos
					var ahead: float = rel.dot(f) - c.spec.len / 2
					if ahead < -0.8 or ahead > 20.0 or absf(rel.cross(f)) > sg.w / 2 + 0.6: continue
					var st := light_state(time, sg.group)
					if st == "r" or (st == "y" and ahead > 6.0): target = minf(target, maxf(0.0, (ahead - 0.4) * 1.2))
		# lombada: passar devagar
		for bp: Array in world.roadnet.bumps.get(Vector2i((c.pos / World.CH).floor()), []):
			var rel: Vector2 = bp[0] - c.pos
			if rel.dot(f) > 0.0 and rel.dot(f) < 11.0 and absf(rel.cross(f)) < bp[2] / 2: target = minf(target, 4.0)
		var look: float = 4.0 + c.speed * 0.9 + c.spec.len / 2
		for o in cars:
			if o == c: continue
			var d: Vector2 = o.pos - c.pos
			var ahead := d.dot(f)
			if ahead <= 0.0 or ahead > look + o.spec.len / 2 or absf(d.cross(f)) > (0.9 if c.spec.moto else 1.7): continue
			if cos(o.h - c.h) < -0.3 and o.speed == 0.0: continue
			if c.stuck > 6.0 and cos(o.h - c.h) < 0.6: continue
			target = minf(target, maxf(0.0, (ahead - o.spec.len / 2 - c.spec.len / 2 - 1.2) * 1.3))
		var human := false
		for p in peds:
			var d: Vector2 = p.pos - c.pos
			if p.state != "dead" and d.dot(f) > 0.0 and d.dot(f) < look and absf(d.cross(f)) < 1.4: human = true
		if player_car == null:
			var d := player - c.pos
			if d.dot(f) > 0.0 and d.dot(f) < look and absf(d.cross(f)) < 1.5: human = true
		if human:
			target = 0.0
			if c.honk <= 0.0 and c.speed > 1.0:
				c.honk = 3.0
				on_horn.call(c.pos)
		c.speed = maxf(0.0, c.speed + clampf(target - c.speed, -22.0 * dt, c.spec.acc * 0.5 * dt))
		c.stuck = c.stuck + dt if c.speed < 0.3 else 0.0
		if c.stuck > 5.0 and c.honk <= 0.0 and rng.randf() < 0.01:
			c.honk = 4.0
			on_horn.call(c.pos)
		c.t += c.speed * dt
		while c.t > c.edge.len:
			c.t -= c.edge.len
			var prev := c.from
			c.from = c.to
			var next := pick_edge(c.from, prev)
			if next.is_empty(): next = {"to": prev, "len": c.edge.len, "road": c.edge.road}
			c.edge = next
			c.to = next.to
		var lp := lane_point(c)
		c.pos = c.pos.lerp(lp[0], minf(1.0, dt * 7.0))
		var diff := angle_difference(c.h, lp[1])
		steer = clampf(-diff * 2.0, -1.0, 1.0)
		c.h += diff * minf(1.0, dt * 6.0)
	elif c.ai == "chase":
		var d := c.pos.distance_to(player)
		var tg := player
		if d > 45.0:
			if c.to < 0: c.to = nearest_node(c.pos)
			if nodes[c.to].p.distance_to(c.pos) < 7.0:
				var best := c.to
				var bd := 1e9
				for e in nodes[c.to].adj:
					var score: float = nodes[e.to].p.distance_to(player) + (60.0 if e.to == c.from else 0.0) + rng.randf() * 8.0
					if score < bd:
						bd = score
						best = e.to
				c.from = c.to
				c.to = best
			tg = nodes[c.to].p
		var dir := tg - c.pos
		var diff := angle_difference(c.h, atan2(dir.x, dir.y))
		var want := 0.0 if d < 7.0 or c.hp <= 0.0 else (8.0 if absf(diff) > 0.8 else 23.0)
		c.speed += clampf(want - c.speed, -24.0 * dt, 10.0 * dt)
		c.h += clampf(diff, -3.0 * dt, 3.0 * dt)
		steer = clampf(-diff * 2.0, -1.0, 1.0)
		c.pos += Vector2(sin(c.h), cos(c.h)) * c.speed * dt
		var fix := world.collide(c.pos, 1.1)
		if fix != Vector2.ZERO:
			c.pos += fix
			c.speed *= 0.9
			c.stuck += dt
			if c.stuck > 3.0:
				c.pos = nodes[nearest_node(c.pos)].p
				c.stuck = 0.0
	elif c.ai == "parked":
		c.speed = 0.0
	c.sync(dt, steer)

func _walk(p: Ped, dt: float, player: Vector2) -> void:
	var h := p.human
	var v := 0.0
	match p.state:
		"walk":
			var a: Vector2 = nodes[p.from].p
			var b: Vector2 = nodes[p.to].p
			var d := (b - a).normalized()
			var tg := b + Vector2(-d.y, d.x) * p.off
			if p.pos.distance_to(tg) < 1.5:
				var opts: Array = nodes[p.to].adj.filter(func(e): return e.to != p.from)
				if opts.is_empty(): opts = nodes[p.to].adj
				var e: Dictionary = opts[rng.randi() % opts.size()]
				p.from = p.to
				p.to = e.to
				# de vez em quando atravessa a rua
				p.off = signf(p.off) * (e.road.w / 2 + 1.1) * (-1.0 if rng.randf() < 0.2 else 1.0)
			else:
				var dir := tg - p.pos
				p.h = atan2(dir.x, dir.y)
				v = p.speed
				if rng.randf() < dt * 0.012 and world.road_gap(p.pos) > 0.3:
					p.state = "stand"
					p.timer = rng.randf_range(3, 9)
		"flee":
			v = 5.6
			p.timer -= dt
			if p.timer < 0.0: p.state = "stand"
		"stand", "gawk":
			if p.state == "gawk":
				var dir := p.look_at - p.pos
				p.h = atan2(dir.x, dir.y)
			p.timer -= dt
			if p.timer < 0.0:
				p.state = "walk" if p.to != p.from else "talk"
		"dead":
			p.timer -= dt
	if v > 0.0:
		p.pos += Vector2(sin(p.h), cos(p.h)) * v * dt
		var fix := world.collide(p.pos, 0.35)
		p.pos += fix
		if fix != Vector2.ZERO and p.state == "flee": p.h += 1.7
	var d := p.pos.distance_to(player)
	h.visible = d < 90.0
	h.set_active(d < 55.0)
	h.position = Vector3(p.pos.x, 0, p.pos.y)
	h.rotation.y = lerp_angle(h.rotation.y, p.h, minf(1.0, dt * 10.0))
	if d < 55.0:
		if p.state == "dead": h.play("Death01")
		elif p.state == "talk" or p.state == "gawk": h.play("Idle_Talking")
		else: h.locomotion(v)
