class_name SniperScopeOverlay
extends Control

## Procedural full-screen optical sniper scope overlay with mil-dot reticle,
## stadia ticks, illuminated center dot, breathing drift, and zoom readout.

@export var zoom_label_path: NodePath = NodePath("ZoomReadout")

var current_zoom: float = 2.0
var is_suppressed_optic: bool = false
var _breath_time: float = 0.0
var _zoom_label: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not zoom_label_path.is_empty():
		_zoom_label = get_node_or_null(zoom_label_path) as Label
	_refresh_zoom_label()


func _process(delta: float) -> void:
	if visible:
		_breath_time += delta
		queue_redraw()


func set_scope_zoom(zoom_mult: float, suppressed: bool = false) -> void:
	current_zoom = maxf(zoom_mult, 1.0)
	is_suppressed_optic = suppressed
	_refresh_zoom_label()
	if visible:
		queue_redraw()


func _refresh_zoom_label() -> void:
	if is_instance_valid(_zoom_label):
		_zoom_label.text = "OPTIC  x%d   |   [X] GANTI LENSA" % int(round(current_zoom))


func _draw() -> void:
	var vp_size: Vector2 = size
	if vp_size.x < 10.0 or vp_size.y < 10.0:
		return

	var drift := Vector2(sin(_breath_time * 1.1) * 1.4, cos(_breath_time * 1.65) * 1.8)
	var center: Vector2 = vp_size * 0.5 + drift
	var radius: float = minf(vp_size.x, vp_size.y) * 0.40

	# Solid black mask outside the circular lens aperture
	var mask_color := Color(0.01, 0.01, 0.015, 0.99)
	draw_rect(Rect2(Vector2.ZERO, Vector2(vp_size.x, maxf(center.y - radius, 0.0))), mask_color)
	draw_rect(Rect2(Vector2(0.0, center.y + radius), Vector2(vp_size.x, maxf(vp_size.y - (center.y + radius), 0.0))), mask_color)
	draw_rect(Rect2(Vector2(0.0, center.y - radius), Vector2(maxf(center.x - radius, 0.0), radius * 2.0)), mask_color)
	draw_rect(Rect2(Vector2(center.x + radius, center.y - radius), Vector2(maxf(vp_size.x - (center.x + radius), 0.0), radius * 2.0)), mask_color)

	var ring_thick: float = radius * 0.90
	draw_arc(center, radius + ring_thick * 0.5 - 2.0, 0.0, TAU, 96, mask_color, ring_thick, true)

	# Outer scope housing rim
	draw_arc(center, radius, 0.0, TAU, 96, Color(0.08, 0.09, 0.1, 1.0), 4.0, true)
	draw_arc(center, radius - 5.0, 0.0, TAU, 96, Color(0.22, 0.28, 0.25, 0.45), 1.5, true)

	# Thick outer posts + fine inner reticle lines
	var post_len: float = radius * 0.42
	var fine_color := Color(0.04, 0.04, 0.05, 0.92)
	var post_color := Color(0.02, 0.02, 0.03, 0.98)

	draw_line(center + Vector2(-radius, 0.0), center + Vector2(radius, 0.0), fine_color, 1.4, true)
	draw_line(center + Vector2(0.0, -radius), center + Vector2(0.0, radius), fine_color, 1.4, true)

	draw_line(center + Vector2(-radius, 0.0), center + Vector2(-radius + post_len, 0.0), post_color, 4.5, true)
	draw_line(center + Vector2(radius - post_len, 0.0), center + Vector2(radius, 0.0), post_color, 4.5, true)
	draw_line(center + Vector2(0.0, radius - post_len), center + Vector2(0.0, radius), post_color, 4.5, true)

	# Mil-dot ticks along horizontal and vertical axes
	var step: float = radius * 0.12
	for k: int in range(1, 5):
		var d: float = step * float(k)
		var tick_len: float = 6.0 if (k % 2 == 0) else 4.0
		draw_line(center + Vector2(-d, -tick_len), center + Vector2(-d, tick_len), fine_color, 1.4)
		draw_line(center + Vector2(d, -tick_len), center + Vector2(d, tick_len), fine_color, 1.4)
		draw_line(center + Vector2(-tick_len, -d), center + Vector2(tick_len, -d), fine_color, 1.4)
		draw_line(center + Vector2(-tick_len, d), center + Vector2(tick_len, d), fine_color, 1.4)

	# Illuminated center dot (green for suppressed DMR-20 Ghost, red for heavy snipers)
	var dot_color: Color = Color(0.25, 1.0, 0.48, 0.95) if is_suppressed_optic else Color(1.0, 0.22, 0.18, 0.95)
	draw_circle(center, 2.8, dot_color)
