class_name Game
extends Node3D

const TEAM_AI_SCRIPT = preload("res://scripts/team_ai.gd")
## Матч 5 на 5: загрузка карты, раунды, боты, эффекты, окружение.

signal back_to_menu

const ROUND_TIME := 150.0
const FREEZE_TIME := 4.0
const NAMES_BLUE := ["Hawk", "Viper", "Ghost", "Raven", "Titan", "Cobra", "Echo", "Wolf"]
const NAMES_RED := ["Bear", "Reaper", "Havoc", "Storm", "Rhino", "Shadow", "Anvil", "Fang"]

var player_weapon := "ak47"
var player_team := 0
var quality := 2
var sens := 1.0
var map := MapBuilder.new()
var nav_region: NavigationRegion3D
var world_root: Node3D
var hud: Hud
var player: Player
var soldiers: Array = [[], []]
var score := [0, 0]
var round_no := 0
var state := "loading"
var state_t := 0.0
var round_t := 0.0
var team_goal := [Vector3.ZERO, Vector3.ZERO]
var goal_ver := [0, 0]
var goal_t := [0.0, 0.0]
var paused := false
var impacts: Array[Node3D] = []
var casings: Array[RigidBody3D] = []
var loading_layer: CanvasLayer
var loading_label: Label
var debug_t := 0.0
var shared_enemy := [null, null]
var team_ai: Array = []   # командные «мозги» ботов (по одному на команду)


func _ready() -> void:
	_build_loading()
	_start_async()


func _build_loading() -> void:
	loading_layer = CanvasLayer.new()
	loading_layer.layer = 20
	add_child(loading_layer)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.03)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_layer.add_child(bg)
	loading_label = Label.new()
	_at(loading_label, Control.PRESET_CENTER, -300, -20, 600, 40)
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_label.add_theme_font_size_override("font_size", 28)
	loading_label.text = "Загрузка карты…"
	loading_layer.add_child(loading_label)


func _at(c: Control, preset: int, x: float, y: float, w: float, h: float) -> void:
	c.set_anchors_preset(preset as Control.LayoutPreset)
	c.offset_left = x
	c.offset_top = y
	c.offset_right = x + w
	c.offset_bottom = y + h


func _start_async() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	Mats.init()
	_environment()
	_postfx()
	world_root = Node3D.new()
	world_root.name = "World"
	nav_region = NavigationRegion3D.new()
	add_child(nav_region)
	loading_label.text = "Строим карту…"
	await get_tree().process_frame
	map.build(nav_region)
	loading_label.text = "Генерация текстур 2K…"
	var t0 := Time.get_ticks_msec()
	while not Mats.is_ready() and Time.get_ticks_msec() - t0 < 25000:
		loading_label.text = "Генерация текстур 2K… %d%%" % int(Mats.loading_progress() * 100.0)
		await get_tree().process_frame
	loading_label.text = "Расчёт навигации для ботов…"
	await get_tree().process_frame
	await get_tree().process_frame
	_bake_nav()
	await get_tree().physics_frame
	await get_tree().physics_frame
	hud = Hud.new()
	add_child(hud)
	hud.resume_pressed.connect(toggle_pause)
	hud.menu_pressed.connect(_to_menu)
	loading_layer.queue_free()
	await get_tree().physics_frame
	start_round()


func _bake_nav() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.4
	nm.cell_height = 0.25
	nm.agent_radius = 0.4
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.25
	nm.agent_max_slope = 40.0
	nm.region_min_size = 8.0
	nm.filter_baking_aabb = AABB(Vector3(-130, -5, -130), Vector3(260, 50, 260))
	NavigationServer3D.map_set_cell_size(nav_region.get_navigation_map(), 0.4)
	nav_region.navigation_mesh = nm
	nav_region.bake_navigation_mesh(false)
	print("[nav] polygons: ", nav_region.navigation_mesh.get_polygon_count())


func _environment() -> void:
	var quality_level := clampi(quality, 0, 2)
	var we := WorldEnvironment.new()
	var env := Environment.new()

	# Холодный пасмурный дневной свет: сохраняет детали в тенях и не выбивает белые поверхности.
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.12, 0.17, 0.24)
	sky_mat.sky_horizon_color = Color(0.43, 0.49, 0.53)
	sky_mat.ground_horizon_color = Color(0.31, 0.33, 0.32)
	sky_mat.ground_bottom_color = Color(0.13, 0.15, 0.15)
	sky_mat.sun_angle_max = 18.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.58
	env.ambient_light_sky_contribution = 0.72

	# Киношная тональная компрессия, приглушённая палитра и мягкие светлые участки.
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 5.2
	env.adjustment_enabled = true
	env.adjustment_brightness = 0.98
	env.adjustment_contrast = 1.14
	env.adjustment_saturation = 0.84

	env.glow_enabled = quality_level >= 1
	env.glow_intensity = 0.28
	env.glow_bloom = 0.035
	env.glow_hdr_threshold = 1.35
	env.glow_hdr_scale = 1.0

	env.fog_enabled = true
	env.fog_light_color = Color(0.48, 0.53, 0.56)
	env.fog_density = 0.00085
	env.fog_sky_affect = 0.18

	# Объёмный воздух включён только на максимальном пресете.
	env.volumetric_fog_enabled = quality_level >= 2
	env.volumetric_fog_density = 0.006
	env.volumetric_fog_albedo = Color(0.48, 0.54, 0.58)
	env.volumetric_fog_emission = Color(0.015, 0.02, 0.025)
	env.volumetric_fog_length = 110.0
	env.volumetric_fog_detail_spread = 2.0

	env.ssao_enabled = quality_level >= 1
	env.ssao_radius = 1.05
	env.ssao_intensity = 2.0
	env.ssao_power = 1.35
	env.ssao_detail = 0.5
	env.ssao_horizon = 0.06
	env.ssao_light_affect = 0.12

	env.ssil_enabled = quality_level >= 2
	env.ssil_radius = 2.8
	env.ssil_intensity = 0.65
	env.ssil_detail = 0.5
	env.ssil_normal_rejection = 0.8

	env.ssr_enabled = quality_level >= 2
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.12
	env.ssr_fade_out = 1.0
	env.ssr_depth_tolerance = 0.2

	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, -28, 0)
	sun.light_color = Color(0.84, 0.88, 0.92)
	sun.light_energy = 1.18
	sun.shadow_enabled = true
	sun.shadow_bias = 0.028
	sun.shadow_normal_bias = 1.45
	sun.shadow_blur = 1.25
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 125.0
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.82
	add_child(sun)
	_sky_dome(sun)

	var vp := get_viewport()
	# TAA борется с мерцанием мелких деталей, MSAA 2x дополнительно сглаживает силуэт.
	vp.use_taa = quality_level >= 2
	vp.msaa_3d = Viewport.MSAA_4X if quality_level >= 2 else (Viewport.MSAA_2X if quality_level == 1 else Viewport.MSAA_DISABLED)
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if quality_level == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.scaling_3d_scale = 1.0 if quality_level >= 1 else 0.82


var sky_dome: MeshInstance3D


func _sky_dome(sun: DirectionalLight3D) -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 sun_dir;
varying vec3 wdir;
void vertex() { wdir = normalize((MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz); }
void fragment() {
	vec3 d = normalize(wdir);
	float h = clamp(d.y, 0.0, 1.0);
	vec3 horizon = vec3(0.43, 0.47, 0.49);
	vec3 zenith = vec3(0.16, 0.20, 0.25);
	vec3 col = mix(horizon, zenith, smoothstep(0.02, 0.92, h));
	if (d.y < 0.0) {
		col = mix(horizon, vec3(0.25, 0.27, 0.27), clamp(-d.y * 3.5, 0.0, 1.0));
	}
	vec2 cloud_uv = d.xz / max(d.y + 0.34, 0.06);
	float cloud_a = sin(cloud_uv.x * 1.8 + 0.8) * sin(cloud_uv.y * 1.4 - 0.3);
	float cloud_b = sin(cloud_uv.x * 3.1 - cloud_uv.y * 2.4) * 0.36;
	float cloud_c = sin(cloud_uv.x * 6.0 + cloud_uv.y * 3.7) * 0.12;
	float clouds = smoothstep(-0.15, 0.72, cloud_a + cloud_b + cloud_c);
	col = mix(col, vec3(0.61, 0.64, 0.65), clouds * 0.38 * smoothstep(0.015, 0.30, d.y));
	float sun_soft = max(dot(d, normalize(sun_dir)), 0.0);
	col += vec3(0.16, 0.15, 0.12) * pow(sun_soft, 8.0);
	ALBEDO = col;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("sun_dir", sun.global_transform.basis.z)
	sky_dome = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 420.0
	sm.height = 840.0
	sm.radial_segments = 32
	sm.rings = 16
	sky_dome.mesh = sm
	sky_dome.material_override = m
	sky_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky_dome.extra_cull_margin = 16384.0
	add_child(sky_dome)
	sun.rotation_degrees = Vector3(-42, -35, 0)
	m.set_shader_parameter("sun_dir", Basis.from_euler(Vector3(deg_to_rad(-42), deg_to_rad(-35), 0)).z)


func _postfx() -> void:
	if OS.get_cmdline_user_args().has("--nofx"):
		return
	var shader_resource := load("res://shaders/bodycam.gdshader") as Shader
	if shader_resource == null:
		push_warning("Bodycam shader not found; cinematic post-processing is disabled.")
		return
	var cl := CanvasLayer.new()
	cl.layer = 1
	var cr := ColorRect.new()
	cr.set_anchors_preset(Control.PRESET_FULL_RECT)
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = shader_resource
	mat.set_shader_parameter("lens_distortion", 0.035)
	mat.set_shader_parameter("chromatic_aberration", 0.0012)
	mat.set_shader_parameter("vignette_strength", 0.28)
	mat.set_shader_parameter("grain_strength", 0.018)
	mat.set_shader_parameter("sensor_noise", 0.006)
	cr.material = mat
	cl.add_child(cr)
	add_child(cl)


# ------------------------------------------------------------ раунды
func _clear_round() -> void:
	for n in get_tree().get_nodes_in_group("round_obj"):
		n.queue_free()
	casings.clear()
	impacts.clear()
	for t in 2:
		for s in soldiers[t]:
			if is_instance_valid(s) and s != player:
				s.queue_free()
		soldiers[t] = []


func _nav_snap(p: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(nav_region.get_navigation_map(), p)


func nav_snap(p: Vector3) -> Vector3:
	return _nav_snap(p)


func start_round() -> void:
	round_no += 1
	_clear_round()
	if team_ai.is_empty():
		team_ai = [TEAM_AI_SCRIPT.new(self, 0), TEAM_AI_SCRIPT.new(self, 1)]
	var bw := ["ak47", "m4", "ak47", "m4", "shotgun", "pistol"]
	for t in 2:
		var spawns: Array[Vector3] = map.blue_spawns if t == 0 else map.red_spawns
		var names: Array = (NAMES_BLUE if t == 0 else NAMES_RED).duplicate()
		names.shuffle()
		var ni := 0
		for i in 5:
			var is_pl := (t == player_team and i == 0)
			var s: Soldier
			if is_pl:
				if player == null or not is_instance_valid(player):
					player = Player.new()
					player.game = self
					player.callsign = "ВЫ"
					add_child(player)
					var wl := [player_weapon]
					if player_weapon != "pistol":
						wl.append("pistol")
					player.init_soldier(t, wl, true)
					player.hud = hud
					player.sens = 0.0022 * sens
					player.setup_player()
					hud.on_weapon_changed(player)
					player.died.connect(_on_died)
				else:
					_reset_player()
				s = player
			else:
				var b := Bot.new()
				b.game = self
				b.callsign = names[ni]
				ni += 1
				add_child(b)
				b.init_soldier(t, [bw[randi() % bw.size()]], false)
				b.died.connect(_on_died)
				s = b
			var sp := _nav_snap(spawns[i])
			s.global_position = sp + Vector3(0, 0.1, 0)
			s.yaw = 0.0 if t == 0 else PI
			s.pitch = 0.0
			s.rotation.y = s.yaw
			s.velocity = Vector3.ZERO
			s.frozen = true
			soldiers[t].append(s)
	state = "freeze"
	state_t = FREEZE_TIME
	round_t = ROUND_TIME
	_pick_goal(0)
	_pick_goal(1)
	# каждой команде раздаём роли (штурм / поддержка / фланг / якорь / резерв)
	for t in 2:
		var bots: Array = []
		for s in soldiers[t]:
			if not s.is_player:
				bots.append(s)
		team_ai[t].call("assign_roles", bots)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.banner("РАУНД %d" % round_no, "Приготовьтесь…  [WASD] движение  [ЛКМ] огонь  [ПКМ] прицел  [R] перезарядка  [1/2] оружие", FREEZE_TIME)
	print("[game] round %d started" % round_no)


func _reset_player() -> void:
	var p := player
	p.alive = true
	p.health = 100.0
	p.collision_layer = 2
	p.collision_mask = 1
	p.reloading = false
	p.fire_cd = 0.0
	p.crouch_t = 0.0
	p.want_crouch = false
	for id in p.weapons:
		p.ammo[id] = int(Weapons.DATA[id]["mag"])
		p.reserve[id] = int(Weapons.DATA[id]["reserve"])
	if p.model != null and is_instance_valid(p.model):
		p.model.queue_free()
	p.model = null
	p.weapon_node = null
	p.muzzle = null
	p.flash_root = null
	p.parts.clear()
	p.head_hit_lock_t = 0.0
	p.phase = 0.0
	p.speed_h = 0.0
	p.build_model()
	p.equip(0)
	p.revive_view()


func _on_died(victim: Soldier, killer: Soldier, wid: String, head: bool) -> void:
	var kn := killer.callsign if killer != null else "—"
	var kt := killer.team if killer != null else 1 - victim.team
	hud.add_kill(kn, kt, victim.callsign, victim.team, Weapons.DATA[wid]["name"], head)
	print("[kill] %s -> %s (%s%s)" % [kn, victim.callsign, wid, ", HEAD" if head else ""])
	var alive_blue := alive_of(0).size()
	var alive_red := alive_of(1).size()
	if state == "live" and (alive_blue == 0 or alive_red == 0):
		_end_round(0 if alive_red == 0 else 1)


func _end_round(winner: int) -> void:
	state = "ended"
	state_t = 5.0
	if winner >= 0:
		score[winner] += 1
	var text := "ПОБЕДА" if winner == player_team else ("НИЧЬЯ" if winner < 0 else "ПОРАЖЕНИЕ")
	var col := "Синие" if winner == 0 else "Красные"
	hud.banner(text, "Раунд выигрывают: %s   ·   Счёт %d : %d" % [col if winner >= 0 else "—", score[0], score[1]], 4.5)
	print("[game] round over, winner=", winner, " score=", score)


func alive_of(team: int) -> Array:
	var res: Array = []
	for s in soldiers[team]:
		if is_instance_valid(s) and s.alive:
			res.append(s)
	return res


func enemies_of(team: int) -> Array:
	return alive_of(1 - team)


func notify_shot(shooter: Soldier) -> void:
	for e in alive_of(1 - shooter.team):
		if e is Bot and e.global_position.distance_to(shooter.global_position) < 65.0:
			(e as Bot).hear(shooter.global_position)


func share_enemy(team: int, enemy: Soldier) -> void:
	# напарники узнают о враге через командный мозг (приказы раздаёт TeamAI)
	if team_ai.size() > team:
		team_ai[team].call("report_seen", enemy, null)


func goal_of(team: int) -> Vector3:
	return team_goal[team]


func goal_version_of(team: int) -> int:
	return goal_ver[team]


func _pick_goal(team: int) -> void:
	var p: Vector3
	var enemy_side := -1.0 if team == 0 else 1.0
	if team == player_team and player != null and player.alive and randf() < 0.45:
		p = player.global_position
	elif map.pois.size() > 0:
		var best := map.pois[randi() % map.pois.size()]
		# предпочитаем точки в сторону противника
		for k in 3:
			var c := map.pois[randi() % map.pois.size()]
			if c.z * enemy_side > best.z * enemy_side:
				best = c
		p = best
	else:
		p = Vector3.ZERO
	team_goal[team] = _nav_snap(p)
	goal_ver[team] += 1
	goal_t[team] = randf_range(18.0, 30.0)


# ------------------------------------------------------------ процедурные боевые эффекты
func add_casing(pos: Vector3, eject_dir: Vector3, inherited_velocity: Vector3) -> void:
	# Ограничиваем число физических гильз, чтобы эффект не влиял на FPS.
	while not casings.is_empty() and not is_instance_valid(casings[0]):
		casings.pop_front()
	while casings.size() >= 32:
		var old: RigidBody3D = casings.pop_front()
		if is_instance_valid(old):
			old.queue_free()

	var casing := RigidBody3D.new()
	casing.name = "SpentCasing"
	casing.mass = 0.012
	casing.linear_damp = 0.65
	casing.angular_damp = 1.8
	casing.collision_layer = 8
	casing.collision_mask = 1
	casing.contact_monitor = true
	casing.max_contacts_reported = 1

	var shell_mesh := CylinderMesh.new()
	shell_mesh.top_radius = 0.0042
	shell_mesh.bottom_radius = 0.0042
	shell_mesh.height = 0.028
	shell_mesh.radial_segments = 10
	shell_mesh.rings = 2
	var shell_visual := MeshInstance3D.new()
	shell_visual.mesh = shell_mesh
	shell_visual.material_override = Mats.flat(Color(0.55, 0.34, 0.12), 0.28, 0.78)
	shell_visual.rotation_degrees.z = 90.0
	casing.add_child(shell_visual)

	var shell_shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.0045
	cylinder.height = 0.028
	shell_shape.shape = cylinder
	shell_shape.rotation_degrees.z = 90.0
	casing.add_child(shell_shape)

	add_child(casing)
	casing.global_position = pos
	var side := eject_dir.normalized() if eject_dir.length_squared() > 0.01 else Vector3.RIGHT
	casing.linear_velocity = inherited_velocity + side * randf_range(1.3, 2.1) + Vector3.UP * randf_range(0.8, 1.45)
	casing.angular_velocity = Vector3(randf_range(-18, 18), randf_range(-24, 24), randf_range(-28, 28))
	casing.add_to_group("round_obj")
	casings.append(casing)

	casing.body_entered.connect(func(_body: Node) -> void:
		if not bool(casing.get_meta("impact_sound_played", false)):
			casing.set_meta("impact_sound_played", true)
			Sfx.play3d(self, "impact_metal", casing.global_position, -22.0, 12.0, 3.0)
	)
	var life := create_tween()
	life.tween_interval(7.5)
	life.tween_callback(casing.queue_free)


func add_tracer(a: Vector3, b: Vector3) -> void:
	if a.distance_to(b) < 0.15:
		return
	var tracer_mat := Mats.flat(Color(0.82, 0.87, 0.8, 0.72), 0.24, 0.08, true)
	var tracer := Util.segment(self, a, b, 0.0055, tracer_mat, 1)
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tracer.add_to_group("round_obj")
	var tw := create_tween()
	tw.tween_interval(0.055)
	tw.tween_callback(tracer.queue_free)


func add_impact(pos: Vector3, normal: Vector3, flesh: bool) -> void:
	var particle := CPUParticles3D.new()
	particle.one_shot = true
	particle.explosiveness = 1.0
	particle.amount = 7 if flesh else 12
	particle.lifetime = 0.38 if flesh else 0.55
	particle.direction = normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	particle.spread = 38.0 if flesh else 58.0
	particle.initial_velocity_min = 1.0 if flesh else 2.0
	particle.initial_velocity_max = 3.2 if flesh else 5.5
	particle.gravity = Vector3(0, -8.0, 0)
	particle.scale_amount_min = 0.45
	particle.scale_amount_max = 1.0
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.012 if flesh else 0.018
	particle_mesh.height = particle_mesh.radius * 2.0
	particle_mesh.radial_segments = 6
	particle_mesh.rings = 3
	particle.mesh = particle_mesh
	particle.material_override = Mats.flat(Color(0.38, 0.035, 0.025) if flesh else Color(0.66, 0.61, 0.52), 0.9)
	add_child(particle)
	particle.global_position = pos
	particle.emitting = true
	particle.add_to_group("round_obj")
	var particle_tween := create_tween()
	particle_tween.tween_interval(1.0)
	particle_tween.tween_callback(particle.queue_free)

	if not flesh and normal.length_squared() > 0.01:
		var decal := MeshInstance3D.new()
		var disc := QuadMesh.new()
		disc.size = Vector2(0.065, 0.065)
		decal.mesh = disc
		decal.material_override = Mats.flat(Color(0.018, 0.016, 0.014), 1.0)
		decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(decal)
		decal.global_position = pos + normal.normalized() * 0.012
		var up := Vector3.UP if absf(normal.normalized().y) < 0.92 else Vector3.RIGHT
		decal.look_at(decal.global_position + normal.normalized(), up)
		decal.add_to_group("round_obj")
		impacts.append(decal)
		if impacts.size() > 180:
			var old: Node3D = impacts.pop_front()
			if is_instance_valid(old):
				old.queue_free()


# ------------------------------------------------------------ цикл
var _shot_t := 0.0
var _shot_n := 0
var _tp_done := false
var _kt_done := false
var _kt_t := 0.0


func _debug_shots(delta: float) -> void:
	var a := OS.get_cmdline_user_args()
	if a.has("--god") and player != null:
		player.health = 100.0
		player.collision_layer = 0
	if _kt_done and a.has("--killtest"):
		_kt_t += delta
		if _kt_t > 2.0 and _kt_t < 2.05:
			for r in get_tree().get_nodes_in_group("round_obj"):
				if r.name.begins_with("Ragdoll_"):
					var mx := -1e9
					for c in r.get_children():
						if c is RigidBody3D:
							mx = maxf(mx, c.global_position.y)
					print("[ragdoll] ", r.name, " maxy=%.1f" % mx)
	if a.has("--killtest") and state == "live" and not _kt_done:
		_kt_done = true
		var n := 0
		for b in alive_of(1 - player_team):
			if n < 2:
				(b as Soldier).take_damage(300.0, player, "ak47", n == 1, Vector3(0, 0.3, -1))
			n += 1
	for x in a:
		if x.begins_with("--tp=") and not _tp_done:
			_tp_done = true
			var v := x.substr(5).split(",")
			player.global_position = Vector3(float(v[0]), 0.2, float(v[1]))
			if v.size() > 2:
				player.yaw = float(v[2])
	for x in a:
		if x.begins_with("--shot="):
			_shot_t += delta
			if _shot_t > 1.5 + _shot_n * 2.5 and state != "loading":
				_shot_n += 1
				var img := get_viewport().get_texture().get_image()
				img.save_png(x.substr(7).replace(".png", "%d.png" % _shot_n))
				print("[shot] saved ", _shot_n)


func _process(delta: float) -> void:
	if hud == null or state == "loading":
		return
	_debug_shots(delta)
	var cam := get_viewport().get_camera_3d()
	if sky_dome != null and cam != null:
		sky_dome.global_position = cam.global_position
	if get_tree().paused:
		return
	if player != null:
		hud.update_player(player)
	var ab := alive_of(0).size()
	var ar := alive_of(1).size()
	match state:
		"freeze":
			for t in 2:
				team_ai[t].call("update", delta)
			state_t -= delta
			if state_t <= 0.0:
				state = "live"
				for t in 2:
					for s in soldiers[t]:
						s.frozen = false
				hud.banner("В БОЙ!", "", 1.2)
		"live":
			round_t -= delta
			for t in 2:
				team_ai[t].call("update", delta)
				goal_t[t] -= delta
				if goal_t[t] <= 0.0:
					_pick_goal(t)
			if round_t <= 0.0:
				_end_round(0 if ab > ar else (1 if ar > ab else -1))
		"ended":
			state_t -= delta
			if state_t <= 0.0:
				start_round()
	hud.set_score(ab, ar, score[0], score[1], round_t, player_team)
	debug_t += delta
	if debug_t > 10.0:
		debug_t = 0.0
		print("[debug] fps=%d state=%s alive=%d/%d t=%.0f" % [Engine.get_frames_per_second(), state, ab, ar, round_t])
		if OS.get_cmdline_user_args().has("--verbose-bots"):
			for t in 2:
				for s in soldiers[t]:
					if is_instance_valid(s) and s.alive:
						print("   bot t%d %s [%s] at (%.0f, %.0f) speed %.1f hp %.0f" % [t, s.callsign, (s as Bot).role_name() if s is Bot else "игрок", s.global_position.x, s.global_position.z, s.speed_h, s.health])


func toggle_pause() -> void:
	paused = not paused
	get_tree().paused = paused
	hud.set_pause(paused)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED


func _to_menu() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	back_to_menu.emit()
