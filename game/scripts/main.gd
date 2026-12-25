extends Node3D
## Ponto de entrada: monta o mundo, o jogador, os NPCs e a interface.

const World = preload("res://scripts/world.gd")
const Player = preload("res://scripts/player.gd")
const Npc = preload("res://scripts/npc.gd")
const Dummy = preload("res://scripts/dummy.gd")
const Hud = preload("res://scripts/hud.gd")

var world: Node3D
var player: CharacterBody3D
var hud: CanvasLayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # só o jogador interpola
	world = World.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)

	player = Player.new()
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.world = world
	add_child(player)
	player.position = Vector3(0, world.height(0, 13) + 0.1, 13)

	for p in [Vector2(5, -2), Vector2(8, -4.5), Vector2(8.5, 0.5)]:
		var d := Dummy.new()
		d.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(d)
		d.position = Vector3(p.x, world.height(p.x, p.y), p.y)

	_npc("mestre", "Mestre Orun", Vector3(1.8, 0, -4.5), [], [
		"Fogo não é raiva, %s. É respiração. Perca o fôlego e a chama se perde junto.",
		"Treine nos postes: três golpes leves em sequência terminam num chute de chamas.",
		"Segure o golpe pesado para concentrar o calor antes da rajada. Paciência vira força.",
		"Os povos do Monte, do Sopro e da Maré você ainda vai conhecer. Primeiro, domine a si."])
	_npc("aldea", "Iara, tecelã", Vector3(-4, 0, 3), [Vector2(-4, 3), Vector2(-4, -8), Vector2(2, -10), Vector2(-1.5, 2)], [
		"Bom dia! O Vale de Aruna fica calmo... quando ninguém solta fogo perto do meu tear.",
		"Dizem que além das montanhas os portos já não recebem navios. Algo mudou."])

	hud = Hud.new()
	hud.player = player
	hud.main = self
	add_child(hud)
	player.hud = hud

	if OS.get_cmdline_user_args().has("--shots"):
		var s = load("res://scripts/shots.gd").new()
		s.main = self
		add_child(s)
	if OS.get_cmdline_user_args().has("--demo"):
		var m = load("res://scripts/demo.gd").new()
		m.main = self
		add_child(m)
	if OS.get_cmdline_user_args().has("--audit"):
		var a = load("res://scripts/audit.gd").new()
		a.main = self
		add_child(a)

func _npc(model: String, title: String, pos: Vector3, route: Array, lines: Array) -> void:
	var n := Npc.new()
	n.process_mode = Node.PROCESS_MODE_PAUSABLE
	n.model_name = model
	n.title = title
	n.route = route
	n.lines = lines
	n.world = world
	n.player = player
	add_child(n)
	n.position = Vector3(pos.x, world.height(pos.x, pos.z), pos.z)
