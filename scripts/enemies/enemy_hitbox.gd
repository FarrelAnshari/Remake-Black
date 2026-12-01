class_name EnemyHitbox
extends Area3D

## Modular hitbox Area3D supporting headshot multipliers (x2.5), hitmarker SFX,
## and decoupled forwarding to EnemyAIController.

@export var ai_controller_path: NodePath
@export var is_head: bool = false
@export var headshot_multiplier: float = 2.5
@export var body_multiplier: float = 1.0
@export var hit_audio_stream: AudioStream

var _ai_controller: EnemyAIController = null


func _ready() -> void:
	_resolve_ai_controller()
	_load_fallback_hit_sound()


func apply_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO) -> void:
	take_damage(amount, hit_pos, hit_dir)


func take_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0.0:
		return

	_resolve_ai_controller()
	if not is_instance_valid(_ai_controller):
		return

	var mult: float = headshot_multiplier if is_head else body_multiplier
	var scaled_damage: float = amount * mult
	_play_hitmarker_audio(hit_pos)
	_ai_controller.take_damage(scaled_damage, hit_pos, hit_dir, is_head)


func _play_hitmarker_audio(origin: Vector3) -> void:
	if hit_audio_stream == null:
		_load_fallback_hit_sound()
	if hit_audio_stream == null:
		return

	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var parent_node: Node = tree.current_scene if tree.current_scene != null else tree.root
	if parent_node == null:
		return

	var sfx := AudioStreamPlayer3D.new()
	sfx.stream = hit_audio_stream
	sfx.volume_db = 1.5 if is_head else -1.5
	sfx.pitch_scale = randf_range(0.96, 1.05)
	sfx.max_distance = 55.0
	parent_node.add_child(sfx)
	sfx.global_position = origin if origin != Vector3.ZERO else global_position
	sfx.finished.connect(sfx.queue_free)
	sfx.play()


func _resolve_ai_controller() -> void:
	if is_instance_valid(_ai_controller):
		return
	if not ai_controller_path.is_empty():
		_ai_controller = get_node_or_null(ai_controller_path) as EnemyAIController
	if _ai_controller == null:
		var current: Node = get_parent()
		while current != null:
			if current is EnemyAIController:
				_ai_controller = current as EnemyAIController
				break
			current = current.get_parent()


func _load_fallback_hit_sound() -> void:
	if hit_audio_stream != null:
		return
	var target_path: String = "res://assets/audio/hitmarker_headshot.wav" if is_head else "res://assets/audio/hitmarker_body.wav"
	if ResourceLoader.exists(target_path):
		hit_audio_stream = load(target_path) as AudioStream
