class_name EnemyAIController
extends CharacterBody3D

## Tactical enemy AI controller with 4-state machine (IDLE, ALERT, ENGAGE, STUNNED),
## NavigationAgent3D pathfinding, VisionRayCast line-of-sight checks, spread gunfire,
## procedural flinch tweening, and impulse-driven ragdoll spawning on death.

enum AIState { IDLE, ALERT, ENGAGE, STUNNED }

signal state_changed(new_state: AIState)
signal enemy_damaged(current_hp: float, max_hp: float, is_headshot: bool)
signal enemy_died(enemy: EnemyAIController, origin: Vector3)

@export_group("Stats & Detection")
@export var max_hp: float = 100.0
@export var detection_radius: float = 28.0
@export var engage_radius: float = 24.0
@export var preferred_combat_distance: float = 9.0
@export var move_speed: float = 3.2
@export var turn_speed: float = 7.0
@export var stun_duration: float = 0.4

@export_group("Combat & Shooting")
@export var enemy_damage: float = 10.0
@export var fire_interval: float = 0.48
@export var shot_spread_degrees: float = 4.2
@export var max_shoot_range: float = 60.0
@export_flags_3d_physics var shoot_collision_mask: int = 7  # World (1) + Player (2) + Destructible (4)
@export var tracer_scene: PackedScene
@export var dead_ragdoll_scene: PackedScene
@export var ragdoll_base_impulse: float = 9.5
@export var ragdoll_headshot_impulse: float = 14.5

@export_group("Node Paths")
@export var nav_agent_path: NodePath = NodePath("NavigationAgent3D")
@export var vision_raycast_path: NodePath = NodePath("VisionRayCast")
@export var mesh_pivot_path: NodePath = NodePath("MeshPivot")
@export var muzzle_point_path: NodePath = NodePath("MeshPivot/EnemyRifle/MuzzlePoint")
@export var muzzle_flash_path: NodePath = NodePath("MeshPivot/EnemyRifle/MuzzleFlashLight")
@export var fire_audio_path: NodePath = NodePath("EnemyFireAudio")

var current_hp: float = 100.0
var current_state: AIState = AIState.IDLE

var _player: Node3D = null
var _nav_agent: NavigationAgent3D = null
var _vision_raycast: RayCast3D = null
var _mesh_pivot: Node3D = null
var _muzzle_point: Node3D = null
var _muzzle_flash: OmniLight3D = null
var _fire_audio: AudioStreamPlayer3D = null

var _last_known_player_pos: Vector3 = Vector3.ZERO
var _stun_timer: float = 0.0
var _fire_timer: float = 0.25
var _flash_token: int = 0
var _is_dead: bool = false
var _flinch_tween: Tween = null
var _gravity: float = 9.8
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	add_to_group("enemies")
	current_hp = maxf(max_hp, 1.0)
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	_resolve_nodes()
	_find_player()
	if is_instance_valid(_muzzle_flash):
		_muzzle_flash.visible = false
	if is_instance_valid(_vision_raycast):
		_vision_raycast.add_exception(self)


func _physics_process(delta: float) -> void:
	if _is_dead:
		return

	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0

	if not is_instance_valid(_player):
		_find_player()

	var has_los: bool = false
	var dist_to_player: float = INF
	if is_instance_valid(_player):
		dist_to_player = global_position.distance_to(_player.global_position)
		if dist_to_player <= detection_radius:
			has_los = has_line_of_sight()
			if has_los:
				_last_known_player_pos = _player.global_position

	match current_state:
		AIState.STUNNED:
			velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
			_stun_timer -= delta
			if _stun_timer <= 0.0:
				_set_state(AIState.ENGAGE if has_los else AIState.ALERT)

		AIState.IDLE:
			velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
			if is_instance_valid(_player) and dist_to_player <= detection_radius:
				if has_los:
					_set_state(AIState.ENGAGE)
				elif dist_to_player <= detection_radius * 0.6:
					_last_known_player_pos = _player.global_position
					_set_state(AIState.ALERT)

		AIState.ALERT:
			if has_los and dist_to_player <= engage_radius:
				_set_state(AIState.ENGAGE)
			else:
				_steer_toward(_last_known_player_pos, move_speed, delta)
				if global_position.distance_to(_last_known_player_pos) <= 1.2 and not has_los:
					_set_state(AIState.IDLE)

		AIState.ENGAGE:
			if not is_instance_valid(_player) or dist_to_player > detection_radius * 1.2:
				_set_state(AIState.IDLE)
			elif not has_los:
				_set_state(AIState.ALERT)
			else:
				_face_target(_player.global_position, delta)
				if dist_to_player > preferred_combat_distance:
					_steer_toward(_player.global_position, move_speed * 0.72, delta)
				else:
					velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
					velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)

				_fire_timer -= delta
				if _fire_timer <= 0.0:
					_fire_timer = fire_interval + _rng.randf_range(-0.08, 0.14)
					_fire_at_player()

	move_and_slide()


func has_line_of_sight() -> bool:
	if not is_instance_valid(_player) or not is_instance_valid(_vision_raycast):
		return false

	var target_head: Vector3 = _player.global_position + Vector3(0.0, 1.48, 0.0)
	_vision_raycast.target_position = _vision_raycast.to_local(target_head)
	_vision_raycast.force_raycast_update()

	if not _vision_raycast.is_colliding():
		return false

	var collider: Object = _vision_raycast.get_collider()
	if collider == _player:
		return true
	if collider is Node and _player.is_ancestor_of(collider as Node):
		return true
	return false


func apply_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO, is_headshot: bool = false) -> void:
	take_damage(amount, hit_pos, hit_dir, is_headshot)


func take_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO, is_headshot: bool = false) -> void:
	if _is_dead or amount <= 0.0:
		return

	current_hp = maxf(current_hp - amount, 0.0)
	if is_instance_valid(_player):
		_last_known_player_pos = _player.global_position

	enemy_damaged.emit(current_hp, max_hp, is_headshot)

	if current_hp <= 0.0:
		_die(hit_pos, hit_dir, is_headshot)
		return

	_stun_timer = stun_duration
	_set_state(AIState.STUNNED)
	_play_flinch_animation(is_headshot)


func _fire_at_player() -> void:
	if not is_instance_valid(_player):
		return

	var muzzle_pos: Vector3 = global_position + Vector3(0.0, 1.35, 0.0)
	if is_instance_valid(_muzzle_point):
		muzzle_pos = _muzzle_point.global_position

	var aim_target: Vector3 = _player.global_position + Vector3(0.0, 1.28, 0.0)
	var base_dir: Vector3 = (aim_target - muzzle_pos).normalized()
	var shoot_dir: Vector3 = _apply_spread(base_dir, shot_spread_degrees)
	var ray_end: Vector3 = muzzle_pos + shoot_dir * max_shoot_range
	var hit_pos: Vector3 = ray_end

	var world: World3D = get_world_3d()
	if world != null and world.direct_space_state != null:
		var query := PhysicsRayQueryParameters3D.create(muzzle_pos, ray_end, shoot_collision_mask)
		query.exclude = [get_rid()]
		query.collide_with_areas = false
		query.collide_with_bodies = true

		var result: Dictionary = world.direct_space_state.intersect_ray(query)
		if not result.is_empty():
			var hit_point_var: Variant = result.get("position", ray_end)
			if hit_point_var is Vector3:
				hit_pos = hit_point_var
			var collider_var: Variant = result.get("collider", null)
			if collider_var is Object:
				var col: Object = collider_var as Object
				if col.has_method("take_damage"):
					col.call("take_damage", enemy_damage, hit_pos, shoot_dir)
				elif col.has_method("apply_damage"):
					col.call("apply_damage", enemy_damage, hit_pos, shoot_dir)

	_spawn_tracer(muzzle_pos, hit_pos)
	_trigger_muzzle_flash()

	if is_instance_valid(_fire_audio) and _fire_audio.stream != null:
		_fire_audio.pitch_scale = _rng.randf_range(0.92, 1.06)
		_fire_audio.play()


func _play_flinch_animation(is_headshot: bool) -> void:
	if not is_instance_valid(_mesh_pivot):
		return

	if _flinch_tween != null and _flinch_tween.is_valid():
		_flinch_tween.kill()

	var kick_deg: float = -22.0 if is_headshot else -14.0
	var yaw_deg: float = _rng.randf_range(-10.0, 10.0)
	_flinch_tween = create_tween()
	_flinch_tween.tween_property(
		_mesh_pivot,
		"rotation",
		Vector3(deg_to_rad(kick_deg), deg_to_rad(yaw_deg), 0.0),
		0.07
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flinch_tween.tween_property(
		_mesh_pivot,
		"rotation",
		Vector3.ZERO,
		0.22
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _die(_hit_pos: Vector3, hit_dir: Vector3, is_headshot: bool) -> void:
	if _is_dead:
		return
	_is_dead = true

	var death_origin: Vector3 = global_position
	var tree: SceneTree = get_tree()
	var ragdoll_parent: Node = tree.current_scene if (tree != null and tree.current_scene != null) else get_parent()

	if dead_ragdoll_scene == null and ResourceLoader.exists("res://scenes/enemies/dead_ragdoll.tscn"):
		dead_ragdoll_scene = load("res://scenes/enemies/dead_ragdoll.tscn") as PackedScene

	if dead_ragdoll_scene != null and is_instance_valid(ragdoll_parent):
		var inst: Node = dead_ragdoll_scene.instantiate()
		if inst is RigidBody3D:
			var ragdoll: RigidBody3D = inst as RigidBody3D
			ragdoll_parent.add_child(ragdoll)
			ragdoll.global_position = global_position + Vector3(0.0, 0.85, 0.0)
			ragdoll.global_rotation = global_rotation

			var push_dir: Vector3 = hit_dir.normalized() if hit_dir.length_squared() > 0.001 else -global_transform.basis.z
			var impulse_dir: Vector3 = (push_dir + Vector3(0.0, 0.38, 0.0)).normalized()
			var force: float = ragdoll_headshot_impulse if is_headshot else ragdoll_base_impulse
			ragdoll.linear_velocity = impulse_dir * force
			ragdoll.apply_central_impulse(impulse_dir * (force * 0.25))
			ragdoll.angular_velocity = Vector3(
				_rng.randf_range(-5.0, 5.0),
				_rng.randf_range(-4.0, 4.0),
				_rng.randf_range(-5.0, 5.0)
			)
		elif is_instance_valid(inst):
			inst.queue_free()

	enemy_died.emit(self, death_origin)
	queue_free()


func _steer_toward(target_pos: Vector3, speed: float, delta: float) -> void:
	var next_pos: Vector3 = target_pos
	if is_instance_valid(_nav_agent):
		_nav_agent.target_position = target_pos
		if not _nav_agent.is_navigation_finished():
			var candidate: Vector3 = _nav_agent.get_next_path_position()
			if candidate.distance_squared_to(global_position) > 0.01:
				next_pos = candidate

	var to_next := Vector3(next_pos.x - global_position.x, 0.0, next_pos.z - global_position.z)
	if to_next.length_squared() > 0.02:
		var dir: Vector3 = to_next.normalized()
		velocity.x = move_toward(velocity.x, dir.x * speed, 14.0 * delta)
		velocity.z = move_toward(velocity.z, dir.z * speed, 14.0 * delta)
		_face_target(global_position + dir, delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)


func _face_target(target_pos: Vector3, delta: float) -> void:
	var flat_dir := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
	if flat_dir.length_squared() < 0.001:
		return
	var desired_yaw: float = atan2(-flat_dir.x, -flat_dir.z)
	rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(turn_speed * delta, 0.0, 1.0))


func _apply_spread(forward_dir: Vector3, spread_deg: float) -> Vector3:
	if spread_deg <= 0.01:
		return forward_dir.normalized()

	var ref_up: Vector3 = Vector3.UP if absf(forward_dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	var right_axis: Vector3 = forward_dir.cross(ref_up).normalized()
	var up_axis: Vector3 = right_axis.cross(forward_dir).normalized()

	var max_rad: float = deg_to_rad(spread_deg)
	var angle: float = _rng.randf_range(0.0, TAU)
	var radius: float = sqrt(_rng.randf()) * tan(max_rad)

	return (forward_dir + (right_axis * cos(angle) + up_axis * sin(angle)) * radius).normalized()


func _spawn_tracer(start_pos: Vector3, end_pos: Vector3) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var parent_node: Node = tree.current_scene if tree.current_scene != null else tree.root
	TracerEffect.spawn(parent_node, start_pos, end_pos, 175.0, tracer_scene, Color(1.0, 0.35, 0.18, 1.0))


func _trigger_muzzle_flash() -> void:
	if not is_instance_valid(_muzzle_flash):
		return
	_flash_token += 1
	var active_token: int = _flash_token
	_muzzle_flash.visible = true
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var timer: SceneTreeTimer = tree.create_timer(0.05)
	await timer.timeout
	if is_inside_tree() and active_token == _flash_token and is_instance_valid(_muzzle_flash):
		_muzzle_flash.visible = false


func _set_state(next_state: AIState) -> void:
	if current_state == next_state:
		return
	current_state = next_state
	state_changed.emit(current_state)


func _find_player() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var p_node: Node = tree.get_first_node_in_group("player")
	if p_node is Node3D:
		_player = p_node as Node3D


func _resolve_nodes() -> void:
	if not nav_agent_path.is_empty():
		_nav_agent = get_node_or_null(nav_agent_path) as NavigationAgent3D
	if not vision_raycast_path.is_empty():
		_vision_raycast = get_node_or_null(vision_raycast_path) as RayCast3D
	if not mesh_pivot_path.is_empty():
		_mesh_pivot = get_node_or_null(mesh_pivot_path) as Node3D
	if not muzzle_point_path.is_empty():
		_muzzle_point = get_node_or_null(muzzle_point_path) as Node3D
	if not muzzle_flash_path.is_empty():
		_muzzle_flash = get_node_or_null(muzzle_flash_path) as OmniLight3D
	if not fire_audio_path.is_empty():
		_fire_audio = get_node_or_null(fire_audio_path) as AudioStreamPlayer3D
