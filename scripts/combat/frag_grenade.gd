class_name FragGrenade
extends RigidBody3D

## Physical hand-thrown fragmentation grenade with bounce foley, blinking fuse LED,
## radial ExplosionSystem detonation, and DebrisPool shrapnel burst.

@export var fuse_time: float = 2.6
@export var explosion_radius: float = 8.0
@export var explosion_damage: float = 150.0
@export var explosion_impulse: float = 18.0
@export var debris_count: int = 10
@export var bounce_audio_stream: AudioStream
@export var blink_light_path: NodePath = NodePath("BlinkLight")
@export var bounce_audio_path: NodePath = NodePath("BounceAudio")

var _fuse_remaining: float = 2.6
var _detonated: bool = false
var _bounce_cooldown: float = 0.0
var _blink_timer: float = 0.0

var _blink_light: OmniLight3D = null
var _bounce_audio: AudioStreamPlayer3D = null


func _ready() -> void:
	add_to_group("active_grenades")
	_fuse_remaining = maxf(fuse_time, 0.2)
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)

	if not blink_light_path.is_empty():
		_blink_light = get_node_or_null(blink_light_path) as OmniLight3D
	if not bounce_audio_path.is_empty():
		_bounce_audio = get_node_or_null(bounce_audio_path) as AudioStreamPlayer3D

	if bounce_audio_stream == null and ResourceLoader.exists("res://assets/audio/grenade_bounce.wav"):
		bounce_audio_stream = load("res://assets/audio/grenade_bounce.wav") as AudioStream
	if is_instance_valid(_bounce_audio) and _bounce_audio.stream == null and bounce_audio_stream != null:
		_bounce_audio.stream = bounce_audio_stream


func _process(delta: float) -> void:
	if _detonated:
		return

	if _bounce_cooldown > 0.0:
		_bounce_cooldown = maxf(_bounce_cooldown - delta, 0.0)

	_fuse_remaining -= delta
	_update_blink_led(delta)

	if _fuse_remaining <= 0.0:
		detonate()


func detonate() -> void:
	if _detonated:
		return
	_detonated = true

	var origin: Vector3 = global_position + Vector3(0.0, 0.15, 0.0)
	var tree: SceneTree = get_tree()
	if tree != null:
		var exp_node: Node = tree.get_first_node_in_group("explosion_system")
		if exp_node is ExplosionSystem:
			(exp_node as ExplosionSystem).trigger_explosion(
				origin,
				explosion_radius,
				explosion_damage,
				explosion_impulse
			)

		var pool_node: Node = tree.get_first_node_in_group("debris_pool")
		if pool_node is DebrisPool:
			(pool_node as DebrisPool).spawn_debris_burst(
				origin,
				debris_count,
				Vector3.UP,
				Color(0.28, 0.30, 0.26, 1.0),
				Vector2(0.10, 0.22),
				1.45
			)

	queue_free()


func _update_blink_led(delta: float) -> void:
	if not is_instance_valid(_blink_light):
		return
	var interval: float = 0.08 if _fuse_remaining <= 0.9 else 0.24
	_blink_timer += delta
	if _blink_timer >= interval:
		_blink_timer = 0.0
		_blink_light.visible = not _blink_light.visible


func _on_body_entered(_body: Node) -> void:
	if _detonated or _bounce_cooldown > 0.0:
		return
	if linear_velocity.length() < 1.1:
		return

	_bounce_cooldown = 0.09
	if is_instance_valid(_bounce_audio) and _bounce_audio.stream != null:
		_bounce_audio.pitch_scale = randf_range(0.92, 1.12)
		_bounce_audio.play()
