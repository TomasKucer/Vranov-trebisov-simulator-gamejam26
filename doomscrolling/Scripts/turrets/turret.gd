extends StaticBody3D

# ------------------------------------ USAGE ------------------------------------

## Stationary turret. Finds nearest goblin (group "goblin") within detection_range,
## rotates head towards it, fires hitscan when aligned and cooldown is ready.
## Damage resolves via the target's take_damage(amount, source) if present.

# ------------------------------------ SIGNALS ------------------------------------

signal fired(target: Node)

# ------------------------------------ EXPORTS ------------------------------------

@export var detection_range : float = 18.0
@export var shoot_range : float = 15.0
@export var fire_rate : float = 1.2              # shots per second
@export var damage : float = 15.0
@export var aim_slerp_speed : float = 6.0
@export var aim_tolerance_deg : float = 8.0
@export var target_aim_height : float = 0.8          # Y offset voči goblin.origin — stred kapsule
@export_flags_3d_physics var wall_layers : int = 1  # layers, ktoré blokujú LOS (steny)
@export var beam_color : Color = Color(1.0, 0.7, 0.25)
@export var beam_lifetime : float = 0.22
@export var beam_radius : float = 0.05
@export var impact_flash_lifetime : float = 0.22

# ------------------------------------ ONREADY ------------------------------------

@onready var head : Node3D = $Head
@onready var raycast : RayCast3D = $Head/RayCast3D
@onready var barrel_tip : Node3D = $Head/BarrelTip

# ------------------------------------ VARS ------------------------------------

var _cooldown : float = 0.0
var _target : Node3D

# ------------------------------------ LIFECYCLE ------------------------------------

func _ready() -> void:
	add_to_group("turret")

func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_acquire_target()
	if _target == null:
		return

	# Plná 3D mierka — hlava sa nakloní hore/dole aj otočí do strán.
	# Pracujeme v lokálnom priestore rodiča hlavy (turretu), aby sa pri
	# rotácii nestratil scale. `Transform3D.looking_at()` vracia basis
	# s unit scale, takže sa to musí ošetriť.
	var aim_point : Vector3 = _target.global_position + Vector3(0, target_aim_height, 0)
	var to_aim : Vector3 = aim_point - head.global_position
	if to_aim.length() < 0.05:
		return

	var parent : Node3D = head.get_parent() as Node3D
	if parent == null:
		return

	var aim_local : Vector3 = parent.to_local(aim_point)
	var local_scale : Vector3 = head.transform.basis.get_scale()

	var current_rot : Basis = head.transform.basis.orthonormalized()
	var desired_rot : Basis = head.transform.looking_at(aim_local, Vector3.UP).basis.orthonormalized()
	var new_rot : Basis = current_rot.slerp(desired_rot, clampf(aim_slerp_speed * delta, 0.0, 1.0))

	head.transform.basis = new_rot.scaled(local_scale)

	if _cooldown <= 0.0:
		var head_forward : Vector3 = -head.global_transform.basis.z.normalized()
		var dir_to_target : Vector3 = to_aim.normalized()
		var angle_deg : float = rad_to_deg(head_forward.angle_to(dir_to_target))
		if angle_deg <= aim_tolerance_deg:
			_fire(_target)
			_cooldown = 1.0 / maxf(fire_rate, 0.01)

# ------------------------------------ TARGETING ------------------------------------

func _acquire_target() -> void:
	# Drop current target if out of range OR už na neho nevidíme
	if is_instance_valid(_target):
		var d : float = global_position.distance_to(_target.global_position)
		if d > detection_range or not _has_line_of_sight(_target):
			_target = null
		else:
			return

	var best : Node3D = null
	var best_dist : float = INF
	for g in get_tree().get_nodes_in_group("goblin"):
		if not (g is Node3D): continue
		if "_dead" in g and g._dead: continue
		var d : float = global_position.distance_to(g.global_position)
		if d >= detection_range or d >= best_dist: continue
		if not _has_line_of_sight(g): continue
		best = g
		best_dist = d
	_target = best

func _has_line_of_sight(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target): return false
	if head == null: return true
	var space_state : PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var from : Vector3 = head.global_position
	var to : Vector3 = target.global_position + Vector3(0, target_aim_height, 0)
	var query := PhysicsRayQueryParameters3D.create(from, to, wall_layers)
	query.exclude = [get_rid()]
	query.collide_with_areas = false
	var result : Dictionary = space_state.intersect_ray(query)
	# Ak raycast narazil na stenu pred cieľom -> nevidíme ho.
	return result.is_empty()

# ------------------------------------ FIRING ------------------------------------

func _fire(target: Node3D) -> void:
	raycast.force_raycast_update()

	var from : Vector3 = barrel_tip.global_position
	var head_forward : Vector3 = -head.global_transform.basis.z
	var to_point : Vector3 = from + head_forward * shoot_range
	var hit_node : Node = null

	if raycast.is_colliding():
		to_point = raycast.get_collision_point()
		hit_node = raycast.get_collider()

	_spawn_beam(from, to_point)
	_spawn_impact(to_point)
	_flash_muzzle()

	if hit_node and hit_node.has_method("take_damage"):
		hit_node.take_damage(damage, self)
	elif target and target.has_method("take_damage"):
		# Fallback: even if raycast missed terrain, damage designated target at close range
		target.take_damage(damage, self)

	fired.emit(target)

func _spawn_beam(from: Vector3, to: Vector3) -> void:
	var dist : float = from.distance_to(to)
	if dist < 0.05: return

	var beam := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = beam_radius
	mesh.bottom_radius = beam_radius
	mesh.height = dist
	beam.mesh = mesh

	var mat := StandardMaterial3D.new()
	mat.albedo_color = beam_color
	mat.emission_enabled = true
	mat.emission = beam_color
	mat.emission_energy_multiplier = 8.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.material_override = mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	get_tree().current_scene.add_child(beam)

	var mid : Vector3 = (from + to) * 0.5
	beam.global_position = mid
	beam.look_at(to, Vector3.UP)
	# look_at aligns -Z to target, but cylinder's length is along +Y. Rotate so Y -> -Z.
	beam.rotate_object_local(Vector3(1, 0, 0), -PI / 2.0)

	# Fade out cez tween namiesto prudkého zmiznutia
	var tween := beam.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, beam_lifetime)
	tween.parallel().tween_property(mat, "emission_energy_multiplier", 0.0, beam_lifetime)
	tween.tween_callback(func():
		if is_instance_valid(beam):
			beam.queue_free())

func _spawn_impact(at: Vector3) -> void:
	# Malá žiariaca guľka v bode zásahu
	var flash := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.16
	mesh.height = 0.32
	flash.mesh = mesh

	var mat := StandardMaterial3D.new()
	mat.albedo_color = beam_color
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.85, 0.4)
	mat.emission_energy_multiplier = 10.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash.material_override = mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	get_tree().current_scene.add_child(flash)
	flash.global_position = at

	var tween := flash.create_tween()
	tween.tween_property(flash, "scale", Vector3.ONE * 2.0, impact_flash_lifetime * 0.6)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, impact_flash_lifetime)
	tween.parallel().tween_property(mat, "emission_energy_multiplier", 0.0, impact_flash_lifetime)
	tween.tween_callback(func():
		if is_instance_valid(flash):
			flash.queue_free())

func _flash_muzzle() -> void:
	# Kratučký blik svetla pri hlavni
	var muzzle_light : OmniLight3D = get_node_or_null("Head/BarrelTip/MuzzleLight")
	if muzzle_light == null: return
	muzzle_light.light_energy = 5.0
	var tween := muzzle_light.create_tween()
	tween.tween_property(muzzle_light, "light_energy", 0.0, 0.12)
