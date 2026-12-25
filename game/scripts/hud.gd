extends CanvasLayer
## Interface: barras, minimapa, diálogo, mira, menus e controles de toque.

var player: CharacterBody3D
var main: Node
var canvas: Control
var menu: Control
var dlg_title := ""
var dlg_text := ""
var dlg_time := 0.0
var toast_text := ""
var toast_time := 0.0
var touch := false
var move_id := -1
var look_id := -1
var origin := Vector2.ZERO
var knob := Vector2.ZERO
var pressed := {}   # dedo -> ação
var high := true
var started := false

# ação, rótulo, deslocamento a partir do canto inferior direito, raio
const BUTTONS = [["light", "Golpe", Vector2(-105, -110), 58.0], ["heavy", "Pesado", Vector2(-232, -82), 48.0],
	["special", "Arco", Vector2(-216, -196), 46.0], ["jump", "Saltar", Vector2(-80, -238), 42.0],
	["dodge", "Esquiva", Vector2(-340, -68), 42.0], ["guard", "Defesa", Vector2(-322, -172), 42.0],
	["lock", "Mira", Vector2(-150, -332), 34.0], ["switch", "Trocar", Vector2(-62, -346), 34.0], ["interact", "Falar", Vector2(-238, -302), 34.0]]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	touch = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	canvas = Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(_draw_hud)
	add_child(canvas)
	title_menu()

func _panel(title: String, sub: String) -> VBoxContainer:
	if menu:
		menu.queue_free()
	menu = ColorRect.new()
	menu.color = Color(0.03, 0.02, 0.015, 0.45)
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(menu)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	v.offset_left = 70
	v.offset_right = 520
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10)
	menu.add_child(v)
	for p in [[title, 50, Color(0.96, 0.8, 0.48)], [sub, 19, Color(0.92, 0.88, 0.8)]]:
		var l := Label.new()
		l.text = p[0]
		l.add_theme_font_size_override("font_size", p[1])
		l.add_theme_color_override("font_color", p[2])
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		l.add_theme_constant_override("shadow_offset_y", 3)
		v.add_child(l)
	return v

func _button(box: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(380, 52)
	b.add_theme_font_size_override("font_size", 21)
	for s in ["normal", "hover", "pressed"]:
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.10, 0.06, 0.04, 0.88) if s == "normal" else Color(0.45, 0.14, 0.06, 0.95)
		st.border_color = Color(0.82, 0.62, 0.3)
		st.set_border_width_all(1)
		st.set_corner_radius_all(4)
		b.add_theme_stylebox_override(s, st)
	b.pressed.connect(cb)
	box.add_child(b)
	return b

func title_menu() -> void:
	get_tree().paused = true
	release_touches()
	var v := _panel("PRIMÓRDIA", "OS QUATRO POVOS  ·  Fase 1: Vale de Aruna")
	_button(v, "Jogar como Naia", func(): _start("naia"))
	_button(v, "Jogar como Kael", func(): _start("kael"))

func _start(c: String) -> void:
	player.set_character(c)
	started = true
	close_menu()
	dialog("Vale de Aruna", "Mestre Orun espera na praça. Aproxime-se e fale com ele; os postes de treino ficam à direita.")

func close_menu() -> void:
	if menu:
		menu.queue_free()
		menu = null
	get_tree().paused = false
	if not touch:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func pause_menu() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	release_touches()
	var v := _panel("PAUSA", "Teclado: WASD mover · Shift correr · Espaço saltar\nJ/clique golpe · K/botão direito pesado (segure)\nQ arco · F defesa · C esquiva · Tab mira · R trocar · E falar")
	_button(v, "Continuar", close_menu)
	_button(v, "Gráficos: " + ("Alto" if high else "Desempenho"), func():
		high = not high
		main.world.set_quality(high)
		pause_menu())
	_button(v, "Sensibilidade da câmera: %.1fx" % player.sensitivity, func():
		player.sensitivity = 0.5 if player.sensitivity >= 2.0 else player.sensitivity + 0.5
		pause_menu())
	_button(v, "Trocar personagem", title_menu)

# dedos levantados com o menu aberto não chegam ao jogo: zera tudo
func release_touches() -> void:
	pressed.clear()
	move_id = -1
	look_id = -1
	player.held.clear()
	player.stick = Vector2.ZERO

func _notification(what: int) -> void:
	if not started:
		if what == NOTIFICATION_WM_GO_BACK_REQUEST:
			get_tree().quit()
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if menu: close_menu()
		else: pause_menu()
	elif what == NOTIFICATION_APPLICATION_PAUSED and not menu:
		pause_menu()

func dialog(title: String, text: String) -> void:
	dlg_title = title
	dlg_text = text
	dlg_time = 6.0

func toast(text: String) -> void:
	toast_text = text
	toast_time = 1.5

func _size() -> Vector2:
	return canvas.size

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode in [KEY_ESCAPE, KEY_P] and started:
		if menu: close_menu()
		else: pause_menu()
		return
	if menu or not (e is InputEventScreenTouch or e is InputEventScreenDrag):
		return
	touch = true
	var sz := _size()
	if e is InputEventScreenTouch:
		if e.pressed:
			if Rect2(sz.x / 2 - 40, 8, 80, 50).has_point(e.position):
				pause_menu()
				return
			for b in BUTTONS:
				if e.position.distance_to(sz + b[2]) < b[3] + 8:
					pressed[e.index] = b[0]
					player.action(b[0])
					return
			if e.position.x < sz.x * 0.42 and move_id < 0:
				move_id = e.index
				origin = e.position
				knob = e.position
			else:
				look_id = e.index
		else:
			if pressed.has(e.index):
				player.release(pressed[e.index])
				pressed.erase(e.index)
			if e.index == move_id:
				move_id = -1
				player.stick = Vector2.ZERO
			if e.index == look_id:
				look_id = -1
	else:
		if e.index == move_id:
			var d: Vector2 = (e.position - origin).limit_length(80)
			knob = origin + d
			player.stick = d / 80.0 if d.length() > 10 else Vector2.ZERO
		elif e.index == look_id:
			player.look(e.relative * 1.4)

func _process(dt: float) -> void:
	if not get_tree().paused:
		dlg_time -= dt
		toast_time -= dt
	canvas.queue_redraw()

func _text(pos: Vector2, s: String, size: int, col: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var f := ThemeDB.fallback_font
	canvas.draw_string_outline(f, pos, s, align, width, size, 5, Color(0, 0, 0, 0.75))
	canvas.draw_string(f, pos, s, align, width, size, col)

func _bar(pos: Vector2, w: float, v: float, col: Color) -> void:
	canvas.draw_rect(Rect2(pos - Vector2(2, 2), Vector2(w + 4, 18)), Color(0.05, 0.03, 0.02, 0.8))
	canvas.draw_rect(Rect2(pos, Vector2(w * v, 14)), col)
	canvas.draw_rect(Rect2(pos, Vector2(w * v, 5)), Color(1, 1, 1, 0.18))
	canvas.draw_rect(Rect2(pos - Vector2(2, 2), Vector2(w + 4, 18)), Color(0.82, 0.62, 0.3), false, 1.0)

func _draw_hud() -> void:
	if menu:
		return
	var sz := _size()
	var gold := Color(0.95, 0.8, 0.5)
	canvas.draw_circle(Vector2(52, 52), 30, Color(0.12, 0.05, 0.03, 0.85))
	canvas.draw_arc(Vector2(52, 52), 30, 0, TAU, 40, gold, 2.0, true)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(52, 32), Vector2(65, 56), Vector2(58, 70), Vector2(46, 70), Vector2(39, 56), Vector2(47, 47), Vector2(50, 55)]), Color(0.95, 0.38, 0.08))
	_text(Vector2(94, 34), player.display_name() + "  ·  Povo da Brasa", 19, gold)
	_bar(Vector2(96, 44), 250, player.hp / 100.0, Color(0.68, 0.12, 0.09))
	_bar(Vector2(96, 68), 210, player.chi / 100.0, Color(0.92, 0.5, 0.1))
	if player.state == "charge":
		_bar(Vector2(sz.x / 2 - 90, sz.y * 0.72), 180, player.charge, Color(1.0, 0.65, 0.2))
	# minimapa orientado pela câmera
	var c := Vector2(sz.x - 92, 92)
	canvas.draw_circle(c, 74, Color(0.08, 0.07, 0.04, 0.72))
	canvas.draw_arc(c, 74, 0, TAU, 64, gold, 2.0, true)
	var proj := func(p: Vector3) -> Vector2:
		var d := Vector2(p.x - player.global_position.x, p.z - player.global_position.z).rotated(player.yaw) * 3.2
		return c + d.limit_length(70)
	for h in [Vector2(0, -17), Vector2(-10.5, -8), Vector2(-11, 4.5), Vector2(14, -10), Vector2(14.5, 6), Vector2(-8, -20)]:
		var p: Vector2 = proj.call(Vector3(h.x, 0, h.y))
		if p.distance_to(c) < 66:
			canvas.draw_rect(Rect2(p - Vector2(6, 5), Vector2(12, 10)), Color(0.6, 0.36, 0.25))
	for n in get_tree().get_nodes_in_group("target"):
		canvas.draw_circle(proj.call(n.global_position), 4, Color(0.9, 0.3, 0.2))
	for n in get_tree().get_nodes_in_group("npc"):
		canvas.draw_circle(proj.call(n.global_position), 4, Color(0.45, 0.85, 0.55))
	var dir := Vector2(sin(player.facing), cos(player.facing)).rotated(player.yaw)
	canvas.draw_colored_polygon(PackedVector2Array([c + dir * 10, c + dir.rotated(2.5) * 7, c + dir.rotated(-2.5) * 7]), Color.WHITE)
	_text(Vector2(c.x - 75, c.y + 94), "Vale de Aruna", 15, gold, 150, HORIZONTAL_ALIGNMENT_CENTER)
	if player.lock and not player.cam.is_position_behind(player.lock.global_position):
		var s: Vector2 = player.cam.unproject_position(player.lock.global_position + Vector3(0, 1.15, 0))
		for i in 4:
			var a := i * PI / 2 + Time.get_ticks_msec() * 0.002
			canvas.draw_arc(s, 24, a, a + 0.8, 10, Color(1, 0.75, 0.3), 3.0, true)
		_bar(s + Vector2(-45, -95), 90, max(0.0, player.lock.hp / 100.0), Color(0.75, 0.2, 0.12))
	for n in get_tree().get_nodes_in_group("npc"):
		if n.global_position.distance_to(player.global_position) < 2.6 and dlg_time <= 0:
			_text(Vector2(0, sz.y * 0.64), ("Toque em Falar — " if touch else "E — Falar com ") + n.title, 21, Color.WHITE, sz.x, HORIZONTAL_ALIGNMENT_CENTER)
	if dlg_time > 0:
		var w: float = min(680.0, sz.x - 40)
		var y := 130.0 if touch else sz.y - 160
		var r := Rect2((sz.x - w) / 2, y, w, 108)
		canvas.draw_rect(r, Color(0.06, 0.04, 0.025, 0.86))
		canvas.draw_rect(r, gold, false, 1.0)
		_text(r.position + Vector2(20, 30), dlg_title, 20, gold)
		canvas.draw_multiline_string(ThemeDB.fallback_font, r.position + Vector2(20, 58), dlg_text, HORIZONTAL_ALIGNMENT_LEFT, w - 40, 17, 3, Color(0.94, 0.91, 0.84))
	if toast_time > 0:
		_text(Vector2(0, sz.y * 0.58), toast_text, 20, Color(1, 0.6, 0.4), sz.x, HORIZONTAL_ALIGNMENT_CENTER)
	if touch:
		var base := origin if move_id >= 0 else Vector2(150, sz.y - 140)
		canvas.draw_circle(base, 82, Color(0, 0, 0, 0.25))
		canvas.draw_arc(base, 82, 0, TAU, 48, Color(1, 0.9, 0.7, 0.55), 2.0, true)
		canvas.draw_circle(knob if move_id >= 0 else base, 34, Color(1, 0.88, 0.65, 0.55))
		for b in BUTTONS:
			var p: Vector2 = sz + b[2]
			canvas.draw_circle(p, b[3], Color(0.55, 0.18, 0.06, 0.75) if pressed.values().has(b[0]) else Color(0.05, 0.035, 0.02, 0.5))
			canvas.draw_arc(p, b[3], 0, TAU, 40, Color(0.95, 0.78, 0.45, 0.8), 2.0, true)
			_text(p + Vector2(-b[3], 6), b[1], 16, Color.WHITE, b[3] * 2, HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(sz.x / 2 - 40, 34), "II Pausa", 18, gold, 80, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_text(Vector2(22, sz.y - 20), "Esc / P  pausa e controles", 15, Color(0.9, 0.86, 0.78))
