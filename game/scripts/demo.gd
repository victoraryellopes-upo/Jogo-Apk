extends Node
## Roteiro em movimento para gravar vídeo: ... --write-movie video.avi -- --demo

var main: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	run()

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func run() -> void:
	var p: CharacterBody3D = main.player
	await get_tree().physics_frame
	main.hud._start("naia")
	main.hud.dlg_time = 0
	main.hud.touch = true
	p.stick = Vector2(0, -1)
	await wait(1.6)
	p.action("jump")
	await wait(1.0)
	p.stick = Vector2(0.5, -0.6)
	await wait(1.2)
	p.stick = Vector2.ZERO
	p.teleport(Vector3(2.2, main.world.height(2.2, -2.0) + 0.05, -2.0))
	p.facing = PI / 2
	p.yaw = PI / 2 + 0.95
	await wait(0.6)
	for i in 3:
		p.action("light")
		await wait(0.42)
	await wait(1.0)
	p.action("dodge")
	await wait(1.0)
	get_tree().quit()
