extends SceneTree
var done := false
func _process(_d):
	if done: return true
	done = true
	var H = load("res://scripts/human.gd")
	var worst := 0.0; var first := 0.0; var total := 0.0
	for i in 24:
		var a := Time.get_ticks_usec()
		var h = H.new().setup(H.random_look(i))
		root.add_child(h)
		var ms := (Time.get_ticks_usec() - a) / 1000.0
		if i == 0: first = ms
		else: worst = maxf(worst, ms)
		total += ms
	print("PESSOAS primeira=%.0f ms pior_depois=%.0f ms total24=%.0f ms" % [first, worst, total])
	quit()
	return true
