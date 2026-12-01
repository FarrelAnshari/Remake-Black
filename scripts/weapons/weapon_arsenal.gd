class_name WeaponArsenal
extends Node

## Manages the player's multi-weapon loadout with per-slot ammo persistence,
## dynamic category-grouped hotkeys (1-7 cycles within WeaponData.weapon_category),
## scroll/bracket cycling, Q quick-switch, and B fire-mode toggle.

signal arsenal_changed(slot_index: int, total_slots: int, weapon_data: WeaponData)

@export var weapon_controller_path: NodePath
@export var weapons: Array[WeaponData] = []
@export var starting_slot: int = 0

var current_slot: int = 0
var _previous_slot: int = 0
var _saved_ammo: Array[int] = []
var _category_map: Dictionary = {}
var _weapon_controller: WeaponController = null


func _ready() -> void:
	_resolve_controller()
	_init_ammo_cache()
	_rebuild_category_map()

	if not weapons.is_empty():
		var clamped_start: int = clampi(starting_slot, 0, weapons.size() - 1)
		current_slot = clamped_start
		_previous_slot = clamped_start
		equip_slot.call_deferred(clamped_start)


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless":
		return

	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if not key_ev.pressed or key_ev.echo:
			return
		var keycode: Key = key_ev.physical_keycode
		if keycode >= KEY_1 and keycode <= KEY_7:
			var cat_num: int = int(keycode) - int(KEY_1) + 1
			equip_category_key(cat_num)
		elif keycode == KEY_BRACKETLEFT:
			previous_weapon()
		elif keycode == KEY_BRACKETRIGHT:
			next_weapon()
		elif keycode == KEY_Q:
			quick_switch()
		elif keycode == KEY_B:
			cycle_fire_mode()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			previous_weapon()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			next_weapon()


func equip_category_key(cat_number: int) -> bool:
	if weapons.is_empty():
		return false
	if _category_map.is_empty():
		_rebuild_category_map()

	if not _category_map.has(cat_number):
		return false

	var slot_list: Array = _category_map[cat_number] as Array
	if slot_list.is_empty():
		return false

	var pos_in_cat: int = slot_list.find(current_slot)
	if pos_in_cat >= 0:
		var next_pos: int = (pos_in_cat + 1) % slot_list.size()
		return equip_slot(int(slot_list[next_pos]))

	return equip_slot(int(slot_list[0]))


func get_slots_in_category(cat_number: int) -> Array[int]:
	var result: Array[int] = []
	if _category_map.is_empty():
		_rebuild_category_map()
	if _category_map.has(cat_number):
		var raw_arr: Array = _category_map[cat_number] as Array
		for idx_var: Variant in raw_arr:
			result.append(int(idx_var))
	return result


func equip_slot(index: int) -> bool:
	if weapons.is_empty() or index < 0 or index >= weapons.size():
		return false

	var target_data: WeaponData = weapons[index]
	if target_data == null:
		return false

	_resolve_controller()
	if not is_instance_valid(_weapon_controller):
		return false

	if current_slot >= 0 and current_slot < _saved_ammo.size():
		if _weapon_controller.weapon_data == weapons[current_slot]:
			_saved_ammo[current_slot] = _weapon_controller.current_ammo

	if index != current_slot:
		_previous_slot = current_slot
	current_slot = index

	var ammo_to_restore: int = _saved_ammo[index] if index < _saved_ammo.size() else target_data.magazine_size
	_weapon_controller.equip_weapon(target_data, ammo_to_restore)
	arsenal_changed.emit(current_slot, weapons.size(), target_data)
	return true


func next_weapon() -> void:
	if weapons.size() <= 1:
		return
	var next_idx: int = (current_slot + 1) % weapons.size()
	equip_slot(next_idx)


func previous_weapon() -> void:
	if weapons.size() <= 1:
		return
	var prev_idx: int = (current_slot - 1 + weapons.size()) % weapons.size()
	equip_slot(prev_idx)


func quick_switch() -> void:
	if weapons.size() <= 1:
		return
	if _previous_slot != current_slot and _previous_slot >= 0 and _previous_slot < weapons.size():
		equip_slot(_previous_slot)
	else:
		next_weapon()


func cycle_fire_mode() -> void:
	_resolve_controller()
	if is_instance_valid(_weapon_controller):
		_weapon_controller.cycle_fire_mode()


func get_saved_ammo(index: int) -> int:
	if index < 0 or index >= _saved_ammo.size():
		return -1
	if index == current_slot and is_instance_valid(_weapon_controller):
		return _weapon_controller.current_ammo
	return _saved_ammo[index]


func _init_ammo_cache() -> void:
	_saved_ammo.clear()
	for w: WeaponData in weapons:
		if w != null:
			_saved_ammo.append(maxi(w.magazine_size, 0))
		else:
			_saved_ammo.append(0)


func _rebuild_category_map() -> void:
	_category_map.clear()
	for i: int in range(weapons.size()):
		var w: WeaponData = weapons[i]
		if w == null:
			continue
		var cat: int = clampi(w.weapon_category, 1, 7)
		if not _category_map.has(cat):
			_category_map[cat] = []
		var arr: Array = _category_map[cat] as Array
		arr.append(i)


func _resolve_controller() -> void:
	if is_instance_valid(_weapon_controller):
		return
	if not weapon_controller_path.is_empty():
		var node: Node = get_node_or_null(weapon_controller_path)
		if node is WeaponController:
			_weapon_controller = node as WeaponController
