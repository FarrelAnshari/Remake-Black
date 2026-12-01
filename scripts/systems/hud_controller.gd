class_name HUDController
extends CanvasLayer

## Displays tactical FPS HUD: dynamic crosshair spread, ammo counter,
## reload progress bar, and compact controls hint.

@export var weapon_controller_path: NodePath
@export var weapon_arsenal_path: NodePath
@export var weapon_name_label_path: NodePath
@export var weapon_info_label_path: NodePath
@export var ammo_label_path: NodePath
@export var reload_bar_path: NodePath
@export var reload_label_path: NodePath
@export var crosshair_root_path: NodePath

@export var base_crosshair_gap: float = 10.0
@export var ads_crosshair_gap: float = 4.0
@export var bloom_per_shot: float = 8.0
@export var bloom_decay_speed: float = 28.0

var _weapon: WeaponController = null
var _arsenal: WeaponArsenal = null
var _weapon_name_label: Label = null
var _weapon_info_label: Label = null
var _ammo_label: Label = null
var _reload_bar: ProgressBar = null
var _reload_label: Label = null
var _crosshair_root: Control = null

var _crosshair_top: ColorRect = null
var _crosshair_bottom: ColorRect = null
var _crosshair_left: ColorRect = null
var _crosshair_right: ColorRect = null

var _current_bloom: float = 0.0
var _is_reloading_ui: bool = false
var _reload_elapsed: float = 0.0
var _reload_duration: float = 1.0


func _ready() -> void:
	_resolve_nodes()
	_connect_weapon()
	if is_instance_valid(_reload_bar):
		_reload_bar.visible = false
	if is_instance_valid(_reload_label):
		_reload_label.visible = false


func _process(delta: float) -> void:
	_current_bloom = maxf(_current_bloom - bloom_decay_speed * delta, 0.0)
	_update_crosshair()

	if _is_reloading_ui and is_instance_valid(_reload_bar):
		_reload_elapsed += delta
		var ratio: float = clampf(_reload_elapsed / maxf(_reload_duration, 0.01), 0.0, 1.0)
		_reload_bar.value = ratio * 100.0


func _on_ammo_changed(current_ammo: int, max_ammo: int) -> void:
	if is_instance_valid(_ammo_label):
		_ammo_label.text = "%02d / %02d" % [current_ammo, max_ammo]
		var low_threshold: int = maxi(int(ceil(float(max_ammo) * 0.25)), 1)
		if current_ammo <= low_threshold:
			_ammo_label.modulate = Color(1.0, 0.38, 0.32, 1.0)
		else:
			_ammo_label.modulate = Color(0.95, 0.96, 0.98, 1.0)

	_refresh_weapon_header()


func _refresh_weapon_header() -> void:
	if not is_instance_valid(_weapon) or _weapon.weapon_data == null:
		return

	if is_instance_valid(_weapon_name_label):
		_weapon_name_label.text = _weapon.weapon_data.weapon_name

	if is_instance_valid(_weapon_info_label):
		var slot_prefix: String = ""
		if is_instance_valid(_arsenal) and not _arsenal.weapons.is_empty():
			slot_prefix = "[%d/%d] " % [_arsenal.current_slot + 1, _arsenal.weapons.size()]
		var cat: String = _weapon.weapon_data.weapon_category.to_upper()
		var mode_str: String = _weapon.get_fire_mode_label()
		_weapon_info_label.text = "%s%s | %s" % [slot_prefix, cat, mode_str]


func _on_weapon_equipped(_data: WeaponData) -> void:
	_on_reloading_finished()
	_refresh_weapon_header()


func _on_fire_mode_changed(_mode_label: String) -> void:
	_refresh_weapon_header()


func _on_arsenal_changed(_slot_index: int, _total_slots: int, _data: WeaponData) -> void:
	_refresh_weapon_header()


func _on_reloading_started(duration: float) -> void:
	_is_reloading_ui = true
	_reload_elapsed = 0.0
	_reload_duration = maxf(duration, 0.1)
	if is_instance_valid(_reload_bar):
		_reload_bar.value = 0.0
		_reload_bar.visible = true
	if is_instance_valid(_reload_label):
		_reload_label.visible = true


func _on_reloading_finished() -> void:
	_is_reloading_ui = false
	if is_instance_valid(_reload_bar):
		_reload_bar.visible = false
	if is_instance_valid(_reload_label):
		_reload_label.visible = false


func _on_weapon_fired(_data: WeaponData) -> void:
	_current_bloom = minf(_current_bloom + bloom_per_shot, 28.0)


func _update_crosshair() -> void:
	if not is_instance_valid(_crosshair_root):
		return

	var aiming: bool = is_instance_valid(_weapon) and _weapon.is_aiming
	_crosshair_root.modulate.a = 0.45 if aiming else 0.92
	var gap: float = (ads_crosshair_gap if aiming else base_crosshair_gap) + _current_bloom

	if is_instance_valid(_crosshair_top):
		_crosshair_top.position = Vector2(-1.0, -(gap + 10.0))
	if is_instance_valid(_crosshair_bottom):
		_crosshair_bottom.position = Vector2(-1.0, gap)
	if is_instance_valid(_crosshair_left):
		_crosshair_left.position = Vector2(-(gap + 10.0), -1.0)
	if is_instance_valid(_crosshair_right):
		_crosshair_right.position = Vector2(gap, -1.0)


func _resolve_nodes() -> void:
	if not weapon_controller_path.is_empty():
		var w_node: Node = get_node_or_null(weapon_controller_path)
		if w_node is WeaponController:
			_weapon = w_node as WeaponController

	if not weapon_arsenal_path.is_empty():
		var a_node: Node = get_node_or_null(weapon_arsenal_path)
		if a_node is WeaponArsenal:
			_arsenal = a_node as WeaponArsenal

	if not weapon_name_label_path.is_empty():
		var wn: Node = get_node_or_null(weapon_name_label_path)
		if wn is Label:
			_weapon_name_label = wn as Label

	if not weapon_info_label_path.is_empty():
		var wi: Node = get_node_or_null(weapon_info_label_path)
		if wi is Label:
			_weapon_info_label = wi as Label

	if not ammo_label_path.is_empty():
		var al: Node = get_node_or_null(ammo_label_path)
		if al is Label:
			_ammo_label = al as Label

	if not reload_bar_path.is_empty():
		var rb: Node = get_node_or_null(reload_bar_path)
		if rb is ProgressBar:
			_reload_bar = rb as ProgressBar

	if not reload_label_path.is_empty():
		var rl: Node = get_node_or_null(reload_label_path)
		if rl is Label:
			_reload_label = rl as Label

	if not crosshair_root_path.is_empty():
		var cr: Node = get_node_or_null(crosshair_root_path)
		if cr is Control:
			_crosshair_root = cr as Control
			_crosshair_top = _crosshair_root.get_node_or_null("Top") as ColorRect
			_crosshair_bottom = _crosshair_root.get_node_or_null("Bottom") as ColorRect
			_crosshair_left = _crosshair_root.get_node_or_null("Left") as ColorRect
			_crosshair_right = _crosshair_root.get_node_or_null("Right") as ColorRect


func _connect_weapon() -> void:
	if not is_instance_valid(_weapon):
		return

	if not _weapon.ammo_changed.is_connected(_on_ammo_changed):
		_weapon.ammo_changed.connect(_on_ammo_changed)
	if not _weapon.reloading_started.is_connected(_on_reloading_started):
		_weapon.reloading_started.connect(_on_reloading_started)
	if not _weapon.reloading_finished.is_connected(_on_reloading_finished):
		_weapon.reloading_finished.connect(_on_reloading_finished)
	if not _weapon.weapon_fired.is_connected(_on_weapon_fired):
		_weapon.weapon_fired.connect(_on_weapon_fired)
	if not _weapon.weapon_equipped.is_connected(_on_weapon_equipped):
		_weapon.weapon_equipped.connect(_on_weapon_equipped)
	if not _weapon.fire_mode_changed.is_connected(_on_fire_mode_changed):
		_weapon.fire_mode_changed.connect(_on_fire_mode_changed)

	if is_instance_valid(_arsenal) and not _arsenal.arsenal_changed.is_connected(_on_arsenal_changed):
		_arsenal.arsenal_changed.connect(_on_arsenal_changed)

	if _weapon.weapon_data != null:
		_on_ammo_changed(_weapon.current_ammo, _weapon.weapon_data.magazine_size)
