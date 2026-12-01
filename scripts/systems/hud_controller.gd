class_name HUDController
extends CanvasLayer

## Displays tactical 4-corner FPS HUD: top-left radar, top-right health + 3 medkit slots,
## bottom-right weapon/ammo/grenade counter, dynamic crosshair, and reload bar.

@export var weapon_controller_path: NodePath
@export var weapon_arsenal_path: NodePath
@export var player_vitals_path: NodePath
@export var weapon_name_label_path: NodePath
@export var weapon_info_label_path: NodePath
@export var ammo_label_path: NodePath
@export var grenade_label_path: NodePath
@export var health_bar_path: NodePath
@export var health_label_path: NodePath
@export var medkit_slots_path: NodePath
@export var status_flash_path: NodePath
@export var scope_overlay_path: NodePath
@export var reload_bar_path: NodePath
@export var reload_label_path: NodePath
@export var crosshair_root_path: NodePath

@export var base_crosshair_gap: float = 10.0
@export var ads_crosshair_gap: float = 4.0
@export var bloom_per_shot: float = 8.0
@export var bloom_decay_speed: float = 28.0

var _weapon: WeaponController = null
var _arsenal: WeaponArsenal = null
var _vitals: PlayerVitals = null
var _weapon_name_label: Label = null
var _weapon_info_label: Label = null
var _ammo_label: Label = null
var _grenade_label: Label = null
var _health_bar: ProgressBar = null
var _health_label: Label = null
var _medkit_slots_container: Control = null
var _medkit_slots: Array[PanelContainer] = []
var _status_flash: ColorRect = null
var _scope_overlay: SniperScopeOverlay = null
var _flash_tween: Tween = null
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
	_connect_vitals()
	if is_instance_valid(_reload_bar):
		_reload_bar.visible = false
	if is_instance_valid(_reload_label):
		_reload_label.visible = false
	if is_instance_valid(_status_flash):
		_status_flash.color = Color(1.0, 0.0, 0.0, 0.0)
	if is_instance_valid(_scope_overlay):
		_scope_overlay.visible = false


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
		var cat: String = _weapon.weapon_data.get_category_name()
		var mode_str: String = _weapon.get_fire_mode_label()
		var supp_suffix: String = " | SUPPRESSED" if _weapon.weapon_data.is_suppressed else ""
		var scope_suffix: String = " | x%d" % int(round(_weapon.get_current_scope_zoom())) if _weapon.weapon_data.has_scope else ""
		_weapon_info_label.text = "%s%s | %s%s%s" % [slot_prefix, cat, mode_str, scope_suffix, supp_suffix]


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
		_crosshair_top.position = Vector2(-1.0, - (gap + 10.0))
	if is_instance_valid(_crosshair_bottom):
		_crosshair_bottom.position = Vector2(-1.0, gap)
	if is_instance_valid(_crosshair_left):
		_crosshair_left.position = Vector2(- (gap + 10.0), -1.0)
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

	if not player_vitals_path.is_empty():
		var v_node: Node = get_node_or_null(player_vitals_path)
		if v_node is PlayerVitals:
			_vitals = v_node as PlayerVitals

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

	if not grenade_label_path.is_empty():
		_grenade_label = get_node_or_null(grenade_label_path) as Label

	if not health_bar_path.is_empty():
		_health_bar = get_node_or_null(health_bar_path) as ProgressBar

	if not health_label_path.is_empty():
		_health_label = get_node_or_null(health_label_path) as Label

	if not medkit_slots_path.is_empty():
		_medkit_slots_container = get_node_or_null(medkit_slots_path) as Control
		_medkit_slots.clear()
		if is_instance_valid(_medkit_slots_container):
			for child: Node in _medkit_slots_container.get_children():
				if child is PanelContainer:
					_medkit_slots.append(child as PanelContainer)

	if not status_flash_path.is_empty():
		_status_flash = get_node_or_null(status_flash_path) as ColorRect

	if not scope_overlay_path.is_empty():
		_scope_overlay = get_node_or_null(scope_overlay_path) as SniperScopeOverlay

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
	if not _weapon.scope_zoom_changed.is_connected(_on_scope_zoom_changed):
		_weapon.scope_zoom_changed.connect(_on_scope_zoom_changed)
	if not _weapon.scope_state_changed.is_connected(_on_scope_state_changed):
		_weapon.scope_state_changed.connect(_on_scope_state_changed)

	if is_instance_valid(_arsenal) and not _arsenal.arsenal_changed.is_connected(_on_arsenal_changed):
		_arsenal.arsenal_changed.connect(_on_arsenal_changed)

	if _weapon.weapon_data != null:
		_on_ammo_changed(_weapon.current_ammo, _weapon.weapon_data.magazine_size)


func _connect_vitals() -> void:
	if not is_instance_valid(_vitals):
		return

	if not _vitals.health_changed.is_connected(_on_health_changed):
		_vitals.health_changed.connect(_on_health_changed)
	if not _vitals.medkits_changed.is_connected(_on_medkits_changed):
		_vitals.medkits_changed.connect(_on_medkits_changed)
	if not _vitals.grenades_changed.is_connected(_on_grenades_changed):
		_vitals.grenades_changed.connect(_on_grenades_changed)
	if not _vitals.damaged.is_connected(_on_player_damaged):
		_vitals.damaged.connect(_on_player_damaged)
	if not _vitals.healed.is_connected(_on_player_healed):
		_vitals.healed.connect(_on_player_healed)

	_on_health_changed(_vitals.current_health, _vitals.max_health)
	_on_medkits_changed(_vitals.current_medkits, _vitals.max_medkits)
	_on_grenades_changed(_vitals.current_grenades, _vitals.max_grenades)


func _on_health_changed(current_hp: float, max_hp: float) -> void:
	var ratio: float = clampf(current_hp / maxf(max_hp, 1.0), 0.0, 1.0)
	if is_instance_valid(_health_bar):
		_health_bar.max_value = max_hp
		_health_bar.value = current_hp
		if ratio <= 0.30:
			_health_bar.modulate = Color(1.0, 0.32, 0.28, 1.0)
		elif ratio <= 0.60:
			_health_bar.modulate = Color(1.0, 0.78, 0.25, 1.0)
		else:
			_health_bar.modulate = Color(0.32, 0.92, 0.52, 1.0)

	if is_instance_valid(_health_label):
		_health_label.text = "%d / %d" % [int(ceil(current_hp)), int(round(max_hp))]


func _on_medkits_changed(current_medkits: int, _max_medkits: int) -> void:
	for i: int in range(_medkit_slots.size()):
		var slot: PanelContainer = _medkit_slots[i]
		if not is_instance_valid(slot):
			continue
		var filled: bool = i < current_medkits
		slot.modulate = Color(0.38, 0.98, 0.56, 1.0) if filled else Color(0.35, 0.38, 0.42, 0.42)


func _on_grenades_changed(current_grenades: int, max_grenades: int) -> void:
	if is_instance_valid(_grenade_label):
		_grenade_label.text = "[G] FRAG: %d / %d" % [current_grenades, max_grenades]
		_grenade_label.modulate = Color(1.0, 0.45, 0.32, 1.0) if current_grenades <= 0 else Color(0.95, 0.84, 0.45, 1.0)


func _on_player_damaged(_amount: float) -> void:
	_pulse_status_flash(Color(0.95, 0.12, 0.1, 0.34), 0.35)


func _on_player_healed(_amount: float) -> void:
	_pulse_status_flash(Color(0.22, 0.95, 0.48, 0.26), 0.40)


func _on_scope_zoom_changed(zoom_multiplier: float, _has_scope: bool) -> void:
	if is_instance_valid(_scope_overlay) and is_instance_valid(_weapon) and _weapon.weapon_data != null:
		_scope_overlay.set_scope_zoom(zoom_multiplier, _weapon.weapon_data.is_suppressed)
	_refresh_weapon_header()


func _on_scope_state_changed(is_scoped: bool, zoom_multiplier: float) -> void:
	if is_instance_valid(_scope_overlay):
		if is_instance_valid(_weapon) and _weapon.weapon_data != null:
			_scope_overlay.set_scope_zoom(zoom_multiplier, _weapon.weapon_data.is_suppressed)
		_scope_overlay.visible = is_scoped
	if is_instance_valid(_crosshair_root):
		_crosshair_root.visible = not is_scoped


func _pulse_status_flash(flash_color: Color, duration: float) -> void:
	if not is_instance_valid(_status_flash):
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_status_flash.color = flash_color
	_flash_tween = create_tween()
	_flash_tween.tween_property(_status_flash, "color:a", 0.0, maxf(duration, 0.08))
