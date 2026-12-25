extends Node
## Testes de regressão: godot --headless --path game --fixed-fps 60 -- --audit

var main: Node
var p: CharacterBody3D
var fails := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	run()

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func check(ok: bool, what: String) -> void:
	print(("OK    " if ok else "FALHA ") + what)
	if not ok:
		fails += 1

# anda em linha reta contra um ponto e devolve a menor distância horizontal alcançada
func push_into(target: Vector3, from_dist := 3.0, dir := Vector3(0, 0, 1)) -> float:
	var a := target + dir * from_dist
	p.global_position = Vector3(a.x, main.world.height(a.x, a.z) + 0.1, a.z)
	p.velocity = Vector3.ZERO
	p.state = "move"
	p.yaw = atan2(dir.x, dir.z)
	p.stick = Vector2(0, -0.8)
	var best := 99.0
	for i in 90:
		await get_tree().physics_frame
		best = min(best, Vector2(p.global_position.x - target.x, p.global_position.z - target.z).length())
	p.stick = Vector2.ZERO
	return best

func run() -> void:
	p = main.player
	var hud = main.hud
	await frames(10)
	hud._start("naia")

	var post: Node3D = get_tree().get_nodes_in_group("target")[0]
	check(await push_into(post.global_position) > 0.45, "não atravessa poste de treino")
	var npc: Node3D = get_tree().get_nodes_in_group("npc")[0]
	check(await push_into(npc.global_position) > 0.45, "não atravessa NPC")

	var rocks := 0
	var rock_hit := 0
	var trees := 0
	var tree_hit := 0
	for n in main.world.get_children():
		if not n is Node3D or n.scene_file_path == "":
			continue
		var path: String = n.scene_file_path
		var flat: Vector2 = Vector2(n.position.x, n.position.z)
		if "rock" in path and flat.length() < 24 and rocks < 6:
			var m: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false).filter(func(x): return not x.is_queued_for_deletion())[0]
			var box: AABB = m.global_transform * m.mesh.get_aabb()
			if box.size.y < 0.7:
				continue
			rocks += 1
			var c := box.get_center()
			if await push_into(c, box.size.length() + 1.0) > 0.25:
				rock_hit += 1
		elif "tree_a" in path or "tree_b" in path:
			if flat.length() > 24 and flat.length() < 34 and trees < 6:
				trees += 1
				if await push_into(n.position, 2.0, -n.position.normalized() * Vector3(1, 0, 1)) > 0.45:
					tree_hit += 1
	check(rocks > 0 and rock_hit == rocks, "pedras sólidas (%d de %d)" % [rock_hit, rocks])
	check(trees > 0 and tree_hit == trees, "árvores distantes sólidas (%d de %d)" % [tree_hit, trees])

	# pausar com o dedo no joystick não pode prender o controle
	hud.move_id = 3
	hud.pressed[4] = "guard"
	hud.pause_menu()
	hud.close_menu()
	check(hud.move_id == -1 and hud.pressed.is_empty(), "toques são zerados na pausa")

	check(not get_tree().is_quit_on_go_back(), "botão voltar do Android não fecha o jogo")

	p.global_position = Vector3(0, -30, 0)
	await frames(5)
	check(p.global_position.y > -5, "queda para fora do mapa é recuperada")

	var meshes: Array = main.world.get_children().filter(func(n): return n is MeshInstance3D and n.mesh is ArrayMesh)
	check(meshes.size() > 4, "terreno em blocos (limite de luzes por objeto)")
	print("RESULTADO: %d falha(s)" % fails)
	get_tree().quit(1 if fails else 0)
