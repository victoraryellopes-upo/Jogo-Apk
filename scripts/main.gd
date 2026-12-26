extends Node
## Tela inicial, carregamento e botão voltar do Android.
var ui: CanvasLayer
var menu: Control
var game: Game
var hud: Hud
var quality := 1

func _ready() -> void:
	get_tree().quit_on_go_back = false
	Geo.setup()
	var c := ConfigFile.new()
	if c.load(Hud.CFG) == OK: quality = c.get_value("ui", "quality", 1)
	ui = CanvasLayer.new()
	add_child(ui)
	_menu()

func _menu() -> void:
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([Color("2b1555"), Color("e8622c"), Color("1a0f14")])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_to = Vector2(0, 1)
	bg.texture = gt
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	var label := func(t: String, s: int, col: Color) -> void:
		var l := Label.new()
		l.text = t
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", s)
		l.add_theme_color_override("font_color", col)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 10)
		v.add_child(l)
	label.call("GTA TERESINA", 86, Color("ffca28"))
	label.call("DEFINITIVE REMASTER · O crime tem endereço", 26, Color.WHITE)
	var button := func(t: String, cb: Callable) -> void:
		var b := Button.new()
		b.text = t
		b.custom_minimum_size = Vector2(420, 68)
		b.add_theme_font_size_override("font_size", 28)
		b.pressed.connect(cb)
		v.add_child(b)
	if Game.has_save(): button.call("Continuar", func(): _start(false))
	button.call("Novo jogo", func(): _start(true))
	var qb := Button.new()
	qb.text = "Gráficos: " + Game.QUALITY[quality].name
	qb.custom_minimum_size = Vector2(420, 56)
	qb.pressed.connect(func():
		quality = (quality + 1) % 3
		qb.text = "Gráficos: " + Game.QUALITY[quality].name)
	v.add_child(qb)
	label.call("Mapa © colaboradores do OpenStreetMap (ODbL) · Animações e árvores: Quaternius (CC0)", 16, Color("cfd8dc"))
	center.add_child(v)
	menu.add_child(center)
	ui.add_child(menu)

func _start(fresh: bool) -> void:
	for n in menu.find_children("*", "Button", true, false): n.disabled = true
	var l := Label.new()
	l.text = "Construindo Teresina..."
	l.add_theme_font_size_override("font_size", 28)
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 30)
	menu.add_child(l)
	await get_tree().process_frame
	await get_tree().process_frame
	game = Game.new()
	add_child(game)
	game.start(fresh, quality)
	hud = Hud.new()
	ui.add_child(hud)
	hud.setup(game)
	menu.queue_free()
	menu = null

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if hud: hud.back()
		else: get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_PAUSED and hud:
		hud.release_all()
		game.persist()
