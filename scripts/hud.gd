class_name Hud
extends CanvasLayer
## Интерфейс: бодикам-оверлей (REC, время), здоровье, патроны, счёт, килфид, хитмаркер, пауза.

signal resume_pressed
signal menu_pressed

var root: Control
var mono: SystemFont
var hp_label: Label
var hp_bar: ColorRect
var hp_bar_bg: ColorRect
var ammo_label: Label
var weapon_label: Label
var score_label: Label
var timer_label: Label
var rec_label: Label
var cam_label: Label
var msg_label: Label
var sub_label: Label
var feed: VBoxContainer
var flash_rect: ColorRect
var hit_root: Control
var hit_tween: Tween
var death_label: Label
var pause_panel: Control
var dir_markers: Control
var reload_label: Label
var match_time := 0.0


func _init() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	mono = SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Lucida Console", "Courier New", "monospace"])
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	flash_rect = ColorRect.new()
	flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_rect.color = Color(0.8, 0.0, 0.0, 0.0)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash_rect)

	dir_markers = Control.new()
	dir_markers.set_anchors_preset(Control.PRESET_FULL_RECT)
	dir_markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dir_markers)

	# верх слева: REC + время
	rec_label = _label("", 22, Color(1, 1, 1))
	rec_label.position = Vector2(34, 26)
	cam_label = _label("", 18, Color(0.9, 0.9, 0.9))
	cam_label.position = Vector2(34, 56)
	# верх по центру: счёт
	score_label = _label("", 26, Color(1, 1, 1))
	_at(score_label, Control.PRESET_CENTER_TOP, -300, 22, 600, 40)
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_label = _label("", 22, Color(0.9, 0.9, 0.9))
	_at(timer_label, Control.PRESET_CENTER_TOP, -100, 58, 200, 30)
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# килфид справа
	feed = VBoxContainer.new()
	_at(feed, Control.PRESET_TOP_RIGHT, -460, 26, 430, 200)
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feed.alignment = BoxContainer.ALIGNMENT_BEGIN
	root.add_child(feed)
	# здоровье слева снизу
	hp_label = _label("100", 44, Color(1, 1, 1))
	_at(hp_label, Control.PRESET_BOTTOM_LEFT, 40, -110, 300, 50)
	hp_bar_bg = ColorRect.new()
	_at(hp_bar_bg, Control.PRESET_BOTTOM_LEFT, 40, -50, 260, 10)
	hp_bar_bg.color = Color(0, 0, 0, 0.5)
	hp_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hp_bar_bg)
	hp_bar = ColorRect.new()
	hp_bar.size = Vector2(260, 10)
	hp_bar.color = Color(0.3, 0.9, 0.35)
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bar_bg.add_child(hp_bar)
	# патроны справа снизу
	ammo_label = _label("30 / 120", 46, Color(1, 1, 1))
	_at(ammo_label, Control.PRESET_BOTTOM_RIGHT, -340, -112, 300, 60)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_label = _label("AK-47", 22, Color(0.85, 0.85, 0.85))
	_at(weapon_label, Control.PRESET_BOTTOM_RIGHT, -340, -52, 300, 30)
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	reload_label = _label("ПЕРЕЗАРЯДКА", 24, Color(1, 0.8, 0.2))
	_at(reload_label, Control.PRESET_CENTER, -120, 120, 240, 30)
	reload_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reload_label.visible = false
	# центр: сообщения
	msg_label = _label("", 54, Color(1, 1, 1))
	_at(msg_label, Control.PRESET_CENTER, -500, -230, 1000, 70)
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_label = _label("", 26, Color(0.9, 0.9, 0.9))
	_at(sub_label, Control.PRESET_CENTER, -500, -160, 1000, 40)
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_label = _label("", 28, Color(1, 0.85, 0.3))
	_at(death_label, Control.PRESET_CENTER_BOTTOM, -400, -190, 800, 40)
	death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_label.visible = false

	# прицел (увеличенный и чёткий для 2K)
	var cross := Control.new()
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cross)
	for r in [Rect2(-2, -2, 5, 5), Rect2(-22, -1, 14, 3), Rect2(9, -1, 14, 3), Rect2(-1, -22, 3, 14), Rect2(-1, 9, 3, 14)]:
		var cr := ColorRect.new()
		cr.position = r.position
		cr.size = r.size
		cr.color = Color(1, 1, 1, 0.85)
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cross.add_child(cr)
	# хитмаркер
	hit_root = Control.new()
	hit_root.set_anchors_preset(Control.PRESET_CENTER)
	hit_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hit_root.modulate.a = 0.0
	root.add_child(hit_root)
	for ang in [PI / 4.0, -PI / 4.0]:
		var hr := ColorRect.new()
		hr.position = Vector2(-14, -1)
		hr.size = Vector2(28, 3)
		hr.pivot_offset = Vector2(14, 1.5)
		hr.rotation = ang
		hr.color = Color.WHITE
		hr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hit_root.add_child(hr)
	_build_pause()


func _at(c: Control, preset: int, x: float, y: float, w: float, h: float) -> void:
	c.set_anchors_preset(preset as Control.LayoutPreset)
	c.offset_left = x
	c.offset_top = y
	c.offset_right = x + w
	c.offset_bottom = y + h


func _label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", mono)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	return l


func _build_pause() -> void:
	pause_panel = Control.new()
	pause_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_panel.visible = false
	root.add_child(pause_panel)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.65)
	pause_panel.add_child(dim)
	var box := VBoxContainer.new()
	_at(box, Control.PRESET_CENTER, -150, -90, 300, 180)
	box.add_theme_constant_override("separation", 14)
	pause_panel.add_child(box)
	var t := Label.new()
	t.text = "ПАУЗА"
	t.add_theme_font_size_override("font_size", 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var b1 := Button.new()
	b1.text = "Продолжить"
	b1.custom_minimum_size = Vector2(300, 52)
	b1.pressed.connect(func(): resume_pressed.emit())
	box.add_child(b1)
	var b2 := Button.new()
	b2.text = "В главное меню"
	b2.custom_minimum_size = Vector2(300, 52)
	b2.pressed.connect(func(): menu_pressed.emit())
	box.add_child(b2)


func set_pause(on: bool) -> void:
	pause_panel.visible = on


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		if pause_panel.visible:
			resume_pressed.emit()
		else:
			get_parent().call("toggle_pause")


func _process(delta: float) -> void:
	if not get_tree().paused:
		match_time += delta
	var secs := int(match_time)
	var dt := Time.get_datetime_dict_from_system()
	var stamp := "%04d-%02d-%02d  %02d:%02d:%02d" % [dt.year, dt.month, dt.day, dt.hour, dt.minute, dt.second]
	var blink := int(Time.get_ticks_msec() / 600) % 2 == 0
	rec_label.text = ("● " if blink else "  ") + "REC  %02d:%02d:%02d" % [secs / 3600, (secs / 60) % 60, secs % 60]
	rec_label.modulate = Color(1, 0.35, 0.3) if blink else Color(1, 1, 1)
	cam_label.text = stamp + "\nBODYCAM  UNIT-07"
	flash_rect.color.a = move_toward(flash_rect.color.a, 0.0, delta * 0.7)


func update_player(p: Player) -> void:
	hp_label.text = str(ceili(p.health))
	var f := clampf(p.health / 100.0, 0.0, 1.0)
	hp_bar.size.x = 260.0 * f
	hp_bar.color = Color(0.3, 0.9, 0.35).lerp(Color(0.95, 0.15, 0.1), 1.0 - f)
	if p.alive:
		var id := p.cur_id()
		ammo_label.text = "%d / %d" % [p.ammo[id], p.reserve[id]]
		ammo_label.modulate = Color(1, 0.4, 0.3) if p.ammo[id] <= 5 else Color.WHITE
		reload_label.visible = p.reloading
	else:
		ammo_label.text = "—"
		reload_label.visible = false


func on_weapon_changed(p: Player) -> void:
	weapon_label.text = Weapons.DATA[p.cur_id()]["name"]


func set_score(blue_alive: int, red_alive: int, blue_pts: int, red_pts: int, time_left: float, player_team: int) -> void:
	var c0 := "СИНИЕ" if player_team == 0 else "КРАСНЫЕ"
	var c1 := "КРАСНЫЕ" if player_team == 0 else "СИНИЕ"
	var a0 := blue_alive if player_team == 0 else red_alive
	var a1 := red_alive if player_team == 0 else blue_alive
	var p0 := blue_pts if player_team == 0 else red_pts
	var p1 := red_pts if player_team == 0 else blue_pts
	score_label.text = "%s %d  [%d : %d]  %d %s" % [c0, a0, p0, p1, a1, c1]
	score_label.add_theme_color_override("font_color", Color(0.55, 0.75, 1.0) if player_team == 0 else Color(1.0, 0.55, 0.5))
	var t := int(maxf(time_left, 0.0))
	timer_label.text = "%d:%02d" % [t / 60, t % 60]


func banner(text: String, sub := "", secs := 3.0) -> void:
	msg_label.text = text
	sub_label.text = sub
	msg_label.modulate.a = 1.0
	sub_label.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(secs)
	tw.tween_property(msg_label, "modulate:a", 0.0, 0.6)
	tw.parallel().tween_property(sub_label, "modulate:a", 0.0, 0.6)


func damage_flash(health: float) -> void:
	flash_rect.color.a = clampf(0.45 - health / 250.0, 0.2, 0.55)


func damage_direction(from: Vector3, me: Vector3, yaw: float) -> void:
	var d := from - me
	var ang := atan2(d.x, d.z) # мир
	var rel := (yaw + PI) - ang # угол относительно взгляда (+ = справа)
	var m := ColorRect.new()
	m.size = Vector2(90, 8)
	m.color = Color(1, 0.1, 0.05, 0.85)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := root.get_viewport_rect().size
	var c := vp * 0.5
	var r := 150.0
	m.pivot_offset = m.size * 0.5
	m.position = c + Vector2(sin(rel), -cos(rel)) * r - m.size * 0.5
	m.rotation = rel + PI * 0.5
	dir_markers.add_child(m)
	var tw := create_tween()
	tw.tween_property(m, "modulate:a", 0.0, 1.2)
	tw.tween_callback(m.queue_free)


func hit_marker(head: bool, killed: bool) -> void:
	hit_root.modulate = Color(1, 0.25, 0.2, 1) if (head or killed) else Color(1, 1, 1, 1)
	if hit_tween != null and hit_tween.is_valid():
		hit_tween.kill()
	hit_tween = create_tween()
	hit_tween.tween_property(hit_root, "modulate:a", 0.0, 0.3)


func add_kill(kname: String, kteam: int, vname: String, vteam: int, wname: String, head: bool) -> void:
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.custom_minimum_size = Vector2(430, 0)
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.add_theme_font_override("normal_font", mono)
	rt.add_theme_font_size_override("normal_font_size", 18)
	rt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	rt.add_theme_constant_override("outline_size", 4)
	var ck := "#6fa8ff" if kteam == 0 else "#ff7b70"
	var cv := "#6fa8ff" if vteam == 0 else "#ff7b70"
	rt.text = "[right][color=%s]%s[/color]  [color=#dddddd][%s]%s[/color]  [color=%s]%s[/color][/right]" % [ck, kname, wname, " ☠" if head else "", cv, vname]
	feed.add_child(rt)
	var tw := create_tween()
	tw.tween_interval(6.0)
	tw.tween_property(rt, "modulate:a", 0.0, 0.8)
	tw.tween_callback(rt.queue_free)
	while feed.get_child_count() > 6:
		feed.get_child(0).queue_free()
		break


func show_death(on: bool) -> void:
	death_label.visible = on
	if on:
		death_label.text = "ВЫ ПОГИБЛИ"


func set_spectating(who: String) -> void:
	death_label.visible = true
	death_label.text = "ВЫ ПОГИБЛИ  ·  наблюдение: %s  ·  ЛКМ — следующий" % who
