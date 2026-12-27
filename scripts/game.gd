class_name Game
extends Node3D
## Regras: jogador, direção, câmera, combate, polícia, missões, economia, clima e salvamento.
signal toast(text: String)

const SAVE_PATH := "user://save.json"
const QUALITY := [
	{"name": "Baixa", "view": 260.0, "cars": 9, "peds": 8, "shadow": 0.0, "scale": 0.7, "min_scale": 0.5, "msaa": false},
	{"name": "Média", "view": 340.0, "cars": 14, "peds": 12, "shadow": 45.0, "scale": 0.85, "min_scale": 0.6, "msaa": false},
	{"name": "Alta", "view": 520.0, "cars": 24, "peds": 22, "shadow": 80.0, "scale": 1.0, "min_scale": 0.75, "msaa": true},
]

var world: World
var traffic: Traffic
var sfx: Sfx
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var rain_fx: CPUParticles3D

var s: Dictionary
var input := {"move": Vector2.ZERO, "gas": false, "brake": false, "hand": false, "fire": false, "run": false}
var quality := 1
var sensitivity := 1.0
var auto_res := true     # baixa a resolução 3D quando o aparelho não acompanha
var fps_cap := 60
var res_scale := 0.85
var res_t := 0.0
var paused := false

var pos := Vector2.ZERO
var height := 0.0
var heading := PI
var jump_v := 0.0
var car: Vehicle = null
var human: Human
var safe := Vector2.ZERO
var cam_yaw := 0.0
var cam_pitch := 0.3
var cam_idle := 9.0

var menu: Dictionary = {}
var dialog: Array = []
var choice: Array = []
var dialog_done: Callable

var step := -1
var steps: Array = []
var timer := -1.0
var mission_car: Vehicle = null
var armed_start := true
var job: Dictionary = {}
var conquering := ""

var heat := 0.0
var stars := 0
var evade := 0.0
var bust := 0.0
var cops: Array = []
var fighters: Array = []
var attack_cd := 0.0
var weapon := "punho"
var punch_t := 0.0
var aim_t := 0.0
var hurt_t := 0.0
var on_mirante := false
var tracers: Array = []
var crash_cd := 0.0

var waypoint = null
var gps := PackedVector2Array()
var gps_mesh: MeshInstance3D
var gps_t := 0.0
var marker: Node3D
var giver_marker: Node3D
var time := 0.0
var rain := 0.0
var rain_target := 0.0
var weather_t := 120.0
var save_t := 0.0
var step_t := 0.0

class Fighter:
	var pos := Vector2.ZERO
	var h := 0.0
	var hp := 60.0
	var armed := false
	var kind := "gang"
	var human: Human
	var cd := 1.0
	var dead := 0.0
	var territory := ""
	var mission := false
	var hostile := false

static func default_save() -> Dictionary:
	var home: Vector2 = Geo.pois["casa"].pos
	return {"money": 120, "health": 100.0, "x": home.x, "z": home.y, "hour": 8.0, "ammo": {"pistola": 0, "smg": 0}, "guns": [], "food": 1,
		"outfit": {"skin": "b97a56", "shirt": "1565c0", "pants": "263e66", "hair": "1a120c", "shoes": "eeeeee"},
		"owned": [], "garage": [], "mission": 0, "choice": "", "rep": 0, "territories": [], "day": 1}

static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func load_save() -> Dictionary:
	var d := default_save()
	if FileAccess.file_exists(SAVE_PATH):
		var j = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
		if j is Dictionary:
			d.merge(j, true)
			for k in ["money", "food", "mission", "rep", "day"]: d[k] = int(d[k])
			for k in d.ammo: d.ammo[k] = int(d.ammo[k])
	return d

func persist() -> void:
	s.x = safe.x
	s.z = safe.y
	var f := FileAccess.open(SAVE_PATH + ".tmp", FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify(s))
	f.close()
	DirAccess.rename_absolute(SAVE_PATH + ".tmp", SAVE_PATH)

func start(fresh: bool, q: int) -> void:
	quality = q
	world = World.new()
	world.view_dist = QUALITY[q].view
	add_child(world)
	s = default_save() if fresh else load_save()
	traffic = Traffic.new()
	add_child(traffic)
	traffic.setup(world)
	traffic.on_horn = func(at: Vector2): sfx.play("horn", clampf(1.0 - at.distance_to(pos) / 60.0, 0.0, 0.6))
	sfx = Sfx.new()
	add_child(sfx)
	_environment()
	Human.prewarm()
	Vehicle.prewarm()
	human = Human.new().setup(s.outfit)
	add_child(human)
	pos = Vector2(s.x, s.z)
	safe = pos
	cam = Camera3D.new()
	cam.fov = 65
	cam.near = 0.3
	cam.far = 2500
	add_child(cam)
	cam.make_current()
	traffic.cam = cam
	marker = _marker(Color(1, 0.84, 0, 0.45))
	giver_marker = _marker(Color(0.16, 0.71, 0.96, 0.45))
	gps_mesh = MeshInstance3D.new()
	add_child(gps_mesh)
	_parked()
	set_quality(q)
	cam.position = Vector3(pos.x, 4, pos.y + 6)
	world.stream(pos, 99)

func set_quality(q: int) -> void:
	quality = q
	var c: Dictionary = QUALITY[q]
	world.view_dist = c.view
	traffic.max_cars = c.cars
	traffic.max_peds = c.peds
	sun.shadow_enabled = c.shadow > 0.0
	sun.directional_shadow_max_distance = maxf(c.shadow, 1.0)
	res_scale = c.scale
	get_viewport().scaling_3d_scale = c.scale
	get_viewport().msaa_3d = Viewport.MSAA_2X if c.msaa else Viewport.MSAA_DISABLED
	get_viewport().use_occlusion_culling = true
	get_viewport().mesh_lod_threshold = 4.0 if q == 0 else 2.0

func _environment() -> void:
	sun = DirectionalLight3D.new()
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL # uma passada de sombra, não quatro
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.5
	add_child(sun)
	env = Environment.new()
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 8.0
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	rain_fx = CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.02, 0.7)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.75, 0.83, 0.92, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	q.material = m
	rain_fx.mesh = q
	rain_fx.amount = 500
	rain_fx.lifetime = 0.8
	rain_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain_fx.emission_box_extents = Vector3(22, 1, 22)
	rain_fx.direction = Vector3.DOWN
	rain_fx.spread = 2.0
	rain_fx.initial_velocity_min = 20
	rain_fx.initial_velocity_max = 26
	rain_fx.emitting = false
	add_child(rain_fx)

func _marker(color: Color) -> Node3D:
	var root := Node3D.new()
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	for d in [[2.2, 2.4, 1.2], [0.22, 60.0, 30.0]]:
		var c := CylinderMesh.new()
		c.top_radius = d[0]
		c.bottom_radius = d[0]
		c.height = d[1]
		c.cap_top = false
		c.cap_bottom = false
		c.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.position.y = d[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	add_child(root)
	return root

func curb_spot(p: Vector2) -> Array:
	var n: Dictionary = traffic.nodes[traffic.nearest_node(p)]
	var e: Dictionary = n.adj[0]
	var d: Vector2 = (traffic.nodes[e.to].p - n.p) / e.len
	var at: Vector2 = n.p + d * minf(e.len / 2, 6.0) + Vector2(-d.y, d.x) * (e.road.w / 2 - 0.9)
	return [at, atan2(d.x, d.y)]

func _add_car(type: String, color: String, p: Vector2, h: float) -> Vehicle:
	var c := traffic.make_car(type, color, p, h)
	c.keep = true
	return c

func _parked() -> void:
	var list := [["casa", "moto", 0], ["oficina_dirceu", "mototaxi", 6], ["lanche_dirceu", "hatch", 4], ["ap_joquei", "sedan", 3], ["tshopping", "picape", 2], ["karnak", "taxi", 0], ["posto_sul", "hatch", 5], ["poty", "moto", 4], ["posto_timon", "picape", 1], ["armas_sul", "moto", 2], ["potycabana", "sedan", 8]]
	for item in list:
		var p: Vector2 = Geo.pois[item[0]].pos
		var at := p + Vector2(6, 1.5)
		if world.blocked(at): at = curb_spot(p)[0]
		_add_car(item[1], Vehicle.paint_for(item[1], item[2]), at, PI / 2)
	var home: Vector2 = Geo.pois["casa"].pos
	for i in s.garage.size():
		var c := _add_car(s.garage[i].type, s.garage[i].color, home + Vector2(-8 - i * 3.4, 1), 0.0)
		c.owned = true

func say_toast(t: String) -> void:
	toast.emit(t)

func look(delta: Vector2) -> void:
	cam_yaw -= delta.x * 0.006 * sensitivity
	cam_pitch = clampf(cam_pitch + delta.y * 0.004 * sensitivity, -0.1, 1.2)
	cam_idle = 0.0

func busy() -> bool:
	return not dialog.is_empty() or not menu.is_empty()

# ─────────── ações ───────────
func nearest_car(maxd: float) -> Vehicle:
	var best: Vehicle = null
	var d := maxd
	for c in traffic.cars + cops:
		var e: float = c.pos.distance_to(pos) - c.spec.len / 2
		if e < d:
			d = e
			best = c
	return best

func enter_exit() -> void:
	if paused or busy() or on_mirante: return
	if car:
		if absf(car.speed) > 6.0: return say_toast("Reduza a velocidade para descer")
		var spot := car.pos
		for side in [1.0, -1.0, 2.0, -2.0]:
			var q: Vector2 = car.pos + Vector2(cos(car.h), -sin(car.h)) * side * 1.9
			if not world.blocked(q) and not world.in_water(q):
				spot = q
				break
		car.speed = 0.0
		car.slide = 0.0
		car.ai = "parked"
		if car.spec.moto: car.clear_driver()
		car = null
		pos = spot
		human.visible = true
		return
	var c := nearest_car(2.8)
	if c == null: return say_toast("Nenhum veículo por perto")
	if c.hp <= 0: return say_toast("Esse veículo está destruído")
	if c.driver or c.ai == "traffic" or c.ai == "chase":
		var cop := c.type == "viatura"
		var p := traffic.add_ped(c.pos + Vector2(cos(c.h), -sin(c.h)) * 2.0, "flee")
		p.timer = 8.0
		p.h = c.h + 1.6
		p.from = traffic.nearest_node(p.pos)
		p.to = p.from
		var witness: bool = traffic.peds.any(func(q): return q != p and q.state != "dead" and q.pos.distance_to(c.pos) < 30.0)
		crime(100 if cop else (40 if witness or not cops.is_empty() else 25))
		say_toast("Você tomou uma viatura!" if cop else "Veículo roubado!")
		if cop:
			cops.erase(c)
			traffic.cars.append(c)
	c.clear_driver()
	c.ai = "none"
	c.keep = false
	c.stuck = 0.0
	car = c
	human.visible = false
	if c.spec.moto: c.set_driver(s.outfit)
	say_toast(c.spec.name + (" — toque AÇÃO para fazer corridas" if c.type in ["mototaxi", "taxi"] else ""))

func jump() -> void:
	if car == null and height <= 0.0 and not on_mirante and not busy(): jump_v = 5.0

func horn() -> void:
	if car:
		sfx.play("horn")
		traffic.scare(pos + Vector2(sin(car.h), cos(car.h)) * 5.0, 4.0)

func guns_list() -> Array:
	return ["punho"] + ["pistola", "smg"].filter(func(w): return s.guns.has(w))

func cycle_weapon() -> void:
	var l := guns_list()
	weapon = l[(l.find(weapon) + 1) % l.size()]
	if l.size() == 1: say_toast("Só os punhos. Armas são vendidas no Troca-Troca e no Saci.")

func rank() -> String:
	var r: int = s.rep
	return "Liso" if r < 10 else "Conhecido no bairro" if r < 30 else "Respeitado" if r < 60 else "Nome forte" if r < 100 else "Lenda de Teresina"

func item(label: String, detail: String, run: Callable, disabled := false) -> Dictionary:
	return {"label": label, "detail": detail, "run": run, "disabled": disabled}

func close_menu() -> void:
	menu = {}

func open_inventory() -> void:
	var items := [
		item("Comer marmita (+40 vida)", "%d no inventário" % s.food, func():
			s.food -= 1
			s.health = minf(100.0, s.health + 40.0)
			open_inventory(), s.food <= 0 or s.health >= 100.0),
	]
	for w in [["pistola", "Pistola"], ["smg", "Submetralhadora"]]:
		var has: bool = s.guns.has(w[0])
		items.append(item(w[1], "%d balas" % s.ammo[w[0]] if has else "não possui", func():
			weapon = w[0]
			menu = {}, not has))
	items.append(item("Reputação: %d" % s.rep, rank(), func(): pass, true))
	items.append(item("Imóveis: %d · Territórios: %d/%d" % [s.owned.size(), s.territories.size(), Data.TERRITORIES.size()], "Dia %d" % s.day, func(): pass, true))
	menu = {"title": "Inventário do Davi", "items": items}

func near_poi() -> Dictionary:
	for q in Geo.pois.values():
		if q.kind != "landmark" and q.pos.distance_to(pos) < (6.0 if q.kind == "mirante" else 8.0 if q.kind == "fuel" else 5.0): return q
	return {}

func territory_near() -> Array:
	for t in Data.TERRITORIES:
		if not s.territories.has(t[0]) and Geo.ll(t[2], t[3]).distance_to(pos) < 22.0: return t
	return []

func prompt_text() -> String:
	if on_mirante: return "AÇÃO: descer do mirante"
	var q := near_poi()
	if not q.is_empty():
		if q.kind == "mirante": return "Desça do veículo para subir ao mirante" if car else "AÇÃO: subir ao mirante"
		return "AÇÃO: " + q.name
	if car:
		if car.type in ["mototaxi", "taxi"]: return "AÇÃO: encerrar serviço" if not job.is_empty() else "AÇÃO: fazer corridas"
		return ""
	if not territory_near().is_empty() and conquering == "": return "AÇÃO: desafiar a gangue local"
	var c := nearest_car(2.8)
	if c == null: return ""
	return "CARRO: " + ("roubar " if c.driver or c.ai == "traffic" else "entrar em ") + c.spec.name

func action() -> void:
	if paused: return
	if not dialog.is_empty(): return advance()
	if not menu.is_empty(): return
	if on_mirante:
		on_mirante = false
		pos = Geo.pois["mirante"].pos
		height = 0.0
		return
	var q := near_poi()
	if not q.is_empty(): return use_shop(q)
	if car and car.type in ["mototaxi", "taxi"]:
		if not job.is_empty():
			job = {}
			say_toast("Serviço encerrado")
		else: start_job("mototaxi")
		return
	var t := territory_near()
	if not t.is_empty() and car == null and conquering == "":
		conquering = t[0]
		var c := Geo.ll(t[2], t[3])
		for i in t[4]:
			var f := spawn_fighter(c + Vector2.from_angle(i * 1.9) * 9.0, "gang", i % 2 == 0)
			f.territory = t[0]
			f.hostile = true
		say_toast("Guerra de território: " + t[1])

func pay(v: int) -> bool:
	if s.money < v:
		say_toast("Faltam R$ %d" % (v - s.money))
		return false
	s.money -= v
	sfx.play("coin")
	return true

func use_shop(q: Dictionary) -> void:
	var again := func(): use_shop(q)
	var buy := func(label: String, price: int, run: Callable, detail := "", disabled := false) -> Dictionary:
		return item(label, detail if detail != "" else "R$ %d" % price, func():
			if pay(price):
				run.call()
				persist()
				again.call(), disabled or s.money < price)
	var items: Array = []
	match q.kind:
		"mirante":
			if car: return say_toast("Desça do veículo primeiro")
			on_mirante = true
			height = 76.5
			pos = q.pos
			cam_pitch = 0.25
			return say_toast("Mirante da Ponte Estaiada. Arraste para olhar.")
		"food":
			for f in [["Maria Isabel com paçoca", 18, 60], ["Panelada", 22, 80], ["Cajuína gelada", 6, 15]]:
				items.append(buy.call(f[0], f[1], func():
					s.health = minf(100.0, s.health + f[2])
					say_toast(f[0] + ": que delícia!")))
			items.append(buy.call("Marmita para viagem", 20, func(): s.food += 1, "R$ 20 · você tem %d" % s.food))
			items.append(item("Fazer entregas de comida", "serviço pago", func():
				menu = {}
				start_job("entrega"), not job.is_empty()))
		"guns":
			items.append(buy.call("Pistola + 48 balas", 450, func():
				s.guns.append("pistola")
				s.ammo.pistola += 48
				weapon = "pistola", "", s.guns.has("pistola")))
			items.append(buy.call("Munição de pistola (24)", 80, func(): s.ammo.pistola += 24, "", not s.guns.has("pistola")))
			items.append(buy.call("Submetralhadora + 120 balas", 2200, func():
				s.guns.append("smg")
				s.ammo.smg += 120
				weapon = "smg", "", s.guns.has("smg")))
			items.append(buy.call("Munição de SMG (60)", 220, func(): s.ammo.smg += 60, "", not s.guns.has("smg")))
		"clothes":
			for w in [["Camisa vermelha", "shirt", "c62828"], ["Camisa amarela", "shirt", "fbc02d"], ["Camisa branca", "shirt", "f5f5f5"], ["Camisa preta", "shirt", "1d1d1d"], ["Calça jeans escura", "pants", "1a2744"], ["Calça cáqui", "pants", "9c8a62"], ["Boné verde", "cap", "2e7d32"], ["Sem boné", "cap", ""], ["Cabelo descolorido", "hair", "e8cf7a"], ["Cabelo preto", "hair", "0d0d0d"]]:
				items.append(buy.call(w[0], 45, func():
					if w[2] == "": s.outfit.erase(w[1])
					else: s.outfit[w[1]] = w[2]
					human.dress(s.outfit)))
		"fuel":
			if car:
				var cost := int(ceil((100.0 - car.fuel) * 0.8))
				items.append(buy.call("Encher o tanque", cost, func(): car.fuel = 100.0, "R$ %d · tanque %d%%" % [cost, int(car.fuel)], car.fuel > 99.0))
			else: items.append(item("Encher o tanque", "venha com um veículo", func(): pass, true))
			items.append(buy.call("Água mineral", 4, func(): s.health = minf(100.0, s.health + 8.0)))
		"garage":
			if car:
				items.append(buy.call("Consertar veículo", 90, func(): car.hp = car.spec.hp))
				items.append(buy.call("Pintura nova (despista a polícia)", 150, func():
					car.set_color(Vehicle.PAINTS[(Vehicle.PAINTS.find(car.color) + 1) % Vehicle.PAINTS.size()])
					clear_wanted(), "polícia perto demais (3+ estrelas)" if stars > 2 else "R$ 150", stars > 2))
			else: items.append(item("Traga um veículo para consertar ou pintar", "", func(): pass, true))
		_:
			if q.kind != "home" and not s.owned.has(q.id):
				items.append(buy.call("Comprar imóvel", q.price, func(): s.owned.append(q.id), "R$ %d · rende R$ %d/dia" % [q.price, q.income]))
			else:
				items.append(item("Dormir até de manhã (salva)", "recupera a vida", func():
					if s.hour >= 6.0: new_day()
					s.hour = 7.0
					s.health = 100.0
					persist()
					menu = {}
					say_toast("Jogo salvo. Bom dia, Teresina!"), stars > 0))
				items.append(item("Salvar agora", "", func():
					persist()
					menu = {}
					say_toast("Jogo salvo")))
				var mine: bool = car != null and car.owned
				items.append(item("Este veículo já está na garagem" if mine else "Guardar este veículo na garagem", "%d/4 vagas" % s.garage.size(), func():
					s.garage.append({"type": car.type, "color": car.color})
					car.owned = true
					persist()
					menu = {}
					say_toast("Veículo guardado na garagem"), car == null or mine or s.garage.size() >= 4))
				for v in s.garage:
					items.append(item("Retirar: " + Vehicle.SPECS[v.type].name, "traz para a porta", func():
						for old in traffic.cars.duplicate():
							if old.owned and old.type == v.type and old.color == v.color and old != car:
								traffic.remove_car(old)
								break
						var c := _add_car(v.type, v.color, pos + Vector2(4, 1), PI / 2)
						c.owned = true
						menu = {}, stars > 0 or car != null))
	menu = {"title": q.name, "items": items}

func new_day() -> void:
	s.day += 1
	var income: int = s.territories.size() * 180
	for id in s.owned: income += Geo.pois[id].income
	if income > 0:
		s.money += income
		say_toast("Renda do dia: R$ %d" % income)
		sfx.play("coin")

# ─────────── serviços ───────────
func start_job(kind: String) -> void:
	var opts: Array = []
	for j in Data.JOBS:
		var p := Geo.ll(j[1], j[2])
		if p.distance_to(pos) > 120.0 and p.distance_to(pos) < 1200.0: opts.append([j[0], p])
	if opts.is_empty(): return say_toast("Nenhum chamado por aqui")
	var o: Array = opts[randi() % opts.size()]
	var at: Vector2 = curb_spot(o[1])[0]
	var d := pos.distance_to(at)
	job = {"kind": kind, "stage": 1 if kind == "entrega" else 0, "at": at, "name": o[0], "pay": roundi(20 + d * (0.09 if kind == "entrega" else 0.06)), "t": 30.0 + d / 6.0}
	say_toast(("Entrega para " if kind == "entrega" else "Passageiro chamando: ") + o[0])

func _update_job(dt: float) -> void:
	if job.is_empty(): return
	if job.stage == 1:
		job.t -= dt
		if job.t < 0.0:
			job = {}
			return say_toast("Tempo esgotado. Serviço perdido.")
	if pos.distance_to(job.at) < 7.0 and (car == null or absf(car.speed) < 6.0):
		if job.stage == 0:
			var from: Vector2 = job.at
			start_job("mototaxi")
			if job.is_empty(): return
			job.stage = 1
			job.pay = roundi(15 + from.distance_to(job.at) * 0.08)
			say_toast("Passageiro a bordo! Destino: " + job.name)
		else:
			s.money += job.pay
			s.rep += 1
			sfx.play("coin")
			say_toast("Serviço concluído: + R$ %d" % job.pay)
			var again: bool = job.kind == "mototaxi" and car != null and car.type in ["mototaxi", "taxi"]
			job = {}
			if again: start_job("mototaxi")

# ─────────── missões ───────────
static func at_of(v) -> Vector2:
	return Geo.ll(v[0], v[1])

func next_mission() -> Dictionary:
	return Data.STORY[s.mission] if step < 0 and s.mission < Data.STORY.size() else {}

func current_step() -> Dictionary:
	return steps[step] if step >= 0 and step < steps.size() else {}

func target():
	var st := current_step()
	if not st.is_empty():
		match st.t:
			"go": return at_of(st.at)
			"steal": return null if car == mission_car else (mission_car.pos if mission_car else at_of(st.at))
			"bring": return mission_car.pos if mission_car and car != mission_car else at_of(st.to)
			"fight":
				for f in fighters:
					if f.mission and f.dead == 0.0: return f.pos
				return at_of(st.at)
	return job.get("at")

func start_mission() -> void:
	var m: Dictionary = Data.STORY[s.mission]
	steps = m.steps[s.choice if s.choice != "" else "lia"] if m.steps is Dictionary else m.steps
	step = -1
	job = {}
	say_toast("Missão: " + m.title)
	next_step()

func next_step() -> void:
	step += 1
	timer = -1.0
	if step >= steps.size(): return finish_mission()
	var st: Dictionary = steps[step]
	match st.t:
		"say":
			dialog = st.lines.duplicate()
			dialog_done = next_step
		"choice":
			choice = st.options
			dialog = [[st.who, st.text]]
		"go": timer = float(st.get("time", -1))
		"fight":
			var c := at_of(st.at)
			for i in int(st.n):
				var q: Vector2 = c + Vector2.from_angle(i * 2.4) * (5.0 + i)
				if world.blocked(q): q = curb_spot(q)[0]
				spawn_fighter(q, "gang", st.get("armed", false) and i % 2 == 0).mission = true
		"steal":
			var spot := curb_spot(at_of(st.at))
			mission_car = _add_car(st.car, "6d1b1b", spot[0], spot[1])
		"escape":
			heat = st.stars * 40.0
			stars = int(st.stars)
			evade = 0.0
			if on_mirante: say_toast("Desça do mirante e fuja!")

func finish_mission() -> void:
	var m: Dictionary = Data.STORY[s.mission]
	s.money += int(m.reward)
	s.rep += int(m.rep)
	s.mission += 1
	step = -1
	steps = []
	mission_car = null
	sfx.play("coin")
	say_toast("MISSÃO CUMPRIDA! + R$ %d · reputação +%d" % [m.reward, m.rep])
	persist()

func fail_mission(reason: String) -> void:
	if step < 0: return
	step = -1
	steps = []
	timer = -1.0
	dialog = []
	choice = []
	for f in fighters.duplicate():
		if f.mission: _remove_fighter(f)
	if mission_car and car != mission_car: traffic.remove_car(mission_car)
	mission_car = null
	say_toast("MISSÃO FRACASSADA: %s. Volte ao marcador azul." % reason)

func _update_mission(dt: float) -> void:
	if step < 0:
		var m := next_mission()
		if not m.is_empty():
			var d := pos.distance_to(at_of(m.at))
			if dialog.is_empty() and d < 4.5 and stars == 0 and armed_start and not on_mirante:
				armed_start = false
				start_mission()
			if d > 9.0: armed_start = true
		return
	var st := current_step()
	if timer > 0.0:
		timer -= dt
		if timer <= 0.0: return fail_mission("tempo esgotado")
	if mission_car and mission_car.hp <= 0: return fail_mission("o veículo foi destruído")
	match st.t:
		"go":
			var need: String = st.get("need", "")
			var ok := true
			if need == "moto": ok = car != null and car.spec.moto
			elif need == "car": ok = car != null
			elif st.get("foot", false): ok = car == null
			var r: float = st.get("r", 8)
			if ok and pos.distance_to(at_of(st.at)) < r and (not st.get("foot", false) or on_mirante): next_step()
		"fight":
			if not fighters.any(func(f): return f.mission and f.dead == 0.0): next_step()
		"steal":
			if car and car == mission_car: next_step()
		"bring":
			if car == mission_car and pos.distance_to(at_of(st.to)) < 12.0 and absf(car.speed) < 5.0: next_step()
		"escape":
			if stars == 0 and not on_mirante: next_step()

func advance() -> void:
	if not choice.is_empty() or dialog.is_empty(): return
	dialog.pop_front()
	if dialog.is_empty() and dialog_done.is_valid():
		var d := dialog_done
		dialog_done = Callable()
		d.call()

func choose(i: int) -> void:
	if choice.is_empty(): return
	s.choice = choice[i][1]
	if s.choice == "valdir": s.money += 20000
	else: s.rep += 10
	choice = []
	dialog = []
	next_step()

# ─────────── combate e polícia ───────────
func spawn_fighter(p: Vector2, kind: String, armed: bool) -> Fighter:
	var i := fighters.size()
	var l := {"skin": "a86f4b", "shirt": "6d6552", "pants": "4a4536", "hair": "111111", "cap": "2b2a22", "shoes": "111111"}
	if kind != "cop":
		l = {"skin": ["8d5a3b", "b97a56", "6e442d"][i % 3], "shirt": ["7b1010", "161616"][i % 2], "pants": "2b2b2b", "hair": "111111", "shoes": "222222"}
		if i % 2 == 1: l["cap"] = "7b1010"
	var f := Fighter.new()
	f.pos = p
	f.kind = kind
	f.armed = armed
	f.hp = 80.0 if kind == "cop" else 60.0
	f.cd = 1.0 + randf()
	f.hostile = kind == "cop"
	f.human = Human.new().setup(l)
	add_child(f.human)
	f.human.position = Vector3(p.x, 0, p.y)
	fighters.append(f)
	return f

func _remove_fighter(f: Fighter) -> void:
	f.human.queue_free()
	fighters.erase(f)

func crime(points: float) -> void:
	heat = minf(200.0, heat + points)
	var n := 0 if heat < 20.0 else mini(5, 1 + int((heat - 20.0) / 40.0))
	if n > stars:
		stars = n
		say_toast("A polícia está atrás de você!")
	evade = 0.0

func clear_wanted() -> void:
	heat = 0.0
	stars = 0
	evade = 0.0
	for c in cops: c.queue_free()
	cops.clear()
	for f in fighters.duplicate():
		if f.kind == "cop" and f.dead == 0.0: _remove_fighter(f)

func hurt(d: float) -> void:
	s.health -= d * 0.45 if car else d
	hurt_t = 0.0
	if s.health <= 0.0: respawn("Você apagou e acordou no hospital. Conta: R$ 80", 80, "você caiu")

func respawn(msg: String, cost: int, why: String) -> void:
	fail_mission(why)
	if car:
		car.speed = 0.0
		if car.spec.moto: car.clear_driver()
		car = null
	human.visible = true
	clear_wanted()
	for f in fighters.duplicate(): _remove_fighter(f)
	conquering = ""
	job = {}
	menu = {}
	on_mirante = false
	height = 0.0
	s.health = 100.0
	s.money = maxi(0, s.money - cost)
	pos = Geo.pois["casa"].pos
	safe = pos
	world.stream(pos, 99)
	say_toast(msg)

func attack() -> void:
	if paused or attack_cd > 0.0 or busy() or on_mirante or (car and weapon == "punho"): return
	var gun := weapon != "punho"
	if gun:
		if s.ammo[weapon] <= 0:
			say_toast("Sem munição")
			attack_cd = 0.5
			return
		s.ammo[weapon] -= 1
		attack_cd = 0.11 if weapon == "smg" else 0.38
		aim_t = 0.6
		sfx.play("shot")
	else:
		attack_cd = 0.45
		punch_t = 0.4
	var reach := 45.0 if gun else 2.2
	var facing := cam_yaw + PI if gun else heading
	var best = null
	var bs := 1e9
	for t in fighters + traffic.peds:
		var dead: bool = t.dead > 0.0 if t is Fighter else t.state == "dead"
		if dead: continue
		var d: float = t.pos.distance_to(pos)
		if d > reach: continue
		var v: Vector2 = t.pos - pos
		var a := absf(angle_difference(facing, atan2(v.x, v.y)))
		if a > (0.45 if gun else 1.3): continue
		var score: float = d + a * 20.0 - (15.0 if t is Fighter else 0.0)
		if score < bs:
			bs = score
			best = t
	if best:
		var v: Vector2 = best.pos - pos
		heading = atan2(v.x, v.y)
	elif gun: heading = facing
	if gun:
		var end: Vector2 = best.pos if best else pos + Vector2(sin(heading), cos(heading)) * 30.0
		var dir := Vector2(sin(heading), cos(heading))
		_tracer(Vector3(pos.x + dir.x * 0.6, 1.4, pos.y + dir.y * 0.6), Vector3(end.x, 1.3, end.y))
		traffic.scare(pos, 45.0)
		if traffic.peds.any(func(q): return q.state != "dead" and q.pos.distance_to(pos) < 45.0): crime(3 if weapon == "smg" else 8)
	if best == null: return
	var dmg := (18.0 if weapon == "smg" else 34.0) if gun else 22.0
	if not gun: sfx.play("punch")
	if best is Fighter:
		best.hp -= dmg
		best.hostile = true
		best.pos += Vector2(sin(heading), cos(heading)) * 0.4
		best.human.play("Hit_Chest")
		if best.kind == "cop": crime(45 if gun else 25)
		if best.hp <= 0.0 and best.dead == 0.0:
			best.dead = 0.01
			if best.kind == "gang":
				s.money += 15 + randi() % 40
				s.rep += 1
	else:
		best.state = "dead"
		best.timer = 12.0
		crime(45 if gun else 22)
		traffic.scare(best.pos, 20.0)
		s.rep = maxi(0, s.rep - 1)

func _tracer(a: Vector3, b: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 0.025, a.distance_to(b))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("ffe082")
	bm.material = m
	mi.mesh = bm
	add_child(mi)
	mi.position = (a + b) / 2
	if a.distance_to(b) > 0.1: mi.look_at(b)
	tracers.append([mi, 0.07])

func _update_combat(dt: float) -> void:
	for f in fighters.duplicate():
		var clip := "Idle"
		var v := 0.0
		if f.dead > 0.0:
			f.dead += dt
			clip = "Death01"
			if f.dead > 9.0:
				_remove_fighter(f)
				continue
		else:
			var d: float = f.pos.distance_to(pos)
			var dir: Vector2 = pos - f.pos
			if f.kind == "gang" and not f.hostile and d < (24.0 if weapon != "punho" else 14.0): f.hostile = true
			if f.hostile and d < 70.0 and not on_mirante:
				f.h = atan2(dir.x, dir.y)
				f.cd -= dt
				var shoots: bool = f.armed and (f.kind == "gang" or stars >= 3)
				var reach := 16.0 if shoots else (3.0 if car else 1.5)
				if d > reach:
					f.pos += dir / d * 4.2 * dt
					f.pos += world.collide(f.pos, 0.35)
					v = 4.2
				elif shoots:
					clip = "Pistol_Aim_Neutral"
					if f.cd <= 0.0:
						f.cd = 0.9 + randf()
						sfx.play("shot", clampf(1.0 - d / 60.0, 0.0, 0.7))
						_tracer(Vector3(f.pos.x, 1.4, f.pos.y), Vector3(pos.x, 1.1, pos.y))
						if randf() < 0.55 - d / 60.0: hurt(9.0)
				else:
					clip = "Punch_Jab" if f.cd < 0.35 else "Idle"
					if f.cd <= 0.0:
						f.cd = 1.0
						if f.kind == "gang" or stars >= 2:
							sfx.play("punch")
							hurt(8.0)
			if d > 200.0 and not f.mission:
				_remove_fighter(f)
				continue
		if not is_instance_valid(f.human) or not fighters.has(f): continue
		f.human.position = Vector3(f.pos.x, 0, f.pos.y)
		f.human.rotation.y = lerp_angle(f.human.rotation.y, f.h, minf(1.0, dt * 10.0))
		if v > 0.0: f.human.locomotion(v)
		elif f.human.current != "Hit_Chest" or not f.human.anim.is_playing(): f.human.play(clip)
	if conquering == "": return
	var t: Array = Data.TERRITORIES.filter(func(x): return x[0] == conquering)[0]
	if not fighters.any(func(f): return f.territory == conquering and f.dead == 0.0):
		s.territories.append(conquering)
		s.rep += 12
		s.money += 500
		conquering = ""
		sfx.play("coin")
		say_toast("Território conquistado: %s! + R$ 500 e R$ 180 por dia" % t[1])
		persist()
	elif Geo.ll(t[2], t[3]).distance_to(pos) > 90.0:
		for f in fighters.duplicate():
			if f.territory == conquering: _remove_fighter(f)
		conquering = ""
		say_toast("Você abandonou a disputa")

func _update_police(dt: float) -> void:
	if stars == 0:
		heat = maxf(0.0, heat - dt * 1.5)
		for c in cops: c.queue_free()
		cops.clear()
		return
	if cops.size() < mini(4, stars) and (cops.is_empty() or evade < 2.0) and randf() < dt * (3.0 if cops.is_empty() else 0.5):
		var c := traffic.spawn_car(pos, 90.0, 190.0, "viatura")
		if c:
			traffic.cars.erase(c)
			c.ai = "chase"
			c.to = -1
			c.keep = true
			cops.append(c)
	var nearest := 1e9
	for c in cops.duplicate():
		var d: float = c.pos.distance_to(pos)
		nearest = minf(nearest, d)
		if d > 320.0:
			cops.erase(c)
			c.queue_free()
			continue
		traffic._drive(c, dt, time, pos, car, rain)
		if c.ai == "chase" and d < 15.0 and car == null and absf(c.speed) < 9.0:
			c.ai = "parked"
			c.speed = 0.0
			if fighters.filter(func(f): return f.kind == "cop" and f.dead == 0.0).size() < stars * 2:
				for side in [-1.8, 1.8]:
					spawn_fighter(c.pos + Vector2(cos(c.h), -sin(c.h)) * side, "cop", true)
		elif c.ai == "parked" and (car != null or d > 40.0):
			c.ai = "chase"
			c.to = -1
		if car and d < 3.2:
			c.speed *= 0.6
			if absf(car.speed) > 8.0:
				car.hp -= 40.0 * dt
				hurt(20.0 * dt)
	for f in fighters:
		if f.kind == "cop" and f.dead == 0.0: nearest = minf(nearest, f.pos.distance_to(pos))
	var caught := false
	if car: caught = absf(car.speed) < 2.0 and cops.any(func(c): return c.pos.distance_to(pos) < 6.0)
	else: caught = not on_mirante and fighters.any(func(f): return f.kind == "cop" and f.dead == 0.0 and f.pos.distance_to(pos) < 2.0)
	bust = bust + dt if caught else maxf(0.0, bust - dt)
	if bust > 2.2:
		bust = 0.0
		var fine := 100 * stars
		weapon = "punho"
		s.ammo = {"pistola": 0, "smg": 0}
		return respawn("PRESO! Fiança de R$ %d e munição apreendida." % fine, fine, "você foi preso")
	evade = evade + dt if nearest > 75.0 else 0.0
	if evade > 7.0 + stars * 3.0:
		clear_wanted()
		say_toast("Você despistou a polícia")

# ─────────── movimento ───────────
func _foot(dt: float) -> void:
	var a: Vector2 = input.move
	var mag := minf(1.0, a.length())
	var target_v := 0.0
	if mag > 0.1: target_v = 6.4 if input.run else (3.6 if mag > 0.6 else 1.5)
	if target_v > 0.0:
		var want := cam_yaw + PI - atan2(a.x, a.y)
		heading = lerp_angle(heading, want, minf(1.0, dt * 12.0))
		var next := pos + Vector2(sin(want), cos(want)) * target_v * dt
		if on_mirante:
			if next.distance_to(Geo.pois["mirante"].pos) < 0.9: pos = next
		else:
			next += world.collide(next, 0.4)
			for c in traffic.cars:
				if c.pos.distance_squared_to(next) > 64.0: continue
				var f := Vector2(sin(c.h), cos(c.h))
				var l: float = c.spec.len / 2 - c.spec.wid / 2
				for o in ([-l, 0.0, l] if l > 0.3 else [0.0]):
					var d: Vector2 = next - (c.pos + f * o)
					var r: float = c.spec.wid / 2 + 0.3
					if d.length() < r and d.length() > 0.01: next += d.normalized() * (r - d.length())
			if world.in_water(next): say_toast("A correnteza é forte demais. Use uma ponte.")
			else: pos = next
		step_t -= dt * target_v
		if step_t < 0.0 and height <= 0.0:
			step_t = 1.4
			sfx.play("step", 0.3, randf_range(0.8, 1.2))
	if not on_mirante:
		jump_v -= 14.0 * dt
		height = maxf(0.0, height + jump_v * dt)
		if height == 0.0: jump_v = 0.0
	punch_t -= dt
	aim_t -= dt
	if punch_t > 0.0: human.play("Punch_Jab", 1.6, 0.08)
	elif height > 0.05 and not on_mirante: human.play("Jump", 1.0, 0.1)
	elif aim_t > 0.0: human.play("Pistol_Shoot", 1.0, 0.08)
	elif target_v > 0.0: human.locomotion(target_v)
	elif weapon != "punho": human.play("Pistol_Idle")
	else: human.play("Idle")
	human.position = Vector3(pos.x, height, pos.y)
	human.rotation.y = heading

func _impact(sp: float) -> void:
	if sp > 5.0 and crash_cd <= 0.0:
		crash_cd = 0.6
		car.hp -= sp * 0.9
		sfx.play("crash", minf(1.0, sp / 25.0))
		if sp > 9.0:
			traffic.gawk(car.pos)
			if sp > 14.0 and traffic.peds.any(func(q): return q.pos.distance_to(car.pos) < 25.0): crime(12)
		if sp > 18.0: hurt((sp - 14.0) * (1.4 if car.spec.moto else 0.5))
		if car and car.hp <= 0: say_toast("Veículo destruído! Desça e procure outro.")
	if car: car.speed *= -0.25

func _drive_player(dt: float) -> void:
	var c := car
	var S := c.spec
	var steer: float = input.move.x
	var gas: bool = input.gas
	var brake: bool = input.brake
	var hand: bool = input.hand
	var broken := c.hp <= 0 or c.fuel <= 0
	var road := world.on_road(c.pos)
	var maxv: float = S.max * (1.0 if road else 0.55) * (0.6 if c.hp < S.hp * 0.3 else 1.0)
	if gas and not broken: c.speed += (24.0 if c.speed < 0.0 else S.acc * (1.0 - maxf(0.0, c.speed) / maxf(maxv, 1.0))) * dt
	if brake: c.speed -= (24.0 if c.speed > 0.5 else (0.0 if broken else S.acc * 0.6)) * dt
	if not gas and not brake: c.speed = move_toward(c.speed, 0.0, 3.0 * dt)
	if hand: c.speed = move_toward(c.speed, 0.0, 14.0 * dt)
	if c.speed > maxv: c.speed -= 14.0 * dt
	c.speed = maxf(-8.0, c.speed)
	var grip := 0.65 if rain > 0.3 else 1.0
	var sp := absf(c.speed)
	var turn: float = S.turn * minf(1.0, sp / 7.0) * (1.0 - minf(0.55, sp / 80.0)) * (1.6 if hand else 1.0)
	var dh := -steer * turn * dt * (1.0 if c.speed >= 0.0 else -1.0)
	c.h += dh
	# derrapagem: parte da velocidade continua na direção antiga
	c.slide += -dh * c.speed * (0.9 if hand else 0.25 * (2.0 - grip))
	c.slide *= exp(-dt * (1.6 if hand else 6.0 * grip))
	var f := Vector2(sin(c.h), cos(c.h))
	var next := c.pos + (f * c.speed + Vector2(f.y, -f.x) * c.slide) * dt
	if world.in_water(next) and road and world.river_dist(c.pos) < 1.0: _impact(sp)
	else: c.pos = next
	if car == null: return
	c.fuel = maxf(0.0, c.fuel - sp * dt * 0.018)
	if c.fuel <= 0.0 and gas: say_toast("Sem combustível! Procure um posto ou outro veículo.")
	var half: float = S.len / 2 - S.wid / 2
	for o in [half, -half]:
		var fix := world.collide(c.pos + Vector2(sin(c.h), cos(c.h)) * o, S.wid / 2)
		if fix != Vector2.ZERO:
			c.pos += fix
			_impact(sp)
			break
	if car == null: return
	for o in traffic.cars + cops:
		if o == c: continue
		var d: Vector2 = c.pos - o.pos
		var r: float = (o.spec.wid + S.wid) / 2 + 0.6
		if d.length() < r and d.length() > 0.01:
			var push := d.normalized() * (r - d.length()) / 2.0
			c.pos += push
			o.pos -= push
			o.sync(0.0, 0.0)
			if sp > 6.0:
				o.hp -= sp
				o.speed = 0.0
				o.stuck = 0.0
				if o.ai == "traffic": sfx.play("horn", 0.7)
			_impact(sp)
			if car == null: return
	if sp > 4.0:
		for q in traffic.peds:
			if q.state != "dead" and q.pos.distance_to(c.pos) < S.wid / 2 + 0.7:
				q.state = "dead"
				q.timer = 12.0
				sfx.play("punch")
				crime(30)
				traffic.scare(q.pos, 18.0)
				s.rep = maxi(0, s.rep - 1)
		for q in fighters:
			if q.dead == 0.0 and q.pos.distance_to(c.pos) < S.wid / 2 + 0.7:
				q.dead = 0.01
				sfx.play("punch")
				if q.kind == "cop": crime(50)
	if world.in_water(c.pos):
		car = null
		pos = safe
		human.visible = true
		traffic.remove_car(c)
		say_toast("O veículo afundou no rio!")
		hurt(15.0)
		return
	pos = c.pos
	heading = c.h
	c.sync(dt, steer)

func _camera(dt: float) -> void:
	cam_idle += dt
	if car and cam_idle > 1.4 and absf(car.speed) > 2.0:
		var want := car.h + PI + (PI if car.speed < -2.0 else 0.0)
		cam_yaw = lerp_angle(cam_yaw, want, minf(1.0, dt * 3.0))
		cam_pitch = lerpf(cam_pitch, 0.22, minf(1.0, dt * 1.5))
	var big: bool = car != null and car.spec.len > 6.0
	var d := 9.0 if on_mirante else ((15.0 if big else 8.0) if car else 4.6)
	var ty := height + ((3.0 if big else 1.6) if car else 1.6)
	var dir := Vector2(sin(cam_yaw), cos(cam_yaw)) * cos(cam_pitch)
	if not on_mirante:
		var t := 1.5
		while t <= d:
			if world.blocked(pos + dir * t) and ty + sin(cam_pitch) * t < 6.0:
				d = maxf(1.6, t - 0.6)
				break
			t += 0.6
	var want_pos := Vector3(pos.x + dir.x * d, maxf(0.5, ty + sin(cam_pitch) * d), pos.y + dir.y * d)
	cam.position = cam.position.lerp(want_pos, minf(1.0, dt * (9.0 if car else 14.0)))
	if cam.position.distance_to(want_pos) > 30.0: cam.position = want_pos
	cam.look_at(Vector3(pos.x, ty + (-1.0 - cam_pitch * 10.0 if on_mirante else 0.0), pos.y))
	cam.fov = lerpf(cam.fov, 65.0 + (minf(12.0, absf(car.speed) * 0.4) if car else 0.0), minf(1.0, dt * 3.0))

func _environment_update(dt: float) -> void:
	var before: float = s.hour
	s.hour += dt / 60.0
	if before < 6.0 and s.hour >= 6.0: new_day()
	if s.hour >= 24.0: s.hour -= 24.0
	weather_t -= dt
	if weather_t < 0.0:
		rain_target = 0.0 if rain_target > 0.0 else 1.0
		weather_t = randf_range(50, 100) if rain_target > 0.0 else randf_range(150, 350)
		say_toast("Vai chover em Teresina! Pista escorregadia." if rain_target > 0.0 else "A chuva passou. Lá vem o calorão.")
		if rain_target > 0.0: sfx.play("thunder", 0.6)
	rain = lerpf(rain, rain_target, minf(1.0, dt * 0.25))
	var h: float = s.hour
	var day := smoothstep(5.2, 7.0, h) * (1.0 - smoothstep(17.4, 19.0, h))
	var dusk := maxf(0.0, 1.0 - absf(h - 6.0) / 1.3) + maxf(0.0, 1.0 - absf(h - 18.0) / 1.3)
	dusk = minf(1.0, dusk)
	var top := Color("060a1c").lerp(Color("2f74c8"), day).lerp(Color("5a4a8a"), dusk * 0.6).lerp(Color("525b66") * (0.3 + day * 0.7), rain)
	var hor := Color("141d38").lerp(Color("b9daf2"), day).lerp(Color("ff9a55"), dusk * 0.85).lerp(Color("8a94a0") * (0.3 + day * 0.7), rain)
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor
	sky_mat.ground_bottom_color = hor.darkened(0.5)
	env.ambient_light_color = Color("30406e").lerp(Color("aebfd6"), day).lerp(Color("c99a86"), dusk * 0.5)
	env.ambient_light_energy = 0.8 - day * 0.05
	env.fog_light_color = hor
	var view: float = world.view_dist
	env.fog_depth_begin = 500.0 if on_mirante else view * 0.45 * (1.0 - rain * 0.4)
	env.fog_depth_end = 1800.0 if on_mirante else view * 1.25 * (1.0 - rain * 0.25)
	var ang := (h - 6.0) / 12.0 * PI
	# à noite a mesma luz faz o papel da lua
	var elev := maxf(0.12, sin(ang)) if day > 0.02 or dusk > 0.02 else 0.7
	var dir := Vector3(cos(ang) * 0.8, elev, 0.45).normalized()
	sun.look_at_from_position(dir * 10.0, Vector3.ZERO)
	sun.light_color = Color("ffb066") if dusk > 0.3 else (Color("fff0d4") if day > 0.5 else Color("8ea6ff"))
	sun.light_energy = 0.3 + day * 1.05 * (1.0 - rain * 0.65)
	var night := maxf(1.0 - day, rain * 0.3)
	world.mat.set_shader_parameter("night", night)
	world.mat.set_shader_parameter("wet", rain)
	world.pool_mat.albedo_color.a = smoothstep(0.35, 0.9, night)
	rain_fx.emitting = rain > 0.15
	rain_fx.position = cam.position + Vector3(0, 9, 0)

func objective() -> String:
	var st := current_step()
	if conquering != "": return "Derrote a gangue: %d restantes" % fighters.filter(func(f): return f.territory == conquering and f.dead == 0.0).size()
	if st.has("text") and st.t != "choice": return st.text
	if not job.is_empty():
		if job.stage == 0: return "Busque o passageiro: " + job.name
		return "%s: %s (R$ %d)" % ["Entregue em" if job.kind == "entrega" else "Leve até", job.name, job.pay]
	var m := next_mission()
	if not m.is_empty(): return "%s — fale com %s (marcador azul)" % [m.title, m.giver]
	return "Cidade livre: explore, trabalhe e conquiste territórios" if step < 0 else ""

func set_waypoint(p) -> void:
	waypoint = p
	gps_t = 0.0
	say_toast("Rota marcada no GPS" if p != null else "Rota removida")

func _update_gps() -> void:
	var t = waypoint
	if t == null: t = target()
	if t == null and not next_mission().is_empty(): t = at_of(next_mission().at)
	if waypoint != null and pos.distance_to(waypoint) < 12.0: waypoint = null
	gps = traffic.route(pos, t) if t != null and pos.distance_to(t) > 30.0 else PackedVector2Array()
	gps_mesh.mesh = null
	if gps.size() < 2: return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var total := 0.0
	for i in range(1, gps.size()):
		if total > 220.0: break
		var a := gps[i - 1]
		var b := gps[i]
		total += a.distance_to(b)
		var n := (b - a).normalized().orthogonal() * 0.3
		for p: Vector2 in [a + n, b + n, b - n, a + n, b - n, a - n]:
			st.add_vertex(Vector3(p.x, 0.13, p.y))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.83, 0, 0.98, 0.7)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	gps_mesh.mesh = st.commit()

## Ajusta a resolução do 3D (a interface fica nítida) para manter a fluidez.
func _adapt_resolution(dt: float) -> void:
	res_t += dt
	if res_t < 1.5: return
	res_t = 0.0
	var c: Dictionary = QUALITY[quality]
	var fps := Engine.get_frames_per_second()
	if not auto_res: res_scale = c.scale
	elif fps < fps_cap * 0.75: res_scale = maxf(c.min_scale, res_scale - 0.07)
	elif fps > fps_cap * 0.93: res_scale = minf(c.scale, res_scale + 0.04)
	get_viewport().scaling_3d_scale = res_scale

func set_fps_cap(v: int) -> void:
	fps_cap = v
	Engine.max_fps = v

func _process(dt: float) -> void:
	if paused:
		for k in ["engine", "siren", "music", "city", "night", "rain"]: sfx.loop(k, 0.0)
		return
	_adapt_resolution(dt)
	dt = minf(dt, 0.1)
	var n := int(ceil(dt / 0.034))
	for i in n: tick(dt / n)
	_camera(dt)
	_frame(dt)

func tick(dt: float) -> void:
	attack_cd -= dt
	crash_cd -= dt
	if busy(): return
	time += dt
	if input.fire and weapon == "smg": attack()
	if car: _drive_player(dt)
	else: _foot(dt)
	traffic.update(dt, time, s.hour, pos, car, rain)
	_update_police(dt)
	_update_combat(dt)
	_update_mission(dt)
	_update_job(dt)
	_environment_update(dt)
	hurt_t += dt
	if hurt_t > 8.0 and s.health < 40.0: s.health += dt * 1.5
	if not on_mirante and world.on_road(pos): safe = pos
	save_t += dt
	if save_t > 8.0:
		save_t = 0.0
		persist()

func _frame(dt: float) -> void:
	for t in tracers.duplicate():
		t[1] -= dt
		if t[1] < 0.0:
			t[0].queue_free()
			tracers.erase(t)
	var vel := Vector2(sin(car.h), cos(car.h)) * car.speed if car else Vector2.ZERO
	world.stream(pos, 1, vel)
	var t = target()
	marker.visible = t != null and not on_mirante
	if t != null: marker.position = Vector3(t.x, 0, t.y)
	var m := next_mission()
	giver_marker.visible = not m.is_empty()
	if not m.is_empty():
		var q := at_of(m.at)
		giver_marker.position = Vector3(q.x, 0, q.y)
	gps_t -= dt
	if gps_t <= 0.0:
		gps_t = 1.5
		_update_gps()
	var cop := 0.0
	for c in cops: cop = maxf(cop, 1.0 - c.pos.distance_to(pos) / 120.0)
	var bars := 0.0
	for id in ["lanche_dirceu", "lanche_leste", "bar_raul", "lanche_timon", "mercado", "poty"]:
		bars = maxf(bars, 1.0 - Geo.pois[id].pos.distance_to(pos) / 35.0)
	var quiet := busy()
	var night: bool = s.hour > 19.0 or s.hour < 5.0
	sfx.loop("engine", 0.22 if car and not quiet else 0.0, 0.6 + (absf(car.speed) / car.spec.max * 1.8 if car else 0.0))
	sfx.loop("siren", cop * 0.5 if not quiet else 0.0)
	sfx.loop("music", bars * 0.45)
	sfx.loop("city", 0.0 if night else 0.35)
	sfx.loop("night", 0.12 if night and rain < 0.2 else 0.0)
	sfx.loop("rain", rain * 0.5)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if world: persist()
