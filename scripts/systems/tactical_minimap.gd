class_name TacticalMinimap
extends Control

## Lightweight procedural tactical radar rendered in the top-left HUD corner.
## Displays player orientation, north marker, explosive barrels, and live frag grenades.

@export var player_body_path: NodePath
@export var radar_range_meters: float = 26.0
@export var refresh_rate_hz: float = 20.0

var _player_body: Node3D = null
var _accum: float = 0.0


func _ready() -> void:
	_resolve_player()


func _process(delta: float) -> void:
	_accum += delta
	var interval: float = 1.0 / maxf(refresh_rate_hz, 5.0)
	if _accum >= interval:
		_accum = 0.0
		queue_redraw()


func _draw() -> void:
	var rect_size: Vector2 = size
	var center: Vector2 = rect_size * 0.5
	var radius: float = minf(rect_size.x, rect_size.y) * 0.46
	if radius <= 4.0:
		return

	# Radar background & tactical rings
	draw_circle(center, radius, Color(0.05, 0.08, 0.09, 0.85))
	draw_arc(center, radius, 0.0, TAU, 48, Color(0.28, 0.65, 0.52, 0.55), 1.5)
	draw_arc(center, radius * 0.5, 0.0, TAU, 36, Color(0.28, 0.65, 0.52, 0.25), 1.0)
	draw_line(center + Vector2(-radius, 0.0), center + Vector2(radius, 0.0), Color(0.28, 0.65, 0.52, 0.2), 1.0)
	draw_line(center + Vector2(0.0, -radius), center + Vector2(0.0, radius), Color(0.28, 0.65, 0.52, 0.2), 1.0)

	if not is_instance_valid(_player_body):
		_resolve_player()

	var player_pos := Vector3.ZERO
	var yaw: float = 0.0
	if is_instance_valid(_player_body):
		player_pos = _player_body.global_position
		yaw = _player_body.rotation.y

	# Rotating North dot on outer ring (-Z is world North)
	var north_local: Vector2 = Vector2(0.0, -1.0).rotated(yaw) * (radius - 5.0)
	draw_circle(center + north_local, 3.0, Color(0.55, 0.88, 1.0, 0.85))

	var tree: SceneTree = get_tree()
	if tree != null:
		# Explosive barrels / props (red blips)
		for node: Node in tree.get_nodes_in_group("explosive_prop"):
			if not (node is Node3D):
				continue
			if node is DestructibleProp and (node as DestructibleProp).is_destroyed:
				continue
			var blip: Vector2 = _world_to_radar((node as Node3D).global_position, player_pos, yaw, radius)
			draw_circle(center + blip, 3.2, Color(1.0, 0.32, 0.25, 0.92))

		# Active thrown grenades (bright orange pulsing blips)
		for node: Node in tree.get_nodes_in_group("active_grenades"):
			if not (node is Node3D):
				continue
			var blip: Vector2 = _world_to_radar((node as Node3D).global_position, player_pos, yaw, radius)
			draw_circle(center + blip, 4.0, Color(1.0, 0.72, 0.18, 1.0))

		# Live tactical enemies (amber in IDLE/ALERT, bright crimson in ENGAGE)
		for node: Node in tree.get_nodes_in_group("enemies"):
			if not (node is EnemyAIController):
				continue
			var enemy: EnemyAIController = node as EnemyAIController
			var blip: Vector2 = _world_to_radar(enemy.global_position, player_pos, yaw, radius)
			var blip_color: Color = Color(1.0, 0.18, 0.22, 1.0) if enemy.current_state == EnemyAIController.AIState.ENGAGE else Color(1.0, 0.76, 0.2, 0.95)
			draw_circle(center + blip, 3.8, blip_color)

	# Player directional chevron at radar center (always pointing up)
	var arrow_pts := PackedVector2Array([
		center + Vector2(0.0, -7.0),
		center + Vector2(5.0, 5.5),
		center + Vector2(0.0, 2.5),
		center + Vector2(-5.0, 5.5)
	])
	draw_colored_polygon(arrow_pts, Color(0.35, 0.98, 0.58, 1.0))


func _world_to_radar(world_pos: Vector3, player_pos: Vector3, player_yaw: float, radar_radius: float) -> Vector2:
	var delta_xz := Vector2(world_pos.x - player_pos.x, world_pos.z - player_pos.z)
	var rotated: Vector2 = delta_xz.rotated(player_yaw)
	var scaled: Vector2 = (rotated / maxf(radar_range_meters, 1.0)) * (radar_radius - 6.0)
	if scaled.length() > radar_radius - 5.0:
		scaled = scaled.normalized() * (radar_radius - 5.0)
	return scaled


func _resolve_player() -> void:
	if not player_body_path.is_empty():
		_player_body = get_node_or_null(player_body_path) as Node3D
	if _player_body == null:
		var current: Node = get_parent()
		while current != null:
			if current is CharacterBody3D:
				_player_body = current as Node3D
				break
			current = current.get_parent()
