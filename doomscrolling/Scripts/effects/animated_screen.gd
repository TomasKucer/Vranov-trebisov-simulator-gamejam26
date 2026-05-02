extends MeshInstance3D
class_name AnimatedScreen

# ------------------------------------ USAGE ------------------------------------

## Pripoj tento script na MeshInstance3D, ktorá reprezentuje obrazovku
## (TV alebo monitor). Aplikuje ShaderMaterial s animovaným "feed" obsahom —
## scrollujúce farebné pruhy + CRT scanlines + statický šum.
##
## Všetky parametre sú @export — meníš ich v Inspectore. Inou farbou pre TV,
## inou pre monitor → každá obrazovka môže mať iný look (terminal green, news red…).

# ------------------------------------ EXPORTS ------------------------------------

@export var surface_index : int = 0

@export_group("Colors")
@export var color_a : Color = Color(0.12, 0.55, 1.0)   # primárna farba pruhov
@export var color_b : Color = Color(1.0, 0.45, 0.2)    # sekundárna (kontrast)
@export var emission_energy : float = 4.0

@export_group("Animation")
@export var time_scale : float = 1.0
@export var scroll_speed : float = 0.4

@export_group("CRT effects")
@export_range(0.0, 1.0) var scanline_strength : float = 0.35
@export_range(0.0, 1.0) var noise_strength : float = 0.12
@export_range(2.0, 30.0) var band_count : float = 10.0
@export_range(2.0, 20.0) var block_count : float = 7.0

# ------------------------------------ CONST ------------------------------------

const SHADER_PATH : String = "res://Materials/Shaders/tv_screen.gdshader"

# ------------------------------------ LIFECYCLE ------------------------------------

func _ready() -> void:
	var shader : Shader = load(SHADER_PATH)
	if shader == null:
		push_warning("AnimatedScreen: shader not found at %s" % SHADER_PATH)
		return

	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("color_a", color_a)
	mat.set_shader_parameter("color_b", color_b)
	mat.set_shader_parameter("emission_energy", emission_energy)
	mat.set_shader_parameter("time_scale", time_scale)
	mat.set_shader_parameter("scroll_speed", scroll_speed)
	mat.set_shader_parameter("scanline_strength", scanline_strength)
	mat.set_shader_parameter("noise_strength", noise_strength)
	mat.set_shader_parameter("band_count", band_count)
	mat.set_shader_parameter("block_count", block_count)
	set_surface_override_material(surface_index, mat)
