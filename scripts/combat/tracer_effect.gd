class_name TracerEffect
extends Node3D

## Visual bullet tracer streak that travels rapidly from muzzle to impact point.

@export var default_speed: float = 220.0
@export var tracer_length: float = 2.8
@export var tracer_thickness: float = 0.02
@export var tracer_color: Color = Color(1.0, 0.88, 0.4, 1.0)
@export var max_lifetime: float = 0.35

var on_finished_callback: Callable = Callable()

var _mesh_instance: MeshInstance3D = null
var _start_pos: Vector3 = Vector3.ZERO
var _direction: Vector3 = Vector3.FORWARD
var _total_distance: float = 0.0
var _speed: float = 220.0
var _traveled: float = 0.0
var _age: float = 0.0
var _active: bool = false


func _ready() -> void:
	_ensure_mesh()


func _process(delta: float) -> void:
	if not _active:
		return

	_age += delta
	_traveled += _speed * delta

	var head_dist: float = minf(_traveled, _total_distance)
	var tail_dist: float = clampf(_traveled - tracer_length, 0.0, _total_distance)
	var visible_len: float = head_dist - tail_dist

	if visible_len > 0.01 and is_instance_valid(_mesh_instance):
		var mid_dist: float = (head_dist + tail_dist) * 0.5
		_mesh_instance.global_position = _start_pos + _direction * mid_dist
		_mesh_instance.scale = Vector3(1.0, 1.0, visible_len)
		_mesh_instance.visible = true
	elif is_instance_valid(_mesh_instance):
		_mesh_instance.visible = false

	if _traveled >= _total_distance + tracer_length or _age >= max_lifetime:
		_finish()


func setup(start_pos: Vector3, end_pos: Vector3, speed: float = -1.0, color: Color = Color(-1.0, -1.0, -1.0, -1.0)) -> void:
	_ensure_mesh()

	if color.a >= 0.0 and is_instance_valid(_mesh_instance):
		var mat: Material = _mesh_instance.material_override
		if mat is StandardMaterial3D:
			var unique_mat: StandardMaterial3D = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			unique_mat.albedo_color = color
			_mesh_instance.material_override = unique_mat

	var delta_vec: Vector3 = end_pos - start_pos
	var dist: float = delta_vec.length()
	if dist < 0.05:
		_finish()
		return

	_start_pos = start_pos
	_direction = delta_vec / dist
	_total_distance = dist
	_speed = speed if speed > 0.0 else default_speed
	_traveled = 0.0
	_age = 0.0
	_active = true
	visible = true

	global_position = start_pos

	if is_instance_valid(_mesh_instance):
		var up_axis: Vector3 = Vector3.UP
		if absf(_direction.dot(Vector3.UP)) >= 0.99:
			up_axis = Vector3.FORWARD
		_mesh_instance.global_position = start_pos
		_mesh_instance.look_at(start_pos + _direction, up_axis)
		_mesh_instance.scale = Vector3(1.0, 1.0, 0.01)
		_mesh_instance.visible = false


static func spawn(
	parent: Node,
	start_pos: Vector3,
	end_pos: Vector3,
	speed: float = 220.0,
	scene: PackedScene = null,
	color: Color = Color(-1.0, -1.0, -1.0, -1.0)
) -> TracerEffect:
	if not is_instance_valid(parent):
		return null

	var tracer: TracerEffect = null
	if scene != null:
		var instance: Node = scene.instantiate()
		if instance is TracerEffect:
			tracer = instance as TracerEffect
		elif is_instance_valid(instance):
			instance.queue_free()

	if tracer == null:
		tracer = TracerEffect.new()

	parent.add_child(tracer)
	tracer.setup(start_pos, end_pos, speed, color)
	return tracer


func _ensure_mesh() -> void:
	if is_instance_valid(_mesh_instance):
		return

	var existing: Node = get_node_or_null("TracerMesh")
	if existing is MeshInstance3D:
		_mesh_instance = existing as MeshInstance3D
	else:
		_mesh_instance = MeshInstance3D.new()
		_mesh_instance.name = "TracerMesh"
		add_child(_mesh_instance)

	if _mesh_instance.mesh == null:
		var box := BoxMesh.new()
		box.size = Vector3(tracer_thickness, tracer_thickness, 1.0)
		_mesh_instance.mesh = box

	if _mesh_instance.material_override == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = tracer_color
		mat.no_depth_test = false
		_mesh_instance.material_override = mat

	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _finish() -> void:
	_active = false
	if is_instance_valid(_mesh_instance):
		_mesh_instance.visible = false

	if on_finished_callback.is_valid():
		on_finished_callback.call(self)
	else:
		queue_free()
