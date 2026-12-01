class_name DebrisPool
extends Node3D

## Fixed-capacity object pool for physical debris chunks to prevent frame drops
## during heavy explosions and chained destruction.

@export var max_active_debris: int = 40
@export var debris_lifetime: float = 5.0
@export var debris_scene: PackedScene
@export var rest_linear_threshold: float = 0.15
@export var rest_angular_threshold: float = 0.2
@export var rest_time_before_recycle: float = 1.2
@export var min_launch_speed: float = 4.0
@export var max_launch_speed: float = 11.0
@export var max_angular_speed: float = 9.0

const PARK_POSITION := Vector3(0.0, -500.0, 0.0)
const DEBRIS_COLLISION_LAYER: int = 8  # Layer 4: Debris
const DEBRIS_COLLISION_MASK: int = 5   # Layers 1 (World) + 3 (Destructible)


class DebrisSlot:
	var body: RigidBody3D = null
	var mesh: MeshInstance3D = null
	var material: StandardMaterial3D = null
	var shape: CollisionShape3D = null
	var active: bool = false
	var age: float = 0.0
	var rest_timer: float = 0.0
	var spawn_order: int = 0


var _slots: Array[DebrisSlot] = []
var _spawn_counter: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	add_to_group("debris_pool")
	_initialize_pool()


func _physics_process(delta: float) -> void:
	var lin_thresh_sq: float = rest_linear_threshold * rest_linear_threshold
	var ang_thresh_sq: float = rest_angular_threshold * rest_angular_threshold

	for slot: DebrisSlot in _slots:
		if not slot.active or not is_instance_valid(slot.body):
			continue

		slot.age += delta
		if slot.age >= debris_lifetime:
			_deactivate_slot(slot)
			continue

		if slot.age > 0.35:
			var is_slow: bool = (
				slot.body.linear_velocity.length_squared() <= lin_thresh_sq
				and slot.body.angular_velocity.length_squared() <= ang_thresh_sq
			)
			if is_slow:
				slot.rest_timer += delta
				if slot.rest_timer >= rest_time_before_recycle:
					_deactivate_slot(slot)
			else:
				slot.rest_timer = 0.0


func spawn_debris_burst(
	origin: Vector3,
	count: int,
	base_dir: Vector3 = Vector3.UP,
	color: Color = Color(0.45, 0.45, 0.45, 1.0),
	scale_range: Vector2 = Vector2(0.14, 0.30),
	speed_multiplier: float = 1.0
) -> void:
	if _slots.is_empty():
		_initialize_pool()

	var clamped_count: int = maxi(count, 0)
	var dir_norm: Vector3 = base_dir.normalized() if base_dir.length_squared() > 0.001 else Vector3.UP

	for i: int in range(clamped_count):
		var jitter_dir: Vector3 = Vector3(
			_rng.randf_range(-0.85, 0.85),
			_rng.randf_range(0.25, 1.15),
			_rng.randf_range(-0.85, 0.85)
		)
		var launch_dir: Vector3 = (dir_norm * 0.45 + jitter_dir).normalized()
		var spawn_offset: Vector3 = Vector3(
			_rng.randf_range(-0.25, 0.25),
			_rng.randf_range(0.05, 0.55),
			_rng.randf_range(-0.25, 0.25)
		)
		var launch_speed: float = _rng.randf_range(min_launch_speed, max_launch_speed) * speed_multiplier
		var chunk_scale: float = _rng.randf_range(scale_range.x, scale_range.y)
		spawn_single_debris(origin + spawn_offset, launch_dir * launch_speed, color, chunk_scale)


func spawn_single_debris(
	origin: Vector3,
	initial_velocity: Vector3,
	color: Color = Color(0.45, 0.45, 0.45, 1.0),
	chunk_scale: float = 0.2
) -> void:
	if _slots.is_empty():
		_initialize_pool()
	if _slots.is_empty():
		return

	var slot: DebrisSlot = _acquire_slot()
	if slot == null or not is_instance_valid(slot.body):
		return

	_spawn_counter += 1
	slot.active = true
	slot.age = 0.0
	slot.rest_timer = 0.0
	slot.spawn_order = _spawn_counter

	if is_instance_valid(slot.material):
		slot.material.albedo_color = color

	var clamped_scale: float = clampf(chunk_scale, 0.08, 0.8)
	var chunk_extents := Vector3(
		clamped_scale * _rng.randf_range(0.8, 1.4),
		clamped_scale * _rng.randf_range(0.5, 1.1),
		clamped_scale * _rng.randf_range(0.8, 1.4)
	)
	if is_instance_valid(slot.mesh) and slot.mesh.mesh is BoxMesh:
		(slot.mesh.mesh as BoxMesh).size = chunk_extents
	if is_instance_valid(slot.shape) and slot.shape.shape is BoxShape3D:
		(slot.shape.shape as BoxShape3D).size = chunk_extents

	slot.body.collision_layer = DEBRIS_COLLISION_LAYER
	slot.body.collision_mask = DEBRIS_COLLISION_MASK
	slot.body.global_position = origin
	slot.body.rotation = Vector3(
		_rng.randf_range(0.0, TAU),
		_rng.randf_range(0.0, TAU),
		_rng.randf_range(0.0, TAU)
	)
	slot.body.freeze = false
	slot.body.sleeping = false
	slot.body.linear_velocity = initial_velocity
	slot.body.angular_velocity = Vector3(
		_rng.randf_range(-max_angular_speed, max_angular_speed),
		_rng.randf_range(-max_angular_speed, max_angular_speed),
		_rng.randf_range(-max_angular_speed, max_angular_speed)
	)
	slot.body.visible = true


func get_active_count() -> int:
	var count: int = 0
	for slot: DebrisSlot in _slots:
		if slot.active:
			count += 1
	return count


func _initialize_pool() -> void:
	if not _slots.is_empty():
		return

	var capacity: int = maxi(max_active_debris, 1)
	for i: int in range(capacity):
		var slot: DebrisSlot = _create_slot(i)
		_deactivate_slot(slot)
		_slots.append(slot)


func _create_slot(index: int) -> DebrisSlot:
	var slot := DebrisSlot.new()
	var body: RigidBody3D = null

	if debris_scene != null:
		var inst: Node = debris_scene.instantiate()
		if inst is RigidBody3D:
			body = inst as RigidBody3D
		elif is_instance_valid(inst):
			inst.queue_free()

	if body == null:
		body = RigidBody3D.new()
		body.name = "DebrisChunk_%d" % index
		body.mass = 1.2

		var mesh_inst := MeshInstance3D.new()
		mesh_inst.name = "Mesh"
		var box_mesh := BoxMesh.new()
		box_mesh.size = Vector3(0.2, 0.14, 0.2)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.45, 0.45, 1.0)
		mat.roughness = 0.85
		mesh_inst.mesh = box_mesh
		mesh_inst.material_override = mat
		body.add_child(mesh_inst)

		var col_shape := CollisionShape3D.new()
		col_shape.name = "CollisionShape3D"
		var box_shape := BoxShape3D.new()
		box_shape.size = Vector3(0.2, 0.14, 0.2)
		col_shape.shape = box_shape
		body.add_child(col_shape)

		slot.mesh = mesh_inst
		slot.material = mat
		slot.shape = col_shape
	else:
		body.name = "DebrisChunk_%d" % index
		slot.mesh = _find_mesh_instance(body)
		slot.shape = _find_collision_shape(body)
		if is_instance_valid(slot.mesh):
			var mat := StandardMaterial3D.new()
			mat.roughness = 0.85
			slot.mesh.material_override = mat
			slot.material = mat

	add_child(body)
	slot.body = body
	return slot


func _acquire_slot() -> DebrisSlot:
	for slot: DebrisSlot in _slots:
		if not slot.active:
			return slot

	# Pool is full: recycle the oldest active debris chunk.
	var oldest_slot: DebrisSlot = _slots[0]
	for slot: DebrisSlot in _slots:
		if slot.spawn_order < oldest_slot.spawn_order:
			oldest_slot = slot
	_deactivate_slot(oldest_slot)
	return oldest_slot


func _deactivate_slot(slot: DebrisSlot) -> void:
	slot.active = false
	slot.age = 0.0
	slot.rest_timer = 0.0
	if is_instance_valid(slot.body):
		slot.body.visible = false
		slot.body.linear_velocity = Vector3.ZERO
		slot.body.angular_velocity = Vector3.ZERO
		slot.body.freeze = true
		slot.body.collision_layer = 0
		slot.body.collision_mask = 0
		slot.body.global_position = PARK_POSITION


func _find_mesh_instance(root: Node) -> MeshInstance3D:
	for child: Node in root.get_children():
		if child is MeshInstance3D:
			return child as MeshInstance3D
	return null


func _find_collision_shape(root: Node) -> CollisionShape3D:
	for child: Node in root.get_children():
		if child is CollisionShape3D:
			return child as CollisionShape3D
	return null
