class_name Bot
extends Soldier
## Умный бот: получает роль и приказы от TeamAI, делится информацией о врагах,
## прячется в укрытия, стреляет только в пределах эффективной дистанции.

## --- баланс (нерф) ---
const DMG_MUL := 0.75      # урон ботов по сравнению с игроком
const HEAD_CAP := 1.5      # потолок множителя хедшота у ботов (с одного выстрела в голову не убьют)
const SIGHT := 95.0        # дальность зрения
const RANGE_K := 1.8       # эффективная дистанция стрельбы = pref оружия * RANGE_K
const TEAM_AI_SCRIPT = preload("res://scripts/team_ai.gd")

var agent: NavigationAgent3D
var ai: RefCounted
var target: Soldier
var role: int = TEAM_AI_SCRIPT.R_SUPPORT
var order := {}
var last_known := Vector3.ZERO
var has_last := false
var alert_t := 0.0
var react_t := 0.0
var burst_left := 4
var burst_pause := 0.0
var strafe_dir := 1.0
var strafe_t := 0.0
var strafing := true
var think_t := 0.0
var goal_off := Vector3.ZERO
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
var look_move := true
var visible_enemies := 0
var recent_dmg := 0.0
var look_pos := Vector3.ZERO
var look_t := 0.0
# укрытие
var has_cover := false
var cover_pos := Vector3.ZERO
var cover_arrived := false
var cover_running := false
var cover_t := 0.0
var cover_move_t := 0.0
var cover_search_t := 0.0
var cover_peeking := false
var cover_peek_t := 0.0
var cover_peek_cd := 0.0
var radio_cd := 0.0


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
	goal_off = Vector3(randf_range(-7, 7), 0, randf_range(-7, 7))
	# нерф: боты наносят меньше урона и не убивают хедшотом с одного патрона
	dmg_mul = DMG_MUL
	head_cap = HEAD_CAP


func _physics_process(delta: float) -> void:
	tick(delta)
	radio_cd = maxf(0.0, radio_cd - delta)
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


func _brain() -> RefCounted:
	if ai == null:
		var arr: Array = game.get("team_ai")
		if arr != null and arr.size() > team:
			ai = arr[team] as RefCounted
	return ai


func role_name() -> String:
	return TEAM_AI_SCRIPT.ROLE_NAMES[role]


# ------------------------------------------------------------ восприятие
func _los(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func eff_range() -> float:
	return float(cur_data()["pref"]) * RANGE_K


func _think() -> void:
	var brain: RefCounted = _brain()
	if brain == null:
		return
	role = int(brain.call("role_of", self))
	order = brain.call("order_for", self) as Dictionary
	var had_target := target != null and is_instance_valid(target) and target.alive
	var best: Soldier = null
	var bs := 1e9
	var bdist := 0.0
	var vis := 0
	var eye := eye_pos()
	var fwd := forward()
	for e in game.call("enemies_of", team):
		var en: Soldier = e
		var cp := en.chest_pos()
		var to := cp - eye
		var dist := to.length()
		if dist > SIGHT:
			continue
		if dist > 7.0 and fwd.dot(to / dist) < 0.3:
			continue
		if not _los(eye, cp) and not _los(eye, en.head_pos()):
			continue
		vis += 1
		# приоритет цели: ближе, добить раненого, добивать то, по кому уже бьют напарники
		var score := dist
		if en == target:
			score -= 8.0
		if en.health < 50.0:
			score -= 6.0
		score -= float(brain.call("focus_bonus", self, en))
		if score < bs:
			bs = score
			best = en
			bdist = dist
	visible_enemies = vis
	if best != null:
		if best != target:
			# Короткий процедурный радиосигнал при первом визуальном контакте.
			if not had_target and radio_cd <= 0.0:
				Sfx.play3d(game, "radio", global_position + Vector3(0, 1.35, 0), -22.0, 24.0, 5.0)
				radio_cd = randf_range(4.0, 7.0)
			# реакция: человеку нужно время, чтобы заметить и навести прицел
			if had_target:
				react_t = 0.25 + randf() * 0.2
			else:
				react_t = lerpf(0.85, 0.4, skill) + randf() * 0.3 + minf(bdist / 150.0, 0.4)
			seen_time = 0.0
			# в голову целятся только вблизи и редко
			aim_head = bdist < 22.0 and randf() < 0.1 + skill * 0.15
			burst_left = randi_range(3, 6)
		target = best
		last_known = best.global_position
		has_last = true
		alert_t = 6.0
		brain.call("report_seen", best, self)   # вся команда узнаёт о враге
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
	# нужно ли прятаться?
	if target != null and not has_cover and cover_search_t <= 0.0:
		var need := false
		if health < 35.0:
			need = true
		elif recent_dmg > 40.0 and role != TEAM_AI_SCRIPT.R_ENTRY:
			need = true
		elif reloading and bdist > 8.0:
			need = true
		elif ammo[cur_id()] <= int(cur_data()["mag"]) / 5 and bdist > 8.0:
			need = true
		elif visible_enemies >= 2 and health < 70.0 and role != TEAM_AI_SCRIPT.R_ENTRY:
			need = true
		if need:
			cover_search_t = 1.0
			_find_cover(target.global_position)


## Звук выстрела: бот слышит направление примерно (с погрешностью) и сообщает команде.
func hear(pos: Vector3) -> void:
	if not alive or target != null:
		return
	var d := global_position.distance_to(pos)
	if d > 45.0 and randf() < 0.5:
		return
	var noisy := pos + Vector3(randf_range(-1.0, 1.0), 0, randf_range(-1.0, 1.0)) * (2.0 + d * 0.12)
	look_pos = noisy
	look_t = 1.2
	var brain := _brain()
	if brain != null:
		brain.call("report_sound", noisy)


func on_damaged(attacker: Soldier, dmg: float) -> void:
	recent_dmg += dmg
	if attacker != null and attacker.alive and attacker != self:
		var brain := _brain()
		if brain != null:
			brain.call("report_seen", attacker, self)
		if target == null:
			last_known = attacker.global_position
			has_last = true
			alert_t = 8.0
			react_t = 0.3
			look_pos = attacker.global_position
			look_t = 1.5


# ------------------------------------------------------------ укрытия
func _find_cover(threat: Vector3) -> bool:
	var t_eye := threat + Vector3(0, 1.5, 0)
	var base_d := global_position.distance_to(threat)
	var best_p := Vector3.ZERO
	var best_s := 1e9
	for i in 12:
		var ang := TAU * float(i) / 12.0 + randf() * 0.4
		var raw := global_position + Vector3(cos(ang), 0, sin(ang)) * randf_range(3.0, 9.0)
		var p: Vector3 = game.call("nav_snap", raw)
		if p.distance_to(raw) > 1.5:
			continue
		# укрытие: из головы врага не видно присевшего бота в этой точке
		if _los(t_eye, p + Vector3(0, 0.9, 0)):
			continue
		var dt := p.distance_to(threat)
		var s := global_position.distance_to(p) + maxf(0.0, base_d - dt) * 0.8 - minf(dt, 30.0) * 0.05
		if s < best_s:
			best_s = s
			best_p = p
	if best_s > 1e8:
		return false
	cover_pos = best_p
	has_cover = true
	cover_arrived = false
	cover_running = false
	cover_move_t = 0.0
	cover_peeking = false
	cover_peek_t = 0.0
	cover_peek_cd = randf_range(0.7, 1.4)
	return true


## Бежит в укрытие, сидит там (перезаряжается), затем выглядывает. Возвращает скорость.
func _cover_step(delta: float) -> float:
	var dflat := Vector2(global_position.x - cover_pos.x, global_position.z - cover_pos.z).length()
	if not cover_arrived:
		cover_move_t += delta
		cover_running = true
		want_crouch = false
		_nav_to(cover_pos, delta)
		if dflat < 1.2:
			cover_arrived = true
			cover_running = false
			cover_t = randf_range(2.5, 4.5) if health < 35.0 else randf_range(1.8, 3.2)
			cover_peek_cd = randf_range(0.55, 1.1)
		elif cover_move_t > 5.0:
			has_cover = false
			cover_running = false
		return 4.4
	cover_running = false
	wish_dir = Vector3.ZERO
	cover_t -= delta

	if reloading:
		cover_peeking = false
		want_crouch = true
		cover_t = maxf(cover_t, 0.2)
	elif cover_t > 0.0 and ammo[cur_id()] < int(int(cur_data()["mag"]) * 0.7):
		cover_peeking = false
		want_crouch = true
		start_reload()
	else:
		# Коротко выглядываем из укрытия, делаем несколько выстрелов и снова приседаем.
		cover_peek_cd -= delta
		if cover_peeking:
			cover_peek_t -= delta
			want_crouch = false
			if cover_peek_t <= 0.0:
				cover_peeking = false
				want_crouch = true
				cover_peek_cd = randf_range(1.0, 2.0)
		elif target != null and is_instance_valid(target) and target.alive and cover_peek_cd <= 0.0:
			cover_peeking = true
			cover_peek_t = randf_range(0.32, 0.62)
			want_crouch = false
		else:
			want_crouch = true

	if cover_t <= 0.0 and not reloading and not cover_peeking:
		# закончили восстановление — сменим позицию, чтобы не сидеть в одной точке.
		has_cover = false
		want_crouch = false
		cover_search_t = 2.5
		recent_dmg = 0.0
		cover_peeking = false
	return 1.6 if cover_peeking else 1.9


# ------------------------------------------------------------ действия
func _turn_to(dir: Vector3, delta: float, speed: float) -> void:
	var want_yaw := atan2(-dir.x, -dir.z)
	var want_pitch := asin(clampf(dir.y, -1.0, 1.0))
	var step := speed * delta
	yaw += clampf(angle_difference(yaw, want_yaw), -step, step)
	pitch += clampf(want_pitch - pitch, -step, step)


func _face_point(p: Vector3, delta: float, rate: float) -> void:
	var dir := p - global_position
	dir.y = 0.0
	if dir.length() < 0.1:
		return
	_turn_to(dir.normalized(), delta, rate)


## Осматривает сектор вокруг точки (держит угол).
func _scan_toward(p: Vector3, delta: float) -> void:
	var dir := p - global_position
	dir.y = 0.0
	if dir.length() < 0.1:
		return
	var sweep := sin(Time.get_ticks_msec() * 0.0007 + float(get_instance_id() % 7)) * 0.7
	var want_yaw := atan2(-dir.x, -dir.z) + sweep
	yaw += clampf(angle_difference(yaw, want_yaw), -2.0 * delta, 2.0 * delta)
	pitch = move_toward(pitch, 0.0, delta)


func _flat_dist(p: Vector3) -> float:
	return Vector2(global_position.x - p.x, global_position.z - p.z).length()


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


func _reload_if_needed(ratio: float) -> void:
	if ammo[cur_id()] < int(int(cur_data()["mag"]) * ratio):
		start_reload()


## Дистанция, на которой бот «останавливается» и стреляет, зависит от роли.
func _engage_dist(pref: float) -> float:
	match role:
		TEAM_AI_SCRIPT.R_ENTRY: return pref
		TEAM_AI_SCRIPT.R_FLANK, TEAM_AI_SCRIPT.R_ROTATE: return pref * 1.15
		TEAM_AI_SCRIPT.R_SUPPORT: return pref * 1.3
	return 1e9   # якорь не покидает позицию


func _act(delta: float) -> void:
	var speed := 3.7
	wish_dir = Vector3.ZERO
	look_move = true
	recent_dmg = maxf(0.0, recent_dmg - 15.0 * delta)
	cover_search_t -= delta
	if look_t > 0.0:
		look_t -= delta
	if target != null and is_instance_valid(target) and target.alive:
		speed = _fight(delta)
	else:
		target = null
		speed = _roam(delta)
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


## Бой: целимся, двигаемся по роли, стреляем только в пределах эффективной дистанции.
func _fight(delta: float) -> float:
	look_move = false
	seen_time += delta
	var speed := 3.7
	var d := cur_data()
	var eye := eye_pos()
	jitter_t -= delta
	if jitter_t <= 0.0:
		jitter_t = 0.35
		var mag := (1.0 - skill) * 1.0 * clampf(1.0 - seen_time * 0.2, 0.3, 1.0)
		aim_jitter = Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * mag
	var aim_p := (target.head_pos() if aim_head else target.chest_pos()) + aim_jitter
	var to := aim_p - eye
	var dist := to.length()
	var aim_dir := to / maxf(dist, 0.01)
	_turn_to(aim_dir, delta, 2.6 + skill * 4.4)
	var pref := float(d["pref"])
	var eff := pref * RANGE_K
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	if has_cover:
		speed = _cover_step(delta)
	else:
		# стрейф «остановился — выстрелил»: фазы движения и остановки
		strafe_t -= delta
		if strafe_t <= 0.0:
			strafing = not strafing
			if strafing:
				strafe_t = randf_range(0.5, 1.1)
				if randf() < 0.6:
					strafe_dir = -strafe_dir
				want_crouch = false
			else:
				strafe_t = randf_range(0.5, 1.0)
				want_crouch = dist > 14.0 and randf() < 0.35
		var eng := _engage_dist(pref)
		if dist > eng * 1.35:
			if role == TEAM_AI_SCRIPT.R_ANCHOR:
				want_crouch = true            # якорь держит позицию
			else:
				_nav_to(target.global_position, delta)
				want_crouch = false
				speed = 3.8
				if dist < eff * 1.3 and wish_dir.length() > 0.1:
					# под огнём идёт зигзагом
					wish_dir = (wish_dir + right * strafe_dir * 0.4).normalized()
		elif dist < pref * 0.45:
			wish_dir = -Vector3(aim_dir.x, 0, aim_dir.z).normalized() * 0.8
			speed = 2.5
		elif strafing and role != TEAM_AI_SCRIPT.R_ANCHOR:
			wish_dir = right * strafe_dir
			speed = 2.5
	# стрельба
	react_t -= delta
	burst_pause -= delta
	var tol := clampf(0.6 / maxf(dist, 1.0), 0.02, 0.12)
	var aligned := forward().dot(aim_dir) > cos(tol)
	if react_t <= 0.0 and burst_pause <= 0.0 and aligned and dist <= eff and speed_h < 1.8 and not cover_running:
		# чем дальше цель — тем шире разброс
		var mul := (2.0 - skill * 0.8) * (1.0 + dist / 40.0)
		if want_crouch:
			mul *= 0.7
		if try_fire(eye, forward(), mul):
			burst_left -= 1
			if burst_left <= 0:
				burst_left = randi_range(2, 6) if bool(d["auto"]) else randi_range(1, 3)
				burst_pause = randf_range(0.3, 1.0) / (0.5 + skill)
	if ammo[cur_id()] <= 2 and not reloading and burst_pause > 0.0:
		start_reload()
	return speed


## Врага не видно: следуем приказу команды.
func _roam(delta: float) -> float:
	var speed := 3.7
	var brain := _brain()
	if has_cover:
		var cs := _cover_step(delta)
		if cover_arrived and has_last:
			look_move = false
			_face_point(last_known, delta, 3.0)
		return cs
	want_crouch = false
	pitch = move_toward(pitch, 0.0, delta)
	# услышали выстрел или получили урон — поворачиваемся к источнику
	if look_t > 0.0:
		look_move = false
		_face_point(look_pos, delta, 4.0)
	# осторожно проверяем место, где видели врага
	if has_last and alert_t > 0.0:
		alert_t -= delta
		if alert_t <= 0.0:
			has_last = false
		if role == TEAM_AI_SCRIPT.R_ANCHOR:
			look_move = false
			want_crouch = true
			_face_point(last_known, delta, 3.0)
			_reload_if_needed(0.5)
			return 2.0
		speed = 3.4
		if _nav_to(last_known, delta):
			has_last = false
			alert_t = 0.0
			idle_t = 1.2
			if brain != null:
				brain.call("report_clear", last_known)
		_reload_if_needed(0.5)
		return speed
	# --- приказ от командира
	var mode := str(order.get("mode", "move"))
	var has_watch := order.has("watch")
	var watch: Vector3 = order.get("watch", Vector3.ZERO)
	var opos: Vector3
	if order.has("pos"):
		opos = order["pos"]
	else:
		opos = (game.call("goal_of", team) as Vector3) + goal_off
	if idle_t > 0.0:
		idle_t -= delta
		if look_t <= 0.0:
			look_move = false
			yaw += sin(Time.get_ticks_msec() * 0.002 + float(get_instance_id() % 7)) * delta * 0.8
		_reload_if_needed(1.0)
		return speed
	if mode == "hold":
		if _flat_dist(opos) > 2.5:
			_nav_to(opos, delta)
			speed = 3.9
		else:
			# на позиции: сидим и держим угол
			want_crouch = role == TEAM_AI_SCRIPT.R_ANCHOR
			if look_t <= 0.0:
				look_move = false
				if has_watch:
					_scan_toward(watch, delta)
				else:
					yaw += sin(Time.get_ticks_msec() * 0.002 + float(get_instance_id() % 7)) * delta * 0.8
		_reload_if_needed(1.0)
		return speed
	speed = 3.7 if mode == "move" else 3.2
	if role == TEAM_AI_SCRIPT.R_SUPPORT and mode == "move" and _flat_dist(opos) > 12.0:
		speed = 4.4   # поддержка догоняет штурмовика
	if _nav_to(opos, delta):
		idle_t = randf_range(1.0, 2.5)
		if mode == "hunt" and brain != null:
			brain.call("report_clear", opos)
	elif mode == "hunt" and has_watch and look_t <= 0.0 and _flat_dist(watch) < 28.0:
		# рядом с контактом — идём с наведённым в сторону врага оружием
		look_move = false
		_face_point(watch, delta, 4.0)
	_reload_if_needed(1.0)
	return speed
