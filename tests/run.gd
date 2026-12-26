extends SceneTree
## Testes das regras: godot --headless --path . -s tests/run.gd
var main: Node
var g: Game
var f := 0
var fails := 0
var total := 0

func _initialize():
	DirAccess.remove_absolute(Game.SAVE_PATH)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func ok(cond: bool, name: String):
	total += 1
	if not cond: fails += 1
	print(("OK    " if cond else "FALHA ") + name)

func ticks(n: int):
	for i in n: g.tick(1.0 / 30.0)

func tp(p: Vector2):
	g.pos = p
	g.safe = p

func _process(_d):
	f += 1
	if f == 3: main._start(true)
	if f < 10: return false
	g = main.game
	g.set_process(false)
	run()
	print("RESULTADO: %d/%d testes passaram" % [total - fails, total])
	quit(1 if fails else 0)
	return true

func finish_dialog():
	var guard := 0
	while not g.dialog.is_empty() and g.choice.is_empty() and guard < 40:
		g.advance()
		guard += 1

func run():
	ok(g.world.roads.size() > 100, "mapa real carregado (%d vias)" % g.world.roads.size())
	var total_b := 0
	for k in g.world.buildings: total_b += g.world.buildings[k].size()
	ok(total_b > 1000, "construções geradas (%d)" % total_b)
	for id in ["casa", "lanche_dirceu", "oficina_dirceu", "mercado", "poty", "ap_joquei", "mirante", "albertao"]:
		ok(not g.world.in_water(Geo.pois[id].pos) and not g.world.blocked(Geo.pois[id].pos), "ponto acessível: " + id)
	# missão 1 completa
	tp(Geo.pois["casa"].pos)
	g.armed_start = true
	ticks(2)
	ok(g.step == 0 and not g.dialog.is_empty(), "missão 1 começa no marcador")
	finish_dialog()
	tp(Geo.pois["lanche_dirceu"].pos); ticks(2); finish_dialog()
	tp(Geo.pois["oficina_dirceu"].pos); ticks(2); finish_dialog()
	ok(g.s.mission == 1 and g.s.money == 200, "missão 1 concluída e paga (R$ %d)" % g.s.money)
	# loja
	tp(Geo.pois["lanche_dirceu"].pos)
	g.s.health = 30.0
	g.action()
	ok(not g.menu.is_empty(), "lanchonete abre o cardápio")
	g.menu.items[0].run.call()
	ok(g.s.money == 182 and g.s.health == 90.0, "comer cobra e cura")
	g.close_menu()
	# armas
	g.s.money = 1000
	tp(Geo.pois["armas_centro"].pos); g.action(); g.menu.items[0].run.call(); g.close_menu()
	ok(g.s.guns.has("pistola") and g.s.ammo.pistola == 48 and g.s.money == 550, "compra de pistola")
	# roupa
	tp(Geo.pois["roupa_centro"].pos); g.action(); g.menu.items[0].run.call(); g.close_menu()
	ok(g.s.outfit.shirt == "c62828", "troca de roupa")
	# imóvel e renda
	g.s.money = 5000
	tp(Geo.pois["box_mercado"].pos); g.action(); g.menu.items[0].run.call(); g.close_menu()
	ok(g.s.owned.has("box_mercado"), "compra de imóvel")
	var before: int = g.s.money
	g.new_day()
	ok(g.s.money == before + 120, "imóvel rende por dia")
	# veículo: entrar, acelerar, esterçar, frear, sair
	var r: Dictionary = g.world.roads.filter(func(x): return x.name.contains("Frei Serafim"))[0]
	var a: Vector2 = r.pts[0]
	var d: Vector2 = (r.pts[1] - a).normalized()
	for c in g.traffic.cars.duplicate(): g.traffic.remove_car(c)
	g.traffic.max_cars = 0
	var car := g.traffic.make_car("sedan", "c62828", a, atan2(d.x, d.y))
	tp(a + Vector2(-d.y, d.x) * 2.0)
	g.enter_exit()
	ok(g.car == car, "entrar no carro")
	g.input.gas = true; ticks(45); g.input.gas = false
	ok(g.car != null and g.car.speed > 5.0 and g.car.pos.distance_to(a) > 5.0, "carro acelera (%.1f m/s)" % car.speed)
	var h0 := car.h
	g.input.move = Vector2(1, 0); ticks(10); g.input.move = Vector2.ZERO
	ok(absf(angle_difference(h0, car.h)) > 0.1, "carro faz curva")
	g.input.brake = true; ticks(40); g.input.brake = false
	ok(car.speed <= 0.5, "carro freia")
	car.speed = 0.0
	g.enter_exit()
	ok(g.car == null, "sair do carro")
	# combate e procurado
	g.clear_wanted()
	g.weapon = "punho"
	g.heading = 0.0
	var ped := g.traffic.add_ped(g.pos + Vector2(0, 1.2), "stand")
	g.attack()
	ok(ped.state == "dead" and g.stars >= 1, "agressão gera procurado (%d estrela)" % g.stars)
	g.crime(100)
	var police := false
	for i in 900:
		g.tick(1.0 / 30.0)
		if not g.cops.is_empty(): police = true
		if police or g.stars == 0: break
	ok(police, "viaturas chegam na perseguição")
	g.clear_wanted()
	ok(g.stars == 0 and g.cops.is_empty(), "procurado zera")
	# mototáxi
	tp(g.pos + Vector2(30, 0))
	var moto := g.traffic.make_car("mototaxi", "c62828", g.pos + Vector2(1.5, 0))
	g.enter_exit()
	ok(g.car == moto, "montar no mototáxi")
	g.action()
	ok(not g.job.is_empty() and g.job.stage == 0, "chamado de corrida")
	var money: int = g.s.money
	tp(g.job.at); moto.pos = g.job.at; ticks(1)
	ok(not g.job.is_empty() and g.job.stage == 1, "passageiro embarca")
	tp(g.job.at); moto.pos = g.job.at; moto.speed = 0.0; ticks(1)
	ok(g.s.money > money, "corrida paga (R$ %d)" % (g.s.money - money))
	g.job = {}
	g.enter_exit()
	# território
	g.s.health = 100.0
	var t: Array = Data.TERRITORIES[0]
	tp(Geo.ll(t[2], t[3]))
	g.action()
	ok(g.conquering == t[0] and g.fighters.size() == t[4], "guerra de território começa")
	for x in g.fighters: x.dead = 0.01
	ticks(1)
	ok(g.s.territories.has(t[0]), "território conquistado")
	# escolha da história e campanha até o fim
	for branch in [0, 1]:
		g.s.mission = 6; g.step = -1; g.steps = []
		g.start_mission()
		ok(not g.choice.is_empty(), "missão 7 apresenta a escolha")
		g.choose(branch)
		ok(g.s.mission == 7, "escolha '%s' conclui a missão 7" % g.s.choice)
		g.start_mission()
		var guard := 0
		while g.step >= 0 and guard < 60:
			guard += 1
			var st := g.current_step()
			if st.t == "say": finish_dialog()
			elif st.t == "go": tp(Game.at_of(st.at)); ticks(1)
			elif st.t == "fight":
				for x in g.fighters: x.dead = 0.01
				ticks(1)
			elif st.t == "escape": g.clear_wanted(); ticks(1)
		ok(g.s.mission == 8, "final '%s' é jogável" % g.s.choice)
	# missões 2 a 6
	g.s.mission = 1
	var steps_left := 0
	while g.s.mission < 6 and steps_left < 300:
		steps_left += 1
		g.s.health = 100.0
		if g.step < 0:
			g.clear_wanted(); g.start_mission(); continue
		var st := g.current_step()
		match st.t:
			"say": finish_dialog()
			"go":
				if st.get("need", "") == "moto" and (g.car == null or not g.car.spec.moto):
					g.car = moto; g.human.visible = false
				if st.get("foot", false):
					g.car = null; g.on_mirante = true
				tp(Game.at_of(st.at)); if_car(); ticks(1)
			"fight":
				for x in g.fighters: x.dead = 0.01
				ticks(1)
			"steal":
				g.car = g.mission_car; tp(g.car.pos); ticks(1)
			"bring":
				tp(Game.at_of(st.to)); if_car(); ticks(1)
			"escape":
				g.on_mirante = false; g.clear_wanted(); ticks(1)
	ok(g.s.mission == 6, "missões 2 a 6 concluíveis (parou na %d)" % (g.s.mission + 1))
	# prisão, hospital, salvamento
	g.car = null; g.on_mirante = false; g.human.visible = true
	g.s.money = 1000
	g.hurt(500)
	ok(g.s.health == 100.0 and g.s.money == 920, "hospital cobra e devolve a vida")
	g.persist()
	var saved := g.load_save()
	ok(Game.has_save() and saved.money == 920 and saved.owned.has("box_mercado") and saved.territories.has(t[0]), "salvar e carregar")
	ok(g.traffic.route(Geo.pois["casa"].pos, Geo.pois["karnak"].pos).size() > 10, "GPS traça rota até o Centro")

func if_car():
	if g.car:
		g.car.pos = g.pos
		g.car.speed = 0.0
