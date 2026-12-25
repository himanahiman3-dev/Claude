extends Node3D
## Ограничивает скорости частей рэгдолла (защита от «взрывов» физики) и усыпляет их через несколько секунд.

var age := 0.0


func _physics_process(delta: float) -> void:
	age += delta
	for c in get_children():
		if c is RigidBody3D:
			var b: RigidBody3D = c
			if b.linear_velocity.length() > 9.0:
				b.linear_velocity = b.linear_velocity.normalized() * 9.0
			if b.angular_velocity.length() > 14.0:
				b.angular_velocity = b.angular_velocity.normalized() * 14.0
			if b.global_position.y < -3.0 or b.global_position.y > 12.0:
				b.global_position.y = clampf(b.global_position.y, 0.2, 8.0)
				b.linear_velocity = Vector3.ZERO
