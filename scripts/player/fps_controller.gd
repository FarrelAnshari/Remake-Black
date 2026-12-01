class_name FPSController
extends CharacterBody3D

## First-person character controller with WASD movement, sprint, jump, mouse look,
## ADS camera FOV zoom, recoil kick recovery, and radial explosion screen shake.

@export_group("Movement")
@export var walk_speed: float = 5.8
@export var sprint_speed: float = 8.8
@export var jump_velocity: float = 5.2
@export var ground_acceleration: float = 14.0
@export var air_acceleration: float = 4.5
@export var mouse_sensitivity: float = 0.0022

@export_group("Camera & Shake")
@export var head_path: NodePath
@export var camera_path: NodePath
@export var weapon_controller_path: NodePath
@export var explosion_system_path: NodePath
@export var default_fov: float = 75.0
@export var ads_fov: float = 56.0
@export var fov_lerp_speed: float = 12.0
@export var max_shake_distance: float = 28.0
@export var recoil_recovery_speed: float = 10.0

@export_group("ADS Depth of Field")
@export var enable_ads_dof: bool = true
@export var ads_dof_amount: float = 0.055
@export var ads_dof_far_distance: float = 14.0
@export var ads_dof_transition: float = 18.0
@export var ads_dof_lerp_speed: float = 10.0

var _head: Node3D = null
var _camera: Camera3D = null
var _camera_attributes: CameraAttributesPractical = null
var _weapon: WeaponController = null
var _explosion_system: ExplosionSystem = null

var _pitch_rad: float = 0.0
var _recoil_pitch_rad: float = 0.0
var _recoil_yaw_rad: float = 0.0
var _recoil_kick_z: float = 0.0
var _dof_blend: float = 0.0

var _shake_strength: float = 0.0
var _shake_decay_rate: float = 1.0
var _rng := RandomNumberGenerator.new()
var _gravity: float = 9.8


func _ready() -> void:
	_rng.randomize()
	add_to_group("player")
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	_ensure_input_actions()
	_resolve_nodes()

	if is_instance_valid(_camera):
		_camera.fov = default_fov
		_setup_camera_dof()

	if is_instance_valid(_weapon):
		if not _weapon.recoil_requested.is_connected(_on_weapon_recoil):
			_weapon.recoil_requested.connect(_on_weapon_recoil)

	_connect_explosion_system()

	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if DisplayServer.get_name() != "headless":
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		var sens_scale: float = 1.0
		if is_instance_valid(_camera) and default_fov > 1.0:
			sens_scale = clampf(_camera.fov / default_fov, 0.14, 1.0)
		var eff_sens: float = mouse_sensitivity * sens_scale
		rotate_y(-motion.relative.x * eff_sens)
		_pitch_rad = clampf(_pitch_rad - motion.relative.y * eff_sens, deg_to_rad(-85.0), deg_to_rad(85.0))


func _process(delta: float) -> void:
	_handle_weapon_input()
	_update_camera_effects(delta)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var move_dir: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	var is_sprinting: bool = Input.is_action_pressed("sprint") and input_dir.y < -0.1
	var target_speed: float = sprint_speed if is_sprinting else walk_speed
	var accel: float = ground_acceleration if is_on_floor() else air_acceleration

	if move_dir != Vector3.ZERO:
		velocity.x = move_toward(velocity.x, move_dir.x * target_speed, accel * delta)
		velocity.z = move_toward(velocity.z, move_dir.z * target_speed, accel * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, accel * delta)
		velocity.z = move_toward(velocity.z, 0.0, accel * delta)

	move_and_slide()


func apply_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO) -> void:
	take_damage(amount, hit_pos, hit_dir)


func take_damage(amount: float, _hit_pos: Vector3 = Vector3.ZERO, _hit_dir: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0.0:
		return
	var vitals: PlayerVitals = get_node_or_null("PlayerVitals") as PlayerVitals
	if is_instance_valid(vitals):
		var applied: float = amount if amount <= 25.0 else clampf(amount * 0.45, 25.0, 55.0)
		vitals.take_damage(applied)
	apply_screen_shake(0.18, 0.2)


func apply_screen_shake(intensity: float, duration: float) -> void:
	if intensity <= 0.0:
		return
	_shake_strength = maxf(_shake_strength, intensity)
	_shake_decay_rate = maxf(_shake_strength / maxf(duration, 0.05), 0.1)


func _handle_weapon_input() -> void:
	if not is_instance_valid(_weapon):
		return

	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless":
		_weapon.set_trigger_held(Input.is_action_pressed("fire"))
		_weapon.set_aiming(Input.is_action_pressed("ads"))
		if Input.is_action_just_pressed("reload"):
			_weapon.start_reload()
		if Input.is_action_just_pressed("cycle_scope_zoom"):
			_weapon.cycle_scope_zoom()
	else:
		_weapon.set_trigger_held(false)
		_weapon.set_aiming(false)


func _update_camera_effects(delta: float) -> void:
	_recoil_pitch_rad = lerpf(_recoil_pitch_rad, 0.0, clampf(recoil_recovery_speed * delta, 0.0, 1.0))
	_recoil_yaw_rad = lerpf(_recoil_yaw_rad, 0.0, clampf(recoil_recovery_speed * delta, 0.0, 1.0))
	_recoil_kick_z = lerpf(_recoil_kick_z, 0.0, clampf(recoil_recovery_speed * delta, 0.0, 1.0))

	if is_instance_valid(_head):
		_head.rotation.x = clampf(_pitch_rad + _recoil_pitch_rad, deg_to_rad(-88.0), deg_to_rad(88.0))
		_head.rotation.y = _recoil_yaw_rad

	if is_instance_valid(_camera):
		var aiming: bool = is_instance_valid(_weapon) and _weapon.is_aiming
		var weapon_ads_fov: float = ads_fov
		if aiming and _weapon.weapon_data != null:
			if _weapon.is_scoped_in():
				weapon_ads_fov = _weapon.weapon_data.get_scope_fov(default_fov, _weapon.get_current_scope_zoom())
			else:
				weapon_ads_fov = _weapon.weapon_data.ads_fov
		var target_fov: float = weapon_ads_fov if aiming else default_fov
		_camera.fov = lerpf(_camera.fov, target_fov, clampf(fov_lerp_speed * delta, 0.0, 1.0))
		_update_camera_dof(aiming, delta)

		if _shake_strength > 0.001:
			_camera.h_offset = _rng.randf_range(-1.0, 1.0) * _shake_strength
			_camera.v_offset = _rng.randf_range(-1.0, 1.0) * _shake_strength
			_camera.rotation.z = _rng.randf_range(-0.04, 0.04) * _shake_strength
			_camera.position.z = _recoil_kick_z
			_shake_strength = maxf(_shake_strength - _shake_decay_rate * delta, 0.0)
		else:
			_camera.h_offset = 0.0
			_camera.v_offset = 0.0
			_camera.rotation.z = 0.0
			_camera.position.z = _recoil_kick_z


func _setup_camera_dof() -> void:
	if not is_instance_valid(_camera):
		return
	if _camera.attributes is CameraAttributesPractical:
		_camera_attributes = _camera.attributes as CameraAttributesPractical
	elif _camera.attributes == null:
		_camera_attributes = CameraAttributesPractical.new()
		_camera.attributes = _camera_attributes
	if _camera_attributes != null:
		_camera_attributes.dof_blur_far_enabled = false
		_camera_attributes.dof_blur_far_distance = ads_dof_far_distance
		_camera_attributes.dof_blur_far_transition = ads_dof_transition
		_camera_attributes.dof_blur_amount = 0.0


func _update_camera_dof(aiming: bool, delta: float) -> void:
	if _camera_attributes == null:
		return
	var is_scoped: bool = is_instance_valid(_weapon) and _weapon.is_scoped_in()
	var want_dof: bool = enable_ads_dof and aiming and not is_scoped
	var target_blend: float = 1.0 if want_dof else 0.0
	_dof_blend = lerpf(_dof_blend, target_blend, clampf(ads_dof_lerp_speed * delta, 0.0, 1.0))
	if _dof_blend > 0.002:
		_camera_attributes.dof_blur_far_enabled = true
		_camera_attributes.dof_blur_far_distance = ads_dof_far_distance
		_camera_attributes.dof_blur_far_transition = ads_dof_transition
		_camera_attributes.dof_blur_amount = ads_dof_amount * _dof_blend
	else:
		_camera_attributes.dof_blur_far_enabled = false
		_camera_attributes.dof_blur_amount = 0.0


func _on_weapon_recoil(pitch_deg: float, yaw_deg: float, kick_amount: float) -> void:
	_recoil_pitch_rad = minf(_recoil_pitch_rad + deg_to_rad(pitch_deg), deg_to_rad(14.0))
	_recoil_yaw_rad = clampf(_recoil_yaw_rad + deg_to_rad(yaw_deg), deg_to_rad(-8.0), deg_to_rad(8.0))
	_recoil_kick_z = minf(_recoil_kick_z + kick_amount * 0.25, 0.08)
	apply_screen_shake(kick_amount * 0.14, 0.08)


func _on_explosion_triggered(origin: Vector3, intensity: float, duration: float) -> void:
	var dist: float = global_position.distance_to(origin)
	var falloff: float = 1.0 - clampf(dist / maxf(max_shake_distance, 1.0), 0.0, 1.0)
	if falloff > 0.02:
		apply_screen_shake(intensity * falloff, duration)


func _resolve_nodes() -> void:
	if not head_path.is_empty():
		var h: Node = get_node_or_null(head_path)
		if h is Node3D:
			_head = h as Node3D

	if not camera_path.is_empty():
		var c: Node = get_node_or_null(camera_path)
		if c is Camera3D:
			_camera = c as Camera3D

	if not weapon_controller_path.is_empty():
		var w: Node = get_node_or_null(weapon_controller_path)
		if w is WeaponController:
			_weapon = w as WeaponController


func _connect_explosion_system() -> void:
	if not explosion_system_path.is_empty():
		var node: Node = get_node_or_null(explosion_system_path)
		if node is ExplosionSystem:
			_explosion_system = node as ExplosionSystem

	if _explosion_system == null:
		var tree: SceneTree = get_tree()
		if tree != null:
			var fallback: Node = tree.get_first_node_in_group("explosion_system")
			if fallback is ExplosionSystem:
				_explosion_system = fallback as ExplosionSystem

	if is_instance_valid(_explosion_system):
		if not _explosion_system.explosion_triggered.is_connected(_on_explosion_triggered):
			_explosion_system.explosion_triggered.connect(_on_explosion_triggered)


func _ensure_input_actions() -> void:
	var key_bindings: Dictionary = {
		"move_forward": KEY_W,
		"move_back": KEY_S,
		"move_left": KEY_A,
		"move_right": KEY_D,
		"jump": KEY_SPACE,
		"sprint": KEY_SHIFT,
		"reload": KEY_R,
		"throw_grenade": KEY_G,
		"use_medkit": KEY_H,
		"cycle_scope_zoom": KEY_X
	}
	for action_name: String in key_bindings.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
			var key_ev := InputEventKey.new()
			key_ev.physical_keycode = int(key_bindings[action_name]) as Key
			InputMap.action_add_event(action_name, key_ev)

	var mouse_bindings: Dictionary = {
		"fire": MOUSE_BUTTON_LEFT,
		"ads": MOUSE_BUTTON_RIGHT
	}
	for action_name: String in mouse_bindings.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
			var mb_ev := InputEventMouseButton.new()
			mb_ev.button_index = int(mouse_bindings[action_name]) as MouseButton
			InputMap.action_add_event(action_name, mb_ev)
