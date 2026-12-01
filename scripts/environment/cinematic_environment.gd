@tool
class_name CinematicEnvironment
extends WorldEnvironment

## Mengatur profil post-processing dan pencahayaan sinematik Forward+ untuk Iron Verdict.

@export_group("Tonemap & Grading")
@export var tonemap_exposure: float = 1.05:
	set(value):
		tonemap_exposure = value
		apply_cinematic_settings()
@export var tonemap_white: float = 1.4:
	set(value):
		tonemap_white = value
		apply_cinematic_settings()
@export var enable_color_grading: bool = true:
	set(value):
		enable_color_grading = value
		apply_cinematic_settings()
@export var grading_contrast: float = 1.06:
	set(value):
		grading_contrast = value
		apply_cinematic_settings()
@export var grading_saturation: float = 0.92:
	set(value):
		grading_saturation = value
		apply_cinematic_settings()
@export var grading_brightness: float = 1.04:
	set(value):
		grading_brightness = value
		apply_cinematic_settings()

@export_group("Global Illumination, AO & Reflections")
@export var enable_sdfgi: bool = true:
	set(value):
		enable_sdfgi = value
		apply_cinematic_settings()
@export var sdfgi_bounce_feedback: float = 0.7:
	set(value):
		sdfgi_bounce_feedback = value
		apply_cinematic_settings()
@export var sdfgi_energy: float = 1.25:
	set(value):
		sdfgi_energy = value
		apply_cinematic_settings()
@export var sdfgi_cascades: int = 4:
	set(value):
		sdfgi_cascades = clampi(value, 1, 8)
		apply_cinematic_settings()
@export var enable_ssao: bool = true:
	set(value):
		enable_ssao = value
		apply_cinematic_settings()
@export var ssao_radius: float = 1.2:
	set(value):
		ssao_radius = value
		apply_cinematic_settings()
@export var ssao_intensity: float = 1.65:
	set(value):
		ssao_intensity = value
		apply_cinematic_settings()
@export var enable_ssr: bool = true:
	set(value):
		enable_ssr = value
		apply_cinematic_settings()
@export var ssr_max_steps: int = 48:
	set(value):
		ssr_max_steps = clampi(value, 8, 128)
		apply_cinematic_settings()

@export_group("Glow & Bloom")
@export var enable_glow: bool = true:
	set(value):
		enable_glow = value
		apply_cinematic_settings()
@export_range(0.0, 2.0, 0.05) var glow_intensity: float = 0.6:
	set(value):
		glow_intensity = value
		apply_cinematic_settings()
@export_range(0.0, 1.0, 0.02) var glow_bloom: float = 0.12:
	set(value):
		glow_bloom = value
		apply_cinematic_settings()
@export var glow_hdr_threshold: float = 0.95:
	set(value):
		glow_hdr_threshold = value
		apply_cinematic_settings()

@export_group("Volumetric Fog")
@export var enable_volumetric_fog: bool = true:
	set(value):
		enable_volumetric_fog = value
		apply_cinematic_settings()
@export_range(0.0, 0.2, 0.001) var fog_density: float = 0.012:
	set(value):
		fog_density = value
		apply_cinematic_settings()
@export var fog_albedo: Color = Color(0.62, 0.70, 0.80, 1.0):
	set(value):
		fog_albedo = value
		apply_cinematic_settings()
@export var fog_emission: Color = Color(0.11, 0.14, 0.19, 1.0):
	set(value):
		fog_emission = value
		apply_cinematic_settings()
@export var fog_emission_energy: float = 0.45:
	set(value):
		fog_emission_energy = value
		apply_cinematic_settings()
@export var fog_anisotropy: float = 0.5:
	set(value):
		fog_anisotropy = clampf(value, -0.9, 0.9)
		apply_cinematic_settings()
@export var fog_length: float = 64.0:
	set(value):
		fog_length = maxf(value, 8.0)
		apply_cinematic_settings()
@export var fog_ambient_inject: float = 0.55:
	set(value):
		fog_ambient_inject = value
		apply_cinematic_settings()


func _ready() -> void:
	apply_cinematic_settings()


func apply_cinematic_settings() -> void:
	if environment == null:
		environment = Environment.new()

	var env: Environment = environment

	# Tone mapping ACES sinematik dengan exposure sedikit gelap agar bayangan pekat
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = tonemap_exposure
	env.tonemap_white = tonemap_white

	env.adjustment_enabled = enable_color_grading
	env.adjustment_contrast = grading_contrast
	env.adjustment_saturation = grading_saturation
	env.adjustment_brightness = grading_brightness

	# Ambient sky yang seimbang untuk keterbacaan taktis & kedalaman sinematik
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_energy = 1.15

	# Global Illumination (SDFGI)
	env.sdfgi_enabled = enable_sdfgi
	env.sdfgi_use_occlusion = true
	env.sdfgi_bounce_feedback = sdfgi_bounce_feedback
	env.sdfgi_energy = sdfgi_energy
	env.sdfgi_cascades = sdfgi_cascades
	env.sdfgi_min_cell_size = 0.2
	env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT

	# Ambient Occlusion (SSAO)
	env.ssao_enabled = enable_ssao
	env.ssao_radius = ssao_radius
	env.ssao_intensity = ssao_intensity
	env.ssao_power = 1.35
	env.ssao_detail = 0.5

	# Screen Space Reflections (SSR)
	env.ssr_enabled = enable_ssr
	env.ssr_max_steps = ssr_max_steps
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.25

	# Glow / Bloom untuk ledakan, muzzle flash, dan tracer
	env.glow_enabled = enable_glow
	env.glow_intensity = glow_intensity
	env.glow_bloom = glow_bloom
	env.glow_hdr_threshold = glow_hdr_threshold
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# Kabut volumetrik atmosfer medan tempur
	env.volumetric_fog_enabled = enable_volumetric_fog
	env.volumetric_fog_density = fog_density
	env.volumetric_fog_albedo = fog_albedo
	env.volumetric_fog_emission = fog_emission
	env.volumetric_fog_emission_energy = fog_emission_energy
	env.volumetric_fog_anisotropy = fog_anisotropy
	env.volumetric_fog_length = fog_length
	env.volumetric_fog_ambient_inject = fog_ambient_inject
	env.volumetric_fog_sky_affect = 0.35
