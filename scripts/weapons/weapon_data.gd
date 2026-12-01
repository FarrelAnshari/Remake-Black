class_name WeaponData
extends Resource

## Data resource for weapon ballistics, recoil, and handling stats.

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
@export var weapon_category: String = "Assault Rifle"
@export var pellets_per_shot: int = 1
@export var burst_count: int = 3
@export var supports_fire_mode_toggle: bool = false
@export var ads_fov: float = 56.0
@export var explosive_impact: bool = false
@export var explosion_radius: float = 6.5
@export var explosion_damage: float = 130.0
@export var explosion_impulse: float = 16.0

@export_group("Visual Profile")
@export var visual_style: StringName = &"rifle"
@export var accent_color: Color = Color(0.22, 0.23, 0.25, 1.0)
@export var tracer_color: Color = Color(1.0, 0.88, 0.4, 1.0)


func get_fire_interval() -> float:
	return 1.0 / maxf(fire_rate, 0.01)
