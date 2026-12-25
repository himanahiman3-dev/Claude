class_name Player
extends Soldier
## Игрок: вид от первого лица с камеры на груди (bodycam) + жёсткая тряска камеры при попадании в голову.

var cam: Camera3D
var cam_pivot: Node3D
var view: Node3D
var view_weapon: Node3D
var view_hands: Node3D
var sens := 0.0022
var bob_t := 0.0
var kick_vis := 0.0
var sway := Vector2.ZERO
var mouse_delta := Vector2.ZERO
var fire_prev := false
var aiming := false
var sprinting := false
var spec_target: Soldier
var spec_idx := 0
var hud
var recoil_view := 0.0
var landed_dip := 0.0
var was_on_floor := true
var view_rest := Vector3.ZERO
var head_shake_t := 0.0
var head_shake_total := 0.65


func setup_player() -> void:
	cam_pivot = Node3D.new()
	cam_pivot.position = Vector3(0, 1.38, 0)
	add_child(cam_pivot)
	cam = Camera3D.new()
	cam.fov = 96.0
	cam.near = 0.035
	cam.far = 500.0
	cam.cull_mask = 1048575 & ~2
	cam_pivot.add_child(cam)
	cam.make_current()
	view = Node3D.new()
	cam.add_child(view)
	var listener := AudioListener3D.new()
	cam.add_child(listener)
	listener.make_current()
	_build_view()


func on_equipped() -> void:
	if cam != null:
		_build_view()


func _build_view() -> void:
	if view_weapon != null and is_instance_valid(view_weapon):
		view_weapon.queue_free()
	var id := weapons[cur]
	var d: Dictionary = Weapons.DATA[id]
	view_weapon = Weapons.build(id, 1)
	view.add_child(view_weapon)
	view_rest = Vector3(0.15, -0.2, -0.34) if id != "pistol" else Vector3(0.1, -0.15, -0.3)
	view_weapon.position = view_rest
	# Руки от первого лица тоже полностью процедурные: рукава, манжеты и перчатки.
	var glove := Mats.flat(Color(0.025, 0.03, 0.035), 0.92)
	var sleeve := Mats.uniform(team)
	var cuff := Mats.flat(Color(0.07, 0.08, 0.085), 0.88)
	var gr: Vector3 = d["grip_r"]
	var gl: Vector3 = d["grip_l"]
	Util.capsule(view_weapon, 0.052, 0.48, gr + Vector3(0.12, -0.12, 0.25), sleeve)
	Util.capsule(view_weapon, 0.052, 0.5, gl + Vector3(-0.13, -0.14, 0.27), sleeve)
	Util.sphere(view_weapon, 0.062, gr, glove)
	Util.sphere(view_weapon, 0.062, gl, glove)
	Util.cyl(view_weapon, 0.054, 0.045, gr + Vector3(0.11, -0.09, 0.04), cuff)
	Util.cyl(view_weapon, 0.054, 0.045, gl + Vector3(-0.12, -0.10, 0.05), cuff)
	for finger in 4:
		var fx := -0.025 + float(finger) * 0.017
		Util.segment(view_weapon, gr + Vector3(fx, -0.012, -0.012), gr + Vector3(fx, -0.038, 0.07), 0.008, glove)
		Util.segment(view_weapon, gl + Vector3(fx, -0.012, -0.012), gl + Vector3(fx, -0.038, 0.07), 0.008, glove)
	muzzle = view_weapon.get_node("Muzzle")
	if flash_root != null and is_instance_valid(flash_root):
		flash_root.queue_free()
	_make_flash()
	for c in flash_root.get_children():
		if c is MeshInstance3D:
			c.layers = 1
	if hud != null:
		hud.on_weapon_changed(self)


func tracer_start() -> Vector3:
	return muzzle.global_position if muzzle != null else cam.global_position


func eye_pos() -> Vector3:
	return cam.global_position if cam != null else super.eye_pos()


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		mouse_delta += mm.relative
		if alive and not frozen:
			yaw -= mm.relative.x * sens
			pitch = clampf(pitch - mm.relative.y * sens, -1.45, 1.45)
	elif event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if alive:
			if k == KEY_R:
				start_reload()
			elif k == KEY_1 and weapons.size() > 0:
				equip(0)
			elif k == KEY_2 and weapons.size() > 1:
				equip(1)
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if not alive and mb.button_index == MOUSE_BUTTON_LEFT:
			spec_idx += 1
		elif alive and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN) and weapons.size() > 1:
			equip(1 - cur)
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	tick(delta)
	if not alive:
		_spectate(delta)
		return
	var moving_in := Vector2.ZERO
	if not frozen:
		if Input.is_physical_key_pressed(KEY_W):
			moving_in.y -= 1
		if Input.is_physical_key_pressed(KEY_S):
			moving_in.y += 1
		if Input.is_physical_key_pressed(KEY_A):
			moving_in.x -= 1
		if Input.is_physical_key_pressed(KEY_D):
			moving_in.x += 1
	moving_in = moving_in.normalized()
	rotation.y = yaw
	want_crouch = Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_C)
	aiming = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not frozen and not reloading
	sprinting = Input.is_physical_key_pressed(KEY_SHIFT) and moving_in.y < 0 and not want_crouch and not aiming and not frozen
	var spd := 3.9
	if sprinting:
		spd = 6.6
	elif want_crouch:
		spd = 2.0
	elif aiming:
		spd = 2.6
	var wish := (global_transform.basis * Vector3(moving_in.x, 0, moving_in.y)).normalized()
	if Input.is_physical_key_pressed(KEY_SPACE) and is_on_floor() and not frozen and not want_crouch:
		velocity.y = 6.4
	apply_motion(delta, wish, spd if not frozen else 0.0)
	if not was_on_floor and is_on_floor():
		landed_dip = 0.06
	was_on_floor = is_on_floor()
	animate(delta)

	var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if held and not sprinting:
		var d := cur_data()
		if bool(d["auto"]) or not fire_prev:
			var mul := 1.0 + clampf(speed_h / 4.0, 0.0, 1.5) * 1.2
			if not is_on_floor():
				mul += 2.0
			if want_crouch:
				mul *= 0.6
			if aiming:
				mul *= 0.45
			var aim_dir := -cam.global_transform.basis.z
			try_fire(cam.global_position, aim_dir, mul)
	fire_prev = held
	_update_camera(delta)


func on_fired(d: Dictionary) -> void:
	var rc := float(d["recoil"]) * (0.65 if aiming else 1.0) * (0.7 if want_crouch else 1.0)
	pitch = clampf(pitch + rc * randf_range(0.8, 1.2), -1.45, 1.45)
	yaw += randf_range(-0.4, 0.4) * rc
	recoil_view = minf(recoil_view + float(d["view_kick"]), 0.2)
	kick_vis += rc * 0.8


func on_hit_confirm(_victim: Soldier, head: bool, killed: bool) -> void:
	if hud != null:
		hud.hit_marker(head, killed)
	Sfx.play2d(game, "headshot" if head else "hit", -6.0)


func on_damaged(attacker: Soldier, _dmg: float) -> void:
	if hud != null:
		hud.damage_flash(health)
	if attacker != null and hud != null:
		hud.damage_direction(attacker.global_position, global_position, yaw)


func on_head_damaged(_attacker: Soldier, _dmg: float, duration: float) -> void:
	# Вызывается Soldier.take_damage отдельно от обычного попадания.
	var dur := maxf(duration, 0.1)
	head_shake_total = dur
	head_shake_t = dur
	pitch = clampf(pitch + randf_range(0.14, 0.26), -1.45, 1.45)
	yaw += randf_range(-0.22, 0.22)


func _update_camera(delta: float) -> void:
	var base_y := 1.38 - 0.4 * crouch_t
	bob_t += speed_h * delta * (1.5 if sprinting else 1.9)
	var k := clampf(speed_h / 4.0, 0.0, 1.5)
	landed_dip = move_toward(landed_dip, 0.0, delta * 0.4)

	var shake_pos := Vector3.ZERO
	var shake_rot := Vector3.ZERO
	if head_shake_t > 0.0:
		head_shake_t = maxf(0.0, head_shake_t - delta)
		var env := head_shake_t / head_shake_total
		var t_ms := Time.get_ticks_msec() * 0.055
		shake_pos = Vector3(
			sin(t_ms * 1.7) * 0.075 * env,
			cos(t_ms * 2.3) * 0.075 * env,
			sin(t_ms * 1.9) * 0.04 * env
		)
		shake_rot = Vector3(
			sin(t_ms * 2.1) * 0.18 * env,
			cos(t_ms * 1.6) * 0.16 * env,
			sin(t_ms * 2.7) * 0.24 * env
		)

	var body_sway := Vector3(sin(bob_t * 0.5) * 0.024 * k, sin(bob_t) * 0.026 * k - landed_dip, cos(bob_t * 0.5) * 0.008 * k)
	cam_pivot.position = Vector3(0, base_y, 0) + body_sway + shake_pos
	kick_vis = lerpf(kick_vis, 0.0, delta * 9.0)
	recoil_view = lerpf(recoil_view, 0.0, delta * 12.0)
	cam_pivot.rotation.x = pitch + kick_vis * 0.5 + shake_rot.x
	cam_pivot.rotation.y = shake_rot.y
	cam.rotation.z = sin(bob_t * 0.5) * 0.018 * k - sway.x * 0.12 + (0.004 * sin(Time.get_ticks_msec() * 0.0017)) + shake_rot.z
	var tf := 64.0 if aiming else 96.0
	if sprinting:
		tf = 104.0
	cam.fov = lerpf(cam.fov, tf, delta * 7.5)

	sway = sway.lerp(Vector2(-mouse_delta.x, mouse_delta.y) * 0.0006, delta * 8.0)
	mouse_delta = Vector2.ZERO
	var target := view_rest
	if aiming:
		target = Vector3(0.0, -0.135, -0.26) if cur_id() != "pistol" else Vector3(0.0, -0.105, -0.26)
	var rot := Vector3.ZERO
	if sprinting:
		target += Vector3(0.05, -0.04, 0.02)
		rot = Vector3(0.0, 0.0, 0.0)
		rot.x = -0.1
		rot.y = 0.5
	if reloading:
		var reload_duration := maxf(float(Weapons.DATA[cur_id()]["reload"]), 0.1)
		var reload_progress := clampf(1.0 - reload_t / reload_duration, 0.0, 1.0)
		var reload_wave := sin(reload_progress * TAU)
		target += Vector3(0.035 * sin(reload_progress * PI), -0.17 + 0.035 * reload_wave, 0.055 + 0.045 * reload_progress)
		rot.x = -0.43 + 0.13 * reload_wave
		rot.y = -0.09 * sin(reload_progress * PI)
		rot.z = 0.24 * sin(reload_progress * PI)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_transform.basis.z * 1.0, 1)
	var r := space.intersect_ray(q)
	if not r.is_empty():
		var retract := clampf(1.0 - cam.global_position.distance_to(r["position"]), 0.0, 0.7)
		target.z += retract * 0.5
		rot.x += retract * 0.9
		target.y -= retract * 0.05
	target += Vector3(sway.x, sway.y, 0) + Vector3(sin(bob_t * 0.5) * 0.006 * k, sin(bob_t) * 0.008 * k, 0)
	target.z += recoil_view
	view_weapon.position = view_weapon.position.lerp(target, delta * 14.0)
	view_weapon.rotation = view_weapon.rotation.lerp(Vector3(rot.x + recoil_view * 0.7, rot.y + sway.x * 2.0, rot.z), delta * 12.0)


func on_died_local() -> void:
	cam.top_level = true
	cam.cull_mask = 1048575
	view.visible = false
	spec_idx = 0
	if hud != null:
		hud.show_death(true)


func revive_view() -> void:
	cam.top_level = false
	cam.position = Vector3.ZERO
	cam.rotation = Vector3.ZERO
	cam.cull_mask = 1048575 & ~2
	view.visible = true
	if hud != null:
		hud.show_death(false)


func _spectate(delta: float) -> void:
	var mates: Array = game.call("alive_of", team)
	if mates.is_empty():
		mates = game.call("alive_of", 1 - team)
	if mates.is_empty():
		return
	spec_idx = posmod(spec_idx, mates.size())
	spec_target = mates[spec_idx]
	if not is_instance_valid(spec_target):
		return
	var t: Soldier = spec_target
	var back := Vector3(sin(t.yaw), 0, cos(t.yaw))
	var want := t.global_position + back * 3.0 + Vector3(0, 2.1, 0)
	cam.global_position = cam.global_position.lerp(want, delta * 5.0)
	cam.look_at(t.global_position + Vector3(0, 1.3, 0))
	if hud != null:
		hud.set_spectating(t.callsign)
