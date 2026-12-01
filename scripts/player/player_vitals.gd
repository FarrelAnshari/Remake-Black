class_name PlayerVitals
extends Node

## Manages player health, 3-slot tactical medkit healing (H),
## and throwable fragmentation grenades (G) inspired by Black.

signal health_changed(current_hp: float, max_hp: float)
signal medkits_changed(current_medkits: int, max_medkits: int)
signal grenades_changed(current_grenades: int, max_grenades: int)
signal damaged(amount: float)
signal healed(amount: float)
signal died()

@export_group("Health & Medkits")
@export var max_health: float = 100.0
@export var max_medkits: int = 3
@export var starting_medkits: int = 3
@export var medkit_heal_amount: float = 50.0
@export var auto_revive_delay: float = 1.2

@export_group("Frag Grenades")
@export var max_grenades: int = 4
@export var starting_grenades: int = 4
@export var grenade_scene: PackedScene
@export var grenade_throw_speed: float = 16.5
@export var grenade_upward_boost: float = 3.8
@export var grenade_cooldown: float = 0.85

@export_group("References & Audio")
@export var camera_path: NodePath = NodePath("../Head/Camera3D")
@export var gear_audio_path: NodePath = NodePath("GearAudio")
@export var throw_audio_stream: AudioStream
@export var heal_audio_stream: AudioStream

var current_health: float = 100.0
var current_medkits: int = 3
var current_grenades: int = 4
var is_dead: bool = false

var _grenade_cooldown_remaining: float = 0.0
var _camera: Camera3D = null
var _gear_audio: AudioStreamPlayer3D = null


func _ready() -> void:
	current_health = maxf(max_health, 1.0)
	current_medkits = clampi(starting_medkits, 0, maxi(max_medkits, 1))
	current_grenades = clampi(starting_grenades, 0, maxi(max_grenades, 1))

	_resolve_nodes()
	_load_fallback_assets()

	health_changed.emit.call_deferred(current_health, max_health)
	medkits_changed.emit.call_deferred(current_medkits, max_medkits)
	grenades_changed.emit.call_deferred(current_grenades, max_grenades)


func _process(delta: float) -> void:
	if _grenade_cooldown_remaining > 0.0:
		_grenade_cooldown_remaining = maxf(_grenade_cooldown_remaining - delta, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless":
		return

	if event.is_action_pressed("throw_grenade"):
		throw_grenade()
	elif event.is_action_pressed("use_medkit"):
		use_medkit()


func take_damage(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return

	current_health = maxf(current_health - amount, 0.0)
	damaged.emit(amount)
	health_changed.emit(current_health, max_health)

	if current_health <= 0.0:
		_handle_death()


func use_medkit() -> bool:
	if is_dead:
		return false
	if current_medkits <= 0 or current_health >= max_health - 0.01:
		return false

	current_medkits -= 1
	var prev_hp: float = current_health
	current_health = minf(current_health + medkit_heal_amount, max_health)
	var gained: float = current_health - prev_hp

	_play_gear_audio(heal_audio_stream, 0.0)
	medkits_changed.emit(current_medkits, max_medkits)
	health_changed.emit(current_health, max_health)
	healed.emit(gained)
	return true


func throw_grenade() -> bool:
	if is_dead or current_grenades <= 0 or _grenade_cooldown_remaining > 0.0:
		return false

	if grenade_scene == null and ResourceLoader.exists("res://scenes/effects/frag_grenade.tscn"):
		grenade_scene = load("res://scenes/effects/frag_grenade.tscn") as PackedScene
	if grenade_scene == null:
		return false

	var tree: SceneTree = get_tree()
	if tree == null:
		return false
	var spawn_parent: Node = tree.current_scene
	if spawn_parent == null:
		spawn_parent = tree.root
	if spawn_parent == null:
		return false

	var instance: Node = grenade_scene.instantiate()
	if not (instance is RigidBody3D):
		if is_instance_valid(instance):
			instance.queue_free()
		return false

	var grenade: RigidBody3D = instance as RigidBody3D
	current_grenades -= 1
	_grenade_cooldown_remaining = grenade_cooldown

	var origin: Vector3 = Vector3.ZERO
	var forward_dir: Vector3 = Vector3.FORWARD
	var up_dir: Vector3 = Vector3.UP

	if is_instance_valid(_camera):
		var cam_basis: Basis = _camera.global_transform.basis
		forward_dir = (-cam_basis.z).normalized()
		up_dir = cam_basis.y.normalized()
		origin = _camera.global_position + forward_dir * 0.78 - up_dir * 0.1
	elif get_parent() is Node3D:
		var p3d: Node3D = get_parent() as Node3D
		forward_dir = (-p3d.global_transform.basis.z).normalized()
		origin = p3d.global_position + Vector3(0.0, 1.45, 0.0) + forward_dir * 0.78

	spawn_parent.add_child(grenade)
	grenade.global_position = origin
	grenade.linear_velocity = forward_dir * grenade_throw_speed + Vector3(0.0, grenade_upward_boost, 0.0)
	grenade.angular_velocity = Vector3(randf_range(-8.0, 8.0), randf_range(-6.0, 6.0), randf_range(-8.0, 8.0))

	_play_gear_audio(throw_audio_stream, -2.0)
	grenades_changed.emit(current_grenades, max_grenades)
	return true


func add_medkit(count: int = 1) -> void:
	current_medkits = clampi(current_medkits + maxi(count, 0), 0, max_medkits)
	medkits_changed.emit(current_medkits, max_medkits)


func add_grenade(count: int = 1) -> void:
	current_grenades = clampi(current_grenades + maxi(count, 0), 0, max_grenades)
	grenades_changed.emit(current_grenades, max_grenades)


func _handle_death() -> void:
	if is_dead:
		return
	is_dead = true
	died.emit()

	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var timer: SceneTreeTimer = tree.create_timer(maxf(auto_revive_delay, 0.2))
	await timer.timeout
	if not is_inside_tree():
		return

	is_dead = false
	current_health = max_health
	current_medkits = clampi(starting_medkits, 0, max_medkits)
	current_grenades = clampi(starting_grenades, 0, max_grenades)
	health_changed.emit(current_health, max_health)
	medkits_changed.emit(current_medkits, max_medkits)
	grenades_changed.emit(current_grenades, max_grenades)


func _play_gear_audio(stream: AudioStream, vol_db: float) -> void:
	if not is_instance_valid(_gear_audio) or stream == null:
		return
	_gear_audio.stream = stream
	_gear_audio.volume_db = vol_db
	_gear_audio.pitch_scale = randf_range(0.96, 1.04)
	_gear_audio.play()


func _resolve_nodes() -> void:
	if not camera_path.is_empty():
		_camera = get_node_or_null(camera_path) as Camera3D
	if not gear_audio_path.is_empty():
		_gear_audio = get_node_or_null(gear_audio_path) as AudioStreamPlayer3D


func _load_fallback_assets() -> void:
	if grenade_scene == null and ResourceLoader.exists("res://scenes/effects/frag_grenade.tscn"):
		grenade_scene = load("res://scenes/effects/frag_grenade.tscn") as PackedScene
	if throw_audio_stream == null and ResourceLoader.exists("res://assets/audio/grenade_throw.wav"):
		throw_audio_stream = load("res://assets/audio/grenade_throw.wav") as AudioStream
	if heal_audio_stream == null and ResourceLoader.exists("res://assets/audio/medkit_heal.wav"):
		heal_audio_stream = load("res://assets/audio/medkit_heal.wav") as AudioStream
