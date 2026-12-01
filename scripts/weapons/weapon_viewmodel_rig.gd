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


func _ready() -> void:
	_resolve_nodes()
	_connect_signals()
	_play_idle()


func set_indoor(indoor: bool) -> void:
	is_indoor = indoor


func _on_weapon_fired(_data: WeaponData) -> void:
	if is_instance_valid(_audio_manager):
		_audio_manager.play_gunshot_audio(is_indoor)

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


func _connect_signals() -> void:
	if is_instance_valid(_weapon_controller):
		if not _weapon_controller.weapon_fired.is_connected(_on_weapon_fired):
			_weapon_controller.weapon_fired.connect(_on_weapon_fired)
		if not _weapon_controller.reloading_started.is_connected(_on_reloading_started):
			_weapon_controller.reloading_started.connect(_on_reloading_started)
		if not _weapon_controller.reloading_finished.is_connected(_on_reloading_finished):
			_weapon_controller.reloading_finished.connect(_on_reloading_finished)

	if is_instance_valid(_anim_player):
		if not _anim_player.animation_finished.is_connected(_on_animation_finished):
			_anim_player.animation_finished.connect(_on_animation_finished)
