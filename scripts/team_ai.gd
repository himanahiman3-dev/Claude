class_name TeamAI
extends RefCounted
## Командный «мозг» ботов: распределяет роли, хранит общую информацию о врагах
## и раздаёт каждому боту свой приказ (куда идти, где держать угол, кого обходить).
##
## Роли:
##   ШТУРМ      (ENTRY)   — идёт первым, ждёт поддержку, первым входит в контакт
##   ПОДДЕРЖКА  (SUPPORT) — держится в ~6 м за штурмом, при контакте прикрывает с дистанции
##   ФЛАНГ      (FLANK)   — идёт обходным маршрутом, при контакте заходит сбоку
##   ЯКОРЬ      (ANCHOR)  — держит позицию у своей половины карты, не бегает за врагом
##   РЕЗЕРВ     (ROTATE)  — страхует середину, при контакте подтягивается на помощь

const R_ENTRY := 0
const R_SUPPORT := 1
const R_FLANK := 2
const R_ANCHOR := 3
const R_ROTATE := 4
const ROLE_NAMES := ["Штурм", "Поддержка", "Фланг", "Якорь", "Резерв"]

const CONTACT_TTL := 15.0   # сколько секунд помним увиденного врага
const SOUND_TTL := 8.0      # сколько секунд помним звук выстрела
const PLAN_STEP := 0.32     # как часто пересчитываем приказы

var game: Node3D
var team := 0
var now := 0.0
var plan_t := 0.0

var roles := {}          # id бота -> роль
var sides := {}          # id бота -> сторона обхода (+1 / -1)
var flank_stage := {}    # id бота -> этап фланга (0 — идёт в обход, 1 — ждёт и заходит)
var orders := {}         # id бота -> приказ {mode, pos, watch}
var contacts := {}       # id врага -> {enemy, pos, t}
var hot := {}            # самый свежий контакт {pos, seen, age}

var sound_pos := Vector3.ZERO
var sound_t := -100.0
var goal_ver_seen := -1
var flank_goal := Vector3.ZERO
var anchor_spot := Vector3.ZERO
var spawn_center := Vector3.ZERO
var entry_waiting := false
var entry_wait_t := 0.0


func _init(g: Node3D, t: int) -> void:
	game = g
	team = t


# ------------------------------------------------------------ раунд
func assign_roles(bots: Array) -> void:
	now = 0.0
	plan_t = 0.0
	contacts.clear()
	orders.clear()
	roles.clear()
	sides.clear()
	flank_stage.clear()
	hot = {}
	sound_t = -100.0
	goal_ver_seen = -1
	entry_waiting = false
	entry_wait_t = 0.0
	var m = game.get("map")
	var sp: Array = m.blue_spawns if team == 0 else m.red_spawns
	spawn_center = Vector3.ZERO
	for p in sp:
		spawn_center += p
	if sp.size() > 0:
		spawn_center /= float(sp.size())
	# самые «агрессивные» (дробовик, автомат) идут впереди, пистолетчики — в тылу
	var scored: Array = []
	for b in bots:
		scored.append([_aggr(b) + randf() * 1.2, b])
	scored.sort_custom(func(x, y): return x[0] > y[0])
	var rset: Array
	match scored.size():
		5: rset = [R_ENTRY, R_FLANK, R_SUPPORT, R_ROTATE, R_ANCHOR]
		4: rset = [R_ENTRY, R_FLANK, R_SUPPORT, R_ANCHOR]
		3: rset = [R_ENTRY, R_FLANK, R_SUPPORT]
		2: rset = [R_ENTRY, R_SUPPORT]
		_: rset = [R_ENTRY]
	for i in scored.size():
		var b = scored[i][1]
		roles[b.get_instance_id()] = rset[mini(i, rset.size() - 1)]
		sides[b.get_instance_id()] = 1.0 if randf() < 0.5 else -1.0


func _aggr(b) -> float:
	match b.cur_id():
		"shotgun": return 3.0
		"ak47": return 2.0
		"m4": return 1.6
	return 0.5


func role_of(b) -> int:
	return int(roles.get(b.get_instance_id(), R_SUPPORT))


func order_for(b) -> Dictionary:
	return orders.get(b.get_instance_id(), {})


# ------------------------------------------------------------ разведданные
func report_seen(enemy, _reporter) -> void:
	if enemy == null or not is_instance_valid(enemy) or not enemy.alive:
		return
	contacts[enemy.get_instance_id()] = {"enemy": enemy, "pos": enemy.global_position, "t": now}


func report_sound(pos: Vector3) -> void:
	sound_pos = pos
	sound_t = now


## Бот дошёл до точки и никого не нашёл — контакт «остыл».
func report_clear(pos: Vector3) -> void:
	for k in contacts.keys():
		var c: Dictionary = contacts[k]
		if (c["pos"] as Vector3).distance_to(pos) < 9.0:
			contacts.erase(k)
	if sound_pos.distance_to(pos) < 12.0:
		sound_t = -100.0


## Фокус-огонь: бонус к приоритету врага, по которому уже стреляют напарники.
func focus_bonus(b, enemy) -> float:
	var n := 0
	for o in _bots():
		if o != b and o.target == enemy:
			n += 1
	return minf(float(n), 2.0) * 9.0


# ------------------------------------------------------------ планирование
func update(delta: float) -> void:
	now += delta
	plan_t -= delta
	if plan_t <= 0.0:
		plan_t = PLAN_STEP
		_plan()


func _bots() -> Array:
	var res: Array = []
	for s in game.call("alive_of", team):
		if not s.is_player:
			res.append(s)
	return res


func _with_role(bots: Array, r: int):
	for b in bots:
		if int(roles.get(b.get_instance_id(), -1)) == r:
			return b
	return null


func _fix_roles(bots: Array) -> void:
	# погиб штурмовик — его место занимает поддержка / резерв / фланг
	if _with_role(bots, R_ENTRY) == null:
		for r in [R_SUPPORT, R_ROTATE, R_FLANK, R_ANCHOR]:
			var b = _with_role(bots, r)
			if b != null:
				roles[b.get_instance_id()] = R_ENTRY
				break
	# погибла поддержка — подтягиваем резерв или якоря
	if _with_role(bots, R_SUPPORT) == null and bots.size() >= 2:
		for r in [R_ROTATE, R_ANCHOR]:
			var b = _with_role(bots, r)
			if b != null:
				roles[b.get_instance_id()] = R_SUPPORT
				break


func _hot_contact() -> Dictionary:
	var best := {}
	var bt := -1e9
	for k in contacts.keys():
		var c: Dictionary = contacts[k]
		var en = c["enemy"]
		if not is_instance_valid(en) or not en.alive or now - float(c["t"]) > CONTACT_TTL:
			contacts.erase(k)
			continue
		if float(c["t"]) > bt:
			bt = float(c["t"])
			best = {"pos": c["pos"], "seen": true, "age": now - bt}
	if now - sound_t < SOUND_TTL and sound_t > bt:
		best = {"pos": sound_pos, "seen": false, "age": now - sound_t}
	return best


func _plan() -> void:
	var bots := _bots()
	if bots.is_empty():
		orders.clear()
		return
	for b in bots:
		if not roles.has(b.get_instance_id()):
			roles[b.get_instance_id()] = R_SUPPORT
			sides[b.get_instance_id()] = 1.0
	_fix_roles(bots)
	hot = _hot_contact()
	var gv: int = game.call("goal_version_of", team)
	var goal: Vector3 = game.call("goal_of", team)
	if gv != goal_ver_seen:
		goal_ver_seen = gv
		_new_plan(goal)
	var entry = _with_role(bots, R_ENTRY)
	var support = _with_role(bots, R_SUPPORT)
	# штурмовик не убегает от своих: ждёт поддержку, если оторвался
	if entry != null and support != null and hot.is_empty():
		var ds := _flat(entry.global_position, support.global_position)
		if entry_waiting:
			entry_wait_t += PLAN_STEP
			if ds < 18.0 or entry_wait_t > 8.0:
				entry_waiting = false
		elif ds > 32.0 and entry_wait_t < 8.0:
			entry_waiting = true
		if ds < 15.0:
			entry_wait_t = 0.0
	else:
		entry_waiting = false
	orders.clear()
	for b in bots:
		orders[b.get_instance_id()] = _order(b, role_of(b), entry, goal)


## Новая цель команды: выбираем обходную точку для фланга и позицию якоря.
func _new_plan(goal: Vector3) -> void:
	flank_stage.clear()
	var pois: Array = game.get("map").pois
	var cands: Array = []
	for p in pois:
		if absf(p.x - goal.x) > 14.0 and absf(p.z - goal.z) < 35.0 and _flat(p, goal) > 16.0:
			cands.append(p)
	if cands.size() > 0:
		flank_goal = _snap(cands[randi() % cands.size()])
	else:
		var sx := -1.0 if goal.x > 0.0 else 1.0
		flank_goal = _snap(goal + Vector3(sx * 28.0, 0, 0))
	var at := spawn_center.lerp(goal, 0.35)
	var best := at
	var bd := 1e9
	for p in pois:
		var dd := _flat(p, at)
		if dd < bd:
			bd = dd
			best = p
	anchor_spot = _snap(best if bd < 25.0 else at)


func _order(b, r: int, entry, goal: Vector3) -> Dictionary:
	var id: int = b.get_instance_id()
	var pos: Vector3 = b.global_position
	var off := _off(b)
	if hot.is_empty():
		# ---------- спокойно: каждый идёт своим маршрутом
		match r:
			R_ENTRY:
				if entry_waiting:
					return {"mode": "hold", "pos": pos, "watch": goal}
				return {"mode": "move", "pos": _snap(goal + off)}
			R_SUPPORT:
				if entry != null:
					var ep: Vector3 = entry.global_position
					var back := _dir(ep, spawn_center)
					return {"mode": "move", "pos": _snap(ep + back * 6.0 + off * 0.5)}
				return {"mode": "move", "pos": _snap(goal + off)}
			R_FLANK:
				var st := int(flank_stage.get(id, 0))
				if st == 0 and _flat(pos, flank_goal) < 8.0:
					st = 1
					flank_stage[id] = 1
				if st == 0:
					return {"mode": "move", "pos": _snap(flank_goal + off)}
				# вышли во фланг — ждём, пока штурм не подойдёт к цели
				if entry != null and _flat(entry.global_position, goal) > 30.0:
					return {"mode": "hold", "pos": pos, "watch": goal}
				return {"mode": "move", "pos": _snap(goal + off)}
			R_ANCHOR:
				return {"mode": "hold", "pos": anchor_spot, "watch": goal}
			_:
				var a: Vector3 = entry.global_position if entry != null else goal
				return {"mode": "move", "pos": _snap(a.lerp(anchor_spot, 0.5) + off)}
	# ---------- есть контакт с врагом
	var cpos: Vector3 = hot["pos"]
	match r:
		R_ENTRY:
			return {"mode": "hunt", "pos": _snap(cpos), "watch": cpos}
		R_SUPPORT, R_ROTATE:
			var stand := 16.0 if r == R_SUPPORT else 24.0
			if _flat(pos, cpos) <= stand:
				return {"mode": "hold", "pos": pos, "watch": cpos}
			return {"mode": "hunt", "pos": _snap(cpos + _dir(cpos, pos) * stand + off * 0.4), "watch": cpos}
		R_FLANK:
			var axis := _dir(spawn_center, cpos)
			var perp := axis.cross(Vector3.UP) * float(sides.get(id, 1.0))
			var fp := cpos + perp * 14.0 - axis * 2.0
			var sp := _snap(fp)
			if sp.distance_to(fp) > 4.0:
				# с этой стороны не пройти — обходим с другой
				sides[id] = -float(sides.get(id, 1.0))
				perp = -perp
				fp = cpos + perp * 14.0 - axis * 2.0
				sp = _snap(fp)
			if _flat(pos, sp) < 5.0:
				return {"mode": "hunt", "pos": _snap(cpos), "watch": cpos}
			return {"mode": "hunt", "pos": sp, "watch": cpos}
		R_ANCHOR:
			return {"mode": "hold", "pos": anchor_spot, "watch": cpos}
	return {"mode": "hold", "pos": pos, "watch": cpos}


# ------------------------------------------------------------ утилиты
func _snap(p: Vector3) -> Vector3:
	return game.call("nav_snap", p)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Горизонтальное направление от a к b.
func _dir(a: Vector3, b: Vector3) -> Vector3:
	var v := b - a
	v.y = 0.0
	if v.length() < 0.01:
		return Vector3(0, 0, 1)
	return v.normalized()


## Личное смещение бота, чтобы все не лезли в одну точку.
func _off(b) -> Vector3:
	var a := float(b.get_instance_id() % 628) / 100.0
	return Vector3(cos(a), 0, sin(a)) * 2.5
