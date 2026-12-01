class_name WeaponViewmodelRig
extends Node3D

## Bridges WeaponController signals (weapon_fired, reloading_started, reloading_finished)
## to the viewmodel's AnimationPlayer and WeaponAudioManager without modifying Phase 1 scripts.

@export var weapon_controller_path: NodePath
@export var audio_manager_path: NodePath = NodePath("WeaponAudioManager")
@export var animation_player_path: NodePath = NodePath("AnimationPlayer")
@export var is_indoor: bool = false

@export_group("Animation Names")
@export var idle_anim_name: StringName = &"Idle"
@export var fire_kick_anim_name: StringName = &"Fire_Kick"
@export var reload_tilt_anim_name: StringName = &"Reload_Tilt"

var _weapon_controller: WeaponController = null
var _audio_manager: WeaponAudioManager = null
var _anim_player: AnimationPlayer = null
var _sway_pivot: ProceduralSway = null
var _swap_tween: Tween = null
var _has_initialized_visual: bool = false

var _receiver_mesh: MeshInstance3D = null
var _handguard_mesh: MeshInstance3D = null
var _barrel_mesh: MeshInstance3D = null
var _magazine_mesh: MeshInstance3D = null
var _rear_sight_mesh: MeshInstance3D = null
var _front_sight_mesh: MeshInstance3D = null
var _muzzle_point: Node3D = null


func _ready() -> void:
	_resolve_nodes()
	_connect_signals()
	if is_instance_valid(_weapon_controller) and _weapon_controller.weapon_data != null:
		apply_weapon_visual(_weapon_controller.weapon_data)
		_has_initialized_visual = true
	_play_idle()


func play_swap_transition(new_data: WeaponData) -> void:
	if new_data == null:
		return

	if is_instance_valid(_audio_manager):
		_audio_manager.play_swap_audio()

	if not is_instance_valid(_sway_pivot):
		apply_weapon_visual(new_data)
		_play_idle()
		return

	if _swap_tween != null and _swap_tween.is_valid():
		_swap_tween.kill()

	_swap_tween = create_tween()
	_swap_tween.set_parallel(true)
	_swap_tween.tween_property(_sway_pivot, "swap_offset_y", -0.26, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_swap_tween.tween_property(_sway_pivot, "swap_pitch_rad", -0.35, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	_swap_tween.chain().tween_callback(func() -> void:
		apply_weapon_visual(new_data)
		_play_idle()
	)

	_swap_tween.chain().set_parallel(true)
	_swap_tween.tween_property(_sway_pivot, "swap_offset_y", 0.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_swap_tween.tween_property(_sway_pivot, "swap_pitch_rad", 0.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func set_indoor(indoor: bool) -> void:
	is_indoor = indoor


func apply_weapon_visual(data: WeaponData) -> void:
	if data == null:
		return

	_set_accent_tint(_handguard_mesh, data.accent_color)
	_set_accent_tint(_magazine_mesh, data.accent_color * 0.9)

	var style: StringName = data.visual_style
	match style:
		&"pistol":
			_apply_part_profile(
				Vector3(0.75, 0.72, 0.56), Vector3(0.0, 0.0, 0.04),
				Vector3(0.65, 0.55, 0.36), Vector3(0.0, -0.01, -0.10), false,
				Vector3(1.1, 0.45, 1.1), Vector3(0.0, 0.012, -0.16),
				Vector3(0.85, 0.85, 0.7), true,
				Vector3(0.85, 0.85, 0.85), Vector3(0.0, 0.042, 0.06),
				Vector3(0.9, 0.9, 0.9), Vector3(0.0, 0.042, -0.17),
				Vector3(0.0, 0.012, -0.25)
			)
		&"smg":
			_apply_part_profile(
				Vector3(0.85, 0.85, 0.72), Vector3(0.0, 0.0, 0.02),
				Vector3(0.82, 0.82, 0.55), Vector3(0.0, 0.004, -0.16), true,
				Vector3(0.9, 0.55, 0.9), Vector3(0.0, 0.008, -0.28),
				Vector3(0.75, 1.15, 0.65), true,
				Vector3(0.9, 0.9, 0.9), Vector3(0.0, 0.048, 0.08),
				Vector3(1.0, 1.0, 1.0), Vector3(0.0, 0.046, -0.21),
				Vector3(0.0, 0.008, -0.36)
			)
		&"shotgun":
			_apply_part_profile(
				Vector3(1.1, 0.95, 0.95), Vector3(0.0, 0.0, 0.0),
				Vector3(1.2, 1.05, 1.1), Vector3(0.0, -0.006, -0.28), true,
				Vector3(1.45, 1.35, 1.45), Vector3(0.0, 0.014, -0.49),
				Vector3(1.0, 1.0, 1.0), false,
				Vector3(1.05, 0.8, 0.9), Vector3(0.0, 0.048, 0.10),
				Vector3(1.1, 0.9, 1.1), Vector3(0.0, 0.044, -0.52),
				Vector3(0.0, 0.014, -0.66)
			)
		&"lmg":
			_apply_part_profile(
				Vector3(1.25, 1.18, 1.18), Vector3(0.0, 0.0, 0.0),
				Vector3(1.22, 1.15, 1.25), Vector3(0.0, 0.006, -0.31), true,
				Vector3(1.25, 1.45, 1.25), Vector3(0.0, 0.012, -0.54),
				Vector3(2.8, 1.05, 1.75), true,
				Vector3(1.15, 1.1, 1.1), Vector3(0.0, 0.062, 0.10),
				Vector3(1.1, 1.1, 1.1), Vector3(0.0, 0.056, -0.46),
				Vector3(0.0, 0.012, -0.71)
			)
		&"marksman":
			_apply_part_profile(
				Vector3(1.02, 1.0, 1.12), Vector3(0.0, 0.0, 0.0),
				Vector3(0.95, 0.95, 1.2), Vector3(0.0, 0.005, -0.32), true,
				Vector3(1.15, 1.8, 1.15), Vector3(0.0, 0.01, -0.64),
				Vector3(0.95, 0.72, 1.1), true,
				Vector3(1.15, 1.45, 4.2), Vector3(0.0, 0.064, -0.02),
				Vector3(1.0, 0.9, 1.0), Vector3(0.0, 0.05, -0.56),
				Vector3(0.0, 0.01, -0.84)
			)
		&"launcher":
			_apply_part_profile(
				Vector3(1.35, 1.25, 0.92), Vector3(0.0, 0.0, 0.02),
				Vector3(1.45, 1.35, 0.9), Vector3(0.0, 0.006, -0.22), true,
				Vector3(2.6, 1.05, 2.6), Vector3(0.0, 0.012, -0.39),
				Vector3(2.3, 0.92, 1.8), true,
				Vector3(1.25, 1.2, 1.0), Vector3(0.0, 0.066, 0.08),
				Vector3(1.3, 1.2, 1.2), Vector3(0.0, 0.062, -0.35),
				Vector3(0.0, 0.012, -0.54)
			)
		&"revolver":
			_apply_part_profile(
				Vector3(0.86, 0.92, 0.62), Vector3(0.0, 0.0, 0.03),
				Vector3(0.65, 0.55, 0.36), Vector3(0.0, -0.01, -0.10), false,
				Vector3(1.25, 0.88, 1.25), Vector3(0.0, 0.016, -0.22),
				Vector3(1.55, 0.42, 0.85), true,
				Vector3(0.85, 0.85, 0.85), Vector3(0.0, 0.048, 0.06),
				Vector3(0.95, 0.95, 0.95), Vector3(0.0, 0.048, -0.27),
				Vector3(0.0, 0.016, -0.34)
			)
		&"auto_shotgun":
			_apply_part_profile(
				Vector3(1.22, 1.12, 1.05), Vector3(0.0, 0.0, 0.0),
				Vector3(1.25, 1.1, 1.15), Vector3(0.0, 0.004, -0.29), true,
				Vector3(1.65, 1.35, 1.65), Vector3(0.0, 0.014, -0.50),
				Vector3(2.5, 0.95, 1.6), true,
				Vector3(1.1, 0.95, 1.0), Vector3(0.0, 0.058, 0.10),
				Vector3(1.15, 1.0, 1.1), Vector3(0.0, 0.052, -0.45),
				Vector3(0.0, 0.014, -0.66)
			)
		&"double_barrel":
			_apply_part_profile(
				Vector3(1.38, 0.92, 0.88), Vector3(0.0, 0.0, 0.01),
				Vector3(1.42, 0.85, 1.05), Vector3(0.0, -0.006, -0.25), true,
				Vector3(2.2, 1.45, 1.35), Vector3(0.0, 0.014, -0.48),
				Vector3(1.0, 1.0, 1.0), false,
				Vector3(1.1, 0.75, 0.85), Vector3(0.0, 0.046, 0.08),
				Vector3(1.2, 0.9, 1.1), Vector3(0.0, 0.044, -0.51),
				Vector3(0.0, 0.014, -0.66)
			)
		&"vulcan":
			_apply_part_profile(
				Vector3(1.48, 1.38, 1.25), Vector3(0.0, -0.01, 0.0),
				Vector3(1.5, 1.35, 1.3), Vector3(0.0, 0.0, -0.32), true,
				Vector3(2.35, 1.65, 2.35), Vector3(0.0, 0.012, -0.58),
				Vector3(3.2, 1.15, 2.0), true,
				Vector3(1.25, 1.2, 1.15), Vector3(0.0, 0.068, 0.10),
				Vector3(1.2, 1.1, 1.2), Vector3(0.0, 0.062, -0.48),
				Vector3(0.0, 0.012, -0.78)
			)
		&"rocket":
			_apply_part_profile(
				Vector3(1.65, 1.65, 1.65), Vector3(0.0, 0.02, 0.04),
				Vector3(1.72, 1.72, 1.45), Vector3(0.0, 0.02, -0.32), true,
				Vector3(3.3, 1.55, 3.3), Vector3(0.0, 0.02, -0.56),
				Vector3(1.0, 1.0, 1.0), false,
				Vector3(1.3, 1.3, 1.3), Vector3(0.0, 0.088, 0.05),
				Vector3(1.4, 1.4, 1.4), Vector3(0.0, 0.082, -0.44),
				Vector3(0.0, 0.02, -0.76)
			)
		_:
			_apply_part_profile(
				Vector3.ONE, Vector3.ZERO,
				Vector3.ONE, Vector3(0.0, 0.005, -0.27), true,
				Vector3.ONE, Vector3(0.0, 0.008, -0.45),
				Vector3.ONE, true,
				Vector3.ONE, Vector3(0.0, 0.052, 0.1),
				Vector3.ONE, Vector3(0.0, 0.048, -0.37),
				Vector3(0.0, 0.008, -0.57)
			)

	if data.is_suppressed:
		if is_instance_valid(_barrel_mesh):
			_barrel_mesh.scale = Vector3(
				_barrel_mesh.scale.x * 1.45,
				_barrel_mesh.scale.y * 1.38,
				_barrel_mesh.scale.z * 1.45
			)
			_barrel_mesh.position.z -= 0.06
		if is_instance_valid(_muzzle_point):
			_muzzle_point.position.z -= 0.11


func _apply_part_profile(
	recv_scale: Vector3, recv_pos: Vector3,
	hg_scale: Vector3, hg_pos: Vector3, hg_vis: bool,
	barrel_scale: Vector3, barrel_pos: Vector3,
	mag_scale: Vector3, mag_vis: bool,
	rear_scale: Vector3, rear_pos: Vector3,
	front_scale: Vector3, front_pos: Vector3,
	muzzle_pos: Vector3
) -> void:
	if is_instance_valid(_receiver_mesh):
		_receiver_mesh.scale = recv_scale
		_receiver_mesh.position = recv_pos
	if is_instance_valid(_handguard_mesh):
		_handguard_mesh.visible = hg_vis
		_handguard_mesh.scale = hg_scale
		_handguard_mesh.position = hg_pos
	if is_instance_valid(_barrel_mesh):
		_barrel_mesh.scale = barrel_scale
		_barrel_mesh.position = barrel_pos
	if is_instance_valid(_magazine_mesh):
		_magazine_mesh.visible = mag_vis
		_magazine_mesh.scale = mag_scale
	if is_instance_valid(_rear_sight_mesh):
		_rear_sight_mesh.scale = rear_scale
		_rear_sight_mesh.position = rear_pos
	if is_instance_valid(_front_sight_mesh):
		_front_sight_mesh.scale = front_scale
		_front_sight_mesh.position = front_pos
	if is_instance_valid(_muzzle_point):
		_muzzle_point.position = muzzle_pos


func _set_accent_tint(mesh_node: MeshInstance3D, tint: Color) -> void:
	if not is_instance_valid(mesh_node):
		return
	var mat: Material = mesh_node.material_override
	if mat == null and mesh_node.mesh != null and mesh_node.mesh.get_surface_count() > 0:
		mat = mesh_node.mesh.surface_get_material(0)
	if mat is StandardMaterial3D:
		var unique_mat: StandardMaterial3D = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		unique_mat.albedo_color = tint
		mesh_node.material_override = unique_mat


func _on_weapon_fired(data: WeaponData) -> void:
	if is_instance_valid(_audio_manager):
		var suppressed: bool = data != null and data.is_suppressed
		_audio_manager.play_gunshot_audio(is_indoor, suppressed, data)

	if is_instance_valid(_anim_player) and _anim_player.has_animation(fire_kick_anim_name):
		_anim_player.stop()
		_anim_player.play(fire_kick_anim_name, 0.0, 1.0, false)


func _on_reloading_started(duration: float) -> void:
	if is_instance_valid(_anim_player) and _anim_player.has_animation(reload_tilt_anim_name):
		var anim: Animation = _anim_player.get_animation(reload_tilt_anim_name)
		var anim_len: float = anim.length if anim != null else 1.6
		var speed_scale: float = anim_len / maxf(duration, 0.1)
		_anim_player.play(reload_tilt_anim_name, 0.08, speed_scale, false)


func _on_reloading_finished() -> void:
	_play_idle()


func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == fire_kick_anim_name:
		var reloading: bool = is_instance_valid(_weapon_controller) and _weapon_controller.is_reloading
		if not reloading:
			_play_idle()


func _play_idle() -> void:
	if is_instance_valid(_anim_player) and _anim_player.has_animation(idle_anim_name):
		_anim_player.play(idle_anim_name, 0.12, 1.0, false)


func _on_weapon_equipped(new_data: WeaponData) -> void:
	if not _has_initialized_visual:
		_has_initialized_visual = true
		apply_weapon_visual(new_data)
		_play_idle()
		return
	play_swap_transition(new_data)


func _on_fire_mode_changed(_mode_label: String) -> void:
	if _has_initialized_visual and is_instance_valid(_audio_manager):
		_audio_manager.play_firemode_click()


func _on_scope_zoom_changed(zoom_multiplier: float, has_scope: bool) -> void:
	if _has_initialized_visual and has_scope and is_instance_valid(_audio_manager):
		_audio_manager.play_scope_zoom_click(zoom_multiplier)


func _resolve_nodes() -> void:
	if not weapon_controller_path.is_empty():
		var w_node: Node = get_node_or_null(weapon_controller_path)
		if w_node is WeaponController:
			_weapon_controller = w_node as WeaponController

	if _weapon_controller == null:
		var parent_node: Node = get_parent()
		if parent_node is WeaponController:
			_weapon_controller = parent_node as WeaponController

	if not audio_manager_path.is_empty():
		var a_node: Node = get_node_or_null(audio_manager_path)
		if a_node is WeaponAudioManager:
			_audio_manager = a_node as WeaponAudioManager

	if not animation_player_path.is_empty():
		var ap_node: Node = get_node_or_null(animation_player_path)
		if ap_node is AnimationPlayer:
			_anim_player = ap_node as AnimationPlayer

	_sway_pivot = get_node_or_null("SwayPivot") as ProceduralSway

	_receiver_mesh = get_node_or_null("SwayPivot/AnimPivot/Receiver") as MeshInstance3D
	_handguard_mesh = get_node_or_null("SwayPivot/AnimPivot/Handguard") as MeshInstance3D
	_barrel_mesh = get_node_or_null("SwayPivot/AnimPivot/Barrel") as MeshInstance3D
	_magazine_mesh = get_node_or_null("SwayPivot/AnimPivot/Magazine") as MeshInstance3D
	_rear_sight_mesh = get_node_or_null("SwayPivot/AnimPivot/RearSight") as MeshInstance3D
	_front_sight_mesh = get_node_or_null("SwayPivot/AnimPivot/FrontSight") as MeshInstance3D
	_muzzle_point = get_node_or_null("MuzzlePoint") as Node3D


func _connect_signals() -> void:
	if is_instance_valid(_weapon_controller):
		if not _weapon_controller.weapon_fired.is_connected(_on_weapon_fired):
			_weapon_controller.weapon_fired.connect(_on_weapon_fired)
		if not _weapon_controller.reloading_started.is_connected(_on_reloading_started):
			_weapon_controller.reloading_started.connect(_on_reloading_started)
		if not _weapon_controller.reloading_finished.is_connected(_on_reloading_finished):
			_weapon_controller.reloading_finished.connect(_on_reloading_finished)
		if not _weapon_controller.weapon_equipped.is_connected(_on_weapon_equipped):
			_weapon_controller.weapon_equipped.connect(_on_weapon_equipped)
		if not _weapon_controller.fire_mode_changed.is_connected(_on_fire_mode_changed):
			_weapon_controller.fire_mode_changed.connect(_on_fire_mode_changed)
		if not _weapon_controller.scope_zoom_changed.is_connected(_on_scope_zoom_changed):
			_weapon_controller.scope_zoom_changed.connect(_on_scope_zoom_changed)

	if is_instance_valid(_anim_player):
		if not _anim_player.animation_finished.is_connected(_on_animation_finished):
			_anim_player.animation_finished.connect(_on_animation_finished)
