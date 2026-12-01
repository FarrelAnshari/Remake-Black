class_name DeadRagdoll
extends RigidBody3D

## Physical corpse placeholder spawned on enemy death to receive dramatic
## bullet or explosion impulses, cleaning up automatically after despawn_time.

@export var despawn_time: float = 25.0


func _ready() -> void:
	add_to_group("dead_ragdolls")
	if despawn_time > 0.0:
		var timer: SceneTreeTimer = get_tree().create_timer(despawn_time)
		await timer.timeout
		if is_inside_tree():
			queue_free()
