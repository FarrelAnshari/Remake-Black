class_name WeaponAudioManager
extends Node3D

## Layered weapon sound architecture inspired by heavy tactical shooters:
## low-end bass thump, core transient punch, delayed mechanical bolt/trigger click,
## indoor/outdoor reverb tail, and randomized shell casing drop.

signal gunshot_audio_played(is_indoor: bool)
signal mech_action_played()
signal casing_drop_played(pitch_scale: float)

@export_group("Audio Players")
@export var bass_thump_player: AudioStreamPlayer3D
@export var core_shot_player: AudioStreamPlayer3D
@export var mech_action_player: AudioStreamPlayer3D
@export var reverb_tail_player: AudioStreamPlayer3D
@export var casing_drop_player: AudioStreamPlayer3D
@export var swap_audio_player: AudioStreamPlayer3D
@export var firemode_audio_player: AudioStreamPlayer3D
@export var scope_zoom_player: AudioStreamPlayer3D

@export_group("Layer Timing & Pitch")
@export var core_pitch_variance: float = 0.04
@export var bass_pitch_variance: float = 0.03
@export var mech_delay_min_ms: float = 18.0
@export var mech_delay_max_ms: float = 45.0
@export var casing_delay_min: float = 0.3
@export var casing_delay_max: float = 0.6
@export var casing_pitch_min: float = 0.9
@export var casing_pitch_max: float = 1.1
@export var auto_trigger_casing_drop: bool = true

@export_group("Acoustics")
@export var indoor_reverb_db: float = -1.5
@export var outdoor_reverb_db: float = -9.0
@export var indoor_reverb_pitch: float = 1.08
@export var outdoor_reverb_pitch: float = 0.92
@export var suppressed_volume_offset_db: float = -6.0
@export var suppressed_pitch_boost: float = 1.06

var _rng := RandomNumberGenerator.new()
var _default_core_stream: AudioStream = null


func _ready() -> void:
	_rng.randomize()
	_resolve_fallback_players()
	if is_instance_valid(core_shot_player):
		_default_core_stream = core_shot_player.stream


func play_gunshot_audio(is_indoor: bool = false, is_suppressed: bool = false, weapon_data: WeaponData = null) -> void:
	var base_pitch: float = 1.0
	var bass_db: float = 0.0
	var skip_casing: bool = false
	var skip_mech: bool = false
	var target_core_stream: AudioStream = _default_core_stream

	if weapon_data != null:
		if weapon_data.fire_sound != null:
			target_core_stream = weapon_data.fire_sound
		base_pitch = maxf(weapon_data.sound_pitch_base, 0.2)
		bass_db = weapon_data.bass_gain_db

		if weapon_data.visual_style == &"rocket":
			skip_casing = true
			skip_mech = true
		elif weapon_data.visual_style == &"launcher" or weapon_data.is_explosive_projectile:
			skip_casing = true

	if is_instance_valid(core_shot_player):
		core_shot_player.stream = target_core_stream
		core_shot_player.volume_db = suppressed_volume_offset_db if is_suppressed else 0.0

	if is_instance_valid(bass_thump_player):
		bass_thump_player.volume_db = -26.0 if is_suppressed else bass_db

	var pitch_mult: float = base_pitch * (suppressed_pitch_boost if is_suppressed else 1.0)

	_play_player_with_pitch(
		core_shot_player,
		_rng.randf_range(1.0 - core_pitch_variance, 1.0 + core_pitch_variance) * pitch_mult
	)
	if not is_suppressed:
		_play_player_with_pitch(
			bass_thump_player,
			_rng.randf_range(1.0 - bass_pitch_variance, 1.0 + bass_pitch_variance) * clampf(base_pitch, 0.52, 1.35)
		)

	if is_instance_valid(reverb_tail_player):
		var base_reverb_db: float = indoor_reverb_db if is_indoor else outdoor_reverb_db
		reverb_tail_player.volume_db = (base_reverb_db - 11.0) if is_suppressed else (base_reverb_db + clampf(bass_db * 0.35, -3.0, 3.0))
		reverb_tail_player.pitch_scale = (indoor_reverb_pitch if is_indoor else outdoor_reverb_pitch) * clampf(base_pitch, 0.72, 1.2)
		if reverb_tail_player.stream != null:
			reverb_tail_player.play()

	if not skip_mech:
		var mech_delay_sec: float = _rng.randf_range(
			maxf(mech_delay_min_ms, 0.0),
			maxf(mech_delay_max_ms, mech_delay_min_ms)
		) / 1000.0
		_schedule_mech_action(mech_delay_sec)

	if auto_trigger_casing_drop and not skip_casing:
		var casing_delay: float = _rng.randf_range(
			maxf(casing_delay_min, 0.0),
			maxf(casing_delay_max, casing_delay_min)
		)
		_schedule_casing_drop(casing_delay)

	gunshot_audio_played.emit(is_indoor)


func play_swap_audio() -> void:
	_play_player_with_pitch(swap_audio_player, _rng.randf_range(0.95, 1.05))


func play_firemode_click() -> void:
	_play_player_with_pitch(firemode_audio_player, _rng.randf_range(0.96, 1.04))


func play_scope_zoom_click(zoom_mult: float = 2.0) -> void:
	var pitch: float = clampf(0.88 + (zoom_mult * 0.032), 0.90, 1.18)
	_play_player_with_pitch(scope_zoom_player, pitch)


func play_casing_drop() -> void:
	var pitch: float = _rng.randf_range(casing_pitch_min, maxf(casing_pitch_max, casing_pitch_min))
	if is_instance_valid(casing_drop_player):
		casing_drop_player.pitch_scale = pitch
		if casing_drop_player.stream != null:
			casing_drop_player.play()
	casing_drop_played.emit(pitch)


func _schedule_mech_action(delay_sec: float) -> void:
	if delay_sec <= 0.0:
		_trigger_mech_action()
		return

	var tree: SceneTree = get_tree()
	if tree == null:
		return

	var timer: SceneTreeTimer = tree.create_timer(delay_sec)
	await timer.timeout
	if not is_inside_tree():
		return
	_trigger_mech_action()


func _trigger_mech_action() -> void:
	_play_player_with_pitch(mech_action_player, _rng.randf_range(0.95, 1.05))
	mech_action_played.emit()


func _schedule_casing_drop(delay_sec: float) -> void:
	if delay_sec <= 0.0:
		play_casing_drop()
		return

	var tree: SceneTree = get_tree()
	if tree == null:
		return

	var timer: SceneTreeTimer = tree.create_timer(delay_sec)
	await timer.timeout
	if not is_inside_tree():
		return
	play_casing_drop()


func _play_player_with_pitch(player: AudioStreamPlayer3D, pitch: float) -> void:
	if not is_instance_valid(player):
		return
	player.pitch_scale = pitch
	if player.stream != null:
		player.play()


func _resolve_fallback_players() -> void:
	if bass_thump_player == null:
		bass_thump_player = get_node_or_null("BassThumpPlayer") as AudioStreamPlayer3D
	if core_shot_player == null:
		core_shot_player = get_node_or_null("CoreShotPlayer") as AudioStreamPlayer3D
	if mech_action_player == null:
		mech_action_player = get_node_or_null("MechActionPlayer") as AudioStreamPlayer3D
	if reverb_tail_player == null:
		reverb_tail_player = get_node_or_null("ReverbTailPlayer") as AudioStreamPlayer3D
	if casing_drop_player == null:
		casing_drop_player = get_node_or_null("CasingDropPlayer") as AudioStreamPlayer3D
	if swap_audio_player == null:
		swap_audio_player = get_node_or_null("SwapAudioPlayer") as AudioStreamPlayer3D
	if firemode_audio_player == null:
		firemode_audio_player = get_node_or_null("FireModeAudioPlayer") as AudioStreamPlayer3D
	if scope_zoom_player == null:
		scope_zoom_player = get_node_or_null("ScopeZoomPlayer") as AudioStreamPlayer3D
