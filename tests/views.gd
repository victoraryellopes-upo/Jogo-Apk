extends SceneTree
## Capturas em pontos fixos para comparar antes/depois.
var f := 0
var main: Node
var i := -1
var out := OS.get_environment("SHOTS")
# nome, ponto, hora, yaw, pitch, distancia
var views := [["dirceu", "lanche_dirceu", 9.0, 0.7, 0.28], ["centro", "pedro2", 10.0, 0.4, 0.45], ["jockey", "ap_joquei", 15.0, 2.4, 0.35], ["poty", "poty", 11.0, 1.6, 0.4], ["frei_serafim", "posto_frei", 16.5, 1.2, 0.5], ["saci", "armas_sul", 8.5, 3.6, 0.45]]
func _initialize():
	main = load("res://main.tscn").instantiate(); root.add_child(main)
func _process(_d):
	f += 1
	var k := (f - 40) % 8
	RenderingServer.render_loop_enabled = f >= 40 and k >= 4
	if f == 10:
		var t0 := Time.get_ticks_msec(); main._start(true)
	if f < 40: return false
	var g = main.game
	if k == 0:
		i += 1
		if i >= views.size(): quit(); return true
		var v = views[i]
		g.armed_start = false; g.dialog = []; g.set_process(false); main.hud.visible = false
		g.s.hour = v[2]; g._environment_update(0.01)
		var p: Vector2 = g.curb_spot(Geo.pois[v[1]].pos)[0]
		g.pos = p; g.world.stream(p, 99); g.human.visible = false
		var dir := Vector2(sin(v[3]), cos(v[3]))
		g.cam.position = Vector3(p.x + dir.x * 22, 4 + v[4] * 22, p.y + dir.y * 22)
		g.cam.look_at(Vector3(p.x, 1.5, p.y))
	if k == 7:
		root.get_texture().get_image().save_png("%s/%s.png" % [out, views[i][0]])
	return false
