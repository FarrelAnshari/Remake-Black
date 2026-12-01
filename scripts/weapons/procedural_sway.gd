class_name ProceduralSway
extends Node3D

## Procedural weapon sway (mouse lag), movement bobbing (figure-8/U sine wave
## scaled by player velocity), and gentle idle breathing for first-person viewmodels.

@export_group("References")
@export var player_body_path: NodePath
@export var weapon_controller_path: NodePath

@export_group("Weapon Sway")
@export var sway_position_amount: float = 0.00045
@export var sway_rotation_amount: float = 0.0018
@export var sway_max_offset: float = 0.032
@export var sway_max_rotation_deg: float = 4.5
@export var sway_smooth_speed: float = 10.0

@export_group("Movement Bobbing")
@export var bob_walk_frequency: float = 8.5
@export var bob_sprint_frequency: float = 13.0
@export var bob_amplitude_x: float = 0.012
@export var bob_amplitude_y: float = 0.014
@export var bob_sprint_multiplier: float = 1.65
@export var bob_roll_degrees: float = 2.2
@export var bob_smooth_speed: float = 10.0
@export var walk_speed_reference: float = 5.8
@export var sprint_speed_threshold: float = 7.2
@export var idle_speed_threshold: float = 0.25

@export_group("Idle Breathing")
@export var breathing_speed: float = 1.8
@export var breathing_amplitude: float = 0.0045
@export var breathing_pitch_deg: float = 0.45

@export_group("ADS Dampening")
@export var ads_dampening: float = 0.22

var _player_body: CharacterBody3D = null
var _weapon_controller: WeaponController = null

var _base_position: Vector3 = Vector3.ZERO
var _base_rotation: Vector3 = Vector3.ZERO

var _mouse_delta: Vector2 = Vector2.ZERO
var _current_sway_pos: Vector3 = Vector3.ZERO
var _current_sway_rot: Vector3 = Vector3.ZERO

var _current_bob_pos: Vector3 = Vector3.ZERO
var _current_bob_rot: Vector3 = Vector3.ZERO
var _current_breath_pos: Vector3 = Vector3.ZERO
var _current_breath_rot: Vector3 = Vector3.ZERO

var swap_offset_y: float = 0.0
var swap_pitch_rad: float = 0.0

var _bob_time: float = 0.0
var _breath_time: float = 0.0


func _ready() -> void:
	_base_position = position
	_base_rotation = rotation
	_resolve_references()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		_mouse_delta += motion.relative


func feed_mouse_delta(delta_vec: Vector2) -> void:
	_mouse_delta += delta_vec


func _process(delta: float) -> void:
	var ads_scale: float = 1.0
	if is_instance_valid(_weapon_controller) and _weapon_controller.is_aiming:
		ads_scale = ads_dampening

	_update_sway(delta, ads_scale)
	_update_bob_and_breathing(delta, ads_scale)

	position = _base_position + _current_sway_pos + _current_bob_pos + _current_breath_pos + Vector3(0.0, swap_offset_y, 0.0)
	rotation = _base_rotation + _current_sway_rot + _current_bob_rot + _current_breath_rot + Vector3(swap_pitch_rad, 0.0, 0.0)


func _update_sway(delta: float, ads_scale: float) -> void:
	var max_rot_rad: float = deg_to_rad(sway_max_rotation_deg) * ads_scale
	var max_pos: float = sway_max_offset * ads_scale

	var target_pos := Vector3(
		clampf(-_mouse_delta.x * sway_position_amount * ads_scale, -max_pos, max_pos),
		clampf(_mouse_delta.y * sway_position_amount * ads_scale, -max_pos, max_pos),
		0.0
	)
	var target_rot := Vector3(
		clampf(_mouse_delta.y * sway_rotation_amount * ads_scale, -max_rot_rad, max_rot_rad),
		clampf(-_mouse_delta.x * sway_rotation_amount * ads_scale, -max_rot_rad, max_rot_rad),
		clampf(-_mouse_delta.x * sway_rotation_amount * 0.7 * ads_scale, -max_rot_rad, max_rot_rad)
	)

	var weight: float = clampf(sway_smooth_speed * delta, 0.0, 1.0)
	_current_sway_pos = _current_sway_pos.lerp(target_pos, weight)
	_current_sway_rot = _current_sway_rot.lerp(target_rot, weight)
	_mouse_delta = Vector2.ZERO


func _update_bob_and_breathing(delta: float, ads_scale: float) -> void:
	var horiz_speed: float = 0.0
	var grounded: bool = true

	if is_instance_valid(_player_body):
		var vel: Vector3 = _player_body.velocity
		horiz_speed = Vector2(vel.x, vel.z).length()
		grounded = _player_body.is_on_floor()

	var target_bob_pos: Vector3 = Vector3.ZERO
	var target_bob_rot: Vector3 = Vector3.ZERO
	var target_breath_pos: Vector3 = Vector3.ZERO
	var target_breath_rot: Vector3 = Vector3.ZERO

	if grounded and horiz_speed > idle_speed_threshold:
		var is_sprinting: bool = horiz_speed >= sprint_speed_threshold
		var freq: float = bob_sprint_frequency if is_sprinting else bob_walk_frequency
		var speed_ratio: float = clampf(horiz_speed / maxf(walk_speed_reference, 0.1), 0.25, 1.8)
		var amp_factor: float = speed_ratio * (bob_sprint_multiplier if is_sprinting else 1.0) * ads_scale

		_bob_time += delta * freq
		var bob_x: float = sin(_bob_time) * bob_amplitude_x * amp_factor
		var bob_y: float = -absf(cos(_bob_time)) * bob_amplitude_y * amp_factor + sin(_bob_time * 2.0) * (bob_amplitude_y * 0.35) * amp_factor
		var bob_roll: float = sin(_bob_time) * deg_to_rad(bob_roll_degrees) * amp_factor

		target_bob_pos = Vector3(bob_x, bob_y, 0.0)
		target_bob_rot = Vector3(0.0, 0.0, -bob_roll)
	else:
		_breath_time += delta
		var breath_wave: float = sin(_breath_time * breathing_speed)
		var breath_pitch: float = cos(_breath_time * breathing_speed)
		target_breath_pos = Vector3(0.0, breath_wave * breathing_amplitude * ads_scale, 0.0)
		target_breath_rot = Vector3(breath_pitch * deg_to_rad(breathing_pitch_deg) * ads_scale, 0.0, 0.0)

	var bob_weight: float = clampf(bob_smooth_speed * delta, 0.0, 1.0)
	_current_bob_pos = _current_bob_pos.lerp(target_bob_pos, bob_weight)
	_current_bob_rot = _current_bob_rot.lerp(target_bob_rot, bob_weight)
	_current_breath_pos = _current_breath_pos.lerp(target_breath_pos, bob_weight)
	_current_breath_rot = _current_breath_rot.lerp(target_breath_rot, bob_weight)


func _resolve_references() -> void:
	if not player_body_path.is_empty():
		var p_node: Node = get_node_or_null(player_body_path)
		if p_node is CharacterBody3D:
			_player_body = p_node as CharacterBody3D

	if _player_body == null:
		var current: Node = get_parent()
		while current != null:
			if current is CharacterBody3D:
				_player_body = current as CharacterBody3D
				break
			current = current.get_parent()

	if not weapon_controller_path.is_empty():
		var w_node: Node = get_node_or_null(weapon_controller_path)
		if w_node is WeaponController:
			_weapon_controller = w_node as WeaponController

	if _weapon_controller == null:
		var current: Node = get_parent()
		while current != null:
			if current is WeaponController:
				_weapon_controller = current as WeaponController
				break
			current = current.get_parent()
