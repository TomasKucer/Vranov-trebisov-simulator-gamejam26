extends MeshInstance3D
class_name GlowingScreen

# ------------------------------------ USAGE ------------------------------------

## Attach to any MeshInstance3D that should glow (monitor, TV, phone screen).
## Duplicates the current material on the target surface, enables emission,
## and animates emission energy with a soft flicker (CRT-style).

# ------------------------------------ EXPORTS ------------------------------------

@export var emission_color : Color = Color(0.3, 0.65, 1.0)
@export var base_energy : float = 2.5
@export var flicker_amount : float = 0.4   # 0 = steady glow, higher = more flicker
@export var flicker_speed : float = 7.0
@export var surface_index : int = 0        # which surface on the mesh is the screen

# ------------------------------------ VARS ------------------------------------

var _mat : BaseMaterial3D
var _t : float = 0.0

# ------------------------------------ LIFECYCLE ------------------------------------

func _ready() -> void:
	var src = get_active_material(surface_index)
	if src is BaseMaterial3D:
		_mat = src.duplicate()
	else:
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.02, 0.02, 0.02)

	_mat.emission_enabled = true
	_mat.emission = emission_color
	_mat.emission_energy_multiplier = base_energy
	set_surface_override_material(surface_index, _mat)

func _process(delta: float) -> void:
	_t += delta
	# Two overlaid sines -> organic flicker, no noise library needed
	var wobble : float = sin(_t * flicker_speed) * 0.6 + sin(_t * flicker_speed * 2.1 + 1.3) * 0.3
	_mat.emission_energy_multiplier = maxf(0.0, base_energy + wobble * flicker_amount)
