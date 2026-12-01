class_name WeaponData
extends Resource

## Data resource for weapon ballistics, recoil, handling, and advanced Phase 3 mechanics.

@export var weapon_name: String = "VX-16 Assault Rifle"
@export var damage: float = 30.0
@export var fire_rate: float = 10.5
@export var magazine_size: int = 30
@export var reload_time: float = 1.6
@export var recoil_vertical: float = 1.35
@export var recoil_horizontal: float = 0.4
@export var camera_kick: float = 0.12
@export var spread_hip: float = 2.2
@export var spread_ads: float = 0.35
@export var tracer_speed: float = 240.0
@export var hit_impulse: float = 7.5
@export var automatic: bool = true

@export_group("Ballistics & Variations")
@export_range(1, 7) var weapon_category: int = 1
@export var category_label: String = ""
@export var pellet_count: int = 1
@export var burst_count: int = 3
@export var supports_fire_mode_toggle: bool = false
@export var is_suppressed: bool = false
@export var ai_noise_radius: float = 35.0
@export var ads_fov: float = 56.0
@export var has_scope: bool = false
@export var scope_zoom_levels: PackedFloat32Array = PackedFloat32Array([2.0, 3.0, 6.0, 8.0])
@export var is_explosive_projectile: bool = false
@export var projectile_explosion_radius: float = 0.0
@export var projectile_explosion_damage: float = 0.0
@export var projectile_explosion_impulse: float = 16.0

@export_group("Visual Profile")
@export var visual_style: StringName = &"rifle"
@export var accent_color: Color = Color(0.22, 0.23, 0.25, 1.0)
@export var tracer_color: Color = Color(1.0, 0.88, 0.4, 1.0)

@export_group("Audio Profile")
@export var fire_sound: AudioStream
@export var sound_pitch_base: float = 1.0
@export var bass_gain_db: float = 0.0


func get_fire_interval() -> float:
	return 1.0 / maxf(fire_rate, 0.01)


func get_category_name() -> String:
	if not category_label.is_empty():
		return category_label.to_upper()
	match weapon_category:
		1:
			return "ASSAULT RIFLE"
		2:
			return "SIDEARM"
		3:
			return "SMG"
		4:
			return "SHOTGUN"
		5:
			return "HEAVY LMG"
		6:
			return "MARKSMAN"
		7:
			return "LAUNCHER"
		_:
			return "WEAPON"


func get_effective_noise_radius() -> float:
	return ai_noise_radius * 0.25 if is_suppressed else ai_noise_radius


func get_scope_fov(base_fov: float, zoom_mult: float) -> float:
	var half_rad: float = deg_to_rad(clampf(base_fov, 20.0, 120.0) * 0.5)
	var zoomed_half_rad: float = atan(tan(half_rad) / maxf(zoom_mult, 1.0))
	return rad_to_deg(2.0 * zoomed_half_rad)
