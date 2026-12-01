class_name PlayerAudioController
extends Node3D

## Spatialized movement audio for the FPS player: alternating walk/sprint footsteps,
## jump takeoff sound, and velocity-scaled landing thud.

@export_group("Audio Streams")
@export var footstep_streams: Array[AudioStream] = []
@export var jump_stream: AudioStream
@export var land_stream: AudioStream

@export_group("Audio Players")
@export var footstep_player_path: NodePath = NodePath("FootstepPlayer")
@export var jump_player_path: NodePath = NodePath("JumpPlayer")
@export var land_player_path: NodePath = NodePath("LandPlayer")

@export_group("Cadence & Thresholds")
@export var min_move_speed: float = 1.2
@export var sprint_speed_threshold: float = 7.0
@export var step_interval_walk: float = 0.46
@export var step_interval_sprint: float = 0.30
@export var walk_volume_db: float = -7.0
@export var sprint_volume_db: float = -3.0

var _player_body: CharacterBody3D = null
var _footstep_player: AudioStreamPlayer3D = null
var _jump_player: AudioStreamPlayer3D = null
var _land_player: AudioStreamPlayer3D = null

var _step_timer: float = 0.12
var _step_index: int = 0
var _was_on_floor: bool = true
var _last_air_vy: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_resolve_nodes()
	_load_fallback_streams()
	if is_instance_valid(_player_body):
		_was_on_floor = _player_body.is_on_floor()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player_body):
		return

	var on_floor: bool = _player_body.is_on_floor()
	var vel: Vector3 = _player_body.velocity
	var horiz_speed: float = Vector2(vel.x, vel.z).length()

	if _was_on_floor and not on_floor and vel.y > 1.5:
		_play_jump()
		_step_timer = 0.15

	if not _was_on_floor and on_floor and _last_air_vy < -1.5:
		_play_land(absf(_last_air_vy))
		_step_timer = 0.22

	if on_floor and horiz_speed >= min_move_speed:
		var is_sprinting: bool = horiz_speed >= sprint_speed_threshold
		var interval: float = step_interval_sprint if is_sprinting else step_interval_walk
		_step_timer -= delta
		if _step_timer <= 0.0:
			_play_footstep(is_sprinting)
			_step_timer = interval
	elif on_floor:
		_step_timer = minf(_step_timer, 0.1)

	if not on_floor:
		_last_air_vy = vel.y
	else:
		_last_air_vy = 0.0

	_was_on_floor = on_floor


func _play_footstep(is_sprinting: bool) -> void:
	if not is_instance_valid(_footstep_player) or footstep_streams.is_empty():
		return
	var stream: AudioStream = footstep_streams[_step_index % footstep_streams.size()]
	_step_index += 1
	if stream == null:
		return

	_footstep_player.stream = stream
	_footstep_player.volume_db = sprint_volume_db if is_sprinting else walk_volume_db
	_footstep_player.pitch_scale = _rng.randf_range(0.92, 1.08) * (1.06 if is_sprinting else 1.0)
	_footstep_player.play()


func _play_jump() -> void:
	if not is_instance_valid(_jump_player):
		return
	if jump_stream != null:
		_jump_player.stream = jump_stream
	if _jump_player.stream != null:
		_jump_player.pitch_scale = _rng.randf_range(0.95, 1.05)
		_jump_player.play()


func _play_land(fall_speed: float) -> void:
	if not is_instance_valid(_land_player):
		return
	if land_stream != null:
		_land_player.stream = land_stream
	if _land_player.stream != null:
		var intensity: float = clampf((fall_speed - 1.5) / 8.0, 0.0, 1.0)
		_land_player.volume_db = lerpf(-10.0, -1.0, intensity)
		_land_player.pitch_scale = _rng.randf_range(0.92, 1.04)
		_land_player.play()


func _resolve_nodes() -> void:
	var parent_node: Node = get_parent()
	if parent_node is CharacterBody3D:
		_player_body = parent_node as CharacterBody3D

	if not footstep_player_path.is_empty():
		_footstep_player = get_node_or_null(footstep_player_path) as AudioStreamPlayer3D
	if not jump_player_path.is_empty():
		_jump_player = get_node_or_null(jump_player_path) as AudioStreamPlayer3D
	if not land_player_path.is_empty():
		_land_player = get_node_or_null(land_player_path) as AudioStreamPlayer3D


func _load_fallback_streams() -> void:
	if footstep_streams.is_empty():
		for path: String in ["res://assets/audio/footstep_walk_1.wav", "res://assets/audio/footstep_walk_2.wav"]:
			if ResourceLoader.exists(path):
				var s: AudioStream = load(path) as AudioStream
				if s != null:
					footstep_streams.append(s)

	if jump_stream == null and ResourceLoader.exists("res://assets/audio/player_jump.wav"):
		jump_stream = load("res://assets/audio/player_jump.wav") as AudioStream

	if land_stream == null and ResourceLoader.exists("res://assets/audio/player_land.wav"):
		land_stream = load("res://assets/audio/player_land.wav") as AudioStream
