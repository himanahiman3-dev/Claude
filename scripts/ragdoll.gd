class_name Ragdoll
extends RefCounted
## Превращает модель солдата в физический рэгдолл (RigidBody3D + ConeTwistJoint3D) или проигрывает Mixamo Dying.

const MASS := {
	"pelvis": 12.0, "torso": 20.0, "head": 5.0,
	"up_l": 3.0, "up_r": 3.0, "fore_l": 2.0, "fore_r": 2.0,
	"thigh_l": 8.0, "thigh_r": 8.0, "shin_l": 5.0, "shin_r": 5.0,
}

const JOINTS := [
	["pelvis", "torso", 0.45, 0.35, 1.0],
	["torso", "head", 0.7, 0.6, 1.0],
	["torso", "up_l", 1.5, 0.7, -1.0],
	["torso", "up_r", 1.5, 0.7, -1.0],
	["up_l", "fore_l", 1.35, 0.2, -1.0],
	["up_r", "fore_r", 1.35, 0.2, -1.0],
	["pelvis", "thigh_l", 1.0, 0.3, -1.0],
	["pelvis", "thigh_r", 1.0, 0.3, -1.0],
	["thigh_l", "shin_l", 1.3, 0.1, -1.0],
	["thigh_r", "shin_r", 1.3, 0.1, -1.0],
]


static func _shape(part: String) -> Array:
	var cs: Shape3D
	var off := Vector3.ZERO
	match part:
		"pelvis":
			var b := BoxShape3D.new()
			b.size = Vector3(0.34, 0.2, 0.2)
			cs = b
		"torso":
			var b2 := BoxShape3D.new()
			b2.size = Vector3(0.4, 0.5, 0.26)
			cs = b2
			off = Vector3(0, 0.27, 0)
		"head":
			var s := SphereShape3D.new()
			s.radius = 0.12
			cs = s
			off = Vector3(0, 0.14, 0)
		"up_l", "up_r":
			var c := CapsuleShape3D.new()
			c.radius = 0.06
			c.height = 0.32
			cs = c
			off = Vector3(0, -0.14, 0)
		"fore_l", "fore_r":
			var c2 := CapsuleShape3D.new()
			c2.radius = 0.05
			c2.height = 0.3
			cs = c2
			off = Vector3(0, -0.14, 0)
		"thigh_l", "thigh_r":
			var c3 := CapsuleShape3D.new()
			c3.radius = 0.085
			c3.height = 0.46
			cs = c3
			off = Vector3(0, -0.22, 0)
		_:
			var c4 := CapsuleShape3D.new()
			c4.radius = 0.065
			c4.height = 0.44
			cs = c4
			off = Vector3(0, -0.2, 0)
	return [cs, off]


static func _apply_layer_recursive(node: Node, layer: int) -> void:
	if node is VisualInstance3D:
		node.layers = layer
	for child in node.get_children():
		_apply_layer_recursive(child, layer)


static func spawn(s: Soldier, impulse: Vector3, head_hit: bool) -> void:
	var root := Node3D.new()
	root.name = "Ragdoll_" + s.callsign
	root.set_script(load("res://scripts/ragdoll_ctl.gd"))
	root.add_to_group("round_obj")
	s.game.add_child(root)

	# Если у бойца есть Mixamo модель с анимацией Dying — оставляем её на земле проигрывать смерть
	if s.custom_mesh != null and is_instance_valid(s.custom_mesh):
		var cm := s.custom_mesh
		cm.reparent(root, true)
		_apply_layer_recursive(cm, 1)
		if s.weapon_node != null and is_instance_valid(s.weapon_node):
			var wb := RigidBody3D.new()
			wb.collision_layer = 8
			wb.collision_mask = 1
			wb.mass = 3.0
			root.add_child(wb)
			wb.global_transform = s.weapon_node.global_transform
			var wcs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(0.08, 0.2, 0.7)
			wcs.shape = bs
			wcs.position = Vector3(0, -0.03, -0.1)
			wb.add_child(wcs)
			s.weapon_node.reparent(wb, true)
			_apply_layer_recursive(s.weapon_node, 1)
			wb.linear_velocity = s.velocity + Vector3(0, 1.5, 0)
		if s.model != null:
			s.model.queue_free()
			s.model = null
		return

	var bodies := {}
	for pname in s.parts.keys():
		var pv: Node3D = s.parts[pname]
		var b := RigidBody3D.new()
		b.collision_layer = 8
		b.collision_mask = 1
		b.mass = MASS[pname]
		b.linear_damp = 0.15
		b.angular_damp = 2.0
		root.add_child(b)
		b.global_transform = pv.global_transform
		b.linear_velocity = s.velocity
		for c in pv.get_children():
			if c is MeshInstance3D:
				c.reparent(b, true)
				c.layers = 1
		var sh := _shape(pname)
		var cs := CollisionShape3D.new()
		cs.shape = sh[0]
		cs.position = sh[1]
		b.add_child(cs)
		bodies[pname] = b
	for j in JOINTS:
		var a: RigidBody3D = bodies[j[0]]
		var c: RigidBody3D = bodies[j[1]]
		var joint := ConeTwistJoint3D.new()
		root.add_child(joint)
		var rot := Basis(Vector3(0, 0, 1), PI * 0.5 * float(j[4]))
		joint.global_transform = Transform3D(c.global_transform.basis * rot, c.global_position)
		joint.node_a = a.get_path()
		joint.node_b = c.get_path()
		joint.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, float(j[2]))
		joint.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, float(j[3]))
	var torso: RigidBody3D = bodies["torso"]
	if not OS.get_cmdline_user_args().has("--noimp"):
		torso.apply_central_impulse(impulse)
	if head_hit:
		(bodies["head"] as RigidBody3D).apply_central_impulse(impulse * 0.5 + Vector3(0, 1.5, 0))
	if s.weapon_node != null and is_instance_valid(s.weapon_node):
		var wb := RigidBody3D.new()
		wb.collision_layer = 8
		wb.collision_mask = 1
		wb.mass = 3.0
		root.add_child(wb)
		wb.global_transform = s.weapon_node.global_transform
		var wcs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.08, 0.2, 0.7)
		wcs.shape = bs
		wcs.position = Vector3(0, -0.03, -0.1)
		wb.add_child(wcs)
		s.weapon_node.reparent(wb, true)
		_apply_layer_recursive(s.weapon_node, 1)
		wb.linear_velocity = s.velocity + Vector3(0, 1.5, 0)
	if s.model != null:
		s.model.queue_free()
		s.model = null
