class_name WeaponController
extends Node3D

## Modular FPS weapon controller handling fire rate, ammo, reload, ADS spread,
## ballistic raycasts, tracers, view-model recoil, and impact damage/impulse.

signal ammo_changed(current_ammo: int, max_ammo: int)
signal reloading_started(duration: float)
signal reloading_finished()
signal weapon_fired(weapon_data: WeaponData)
signal recoil_requested(pitch_deg: float, yaw_deg: float, kick_amount: float)
signal weapon_equipped(weapon_data: WeaponData)
signal fire_mode_changed(mode_label: String)

enum FireMode { AUTO, BURST, SEMI }

@export var weapon_data: WeaponData
@export var camera_path: NodePath
@export var muzzle_point_path: NodePath
@export var viewmodel_root_path: NodePath
@export var tracer_scene: PackedScene
@export var muzzle_flash_light_path: NodePath
@export var fire_audio_path: NodePath
@export var reload_audio_path: NodePath
@export var max_range: float = 180.0
@export_flags_3d_physics var hit_collision_mask: int = 0xFFFFFFFF

@export_group("Viewmodel Handling")
@export var hip_position: Vector3 = Vector3(0.24, -0.22, -0.44)
@export var ads_position: Vector3 = Vector3(0.0, -0.145, -0.32)
@export var ads_lerp_speed: float = 14.0
@export var recoil_return_speed: float = 12.0

var current_ammo: int = 0
var is_reloading: bool = false
var is_aiming: bool = false
var is_trigger_held: bool = false
var active_fire_mode: FireMode = FireMode.AUTO

var _cooldown_remaining: float = 0.0
var _burst_remaining: int = 0
var _reload_token: int = 0
var _flash_token: int = 0
var _rng := RandomNumberGenerator.new()

var _camera: Camera3D = null
var _muzzle_point: Node3D = null
var _viewmodel_root: Node3D = null
var _muzzle_flash_light: OmniLight3D = null
var _fire_audio: AudioStreamPlayer3D = null
var _reload_audio: AudioStreamPlayer3D = null
var _exclude_rids: Array[RID] = []

var _vm_recoil_offset: Vector3 = Vector3.ZERO
var _vm_recoil_rot: Vector3 = Vector3.ZERO


func _ready() -> void:
	_rng.randomize()

	if weapon_data == null:
		weapon_data = WeaponData.new()

	_resolve_references()
	_collect_owner_rids()

	current_ammo = maxi(weapon_data.magazine_size, 0)
	active_fire_mode = FireMode.AUTO if weapon_data.automatic else FireMode.SEMI
	if is_instance_valid(_muzzle_flash_light):
		_muzzle_flash_light.visible = false
	if is_instance_valid(_viewmodel_root):
		_viewmodel_root.position = hip_position

	weapon_equipped.emit.call_deferred(weapon_data)
	fire_mode_changed.emit.call_deferred(get_fire_mode_label())
	ammo_changed.emit.call_deferred(current_ammo, weapon_data.magazine_size)


func _process(delta: float) -> void:
	if _cooldown_remaining > 0.0:
		_cooldown_remaining = maxf(_cooldown_remaining - delta, 0.0)

	if weapon_data != null:
		if is_trigger_held and active_fire_mode == FireMode.AUTO:
			try_fire()
		elif _burst_remaining > 0:
			if is_reloading or current_ammo <= 0:
				_burst_remaining = 0
			else:
				try_fire()

	_update_viewmodel(delta)


func equip_weapon(new_data: WeaponData, saved_ammo: int = -1) -> void:
	if new_data == null:
		return

	if is_reloading:
		cancel_reload()

	weapon_data = new_data
	active_fire_mode = FireMode.AUTO if weapon_data.automatic else FireMode.SEMI
	_cooldown_remaining = 0.0
	_burst_remaining = 0
	is_trigger_held = false

	if saved_ammo >= 0:
		current_ammo = clampi(saved_ammo, 0, weapon_data.magazine_size)
	else:
		current_ammo = maxi(weapon_data.magazine_size, 0)

	weapon_equipped.emit(weapon_data)
	fire_mode_changed.emit(get_fire_mode_label())
	ammo_changed.emit(current_ammo, weapon_data.magazine_size)


func cycle_fire_mode() -> String:
	if weapon_data == null:
		return "SEMI"
	if not weapon_data.supports_fire_mode_toggle:
		var static_label: String = get_fire_mode_label()
		fire_mode_changed.emit(static_label)
		return static_label

	match active_fire_mode:
		FireMode.AUTO:
			active_fire_mode = FireMode.BURST
		FireMode.BURST:
			active_fire_mode = FireMode.SEMI
		FireMode.SEMI:
			active_fire_mode = FireMode.AUTO

	_burst_remaining = 0
	var label: String = get_fire_mode_label()
	fire_mode_changed.emit(label)
	return label


func get_fire_mode_label() -> String:
	match active_fire_mode:
		FireMode.AUTO:
			return "AUTO"
		FireMode.BURST:
			var count: int = weapon_data.burst_count if weapon_data != null else 3
			return "%d-BURST" % maxi(count, 1)
		FireMode.SEMI:
			return "SEMI"
	return "AUTO"


func set_trigger_held(held: bool) -> void:
	var was_held: bool = is_trigger_held
	is_trigger_held = held
	if held and not was_held:
		if active_fire_mode == FireMode.BURST and weapon_data != null and _burst_remaining <= 0:
			_burst_remaining = maxi(weapon_data.burst_count, 1)
		try_fire()


func set_aiming(aiming: bool) -> void:
	is_aiming = aiming


func try_fire() -> bool:
	if weapon_data == null:
		return false
	if is_reloading:
		return false
	if _cooldown_remaining > 0.0:
		return false

	if current_ammo <= 0:
		start_reload()
		return false

	_execute_shot()
	return true


func start_reload() -> void:
	if weapon_data == null or is_reloading:
		return
	if current_ammo >= weapon_data.magazine_size:
		return

	is_reloading = true
	_reload_token += 1
	var active_token: int = _reload_token
	var duration: float = maxf(weapon_data.reload_time, 0.1)

	if is_instance_valid(_reload_audio) and _reload_audio.stream != null:
		_reload_audio.play()

	reloading_started.emit(duration)

	var tree: SceneTree = get_tree()
	if tree == null:
		is_reloading = false
		return

	var timer: SceneTreeTimer = tree.create_timer(duration)
	await timer.timeout

	if not is_inside_tree() or active_token != _reload_token or not is_reloading:
		return

	is_reloading = false
	current_ammo = weapon_data.magazine_size
	ammo_changed.emit(current_ammo, weapon_data.magazine_size)
	reloading_finished.emit()


func cancel_reload() -> void:
	if not is_reloading:
		return
	_reload_token += 1
	is_reloading = false
	if is_instance_valid(_reload_audio) and _reload_audio.playing:
		_reload_audio.stop()
	reloading_finished.emit()


func _execute_shot() -> void:
	current_ammo = maxi(current_ammo - 1, 0)
	if _burst_remaining > 0:
		_burst_remaining -= 1
	_cooldown_remaining = weapon_data.get_fire_interval()
	ammo_changed.emit(current_ammo, weapon_data.magazine_size)

	var ray_origin: Vector3 = global_position
	var ray_basis: Basis = global_transform.basis
	if is_instance_valid(_camera):
		ray_origin = _camera.global_position
		ray_basis = _camera.global_transform.basis

	var muzzle_pos: Vector3 = ray_origin + (-ray_basis.z) * 0.45
	if is_instance_valid(_muzzle_point):
		muzzle_pos = _muzzle_point.global_position

	var spread_deg: float = weapon_data.spread_ads if is_aiming else weapon_data.spread_hip
	var pellet_count: int = maxi(weapon_data.pellets_per_shot, 1)
	var world: World3D = get_world_3d()

	for pellet_idx: int in range(pellet_count):
		var shoot_dir: Vector3 = _apply_spread(-ray_basis.z, ray_basis, spread_deg)
		var ray_end: Vector3 = ray_origin + shoot_dir * max_range
		var hit_pos: Vector3 = ray_end
		var did_hit: bool = false

		if world != null and world.direct_space_state != null:
			var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end, hit_collision_mask)
			query.exclude = _exclude_rids
			query.collide_with_areas = false
			query.collide_with_bodies = true

			var result: Dictionary = world.direct_space_state.intersect_ray(query)
			if not result.is_empty():
				did_hit = true
				var hit_point_variant: Variant = result.get("position", ray_end)
				if hit_point_variant is Vector3:
					hit_pos = hit_point_variant
				var collider_variant: Variant = result.get("collider", null)
				if collider_variant is Object:
					_handle_hit(collider_variant as Object, hit_pos, shoot_dir)

		_spawn_tracer(muzzle_pos, hit_pos)

		if weapon_data.explosive_impact and did_hit:
			_trigger_explosive_impact(hit_pos)

	_trigger_muzzle_flash()
	_apply_recoil()

	if is_instance_valid(_fire_audio) and _fire_audio.stream != null:
		_fire_audio.pitch_scale = _rng.randf_range(0.96, 1.04)
		_fire_audio.play()

	weapon_fired.emit(weapon_data)

	if current_ammo <= 0:
		_burst_remaining = 0
		start_reload()


func _trigger_explosive_impact(origin: Vector3) -> void:
	var tree: SceneTree = get_tree()
	if tree == null or weapon_data == null:
		return
	var exp_node: Node = tree.get_first_node_in_group("explosion_system")
	if exp_node is ExplosionSystem:
		(exp_node as ExplosionSystem).trigger_explosion(
			origin,
			weapon_data.explosion_radius,
			weapon_data.explosion_damage,
			weapon_data.explosion_impulse
		)


func _handle_hit(collider: Object, hit_pos: Vector3, shoot_dir: Vector3) -> void:
	var damage_target: Object = _resolve_damage_target(collider)
	if damage_target != null:
		if damage_target.has_method("apply_damage"):
			damage_target.call("apply_damage", weapon_data.damage, hit_pos, shoot_dir)
		elif damage_target.has_method("take_damage"):
			damage_target.call("take_damage", weapon_data.damage, hit_pos, shoot_dir)

	if collider is RigidBody3D:
		var rigid_body: RigidBody3D = collider as RigidBody3D
		var offset: Vector3 = hit_pos - rigid_body.global_position
		rigid_body.apply_impulse(shoot_dir * weapon_data.hit_impulse, offset)


func _resolve_damage_target(collider: Object) -> Object:
	if collider == null:
		return null
	if collider.has_method("apply_damage") or collider.has_method("take_damage"):
		return collider
	if collider is Node:
		var current: Node = (collider as Node).get_parent()
		var depth: int = 0
		while current != null and depth < 4:
			if current.has_method("apply_damage") or current.has_method("take_damage"):
				return current
			current = current.get_parent()
			depth += 1
	return null


func _apply_spread(forward_dir: Vector3, basis_ref: Basis, spread_deg: float) -> Vector3:
	if spread_deg <= 0.001:
		return forward_dir.normalized()

	var max_rad: float = deg_to_rad(spread_deg)
	var angle: float = _rng.randf_range(0.0, TAU)
	var radius: float = sqrt(_rng.randf()) * tan(max_rad)

	var offset: Vector3 = (basis_ref.x * cos(angle) + basis_ref.y * sin(angle)) * radius
	return (forward_dir + offset).normalized()


func _spawn_tracer(start_pos: Vector3, end_pos: Vector3) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var parent_node: Node = tree.current_scene
	if parent_node == null:
		parent_node = tree.root
	var speed: float = weapon_data.tracer_speed if weapon_data != null else 220.0
	var color: Color = weapon_data.tracer_color if weapon_data != null else Color(-1.0, -1.0, -1.0, -1.0)
	TracerEffect.spawn(parent_node, start_pos, end_pos, speed, tracer_scene, color)


func _trigger_muzzle_flash() -> void:
	if not is_instance_valid(_muzzle_flash_light):
		return

	_flash_token += 1
	var active_token: int = _flash_token
	_muzzle_flash_light.visible = true

	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var timer: SceneTreeTimer = tree.create_timer(0.04)
	await timer.timeout

	if is_inside_tree() and active_token == _flash_token and is_instance_valid(_muzzle_flash_light):
		_muzzle_flash_light.visible = false


func _apply_recoil() -> void:
	var ads_factor: float = 0.65 if is_aiming else 1.0
	var pitch_kick: float = weapon_data.recoil_vertical * ads_factor
	var yaw_kick: float = _rng.randf_range(-weapon_data.recoil_horizontal, weapon_data.recoil_horizontal) * ads_factor

	_vm_recoil_offset += Vector3(
		_rng.randf_range(-0.006, 0.006) * ads_factor,
		0.012 * ads_factor,
		0.055 * ads_factor
	)
	_vm_recoil_offset.z = minf(_vm_recoil_offset.z, 0.11)
	_vm_recoil_rot += Vector3(
		deg_to_rad(4.2 * ads_factor),
		deg_to_rad(yaw_kick * 1.5),
		deg_to_rad(_rng.randf_range(-1.6, 1.6) * ads_factor)
	)

	recoil_requested.emit(pitch_kick, yaw_kick, weapon_data.camera_kick * ads_factor)


func _update_viewmodel(delta: float) -> void:
	if not is_instance_valid(_viewmodel_root):
		return

	var target_pos: Vector3 = ads_position if is_aiming else hip_position
	var target_rot: Vector3 = Vector3.ZERO
	if is_reloading:
		target_pos += Vector3(0.04, -0.14, 0.04)
		target_rot = Vector3(deg_to_rad(-24.0), deg_to_rad(18.0), deg_to_rad(-18.0))

	_vm_recoil_offset = _vm_recoil_offset.lerp(Vector3.ZERO, clampf(recoil_return_speed * delta, 0.0, 1.0))
	_vm_recoil_rot = _vm_recoil_rot.lerp(Vector3.ZERO, clampf(recoil_return_speed * delta, 0.0, 1.0))

	var interp_weight: float = clampf(ads_lerp_speed * delta, 0.0, 1.0)
	_viewmodel_root.position = _viewmodel_root.position.lerp(target_pos + _vm_recoil_offset, interp_weight)
	_viewmodel_root.rotation = _viewmodel_root.rotation.lerp(target_rot + _vm_recoil_rot, interp_weight)


func _resolve_references() -> void:
	if not camera_path.is_empty():
		var cam_node: Node = get_node_or_null(camera_path)
		if cam_node is Camera3D:
			_camera = cam_node as Camera3D
	if _camera == null:
		var parent_node: Node = get_parent()
		if parent_node is Camera3D:
			_camera = parent_node as Camera3D

	if not muzzle_point_path.is_empty():
		var muzzle_node: Node = get_node_or_null(muzzle_point_path)
		if muzzle_node is Node3D:
			_muzzle_point = muzzle_node as Node3D

	if not viewmodel_root_path.is_empty():
		var vm_node: Node = get_node_or_null(viewmodel_root_path)
		if vm_node is Node3D:
			_viewmodel_root = vm_node as Node3D

	if not muzzle_flash_light_path.is_empty():
		var light_node: Node = get_node_or_null(muzzle_flash_light_path)
		if light_node is OmniLight3D:
			_muzzle_flash_light = light_node as OmniLight3D

	if not fire_audio_path.is_empty():
		var fire_node: Node = get_node_or_null(fire_audio_path)
		if fire_node is AudioStreamPlayer3D:
			_fire_audio = fire_node as AudioStreamPlayer3D

	if not reload_audio_path.is_empty():
		var reload_node: Node = get_node_or_null(reload_audio_path)
		if reload_node is AudioStreamPlayer3D:
			_reload_audio = reload_node as AudioStreamPlayer3D


func _collect_owner_rids() -> void:
	_exclude_rids.clear()
	var current: Node = get_parent()
	while current != null:
		if current is CollisionObject3D:
			_exclude_rids.append((current as CollisionObject3D).get_rid())
		current = current.get_parent()
