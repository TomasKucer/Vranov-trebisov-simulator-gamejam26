extends Node3D

# ------------------------------------ USAGE ------------------------------------

## Room script. Handles:
##  - optional runtime scale-fix of the GLB map (fallback — prefer setting
##    the Scale in the GLB's Import tab inside Godot)
##  - runtime generation of collisions for every MeshInstance3D in the map
##  - auto-glow on screen/monitor/TV meshes (animated emission)
##  - spawning goblin enemies at predefined Marker3D positions ("GoblinSpawn")

# ------------------------------------ EXPORTS ------------------------------------

# Map
@export var map_scale : float = 1.0

# Day/night lighting
@export_group("Day/night lighting")
@export var enable_time_of_day_lighting : bool = true
@export var day_start_hour : float = 9.0       # plné svetlo do tohoto času
@export var dusk_start_hour : float = 18.0     # začiatok stmievania
@export var night_full_hour : float = 23.0     # plná tma
@export var sunrise_hour : float = 6.0         # začiatok svitania (pre auto-sleep)
@export var day_sun_energy : float = 0.7
@export var night_sun_energy : float = 0.05
@export var day_ceiling_energy : float = 2.0
@export var night_ceiling_energy : float = 0.6
@export var day_fill_energy : float = 0.8
@export var night_fill_energy : float = 0.2
@export var day_ambient_energy : float = 0.45
@export var night_ambient_energy : float = 0.1   # Fallback scaler. 1.0 = no change.

# Goblins (deprecated — spawnovanie teraz rieši SpawnManager autoload)
@export var spawn_goblins : bool = false
@export var goblin_scene : PackedScene = preload("res://Scenes/enemies/goblin.tscn")

# Animated screens (TV / monitor)
@export var auto_animate_screens : bool = true
@export var screen_name_patterns : PackedStringArray = ["screen", "monitor", "tv", "display", "televi"]
## Explicitný zoznam MeshInstance3D NodePath-ov (prekonáva pattern matching).
## Sem si v Inspectore pridaj paths na konkrétne obrazovky v GLB (po Editable Children).
@export var screen_node_paths : Array[NodePath] = []
## Patterny v názvoch MATERIÁLOV. Funguje aj keď je celá mapa jeden mesh (jeden node).
## Ak surface materiál obsahuje slovo z tohoto zoznamu, shader sa naňho aplikuje.
@export var screen_material_patterns : PackedStringArray = ["screen", "monitor", "tv", "display", "televi"]
## Ak true — vypíše do Output panelu všetky MeshInstance3D + surfaces + názvy materiálov.
@export var debug_print_mesh_names : bool = false
@export var screen_color_a : Color = Color(0.12, 0.55, 1.0)
@export var screen_color_b : Color = Color(1.0, 0.45, 0.2)
@export var screen_emission_energy : float = 4.0
@export var screen_time_scale : float = 1.0
@export var screen_scroll_speed : float = 0.4
@export_range(0.0, 1.0) var screen_scanline_strength : float = 0.35
@export_range(0.0, 1.0) var screen_noise_strength : float = 0.12

const SCREEN_SHADER_PATH : String = "res://Materials/Shaders/tv_screen.gdshader"

# ------------------------------------ ONREADY ------------------------------------

@onready var map: Node3D = $Room_1
@onready var sun_light: DirectionalLight3D = get_node_or_null("SunLight")
@onready var ceiling_light: OmniLight3D = get_node_or_null("CeilingLight")
@onready var fill_light: OmniLight3D = get_node_or_null("FillLight")

# ------------------------------------ VARS ------------------------------------

var _screen_shader : Shader

# ------------------------------------ LIFECYCLE ------------------------------------

func _ready() -> void:
	if map and not is_equal_approx(map_scale, 1.0):
		map.scale = Vector3.ONE * map_scale

	_generate_collisions(map)
	if auto_animate_screens:
		_screen_shader = load(SCREEN_SHADER_PATH)
		_setup_animated_screens(map)
	if spawn_goblins:
		_spawn_goblins_from_markers()

func _process(delta: float) -> void:
	if enable_time_of_day_lighting:
		_update_time_of_day_lighting()

func _update_time_of_day_lighting() -> void:
	var t : float = GameState.time_of_day
	# 0.0 = úplný deň (plné svetlo), 1.0 = úplná noc (najtmavšie)
	var darkness : float = _compute_darkness(t)

	if sun_light:
		sun_light.light_energy = lerp(day_sun_energy, night_sun_energy, darkness)
	if ceiling_light:
		ceiling_light.light_energy = lerp(day_ceiling_energy, night_ceiling_energy, darkness)
	if fill_light:
		fill_light.light_energy = lerp(day_fill_energy, night_fill_energy, darkness)

	# Ambient cez WorldEnvironment (ak existuje v scéne)
	var wenv : WorldEnvironment = get_tree().root.find_child("WorldEnvironment", true, false)
	if wenv and wenv.environment:
		wenv.environment.ambient_light_energy = lerp(day_ambient_energy, night_ambient_energy, darkness)

func _compute_darkness(t: float) -> float:
	# Mapping: [sunrise .. day_start] ramps down from 1.0 → 0.0 (ráno svitá)
	#          [day_start .. dusk_start] = 0.0 (plný deň)
	#          [dusk_start .. night_full] ramps 0.0 → 1.0 (večer)
	#          [night_full .. 24] a [0 .. sunrise] = 1.0 (noc)
	if t >= day_start_hour and t < dusk_start_hour:
		return 0.0
	if t >= dusk_start_hour and t < night_full_hour:
		var p : float = (t - dusk_start_hour) / maxf(0.01, night_full_hour - dusk_start_hour)
		return clampf(p, 0.0, 1.0)
	if t >= night_full_hour or t < sunrise_hour:
		return 1.0
	# sunrise_hour .. day_start_hour (ráno)
	var p2 : float = (t - sunrise_hour) / maxf(0.01, day_start_hour - sunrise_hour)
	return clampf(1.0 - p2, 0.0, 1.0)

# ------------------------------------ COLLISIONS ------------------------------------

## Walk the GLB subtree. For each MeshInstance3D create a StaticBody3D child with
## a trimesh (ConcavePolygonShape3D) matching the mesh geometry.
func _generate_collisions(root: Node) -> void:
	if root == null:
		push_warning("Room: map root is null, skipping collision generation.")
		return
	for node in _iter_all(root):
		if node is MeshInstance3D and node.mesh != null:
			var mesh_node : MeshInstance3D = node
			var has_body := false
			for c in mesh_node.get_children():
				if c is StaticBody3D:
					has_body = true
					break
			if has_body: continue

			var body := StaticBody3D.new()
			body.name = "AutoCollision"
			body.collision_layer = 1
			body.collision_mask = 0
			mesh_node.add_child(body)

			var shape := CollisionShape3D.new()
			shape.shape = mesh_node.mesh.create_trimesh_shape()
			body.add_child(shape)

# ------------------------------------ ANIMATED SCREENS ------------------------------------

func _setup_animated_screens(root: Node) -> void:
	if root == null or _screen_shader == null: return

	# 1) Debug výpis — vypíše každý MeshInstance3D + jeho surfaces + materiály
	if debug_print_mesh_names:
		print("=== MeshInstance3D v mape (path | surfaces) ===")
		for node in _iter_all(root):
			if node is MeshInstance3D:
				var mi : MeshInstance3D = node
				var path : String = str(root.get_path_to(mi))
				var sc : int = mi.mesh.get_surface_count() if mi.mesh != null else 0
				print("  %s  (surfaces=%d)" % [path, sc])
				for i in range(sc):
					var m = mi.get_active_material(i)
					var mat_name : String = "<none>"
					if m != null:
						mat_name = m.resource_name if m.resource_name != "" else m.get_class()
					print("    [%d] material = %s" % [i, mat_name])
		print("================================================")

	var applied := 0

	# 2) Explicitne zadané NodePath-y — celý mesh sa berie ako obrazovka (surface 0)
	for np in screen_node_paths:
		if np.is_empty(): continue
		var n : Node = get_node_or_null(np)
		if n == null:
			push_warning("Room: screen NodePath '%s' sa nenašla." % np)
			continue
		if n is MeshInstance3D:
			_apply_screen_shader_to(n, 0)
			applied += 1
		else:
			push_warning("Room: '%s' nie je MeshInstance3D." % np)

	# 3) Auto-detekcia podľa MENA NODU
	for node in _iter_all(root):
		if not (node is MeshInstance3D): continue
		var nlower : String = String(node.name).to_lower()
		for pattern in screen_name_patterns:
			if nlower.find(pattern) != -1:
				_apply_screen_shader_to(node, 0)
				applied += 1
				break

	# 4) Auto-detekcia podľa MENA MATERIÁLU (key feature pre single-mesh GLB)
	for node in _iter_all(root):
		if not (node is MeshInstance3D): continue
		var mi : MeshInstance3D = node
		if mi.mesh == null: continue
		for i in range(mi.mesh.get_surface_count()):
			var m = mi.get_active_material(i)
			if m == null: continue
			var mat_lower : String = String(m.resource_name).to_lower()
			if mat_lower.is_empty():
				continue
			for pattern in screen_material_patterns:
				if mat_lower.find(pattern) != -1:
					_apply_screen_shader_to(mi, i)
					applied += 1
					break

	if debug_print_mesh_names:
		print("Aplikovaných obrazoviek celkom: %d" % applied)

func _apply_screen_shader_to(node: MeshInstance3D, surface_index: int) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = _screen_shader
	mat.set_shader_parameter("color_a", screen_color_a)
	mat.set_shader_parameter("color_b", screen_color_b)
	mat.set_shader_parameter("emission_energy", screen_emission_energy)
	mat.set_shader_parameter("time_scale", screen_time_scale)
	mat.set_shader_parameter("scroll_speed", screen_scroll_speed)
	mat.set_shader_parameter("scanline_strength", screen_scanline_strength)
	mat.set_shader_parameter("noise_strength", screen_noise_strength)
	node.set_surface_override_material(surface_index, mat)

# ------------------------------------ ITERATION ------------------------------------

func _iter_all(node: Node) -> Array:
	var out : Array = [node]
	for c in node.get_children():
		out.append_array(_iter_all(c))
	return out

# ------------------------------------ GOBLINS ------------------------------------

func _spawn_goblins_from_markers() -> void:
	if goblin_scene == null: return
	for child in get_children():
		if child is Marker3D and String(child.name).begins_with("GoblinSpawn"):
			var g = goblin_scene.instantiate()
			add_child(g)
			g.global_transform = child.global_transform
