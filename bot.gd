class_name Bot
extends Soldier
## Бот: ходит по навмешу группой, замечает врагов, слышит выстрелы, стреляет очередями.

var agent: NavigationAgent3D
var target: Soldier
var last_known := Vector3.ZERO
var has_last := false
var alert_t := 0.0
var react_t := 0.0
var burst_left := 4
var burst_pause := 0.0
var strafe_dir := 1.0
var strafe_t := 0.0
var think_t := 0.0
var goal_off := Vector3.ZERO
var goal_version := -1
var skill := 0.5
var seen_time := 0.0
var path_refresh := 0.0
var stuck_t := 0.0
var stuck_pos := Vector3.ZERO
var aim_jitter := Vector3.ZERO
var jitter_t := 0.0
var aim_head := false
var sep := Vector3.ZERO
var idle_t := 0.0
var wish_dir := Vector3.ZERO


func _ready() -> void:
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.8
	agent.target_desired_distance = 1.4
	agent.radius = 0.4
	agent.height = 1.8
	agent.avoidance_enabled = false
	agent.path_max_distance = 3.0
	add_child(agent)
	skill = randf_range(0.35, 0.75)
	strafe_dir = 1.0 if randf() < 0.5 else -1.0
	stuck_pos = global_position


func _physics_process(delta: float) -> void:
	tick(delta)
	if not alive:
		return
	rotation.y = yaw
	if frozen:
		apply_motion(delta, Vector3.ZERO, 0.0)
		animate(delta)
		return
	think_t -= delta
	if think_t <= 0.0:
		think_t = randf_range(0.1, 0.18)
		_think()
	_act(delta)
	animate(delta)


# ------------------------------------------------------------ восприятие
func _los(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _think() -> void:
	var best: Soldier = null
	var bd := 1e9
	var eye := eye_pos()
	var fwd := forward()
	for e in game.call("enemies_of", team):
		var en: Soldier = e
		var cp := en.chest_pos()
		var to := cp - eye
		var dist := to.length()
		if dist > 120.0:
			continue
		if dist > 7.0 and fwd.dot(to / dist) < 0.3:
			continue
		if not _los(eye, cp) and not _los(eye, en.head_pos()):
			continue
		if dist < bd:
			bd = dist
			best = en
	if best != null:
		if best != target:
			react_t = lerpf(0.65, 0.22, skill) + randf() * 0.25
			seen_time = 0.0
			aim_head = randf() < 0.18 + skill * 0.15
			burst_left = randi_range(3, 6)
		target = best
		last_known = best.global_position
		has_last = true
		alert_t = 7.0
		game.call("share_enemy", team, best)
	else:
		target = null
	# расталкивание с союзниками
	sep = Vector3.ZERO
	for m in game.call("alive_of", team):
		var o: Soldier = m
		if o == self:
			continue
		var dv := global_position - o.global_position
		dv.y = 0
		var l := dv.length()
		if l < 1.6 and l > 0.01:
			sep += dv / l * (1.6 - l)


func hear(pos: Vector3) -> void:
	if target == null and alive:
		last_known = pos
		has_last = true
		alert_t = maxf(alert_t, 6.0)


func on_damaged(attacker: Soldier, _dmg: float) -> void:
	if attacker != null and attacker.alive and target == null:
		last_known = attacker.global_position
		has_last = true
		alert_t = 8.0
		react_t = 0.15


# ------------------------------------------------------------ действия
func _turn_to(dir: Vector3, delta: float, speed: float) -> void:
	var want_yaw := atan2(-dir.x, -dir.z)
	var want_pitch := asin(clampf(dir.y, -1.0, 1.0))
	var step := speed * delta
	yaw += clampf(angle_difference(yaw, want_yaw), -step, step)
	pitch += clampf(want_pitch - pitch, -step, step)


func _nav_to(dest: Vector3, delta: float) -> bool:
	path_refresh -= delta
	if path_refresh <= 0.0 or agent.target_position.distance_to(dest) > 2.0:
		agent.target_position = dest
		path_refresh = 0.7
	if agent.is_navigation_finished():
		wish_dir = Vector3.ZERO
		return global_position.distance_to(dest) < 3.0
	var nxt := agent.get_next_path_position()
	var dv := nxt - global_position
	dv.y = 0
	if dv.length() < 0.05:
		wish_dir = Vector3.ZERO
		return false
	wish_dir = dv.normalized()
	return false


func _act(delta: float) -> void:
	var speed := 3.7
	wish_dir = Vector3.ZERO
	var look_move := true
	if target != null and is_instance_valid(target) and target.alive:
		look_move = false
		seen_time += delta
		var d := cur_data()
		var eye := eye_pos()
		jitter_t -= delta
		if jitter_t <= 0.0:
			jitter_t = 0.35
			var mag := (1.0 - skill) * 0.9 * clampf(1.0 - seen_time * 0.25, 0.25, 1.0)
			aim_jitter = Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * mag
		var aim_p := (target.head_pos() if aim_head else target.chest_pos()) + aim_jitter
		var to := aim_p - eye
		var dist := to.length()
		var aim_dir := to / maxf(dist, 0.01)
		_turn_to(aim_dir, delta, 3.5 + skill * 6.0)
		# перемещение
		var pref := float(d["pref"])
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		strafe_t -= delta
		if strafe_t <= 0.0:
			strafe_t = randf_range(0.7, 2.0)
			strafe_dir = -strafe_dir if randf() < 0.6 else strafe_dir
			want_crouch = dist > 14.0 and randf() < 0.3
		if dist > pref * 1.35:
			_nav_to(target.global_position, delta)
			want_crouch = false
			speed = 3.8
		elif dist < pref * 0.45:
			wish_dir = -Vector3(aim_dir.x, 0, aim_dir.z).normalized() * 0.8
			speed = 2.5
		else:
			wish_dir = right * strafe_dir
			if want_crouch:
				wish_dir = Vector3.ZERO
			speed = 2.4
		# стрельба
		react_t -= delta
		burst_pause -= delta
		var err := forward().dot(aim_dir)
		if react_t <= 0.0 and burst_pause <= 0.0 and err > 0.994 - (1.0 - skill) * 0.004:
			var mul := 2.3 - skill * 1.1 + clampf(speed_h / 4.0, 0.0, 1.0) * 0.9
			if want_crouch:
				mul *= 0.7
			if try_fire(eye, forward(), mul):
				burst_left -= 1
				if burst_left <= 0:
					burst_left = randi_range(2, 6) if bool(d["auto"]) else randi_range(1, 3)
					burst_pause = randf_range(0.25, 0.9) / (0.5 + skill)
		if ammo[cur_id()] <= 2 and not reloading and burst_pause > 0.0:
			start_reload()
	elif has_last and alert_t > 0.0:
		alert_t -= delta
		want_crouch = false
		speed = 4.2
		if _nav_to(last_known, delta):
			has_last = false
			alert_t = 0.0
			idle_t = 1.0
		if ammo[cur_id()] < int(cur_data()["mag"]) / 2:
			start_reload()
	else:
		want_crouch = false
		if idle_t > 0.0:
			idle_t -= delta
			# осматриваемся
			yaw += sin(Time.get_ticks_msec() * 0.002 + float(get_instance_id() % 7)) * delta * 0.8
		else:
			var gv: int = game.call("goal_version_of", team)
			if gv != goal_version:
				goal_version = gv
				goal_off = Vector3(randf_range(-7, 7), 0, randf_range(-7, 7))
				path_refresh = 0.0
			var goal: Vector3 = (game.call("goal_of", team) as Vector3) + goal_off
			if _nav_to(goal, delta):
				idle_t = randf_range(1.5, 4.0)
			speed = 3.7
		if ammo[cur_id()] < int(cur_data()["mag"]):
			start_reload()
		pitch = move_toward(pitch, 0.0, delta)
	if look_move and wish_dir.length() > 0.1:
		var want_yaw := atan2(-wish_dir.x, -wish_dir.z)
		yaw += clampf(angle_difference(yaw, want_yaw), -delta * 6.0, delta * 6.0)
	if want_crouch:
		speed = minf(speed, 1.8)
	var w := wish_dir + sep * 0.6
	if w.length() > 1.0:
		w = w.normalized()
	apply_motion(delta, w, speed)
	# застревание
	stuck_t += delta
	if stuck_t > 1.5:
		stuck_t = 0.0
		if wish_dir.length() > 0.5 and global_position.distance_to(stuck_pos) < 0.4:
			goal_off = Vector3(randf_range(-9, 9), 0, randf_range(-9, 9))
			strafe_dir = -strafe_dir
			path_refresh = 0.0
			if is_on_floor():
				velocity.y = 5.5
		stuck_pos = global_position
