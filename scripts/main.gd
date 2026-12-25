extends Node
## Главное меню: выбор оружия, стороны и качества. Запускает матч 5 на 5 с ботами.

var menu_layer: CanvasLayer
var sel_weapon := "ak47"
var sel_team := 0
var quality := 2
var sens := 1.0
var game: Game
var stats_label: Label
var preview_holder: Node3D
var weapon_buttons := {}
var args: PackedStringArray


func _ready() -> void:
	Mats.init() # текстуры 2K начинают генерироваться, пока вы в меню
	args = OS.get_cmdline_user_args()
	_build_menu()
	if "--autostart" in args:
		if "--weapon=m4" in args:
			sel_weapon = "m4"
		_start()
	var quit_after_idx := args.find("--quit-after")
	if quit_after_idx >= 0 and quit_after_idx + 1 < args.size():
		get_tree().create_timer(maxf(0.0, float(args[quit_after_idx + 1]))).timeout.connect(get_tree().quit)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_F11:
		var m := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if m == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)


func _build_menu() -> void:
	menu_layer = CanvasLayer.new()
	add_child(menu_layer)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.03, 0.04, 0.06), Color(0.09, 0.11, 0.15)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 1)
	var tr := TextureRect.new()
	tr.texture = gt
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	menu_layer.add_child(tr)

	var title := Label.new()
	title.text = "BODYCAM 5v5"
	title.add_theme_font_size_override("font_size", 96)
	title.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
	title.position = Vector2(120, 80)
	menu_layer.add_child(title)
	var sub := Label.new()
	sub.text = "Тактический шутер от первого лица · 5 на 5 против ботов · вид с нагрудной камеры"
	sub.add_theme_font_size_override("font_size", 26)
	sub.add_theme_color_override("font_color", Color(0.65, 0.7, 0.78))
	sub.position = Vector2(126, 200)
	menu_layer.add_child(sub)

	var col := VBoxContainer.new()
	col.position = Vector2(126, 290)
	col.size = Vector2(680, 920)
	col.add_theme_constant_override("separation", 16)
	menu_layer.add_child(col)

	col.add_child(_h("ОРУЖИЕ"))
	var grp := ButtonGroup.new()
	var wrow := GridContainer.new()
	wrow.columns = 2
	wrow.add_theme_constant_override("h_separation", 14)
	wrow.add_theme_constant_override("v_separation", 14)
	col.add_child(wrow)
	for id in Weapons.ORDER:
		var b := Button.new()
		b.text = Weapons.DATA[id]["name"]
		b.toggle_mode = true
		b.button_group = grp
		b.custom_minimum_size = Vector2(330, 68)
		b.add_theme_font_size_override("font_size", 26)
		b.button_pressed = id == sel_weapon
		b.pressed.connect(_pick_weapon.bind(id))
		wrow.add_child(b)
		weapon_buttons[id] = b
	stats_label = Label.new()
	stats_label.add_theme_font_size_override("font_size", 22)
	stats_label.add_theme_color_override("font_color", Color(0.8, 0.85, 0.9))
	stats_label.custom_minimum_size = Vector2(674, 96)
	stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(stats_label)

	col.add_child(_h("СТОРОНА"))
	var tgrp := ButtonGroup.new()
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 14)
	col.add_child(trow)
	for t in 2:
		var tb := Button.new()
		tb.text = "Синие · Спецназ" if t == 0 else "Красные · ЧВК"
		tb.toggle_mode = true
		tb.button_group = tgrp
		tb.button_pressed = t == sel_team
		tb.custom_minimum_size = Vector2(330, 58)
		tb.add_theme_font_size_override("font_size", 24)
		tb.pressed.connect(func(): sel_team = t)
		trow.add_child(tb)

	col.add_child(_h("ГРАФИКА И УПРАВЛЕНИЕ"))
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 14)
	col.add_child(qrow)
	var ql := Label.new()
	ql.text = "Качество:"
	ql.add_theme_font_size_override("font_size", 24)
	qrow.add_child(ql)
	var ob := OptionButton.new()
	ob.add_item("Низкое — производительность", 0)
	ob.add_item("Среднее — сглаживание и тени", 1)
	ob.add_item("Ультра — Bodycam, TAA + MSAA 4x, SSAO/SSIL", 2)
	ob.select(quality)
	ob.custom_minimum_size = Vector2(360, 48)
	ob.item_selected.connect(func(i): quality = i)
	qrow.add_child(ob)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 14)
	col.add_child(srow)
	var sl := Label.new()
	sl.text = "Чувствительность:"
	sl.add_theme_font_size_override("font_size", 24)
	srow.add_child(sl)
	var hs := HSlider.new()
	hs.min_value = 0.3
	hs.max_value = 3.0
	hs.step = 0.05
	hs.value = sens
	hs.custom_minimum_size = Vector2(300, 36)
	hs.value_changed.connect(func(v): sens = v)
	srow.add_child(hs)

	var start := Button.new()
	start.text = "▶  НАЧАТЬ МАТЧ"
	start.custom_minimum_size = Vector2(674, 84)
	start.add_theme_font_size_override("font_size", 34)
	start.pressed.connect(_start)
	col.add_child(start)
	var quit := Button.new()
	quit.text = "Выход"
	quit.custom_minimum_size = Vector2(674, 54)
	quit.add_theme_font_size_override("font_size", 22)
	quit.pressed.connect(func(): get_tree().quit())
	col.add_child(quit)

	var help := Label.new()
	help.text = "WASD — ходьба · Shift — бег · Ctrl/C — присесть · Пробел — прыжок · ЛКМ — огонь · ПКМ — прицел\nR — перезарядка · 1/2 — оружие · Esc — пауза · F11 — полный экран"
	help.add_theme_font_size_override("font_size", 20)
	help.add_theme_color_override("font_color", Color(0.55, 0.6, 0.68))
	help.position = Vector2(126, 1340)
	menu_layer.add_child(help)

	# 3D-превью оружия (под 2K)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.position = Vector2(920, 180)
	svc.size = Vector2(1500, 1080)
	menu_layer.add_child(svc)
	var sv := SubViewport.new()
	sv.transparent_bg = true
	sv.msaa_3d = Viewport.MSAA_4X
	sv.size = Vector2i(1500, 1080)
	svc.add_child(sv)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.25, 1.7)
	cam.fov = 40
	sv.add_child(cam)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-35, 30, 0)
	l.light_energy = 1.6
	sv.add_child(l)
	var l2 := DirectionalLight3D.new()
	l2.rotation_degrees = Vector3(-10, -140, 0)
	l2.light_energy = 0.7
	l2.light_color = Color(0.6, 0.7, 1.0)
	sv.add_child(l2)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.55, 0.65)
	env.ambient_light_energy = 0.6
	we.environment = env
	sv.add_child(we)
	preview_holder = Node3D.new()
	sv.add_child(preview_holder)
	_pick_weapon(sel_weapon)


func _h(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Color(0.45, 0.7, 1.0))
	return l


func _pick_weapon(id: String) -> void:
	sel_weapon = id
	var d: Dictionary = Weapons.DATA[id]
	stats_label.text = "%s\nУрон: %d%s · Темп: %d выстр/мин · Магазин: %d · Перезарядка: %.1f с" % [
		d["desc"], int(d["dmg"]), (" ×%d дробин" % int(d["pellets"])) if int(d["pellets"]) > 1 else "",
		int(d["rpm"]), int(d["mag"]), float(d["reload"])]
	for c in preview_holder.get_children():
		c.queue_free()
	var w := Weapons.build(id, 1)
	var s := 1.5 if id == "pistol" else 1.0
	w.scale = Vector3(s, s, s)
	preview_holder.add_child(w)
	w.position = Vector3(0, 0, 0)


func _process(delta: float) -> void:
	if preview_holder != null and preview_holder.get_child_count() > 0:
		preview_holder.rotation.y += delta * 0.7
		preview_holder.rotation.x = -0.15


func _start() -> void:
	menu_layer.visible = false
	game = Game.new()
	game.player_weapon = sel_weapon
	game.player_team = sel_team
	game.quality = quality
	game.sens = sens
	game.back_to_menu.connect(_back)
	add_child(game)


func _back() -> void:
	if game != null:
		game.queue_free()
		game = null
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_layer.visible = true
