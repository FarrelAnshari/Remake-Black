class_name ExplosionSystem
extends Node3D

## Handles heavy radial explosions: one-shot sphere overlap query, distance falloff
## damage & physics impulse, multi-emitter particles, dynamic flash light, and screen shake signal.

signal explosion_triggered(origin: Vector3, shake_intensity: float, shake_duration: float)

@export var default_radius: float = 7.0
@export var default_damage: float = 120.0
@export var default_impulse: float = 14.0
@export var shake_intensity: float = 0.35
@export var shake_duration: float = 0.28
@export var particles_path: NodePath
@export var flash_light_path: NodePath
@export var audio_player_path: NodePath
@export var flash_peak_energy: float = 12.0
@export var flash_fade_duration: float = 0.25
@export_flags_3d_physics var explosion_collision_mask: int = 0xFFFFFFFF

var _particle_nodes: Array[GPUParticles3D] = []
var _flash_light: OmniLight3D = null
var _audio_player: AudioStreamPlayer3D = null
var _flash_tween: Tween = null


func _ready() -> void:
	add_to_group("explosion_system")
	_resolve_nodes()
	if is_instance_valid(_flash_light):
		_flash_light.visible = false
		_flash_light.light_energy = 0.0


func trigger_explosion(
	origin: Vector3,
	radius: float = -1.0,
	damage: float = -1.0,
	impulse: float = -1.0
) -> void:
	var eff_radius: float = radius if radius > 0.0 else default_radius
	var eff_damage: float = damage if damage >= 0.0 else default_damage
	var eff_impulse: float = impulse if impulse >= 0.0 else default_impulse

	global_position = origin

	_trigger_particles()
	_trigger_flash_light()

	if is_instance_valid(_audio_player) and _audio_player.stream != null:
		_audio_player.play()

	_apply_radial_effects(origin, eff_radius, eff_damage, eff_impulse)
	explosion_triggered.emit(origin, shake_intensity, shake_duration)


func _trigger_particles() -> void:
	for p: GPUParticles3D in _particle_nodes:
		if is_instance_valid(p):
			p.emitting = false
			p.restart()
			p.emitting = true


func _trigger_flash_light() -> void:
	if not is_instance_valid(_flash_light):
		return

	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()

	_flash_light.visible = true
	_flash_light.light_energy = flash_peak_energy
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash_light, "light_energy", 0.0, maxf(flash_fade_duration, 0.05))
	_flash_tween.tween_callback(func() -> void:
		if is_instance_valid(_flash_light):
			_flash_light.visible = false
	)


func _apply_radial_effects(origin: Vector3, radius: float, damage: float, impulse: float) -> void:
	var world: World3D = get_world_3d()
	if world == null or world.direct_space_state == null:
		return

	var sphere := SphereShape3D.new()
	sphere.radius = maxf(radius, 0.1)

	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, origin)
	query.collision_mask = explosion_collision_mask
	query.collide_with_bodies = true
	query.collide_with_areas = false

	var hits: Array[Dictionary] = world.direct_space_state.intersect_shape(query, 64)
	var damaged_ids: Dictionary = {}

	for hit_entry: Dictionary in hits:
		var collider_variant: Variant = hit_entry.get("collider", null)
		if not (collider_variant is Object):
			continue
		var collider: Object = collider_variant as Object
		if not (collider is Node3D):
			continue

		var collider_node: Node3D = collider as Node3D
		var to_target: Vector3 = collider_node.global_position - origin
		var dist: float = to_target.length()
		var falloff: float = 1.0 - clampf(dist / maxf(radius, 0.01), 0.0, 1.0)
		if falloff <= 0.01:
			continue

		var push_dir: Vector3 = to_target.normalized() if dist > 0.05 else Vector3.UP
		var lifted_dir: Vector3 = (push_dir + Vector3(0.0, 0.35, 0.0)).normalized()

		if collider is RigidBody3D:
			var rb: RigidBody3D = collider as RigidBody3D
			rb.apply_central_impulse(lifted_dir * impulse * falloff)

		var target: Object = _resolve_damage_target(collider)
		if target != null:
			var target_id: int = target.get_instance_id()
			if not damaged_ids.has(target_id):
				damaged_ids[target_id] = true
				var scaled_damage: float = damage * falloff
				if target.has_method("apply_damage"):
					target.call("apply_damage", scaled_damage, collider_node.global_position, lifted_dir)
				elif target.has_method("take_damage"):
					target.call("take_damage", scaled_damage, collider_node.global_position, lifted_dir)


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


func _resolve_nodes() -> void:
	_particle_nodes.clear()
	if not particles_path.is_empty():
		var primary: Node = get_node_or_null(particles_path)
		if primary is GPUParticles3D:
			_particle_nodes.append(primary as GPUParticles3D)

	for child: Node in get_children():
		if child is GPUParticles3D and not _particle_nodes.has(child as GPUParticles3D):
			_particle_nodes.append(child as GPUParticles3D)

	if not flash_light_path.is_empty():
		var light_node: Node = get_node_or_null(flash_light_path)
		if light_node is OmniLight3D:
			_flash_light = light_node as OmniLight3D

	if not audio_player_path.is_empty():
		var audio_node: Node = get_node_or_null(audio_player_path)
		if audio_node is AudioStreamPlayer3D:
			_audio_player = audio_node as AudioStreamPlayer3D
