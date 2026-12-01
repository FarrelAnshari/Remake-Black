class_name DestructibleProp
extends Node3D

## Breakable or explosive environment prop with intact/destroyed swap,
## pooled debris ejection, and optional delayed chain explosion.

signal damaged(current_hp: float, max_hp: float)
signal destroyed(prop: DestructibleProp, origin: Vector3)

@export var max_hp: float = 100.0
@export var intact_node_path: NodePath
@export var destroyed_node_path: NodePath
@export var debris_pool_path: NodePath
@export var debris_count: int = 6
@export var explosive_on_destroy: bool = false
@export var chain_delay: float = 0.08
@export var explosion_system_path: NodePath
@export var explosion_radius: float = 7.0
@export var explosion_damage: float = 120.0
@export var explosion_impulse: float = 14.0
@export var debris_color: Color = Color(0.55, 0.52, 0.48, 1.0)
@export var break_audio_stream: AudioStream

var current_hp: float = 100.0
var is_destroyed: bool = false

var _intact_node: Node3D = null
var _destroyed_node: Node3D = null
var _debris_pool: DebrisPool = null
var _explosion_system: ExplosionSystem = null


func _ready() -> void:
	current_hp = maxf(max_hp, 1.0)
	if explosive_on_destroy:
		add_to_group("explosive_prop")
	_resolve_nodes()
	if is_instance_valid(_destroyed_node):
		_destroyed_node.visible = false
		_set_collision_disabled(_destroyed_node, true)


func apply_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO) -> void:
	take_damage(amount, hit_pos, hit_dir)


func take_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO) -> void:
	if is_destroyed or amount <= 0.0:
		return

	current_hp = maxf(current_hp - amount, 0.0)
	damaged.emit(current_hp, max_hp)

	if current_hp <= 0.0:
		_destroy(hit_pos, hit_dir)


func _destroy(hit_pos: Vector3, hit_dir: Vector3) -> void:
	if is_destroyed:
		return
	is_destroyed = true

	var origin: Vector3 = global_position + Vector3(0.0, 0.5, 0.0)
	if is_instance_valid(_intact_node):
		origin = _intact_node.global_position + Vector3(0.0, 0.35, 0.0)
		_intact_node.visible = false
		_set_collision_disabled(_intact_node, true)

	if is_instance_valid(_destroyed_node):
		_destroyed_node.visible = true
		_set_collision_disabled(_destroyed_node, false)

	var pool: DebrisPool = _get_debris_pool()
	if is_instance_valid(pool) and debris_count > 0:
		var burst_dir: Vector3 = Vector3.UP if hit_dir.length_squared() < 0.01 else (hit_dir + Vector3(0.0, 0.7, 0.0)).normalized()
		var speed_mult: float = 1.35 if explosive_on_destroy else 0.9
		var spawn_origin: Vector3 = origin if hit_pos == Vector3.ZERO else origin.lerp(hit_pos, 0.3)
		pool.spawn_debris_burst(spawn_origin, debris_count, burst_dir, debris_color, Vector2(0.14, 0.30), speed_mult)

	destroyed.emit(self, origin)

	if not explosive_on_destroy:
		_play_break_sound(origin)
	else:
		_schedule_chain_explosion(origin)


func _play_break_sound(origin: Vector3) -> void:
	if break_audio_stream == null and ResourceLoader.exists("res://assets/audio/prop_break.wav"):
		break_audio_stream = load("res://assets/audio/prop_break.wav") as AudioStream
	if break_audio_stream == null:
		return

	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var parent_node: Node = tree.current_scene
	if parent_node == null:
		parent_node = tree.root
	if parent_node == null:
		return

	var sfx := AudioStreamPlayer3D.new()
	sfx.stream = break_audio_stream
	sfx.volume_db = 1.0
	sfx.pitch_scale = randf_range(0.9, 1.12)
	sfx.max_distance = 45.0
	parent_node.add_child(sfx)
	sfx.global_position = origin
	sfx.finished.connect(sfx.queue_free)
	sfx.play()


func _schedule_chain_explosion(origin: Vector3) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return

	if chain_delay > 0.0:
		var timer: SceneTreeTimer = tree.create_timer(chain_delay)
		await timer.timeout

	if not is_inside_tree():
		return

	var exp_sys: ExplosionSystem = _get_explosion_system()
	if is_instance_valid(exp_sys):
		exp_sys.trigger_explosion(origin, explosion_radius, explosion_damage, explosion_impulse)


func _resolve_nodes() -> void:
	if not intact_node_path.is_empty():
		var intact: Node = get_node_or_null(intact_node_path)
		if intact is Node3D:
			_intact_node = intact as Node3D

	if not destroyed_node_path.is_empty():
		var destroyed_n: Node = get_node_or_null(destroyed_node_path)
		if destroyed_n is Node3D:
			_destroyed_node = destroyed_n as Node3D

	_get_debris_pool()
	_get_explosion_system()


func _get_debris_pool() -> DebrisPool:
	if is_instance_valid(_debris_pool):
		return _debris_pool

	if not debris_pool_path.is_empty():
		var node: Node = get_node_or_null(debris_pool_path)
		if node is DebrisPool:
			_debris_pool = node as DebrisPool
			return _debris_pool

	var tree: SceneTree = get_tree()
	if tree != null:
		var fallback: Node = tree.get_first_node_in_group("debris_pool")
		if fallback is DebrisPool:
			_debris_pool = fallback as DebrisPool

	return _debris_pool


func _get_explosion_system() -> ExplosionSystem:
	if is_instance_valid(_explosion_system):
		return _explosion_system

	if not explosion_system_path.is_empty():
		var node: Node = get_node_or_null(explosion_system_path)
		if node is ExplosionSystem:
			_explosion_system = node as ExplosionSystem
			return _explosion_system

	var tree: SceneTree = get_tree()
	if tree != null:
		var fallback: Node = tree.get_first_node_in_group("explosion_system")
		if fallback is ExplosionSystem:
			_explosion_system = fallback as ExplosionSystem

	return _explosion_system


func _set_collision_disabled(root: Node, disabled: bool) -> void:
	if root == null:
		return
	if root is CollisionShape3D:
		(root as CollisionShape3D).set_deferred("disabled", disabled)
	elif root is CollisionPolygon3D:
		(root as CollisionPolygon3D).set_deferred("disabled", disabled)

	for child: Node in root.get_children():
		_set_collision_disabled(child, disabled)
