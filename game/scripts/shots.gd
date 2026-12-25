extends Node
## Roteiro automático de teste: joga pelas funções reais, confere resultados e salva capturas.
## Uso: godot --path game --fixed-fps 30 -- --shots

var main: Node
var p: CharacterBody3D
var fails := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	run()

func wait(s: float) -> void:
	# renderiza os últimos 0,4 s para as partículas avançarem como no jogo
	var total := int(ceil(s * Engine.physics_ticks_per_second))
	for i in total:
		RenderingServer.render_loop_enabled = i >= total - 16
		await get_tree().physics_frame

func snap(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	var err := get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://").path_join("../shots/%s.png" % name).simplify_path())
	print("captura ", name, " ", err, " t=", Time.get_ticks_msec() / 1000)

func check(ok: bool, what: String) -> void:
	print(("OK    " if ok else "FALHA ") + what)
	if not ok:
		fails += 1

func place(x: float, z: float, facing: float, yaw: float, pitch := -0.16) -> void:
	p.global_position = Vector3(x, main.world.height(x, z) + 0.05, z)
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
	p.facing = facing
	p.yaw = yaw
	p.pitch = pitch
	p.cam_pivot.global_position = p.global_position + Vector3(0, 1.55, 0)

func dummy_hp() -> float:
	var total := 0.0
	for d in get_tree().get_nodes_in_group("target"):
		total += d.hp
	return total

func run() -> void:
	p = main.player
	var hud = main.hud
	await wait(0.5)
	await snap("01_menu")
	hud._start("naia")
	hud.dlg_time = 0
	place(0, 15, PI, 0, -0.07)
	await wait(1.0)
	await snap("02_vila")

	# retrato: câmera frontal
	place(0.4, 4.0, 0.25, 0.5, -0.02)
	p.arm.spring_length = 2.3
	p.cam.h_offset = 0.0
	await wait(1.0)
	await snap("03_naia")
	p.set_character("kael")
	await wait(0.8)
	await snap("04_kael")
	p.set_character("naia")
	p.arm.spring_length = 3.9
	p.cam.h_offset = 0.35

	place(0, 6, PI, 0)
	var start := p.global_position
	p.stick = Vector2(0, -1)
	await wait(0.9)
	await snap("05_corrida")
	p.stick = Vector2.ZERO
	check(p.global_position.distance_to(start) > 4.0, "correr desloca o personagem")
	p.action("jump")
	await wait(0.3)
	check(p.global_position.y > main.world.height(p.global_position.x, p.global_position.z) + 0.7, "salto")
	await snap("06_salto")
	await wait(1.0)

	# combate nos postes, visto de lado
	place(2.2, -2.0, PI / 2, PI / 2 + 0.95, -0.18)
	await wait(0.5)
	p.action("lock")
	check(p.lock != null, "mira travada")
	p.yaw = PI / 2
	p.lock = null
	p.yaw = PI / 2 + 0.95
	var before := dummy_hp()
	p.action("light")
	await wait(0.33)
	await snap("07_soco_fogo")
	p.action("light")
	await wait(0.45)
	await snap("08_segundo_golpe")
	p.action("light")
	await wait(0.6)
	await snap("09_chute_chamas")
	await wait(1.2)
	check(dummy_hp() < before, "combo causa dano")

	place(1.0, -2.0, PI / 2, PI / 2 + 0.8, -0.14)
	p.chi = 100
	p.action("heavy")
	await wait(1.2)
	check(p.charge >= 0.99, "carga completa")
	await snap("10_concentracao")
	before = dummy_hp()
	p.release("heavy")
	await wait(0.3)
	await snap("11_rajada")
	await wait(1.0)
	check(dummy_hp() < before, "rajada causa dano")

	place(3.6, -2.0, PI / 2, PI / 2 + 0.55, -0.32)
	await wait(2.5)
	p.chi = 100
	before = dummy_hp()
	p.action("special")
	check(p.chi <= 55.5, "especial consome energia")
	await wait(0.6)
	await snap("12_arco_de_chamas")
	await wait(1.0)
	check(dummy_hp() < before, "arco causa dano em área")

	place(1.5, -1.5, PI / 2, PI / 2 + 2.3, -0.12)
	await wait(1.0)
	p.action("guard")
	await wait(0.5)
	check(p.state == "guard", "defesa")
	await snap("13_guarda")
	p.release("guard")
	await wait(0.2)
	start = p.global_position
	p.action("dodge")
	await wait(0.3)
	await snap("14_esquiva")
	await wait(0.6)
	check(p.global_position.distance_to(start) > 1.5, "esquiva desloca")

	await wait(3.0)
	place(2.0, -2.0, PI / 2, PI / 2, -0.2)
	p.action("lock")
	var first = p.lock
	p.action("switch")
	check(first != null and p.lock != first, "trocar de alvo")
	await wait(1.0)
	await snap("15_mira")
	p.lock = null

	place(1.8, -2.4, PI, 0.55, -0.12)
	await wait(0.6)
	p.action("interact")
	await wait(1.0)
	check(hud.dlg_title == "Mestre Orun", "conversa com o mestre")
	await snap("16_mestre")
	hud.dlg_time = 0

	hud.touch = true
	place(0, 4, PI, 0, -0.16)
	await wait(1.0)
	await snap("17_controles_toque")
	hud.pause_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	await snap("18_pausa")
	print("RESULTADO: %d falha(s)" % fails)
	get_tree().quit(1 if fails else 0)
