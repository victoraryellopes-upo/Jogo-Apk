extends SceneTree
## Capturas do jogo em andamento: a pé, de carro, de moto e a rua com trânsito e pedestres.
var f := 0
var main: Node
var out := OS.get_environment("SHOTS")
var shot := 0
func _initialize():
	main = load("res://main.tscn").instantiate(); root.add_child(main)
func _save(n):
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
func _process(_d):
	f += 1
	RenderingServer.render_loop_enabled = f > 40 and (f % 120) >= 112 # com --fixed-fps
	if f == 10: main._start(true)
	if f < 30: return false
	var g = main.game
	g.dialog = []
	if f == 31: main.hud.show_fps = true
	if f == 31:
		g.s.hour = 10.0
		var c: Array = g.curb_spot(Geo.pois["posto_frei"].pos)
		g.pos = c[0]; g.world.stream(g.pos, 99)
	if f % 120 == 0: _save(["rua", "carro", "moto", "pessoa"][shot % 4])
	if f == 122:
		var car = g.traffic.make_car("hatch", "b23a36", g.pos + Vector2(2, 0), 0.0); car.keep = true
		g.enter_exit()
	if f == 242:
		g.enter_exit()
		for old in g.traffic.cars.duplicate():
			if old.pos.distance_to(g.pos) < 12.0: g.traffic.remove_car(old)
		var m = g.traffic.make_car("moto", "1565c0", g.pos + Vector2(1.5, 0), 0.0); m.keep = true
		g.enter_exit()
	if f == 300:
		g.set_process(false); main.hud.visible = false
		var b: float = g.car.h + 2.3
		g.cam.position = Vector3(g.pos.x + sin(b) * 3.6, 1.6, g.pos.y + cos(b) * 3.6)
		g.cam.look_at(Vector3(g.pos.x, 0.9, g.pos.y))
	if f == 361:
		g.set_process(true); main.hud.visible = true
	if f == 362:
		g.enter_exit()
		g.set_process(false); main.hud.visible = false
		var h: float = g.human.rotation.y
		var fw := Vector3(sin(h), 0, cos(h))
		g.cam.position = g.human.position + fw * 3.0 + Vector3(0, 1.5, 0)
		g.cam.look_at(g.human.position + Vector3(0, 1.05, 0))
	if f > 500: return true
	if shot != f / 120: shot = f / 120
	return false
