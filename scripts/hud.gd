class_name Hud
extends Control
## HUD e controles de toque (multitoque próprio), minimapa, mapa, diálogos, menus e pausa.
const CFG := "user://config.cfg"
var game: Game
var font: Font
var touches: Dictionary = {}     # dedo -> id do controle
var buttons: Array = []
var stick_center := Vector2.ZERO
var stick := Vector2.ZERO
var ui_scale := 1.0
var toast_text := ""
var toast_t := 0.0
var map_tex: ImageTexture
const MAP_PX := 1024
var big_map := false
var map_zoom := 1.0
var map_center := Vector2(512, 512)
var map_drag := 0.0
var panel: PanelContainer = null
var panel_key := ""
var show_fps := false
var keys: Dictionary = {}

func setup(g: Game) -> void:
	game = g
	font = ThemeDB.fallback_font
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c := ConfigFile.new()
	if c.load(CFG) == OK:
		ui_scale = c.get_value("ui", "scale", 1.0)
		game.sensitivity = c.get_value("ui", "sens", 1.0)
		show_fps = c.get_value("ui", "fps", false)
		game.sfx.enabled = c.get_value("ui", "sound", true)
		game.auto_res = c.get_value("ui", "auto_res", true)
		game.fps_cap = c.get_value("ui", "fps_cap", 60)
	game.set_fps_cap(game.fps_cap)
	game.toast.connect(func(t):
		toast_text = t
		toast_t = 3.8)
	_draw_map_texture()

func save_cfg() -> void:
	var c := ConfigFile.new()
	c.set_value("ui", "scale", ui_scale)
	c.set_value("ui", "sens", game.sensitivity)
	c.set_value("ui", "fps", show_fps)
	c.set_value("ui", "sound", game.sfx.enabled)
	c.set_value("ui", "quality", game.quality)
	c.set_value("ui", "auto_res", game.auto_res)
	c.set_value("ui", "fps_cap", game.fps_cap)
	c.save(CFG)

func to_map(p: Vector2) -> Vector2:
	return (p - Geo.MIN) * (MAP_PX / (Geo.MAX.x - Geo.MIN.x))

func _draw_map_texture() -> void:
	var img := Image.create(MAP_PX, MAP_PX, false, Image.FORMAT_RGBA8)
	img.fill(Color("39412f"))
	var line := func(a: Vector2, b: Vector2, w: int, col: Color) -> void:
		var pa := to_map(a)
		var pb := to_map(b)
		var n := int(pa.distance_to(pb) / maxf(1.0, w * 0.4)) + 1
		for i in n + 1:
			var p := pa.lerp(pb, float(i) / n)
			img.fill_rect(Rect2i(int(p.x) - w / 2, int(p.y) - w / 2, w, w), col)
	for r in game.world.rivers:
		var w := int(r.half * 2 * MAP_PX / (Geo.MAX.x - Geo.MIN.x))
		for i in range(1, r.pts.size()): line.call(r.pts[i - 1], r.pts[i], w, Color("3f7fb5"))
	for cls in [2, 1, 0]:
		for r in game.world.roads:
			if r.cls == cls:
				for i in range(1, r.pts.size()): line.call(r.pts[i - 1], r.pts[i], 4 - cls if cls < 2 else 1, Color("ffd166") if cls == 0 else (Color("e9e4d4") if cls == 1 else Color("9a9d92")))
	map_tex = ImageTexture.create_from_image(img)

# ── controles ──
func _layout() -> void:
	var w := size.x
	var h := size.y
	var u := 58.0 * ui_scale
	var safe := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	var left := 0.0
	var right := 0.0
	if OS.has_feature("mobile") and win.x > 0:
		var k := w / float(win.x)
		left = safe.position.x * k
		right = maxf(0.0, win.x - safe.end.x) * k
	buttons = []
	var add := func(id: String, label: String, x: float, y: float, r: float) -> void:
		buttons.append({"id": id, "label": label, "pos": Vector2(x, y), "r": r})
	var rx := w - right - 20
	var lx := left + 20
	add.call("pause", "II", rx - u * 0.55, u * 0.7, u * 0.5)
	add.call("map", "MAPA", rx - u * 1.8, u * 0.7, u * 0.55)
	add.call("inv", "BOLSA", rx - u * 3.1, u * 0.7, u * 0.55)
	stick_center = Vector2(lx + u * 2.2, h - u * 2.3)
	if game.car:
		add.call("gas", "ACEL", rx - u * 1.2, h - u * 1.6, u * 1.15)
		add.call("brake", "FREIO", rx - u * 3.6, h - u * 1.2, u * 0.95)
		add.call("hand", "MÃO", rx - u * 1.0, h - u * 3.9, u * 0.75)
		add.call("enter", "SAIR", rx - u * 3.1, h - u * 3.4, u * 0.75)
		add.call("horn", "BUZ", rx - u * 4.9, h - u * 2.9, u * 0.65)
		add.call("action", "AÇÃO", rx - u * 2.6, h - u * 5.3, u * 0.7)
		if game.weapon != "punho": add.call("attack", "ATIRAR", rx - u * 5.6, h - u * 1.1, u * 0.75)
	else:
		add.call("attack", "ATACAR", rx - u * 1.3, h - u * 1.6, u * 1.0)
		add.call("run", "CORRER", rx - u * 3.5, h - u * 1.2, u * 0.85)
		add.call("jump", "PULAR", rx - u * 1.0, h - u * 3.8, u * 0.72)
		add.call("action", "AÇÃO", rx - u * 2.9, h - u * 3.2, u * 0.82)
		add.call("enter", "CARRO", rx - u * 4.9, h - u * 2.8, u * 0.72)
		add.call("weapon", "ARMA", rx - u * 2.6, h - u * 5.3, u * 0.62)

func _press(id: String) -> void:
	match id:
		"pause": open_pause()
		"map": toggle_map()
		"inv": game.open_inventory()
		"enter": game.enter_exit()
		"horn": game.horn()
		"action": game.action()
		"attack":
			game.input.fire = true
			game.attack()
		"jump": game.jump()
		"weapon": game.cycle_weapon()
		"gas": game.input.gas = true
		"brake": game.input.brake = true
		"hand": game.input.hand = true
		"run": game.input.run = true

func _release(id: String) -> void:
	match id:
		"attack": game.input.fire = false
		"gas": game.input.gas = false
		"brake": game.input.brake = false
		"hand": game.input.hand = false
		"run": game.input.run = false
		"stick":
			stick = Vector2.ZERO
			game.input.move = Vector2.ZERO

func release_all() -> void:
	for i in touches: _release(touches[i])
	touches.clear()

func _move_stick(p: Vector2) -> void:
	var v := (p - stick_center) / (90.0 * ui_scale)
	var over := v.length()
	v = v.limit_length(1.0)
	stick = v
	if v.length() < 0.12: v = Vector2.ZERO
	game.input.move = Vector2(v.x, 0.0 if game.car else -v.y)
	if game.car == null: game.input.run = over > 1.45 or "run" in touches.values()

func _touch_down(i: int, p: Vector2) -> void:
	if panel: return
	if big_map:
		touches[i] = "mapdrag"
		map_drag = 0.0
		return
	if not game.dialog.is_empty():
		if game.choice.is_empty(): game.advance()
		return
	for b in buttons:
		if p.distance_to(b.pos) <= b.r * 1.12:
			touches[i] = b.id
			_press(b.id)
			return
	if p.x < size.x * 0.4 and p.y > size.y * 0.35:
		touches[i] = "stick"
		stick_center = p.clamp(Vector2(110, size.y * 0.45), Vector2(size.x * 0.36, size.y - 100))
		_move_stick(p)
	else:
		touches[i] = "look"

func _input(e: InputEvent) -> void:
	if game == null or not visible: return
	if e is InputEventScreenTouch:
		if e.pressed: _touch_down(e.index, e.position)
		elif touches.has(e.index):
			var id: String = touches[e.index]
			if id == "mapdrag" and map_drag < 12.0: _map_tap(e.position)
			_release(id)
			touches.erase(e.index)
	elif e is InputEventScreenDrag and touches.has(e.index):
		match touches[e.index]:
			"stick": _move_stick(e.position)
			"look": game.look(e.relative)
			"mapdrag":
				map_drag += e.relative.length()
				map_center -= e.relative / _map_scale()
	elif e is InputEventKey and not e.echo:
		_key(e.keycode, e.pressed)

func _key(k: int, down: bool) -> void:
	keys[k] = down
	var v := Vector2(int(keys.get(KEY_D, false)) - int(keys.get(KEY_A, false)), int(keys.get(KEY_W, false)) - int(keys.get(KEY_S, false)))
	game.input.move = Vector2(v.x, 0.0 if game.car else v.y)
	game.input.gas = keys.get(KEY_W, false) and game.car != null
	game.input.brake = keys.get(KEY_S, false) and game.car != null
	game.input.run = keys.get(KEY_SHIFT, false)
	game.input.hand = keys.get(KEY_SPACE, false) and game.car != null
	if not down: return
	match k:
		KEY_F: game.enter_exit()
		KEY_E: game.action()
		KEY_J: game.attack()
		KEY_Q: game.cycle_weapon()
		KEY_M: toggle_map()
		KEY_SPACE: game.jump()
		KEY_ENTER: game.advance()
		KEY_ESCAPE: back()

func back() -> void:
	if big_map: toggle_map()
	elif not game.menu.is_empty(): game.close_menu()
	elif panel and panel_key == "pause": _close_pause()
	else: open_pause()

# ── mapa ──
func toggle_map() -> void:
	big_map = not big_map
	release_all()
	game.paused = big_map
	if big_map:
		map_center = to_map(game.pos)
		map_zoom = 2.2

func _map_scale() -> float:
	return size.y / MAP_PX * map_zoom

func _map_tap(p: Vector2) -> void:
	if p.x > size.x - 130 and p.y < 90: return toggle_map()
	if p.x > size.x - 110:
		if absf(p.y - size.y * 0.45) < 45: map_zoom = minf(5.0, map_zoom * 1.4)
		if absf(p.y - size.y * 0.62) < 45: map_zoom = maxf(1.0, map_zoom / 1.4)
		if absf(p.y - size.y * 0.79) < 45: game.set_waypoint(null)
		return
	var m := map_center + (p - size / 2) / _map_scale()
	game.set_waypoint(m / (MAP_PX / (Geo.MAX.x - Geo.MIN.x)) + Geo.MIN)

# ── painéis (diálogo com escolha, lojas, pausa) ──
func _button(text: String, cb: Callable, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.custom_minimum_size = Vector2(0, 56)
	b.add_theme_font_size_override("font_size", 22)
	b.clip_text = true
	b.pressed.connect(cb)
	return b

func _make_panel(title: String, entries: Array) -> void:
	_drop_panel()
	release_all()
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.08, 0.1, 0.94)
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(18)
	sb.border_color = Color("f9a825")
	sb.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", Color("ffca28"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for e in entries: list.add_child(e)
	sc.add_child(list)
	var w := minf(700.0, size.x - 80)
	sc.custom_minimum_size = Vector2(w, minf(entries.size() * 60.0 + 8, size.y - 170))
	v.add_child(sc)
	panel.add_child(v)
	add_child(panel)
	panel.position = Vector2((size.x - w - 36) / 2, maxf(16.0, (size.y - sc.custom_minimum_size.y - 100) / 2))

func _drop_panel() -> void:
	if panel:
		panel.queue_free()
		panel = null
		panel_key = ""

func open_pause() -> void:
	game.paused = true
	var e: Array = []
	e.append(_button("Continuar", _close_pause))
	e.append(_button("Gráficos: " + Game.QUALITY[game.quality].name, func():
		game.set_quality((game.quality + 1) % 3)
		save_cfg()
		open_pause()))
	e.append(_button("Tamanho dos controles: %d%%" % roundi(ui_scale * 100), func():
		ui_scale = 0.8 if ui_scale >= 1.29 else ui_scale + 0.15
		save_cfg()
		open_pause()))
	e.append(_button("Sensibilidade da câmera: %.1fx" % game.sensitivity, func():
		game.sensitivity = 0.5 if game.sensitivity >= 1.9 else game.sensitivity + 0.25
		save_cfg()
		open_pause()))
	e.append(_button("Som: " + ("ligado" if game.sfx.enabled else "desligado"), func():
		game.sfx.enabled = not game.sfx.enabled
		save_cfg()
		open_pause()))
	e.append(_button("Resolução automática: " + ("sim" if game.auto_res else "não"), func():
		game.auto_res = not game.auto_res
		save_cfg()
		open_pause()))
	e.append(_button("Limite de quadros: %d" % game.fps_cap, func():
		game.set_fps_cap(30 if game.fps_cap == 60 else 60)
		save_cfg()
		open_pause()))
	e.append(_button("Medidor de desempenho: " + ("sim" if show_fps else "não"), func():
		show_fps = not show_fps
		save_cfg()
		open_pause()))
	e.append(_button("Salvar e sair", func():
		game.persist()
		get_tree().quit()))
	_make_panel("PAUSA", e)
	panel_key = "pause"

func _close_pause() -> void:
	_drop_panel()
	game.paused = false

func _sync_panel() -> void:
	if panel_key == "pause": return
	var key := ""
	if not game.choice.is_empty(): key = "choice"
	elif not game.menu.is_empty(): key = "menu%d" % game.menu.hash()
	if key == panel_key: return
	_drop_panel()
	if key == "": return
	var e: Array = []
	if key == "choice":
		for i in game.choice.size():
			e.append(_button(game.choice[i][0], func(): game.choose(i)))
		var q := Label.new()
		q.text = game.dialog[0][1]
		q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		q.add_theme_font_size_override("font_size", 22)
		q.custom_minimum_size = Vector2(minf(700.0, size.x - 80), 100)
		e.push_front(q)
		_make_panel(game.dialog[0][0], e)
	else:
		for it in game.menu.items:
			var run: Callable = it.run
			e.append(_button(it.label + ("   ·   " + it.detail if it.detail != "" else ""), func(): run.call(), it.disabled))
		e.append(_button("Fechar", game.close_menu))
		_make_panel(game.menu.title, e)
	panel_key = key

func _process(dt: float) -> void:
	if game == null: return
	toast_t -= dt
	_layout()
	_sync_panel()
	queue_redraw()

# ── desenho ──
func _text(p: Vector2, t: String, s: int, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var o := p
	if align == HORIZONTAL_ALIGNMENT_CENTER and width < 0:
		width = 2000.0
		o.x -= 1000.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		width = 2000.0
		o.x -= 2000.0
	draw_string_outline(font, o, t, align, width, s, 6, Color(0, 0, 0, 0.85))
	draw_string(font, o, t, align, width, s, col)

func _dot(c: Vector2, col: Color, r := 5.0) -> void:
	draw_circle(c, r + 1.5, Color.BLACK)
	draw_circle(c, r, col)

func _poi_color(q: Dictionary) -> Color:
	var m := {"home": "00e676", "food": "ff9100", "guns": "b0bec5", "clothes": "f06292", "garage": "a1887f", "fuel": "ffee58", "property": "ce93d8", "landmark": "80deea", "mirante": "80deea"}
	if q.kind == "property" and game.s.owned.has(q.id): return Color("00e676")
	return Color(m[q.kind])

func _minimap() -> void:
	var r := 92.0
	var c := Vector2(20 + r, 20 + r)
	if OS.has_feature("mobile"):
		c.x += DisplayServer.get_display_safe_area().position.x * size.x / maxf(1.0, DisplayServer.window_get_size().x)
	var view := 190.0 if game.car else 120.0
	var k := r / view
	var yaw := game.cam_yaw
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 40:
		var d := Vector2.from_angle(TAU * i / 40.0) * r
		pts.append(c + d)
		uvs.append(to_map(game.pos + d.rotated(-yaw) / k) / MAP_PX)
	draw_circle(c, r + 4, Color(0, 0, 0, 0.7))
	draw_colored_polygon(pts, Color.WHITE, uvs, map_tex)
	var at := func(p: Vector2) -> Vector2: return ((p - game.pos) * k).rotated(yaw)
	if game.gps.size() > 1:
		for i in range(1, game.gps.size()):
			var a: Vector2 = at.call(game.gps[i - 1])
			var b: Vector2 = at.call(game.gps[i])
			if a.length() < r and b.length() < r: draw_line(c + a, c + b, Color("d500f9"), 4.0)
	for q in Geo.pois.values():
		if q.kind != "landmark" and q.kind != "mirante":
			var p: Vector2 = at.call(q.pos)
			if p.length() < r - 4: _dot(c + p, _poi_color(q), 3.5)
	var t = game.target()
	var col := Color("ffd600")
	if t == null and not game.next_mission().is_empty():
		t = Game.at_of(game.next_mission().at)
		col = Color("29b6f6")
	if t != null:
		var p: Vector2 = at.call(t)
		_dot(c + p.limit_length(r - 6), col, 6.5)
	for f in game.fighters:
		if f.dead == 0.0:
			var p: Vector2 = at.call(f.pos)
			if p.length() < r: _dot(c + p, Color("2979ff") if f.kind == "cop" else Color("ff1744"), 4)
	for v in game.cops:
		var p: Vector2 = at.call(v.pos)
		_dot(c + p.limit_length(r - 6), Color("2979ff") if int(game.time * 4) % 2 == 0 else Color("ff1744"), 5)
	var h: float = game.car.h if game.car else game.heading
	draw_set_transform(c, yaw + PI - h, Vector2.ONE)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -10), Vector2(7, 8), Vector2(0, 4), Vector2(-7, 8)]), Color.WHITE)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	draw_arc(c, r, 0, TAU, 48, Color("f9a825"), 2.5)

## Painel de desempenho, para descobrir o gargalo no próprio celular.
func _monitor() -> void:
	var m := func(id: int) -> float: return Performance.get_monitor(id)
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var fps := Engine.get_frames_per_second()
	var lines := [
		"%d FPS · quadro %.1f ms · resolução 3D %d%%" % [fps, 1000.0 / maxf(1.0, fps), roundi(game.res_scale * 100)],
		"lógica %.1f ms · desenho (CPU) %.1f ms" % [m.call(Performance.TIME_PROCESS) * 1000.0, RenderingServer.viewport_get_measured_render_time_cpu(vp)],
		"%d desenhos · %d mil triângulos · %d objetos" % [m.call(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), m.call(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, m.call(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)],
		"vídeo %d MB · nós %d" % [m.call(Performance.RENDER_VIDEO_MEM_USED) / 1048576, m.call(Performance.OBJECT_NODE_COUNT)],
		"%d veículos · %d pessoas · %d blocos" % [game.traffic.cars.size(), game.traffic.peds.size(), game.world.chunks.size()],
	]
	for i in lines.size():
		_text(Vector2(20, 284 + i * 22), lines[i], 16, Color("b2ff59"))

func _draw_big_map() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.05, 0.04, 0.97))
	var k := _map_scale()
	var org := size / 2 - map_center * k
	draw_texture_rect(map_tex, Rect2(org, Vector2(MAP_PX, MAP_PX) * k), false)
	var sp := func(p: Vector2) -> Vector2: return org + to_map(p) * k
	for i in range(1, game.gps.size()):
		draw_line(sp.call(game.gps[i - 1]), sp.call(game.gps[i]), Color("d500f9"), 4.0)
	if map_zoom < 3.0:
		for b in Geo.bairros: _text(sp.call(b.pos), b.name, 14, Color("ffe082"), HORIZONTAL_ALIGNMENT_CENTER)
	for q in Geo.pois.values():
		var p: Vector2 = sp.call(q.pos)
		_dot(p, _poi_color(q), 6)
		if map_zoom >= 3.0: _text(p + Vector2(0, -12), q.name, 15, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	if game.waypoint != null: _dot(sp.call(game.waypoint), Color("d500f9"), 9)
	if not game.next_mission().is_empty(): _dot(sp.call(Game.at_of(game.next_mission().at)), Color("29b6f6"), 10)
	if game.target() != null: _dot(sp.call(game.target()), Color("ffd600"), 10)
	_dot(sp.call(game.pos), Color.WHITE, 8)
	_text(Vector2(20, 40), "Toque no mapa para marcar a rota · arraste para mover", 20)
	for b in [["FECHAR", 45.0], ["+", size.y * 0.45], ["−", size.y * 0.62], ["LIMPAR", size.y * 0.79]]:
		draw_circle(Vector2(size.x - 60, b[1]), 40, Color(0, 0, 0, 0.75))
		_text(Vector2(size.x - 60, b[1] + 8), b[0], 30 if b[0].length() == 1 else 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)

func _draw() -> void:
	if game == null: return
	if big_map: return _draw_big_map()
	var w := size.x
	var h := size.y
	_minimap()
	var s: Dictionary = game.s
	var x := w - 24
	_text(Vector2(x, 112), "R$ %d" % s.money, 34, Color("69f0ae"), HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(x - 220, 122, 220, 14), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(x - 218, 124, 216 * clampf(s.health / 100.0, 0, 1), 10), Color("ef5350"))
	var hour := int(s.hour)
	var minute := int(fmod(s.hour, 1.0) * 60)
	_text(Vector2(x, 164), "%02d:%02d" % [hour, minute], 22, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	var wn: String = {"punho": "Punhos", "pistola": "Pistola", "smg": "SMG"}[game.weapon]
	if game.weapon != "punho": wn += "  %d" % s.ammo[game.weapon]
	_text(Vector2(x, 190), wn, 20, Color("cfd8dc"), HORIZONTAL_ALIGNMENT_RIGHT)
	if game.stars > 0: _text(Vector2(x, 222), "★".repeat(game.stars) + "☆".repeat(5 - game.stars), 30, Color("ffca28"), HORIZONTAL_ALIGNMENT_RIGHT)
	var b := Geo.bairro(game.pos)
	var place: String = "Mirante da Estaiada" if game.on_mirante else (b.name + (" · Timon, MA" if b.style == "timon" else ""))
	_text(Vector2(20, 232), place, 22, Color("ffe082"))
	var obj := game.objective()
	if obj != "":
		var fs := 21
		var max_w := w * 0.46
		draw_multiline_string_outline(font, Vector2(w * 0.24, 30), obj, HORIZONTAL_ALIGNMENT_CENTER, max_w, fs, 3, 6, Color(0, 0, 0, 0.85))
		draw_multiline_string(font, Vector2(w * 0.24, 30), obj, HORIZONTAL_ALIGNMENT_CENTER, max_w, fs, 3, Color.WHITE)
	var tm := game.timer
	if tm < 0 and game.job.get("stage") == 1: tm = game.job.t
	if tm > 0: _text(Vector2(w / 2, 100), "%d s" % ceili(tm), 30, Color("ff8a65"), HORIZONTAL_ALIGNMENT_CENTER)
	var t = game.target()
	if t != null: _text(Vector2(20, 258), "Alvo a %d m" % roundi(t.distance_to(game.pos) / Geo.SCALE), 18)
	if game.car:
		var c := game.car
		_text(Vector2(w / 2, h - 66), "%d km/h" % roundi(absf(c.speed) * 3.6), 40, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(w / 2, h - 32), "%s · tanque %d%% · lataria %d%%" % [c.spec.name, roundi(c.fuel), maxi(0, roundi(c.hp / c.spec.hp * 100))], 18, Color("cfd8dc"), HORIZONTAL_ALIGNMENT_CENTER)
	if show_fps: _monitor()
	if toast_t > 0:
		_text(Vector2(w / 2, h * 0.27), toast_text, 24, Color("fff59d"), HORIZONTAL_ALIGNMENT_CENTER)
	if not game.dialog.is_empty() and game.choice.is_empty():
		var line: Array = game.dialog[0]
		var r := Rect2(w * 0.14, h - 210, w * 0.72, 186)
		draw_rect(r, Color(0.05, 0.06, 0.08, 0.93))
		draw_rect(r, Color("f9a825"), false, 2.0)
		_text(r.position + Vector2(24, 36), line[0], 24, Color("ffca28"))
		draw_multiline_string(font, r.position + Vector2(24, 72), line[1], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 48, 22, 4)
		_text(r.position + Vector2(r.size.x - 18, r.size.y - 12), "toque para continuar ▶", 16, Color("90a4ae"), HORIZONTAL_ALIGNMENT_RIGHT)
		return
	if panel: return
	var p := game.prompt_text()
	if p != "": _text(Vector2(w / 2, h * 0.72), p, 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	# joystick
	var sr := 90.0 * ui_scale
	draw_circle(stick_center, sr, Color(0, 0, 0, 0.28))
	draw_arc(stick_center, sr, 0, TAU, 40, Color(1, 1, 1, 0.35), 2.0)
	draw_circle(stick_center + stick * sr * 0.7, sr * 0.4, Color(1, 1, 1, 0.55))
	if game.car:
		_text(stick_center + Vector2(-sr + 14, 10), "◀", 30)
		_text(stick_center + Vector2(sr - 40, 10), "▶", 30)
	var held := touches.values()
	for bt in buttons:
		draw_circle(bt.pos, bt.r, Color(0.98, 0.66, 0.15, 0.75) if bt.id in held else Color(0, 0, 0, 0.4))
		draw_arc(bt.pos, bt.r, 0, TAU, 32, Color(1, 1, 1, 0.4), 2.0)
		var fs := int(clampf(bt.r * 0.38, 13, 26))
		_text(bt.pos + Vector2(0, fs * 0.36), bt.label, fs, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
