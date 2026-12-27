extends SceneTree
## Fotografa os veículos e personagens num estúdio.
var f := 0
var cam: Camera3D
var out := OS.get_environment("SHOTS")
var mode := OS.get_environment("MODE")
func _initialize():
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("9fb6c8")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("aab4c0")
	env.environment.ambient_light_energy = 0.7
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("6f737a")
	pm.material = m
	floor_.mesh = pm
	root.add_child(floor_)
	cam = Camera3D.new()
	cam.fov = 30
	root.add_child(cam)
	if mode == "people":
		for i in 8:
			var h = load("res://scripts/human.gd").new().setup(load("res://scripts/human.gd").random_look(i * 3 + 1))
			root.add_child(h)
			h.position = Vector3(-3.5 + i, 0, 0)
			h.rotation.y = 0.0 if i % 4 != 3 else 0.6
			if i == 5: h.play("Walk")
			if i == 6: h.play("Sprint")
	else:
		var list := ["hatch", "sedan", "suv", "picape", "taxi", "viatura", "moto", "mototaxi", "onibus", "caminhao"]
		for i in list.size():
			var v = load("res://scripts/vehicle.gd").new()
			root.add_child(v)
			v.setup(list[i], load("res://scripts/vehicle.gd").paint_for(list[i], i), Vector2((i % 3) * 30.0, (i / 3) * 30.0), 0.0)
			if list[i] == "moto": v.set_driver(load("res://scripts/human.gd").random_look(4))
var shots := 0
func _process(_d):
	f += 1
	var k := f % 8
	if mode == "people":
		var views := [["pessoas", Vector3(0, 1.3, 14.5), Vector3(0, 0.95, 0)], ["perto", Vector3(-1.8, 1.45, 6.0), Vector3(-1.8, 0.95, 0)], ["rostos", Vector3(-3.0, 1.65, 2.4), Vector3(-3.0, 1.55, 0)], ["costas", Vector3(0.5, 1.4, -7.0), Vector3(0.5, 1.0, 0)]]
		var i := f / 8 - 3
		if i < 0: return false
		if i >= views.size(): return true
		cam.position = views[i][1]; cam.look_at(views[i][2])
		if k == 7: root.get_texture().get_image().save_png("%s/%s.png" % [out, views[i][0]])
	else:
		var names := ["hatch", "sedan", "suv", "picape", "taxi", "viatura", "moto", "mototaxi", "onibus", "caminhao"]
		var i := f / 8 - 1
		if i < 0: return false
		if i >= names.size(): return true
		var p := Vector3((i % 3) * 30.0, 0, (i / 3) * 30.0)
		var dist := 2.4 if i == 6 or i == 7 else (2.1 if i >= 8 else 1.0)
		var dir := Vector3(9.5, 3.6, 7.5) * dist * (0.42 if i == 6 or i == 7 else 1.0)
		if OS.get_environment("VIEW") == "perto": dir = dir.normalized() * (7.5 if i < 6 else (3.6 if i < 8 else 17.0))
		if OS.get_environment("VIEW") == "tras": dir = Vector3(-6.0, 2.6, -6.5).normalized() * (8.0 if i < 6 else (3.6 if i < 8 else 18.0))
		cam.position = p + dir; cam.look_at(p + Vector3(0, 0.7 if i < 8 else 1.4, 0))
		if k == 7: root.get_texture().get_image().save_png("%s/%s.png" % [out, names[i]])
	return false
