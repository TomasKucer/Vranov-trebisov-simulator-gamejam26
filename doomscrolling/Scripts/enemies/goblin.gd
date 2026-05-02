extends CharacterBody3D

# ------------------------------------ USAGE ------------------------------------

## Follow-only goblin enemy with melee attacks.
## Looks for a Node in group "player", walks towards them while in detection
## range, and when within attack_range bites for `attack_damage` every
## `attack_cooldown` seconds. Uses player.stats.take_damage(...) — PlayerStats
## exposes `took_damage` and `died` signals for HUD / game flow to react.

# ------------------------------------ SIGNALS ------------------------------------

signal attacked(target: Node)
signal died(source: Node)

# ------------------------------------ EXPORTS ------------------------------------

# Movement
@export var speed : float = 2.5
@export var detection_range : float = 25.0
@export var stop_distance : float = 1.1
@export var gravity : float = 12.0
@export var turn_speed : float = 8.0

# Combat
@export var attack_damage : float = 10.0
@export var attack_range : float = 1.4        # slightly larger than stop_distance so goblin reaches before stopping
@export var attack_cooldown : float = 1.2     # seconds between bites
@export var attack_windup : float = 0.25      # delay between "attack starts" and damage resolving

# Health
@export var max_health : float = 50.0
var current_health : float = 50.0
var _dead : bool = false

# Jump
@export var jump_velocity : float = 5.5
@export var jump_cooldown : float = 0.9
@export var obstacle_raycast_distance : float = 0.9   # ako ďaleko pred sebou raycastuje
@export var jumpable_max_height : float = 1.4         # max výška prekážky, ktorú preskočí
@export var height_jump_trigger : float = 0.4         # kedy skákať preto, že hráč je vyššie
var _jump_cooldown_timer : float = 0.0

# ------------------------------------ VARS ------------------------------------

var _player : Node3D
var _seen_once : bool = false
var _attack_timer : float = 0.0
var _winding_up : bool = false
var _windup_remaining : float = 0.0

# ------------------------------------ LIFECYCLE ------------------------------------

func _ready() -> void:
	add_to_group("enemy")
	add_to_group("goblin")
	current_health = max_health
	_player = get_tree().get_first_node_in_group("player")

func _physics_process(delta: float) -> void:
	if _dead: return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")

	# Gravity
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	# Cooldowns always tick down
	if _attack_timer > 0.0:
		_attack_timer -= delta
	if _jump_cooldown_timer > 0.0:
		_jump_cooldown_timer -= delta

	if is_instance_valid(_player):
		var to_player := _player.global_position - global_position
		var flat := Vector3(to_player.x, 0.0, to_player.z)
		var dist := flat.length()

		# Face the player (Y-axis rotation only)
		if dist > 0.05:
			var target_pos := Vector3(_player.global_position.x, global_position.y, _player.global_position.z)
			var t := global_transform.looking_at(target_pos, Vector3.UP)
			global_transform.basis = global_transform.basis.slerp(t.basis, clamp(turn_speed * delta, 0.0, 1.0))

		# Chase / attack decision
		if dist <= attack_range:
			# In bite range: stop moving, try to attack
			velocity.x = move_toward(velocity.x, 0.0, speed * 8.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, speed * 8.0 * delta)
			_try_attack(delta)
		elif dist <= detection_range:
			# Chase
			_winding_up = false
			var dir := flat.normalized()
			velocity.x = dir.x * speed
			velocity.z = dir.z * speed

			# Skok ak je hráč na výške / ak je prekážka v ceste
			if _should_attempt_jump(dir):
				velocity.y = jump_velocity
				_jump_cooldown_timer = jump_cooldown

			if not _seen_once and dist <= 6.0:
				_seen_once = true
				var am := get_node_or_null("/root/AchievementManager")
				if am != null:
					am.unlock("first_goblin")
		else:
			# Out of detection range
			_winding_up = false
			velocity.x = move_toward(velocity.x, 0.0, speed * 6.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, speed * 6.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * 6.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, speed * 6.0 * delta)

	move_and_slide()

# ------------------------------------ COMBAT ------------------------------------

func _try_attack(delta: float) -> void:
	if _winding_up:
		_windup_remaining -= delta
		if _windup_remaining <= 0.0:
			_resolve_attack()
			_winding_up = false
			_attack_timer = attack_cooldown
		return

	if _attack_timer <= 0.0:
		_winding_up = true
		_windup_remaining = attack_windup
		# Hook: play wind-up animation / sound here when model is wired up

func _resolve_attack() -> void:
	# Sanity: player might have moved away during wind-up
	if not is_instance_valid(_player): return
	var dist := (_player.global_position - global_position).length()
	if dist > attack_range + 0.3: return  # player dodged, whiff

	var stats = _player.get("stats")
	if stats == null or not stats.has_method("take_damage"):
		return
	stats.take_damage(attack_damage)
	attacked.emit(_player)

# ------------------------------------ JUMP ------------------------------------

func _should_attempt_jump(flat_dir: Vector3) -> bool:
	if _jump_cooldown_timer > 0.0: return false
	if not is_on_floor(): return false
	if not is_instance_valid(_player): return false

	var dir : Vector3 = Vector3(flat_dir.x, 0.0, flat_dir.z).normalized()
	if dir.length_squared() < 0.01: return false

	# Trigger 1: hráč stojí na vyššej úrovni (schod, stôl, plošina)
	if _player.global_position.y - global_position.y > height_jump_trigger:
		return true

	# Trigger 2: prekážka v ceste (raycast v úrovni pŕs) + nie je to vysoká stena
	var space : PhysicsDirectSpaceState3D = get_world_3d().direct_space_state

	var chest_origin : Vector3 = global_position + Vector3(0, 0.5, 0)
	var chest_target : Vector3 = chest_origin + dir * obstacle_raycast_distance
	var q_low := PhysicsRayQueryParameters3D.create(chest_origin, chest_target, 1)
	q_low.exclude = [get_rid()]
	q_low.collide_with_areas = false
	var low_hit : Dictionary = space.intersect_ray(q_low)
	if low_hit.is_empty():
		return false  # nič neblokuje, netreba skákať

	# Overenie, že horná hrana prekážky je nižšia ako jumpable_max_height
	var head_origin : Vector3 = global_position + Vector3(0, jumpable_max_height + 0.1, 0)
	var head_target : Vector3 = head_origin + dir * obstacle_raycast_distance
	var q_high := PhysicsRayQueryParameters3D.create(head_origin, head_target, 1)
	q_high.exclude = [get_rid()]
	q_high.collide_with_areas = false
	var high_hit : Dictionary = space.intersect_ray(q_high)
	if not high_hit.is_empty():
		return false  # prekážka je príliš vysoká, skok by nepomohol

	return true

# ------------------------------------ HEALTH ------------------------------------

func take_damage(amount: float, source: Node = null) -> void:
	if _dead or amount <= 0.0: return
	current_health -= amount
	_flash_hit()
	if current_health <= 0.0:
		_die(source)

func _flash_hit() -> void:
	# Nájdi všetky mesh inštancie vo vnútri goblina (GLB môže mať viac surfaces)
	var meshes : Array = _find_all_meshes(self)
	if meshes.is_empty(): return

	var originals : Array = []
	for mi in meshes:
		originals.append(mi.material_override)
		var flash := StandardMaterial3D.new()
		flash.albedo_color = Color(1.0, 0.3, 0.3)
		flash.emission_enabled = true
		flash.emission = Color(1.0, 0.15, 0.15)
		flash.emission_energy_multiplier = 3.0
		mi.material_override = flash

	await get_tree().create_timer(0.08).timeout

	for i in range(meshes.size()):
		var m = meshes[i]
		if is_instance_valid(m):
			m.material_override = originals[i]

func _find_all_meshes(node: Node) -> Array:
	var out : Array = []
	for child in node.get_children():
		if child is MeshInstance3D:
			out.append(child)
		out.append_array(_find_all_meshes(child))
	return out

func _die(source: Node) -> void:
	_dead = true
	died.emit(source)
	var am := get_node_or_null("/root/AchievementManager")
	if am:
		am.unlock("first_goblin_kill")
		am.add_progress("goblin_slayer", 1)
	# Quest hooks (L1 + L2 kill questy)
	var qm := get_node_or_null("/root/QuestManager")
	if qm:
		qm.add_progress("day3_kill", 1)
		qm.add_progress("day6_kill5", 1)
	# Let the flash finish then disappear
	await get_tree().create_timer(0.15).timeout
	if is_instance_valid(self):
		queue_free()
