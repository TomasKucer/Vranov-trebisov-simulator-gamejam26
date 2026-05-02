extends Node

# ------------------------------------ USAGE ------------------------------------

## AUTOLOAD. Turret shop / in-game placement handler.
##
## Flow:
##   1. player_hud volá TurretManager.buy_and_place(player, stats)
##   2. Manager vojde do placement režimu — vznikne priesvitný ghost turret
##      pri crosshaire hráča. Kým je v placement móde, raycastuje z kamery
##      a ghost sa polohuje na podlahu.
##   3. LMB = potvrdí, RMB alebo Esc = zruší.
##   4. Po potvrdení sa strhnú peniaze, turret sa inštancuje, emitne sa
##      turret_bought. Po zrušení turret_purchase_failed("Zrušené.").

# ------------------------------------ SIGNALS ------------------------------------

signal turret_bought(turret: Node3D)
signal turret_purchase_failed(reason: String)
signal placement_started()
signal placement_ended(placed: bool)

# ------------------------------------ EXPORTS / CONST ------------------------------------

@export var turret_cost : float = 0.0
@export var turret2_cost : float = 3.0
@export var max_turrets : int = 6
@export var placement_max_distance : float = 12.0
@export_flags_3d_physics var placement_mask : int = 1   # layers, na ktoré môžeme klásť (steny/podlaha)

const TURRET_SCENE : PackedScene = preload("res://Scenes/turrets/turret.tscn")
const TURRET2_SCENE : PackedScene = preload("res://Scenes/turrets/turret2.tscn")
const GHOST_COLOR_OK : Color = Color(0.35, 1.0, 0.45, 0.55)
const GHOST_COLOR_BAD : Color = Color(1.0, 0.25, 0.25, 0.55)

# ------------------------------------ VARS ------------------------------------

var placed_turrets : Array = []

var _placing : bool = false
var _ghost : Node3D = null
var _placing_player : Node3D = null
var _placing_stats = null
var _ghost_valid : bool = false
var _last_ghost_state : int = -1   # 0 = bad, 1 = ok; -1 = uninit, pre re-coloring len pri zmene
var _current_turret_type : String = "turret1"  # aktuálne umiestňovaný typ

# Relokácia (presun už postavenej turrety)
var _is_relocating : bool = false
var _relocation_original_position : Vector3 = Vector3.ZERO

# ------------------------------------ LIFECYCLE ------------------------------------

func _ready() -> void:
	if GameState.quit_game.is_connected(_clear_state):
		return
	GameState.quit_game.connect(_clear_state)

func _process(_delta: float) -> void:
	if not _placing: return
	_update_ghost_position()

func _input(event: InputEvent) -> void:
	if not _placing: return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_confirm_placement()
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel_placement()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		# V placement móde Esc = zrušiť, nie pauza
		_cancel_placement()
		get_viewport().set_input_as_handled()

# ------------------------------------ PUBLIC API ------------------------------------

func can_afford(stats, type: String = "turret1") -> bool:
	if stats == null: return false
	var cost : float = _cost_for(type)
	return stats.money >= cost

func _cost_for(type: String) -> float:
	match type:
		"turret2": return turret2_cost
		_: return turret_cost

func _scene_for(type: String) -> PackedScene:
	match type:
		"turret2": return TURRET2_SCENE
		_: return TURRET_SCENE

func remaining_capacity() -> int:
	_prune_dead()
	return max_turrets - placed_turrets.size()

func is_placing() -> bool:
	return _placing

## Hlavný vstupný bod z UI: začne placement mode.
## `turret_type` = "turret1" (default) alebo "turret2" (drahší, silnejší)
func buy_and_place(player: Node3D, stats, turret_type: String = "turret1") -> bool:
	if _placing:
		turret_purchase_failed.emit("Už umiestňuješ turretu.")
		return false

	_prune_dead()

	if placed_turrets.size() >= max_turrets:
		turret_purchase_failed.emit("Maximálny počet turret dosiahnutý.")
		return false
	if not can_afford(stats, turret_type):
		turret_purchase_failed.emit("Nemáš dosť Doom Coins.")
		return false
	if player == null:
		turret_purchase_failed.emit("Hráč nie je nájdený.")
		return false

	_placing = true
	_placing_player = player
	_placing_stats = stats
	_current_turret_type = turret_type

	_ghost = _scene_for(turret_type).instantiate()
	_ghost.name = "TurretGhost"
	_ghost.process_mode = Node.PROCESS_MODE_DISABLED
	if _ghost is CollisionObject3D:
		(_ghost as CollisionObject3D).collision_layer = 0
		(_ghost as CollisionObject3D).collision_mask = 0
	get_tree().current_scene.add_child(_ghost)
	_apply_ghost_material(_ghost, GHOST_COLOR_OK)
	_last_ghost_state = 1

	placement_started.emit()
	return true

# ------------------------------------ GHOST ------------------------------------

func _update_ghost_position() -> void:
	if _ghost == null or _placing_player == null:
		return
	var camera : Camera3D = _placing_player.get_node_or_null("Head/Camera3D")
	if camera == null:
		return

	var from : Vector3 = camera.global_position
	var forward : Vector3 = -camera.global_transform.basis.z
	var to : Vector3 = from + forward * placement_max_distance

	var space_state : PhysicsDirectSpaceState3D = _placing_player.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, placement_mask)
	query.exclude = [_placing_player.get_rid()]
	query.collide_with_areas = false
	var result : Dictionary = space_state.intersect_ray(query)

	var valid : bool = false
	var pos : Vector3 = from + forward * 4.0
	if result.has("position"):
		pos = result.position
		var normal : Vector3 = result.get("normal", Vector3.UP)
		# Akceptujeme len blízke-horizontálne plochy (podlahu / stôl)
		if normal.dot(Vector3.UP) > 0.7:
			valid = true

	_ghost.global_position = pos
	_ghost_valid = valid
	var desired_state : int = 1 if valid else 0
	if desired_state != _last_ghost_state:
		_apply_ghost_material(_ghost, GHOST_COLOR_OK if valid else GHOST_COLOR_BAD)
		_last_ghost_state = desired_state

func _apply_ghost_material(node: Node, color: Color) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi : MeshInstance3D = child
			var mat := StandardMaterial3D.new()
			mat.albedo_color = color
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 1.5
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mi.material_override = mat
		_apply_ghost_material(child, color)

# ------------------------------------ PLACEMENT RESOLUTION ------------------------------------

func _confirm_placement() -> void:
	if _ghost == null:
		_cancel_placement()
		return
	if not _ghost_valid:
		# Neplatné miesto — nerobíme nič, len drobný negatívny feedback
		turret_purchase_failed.emit("Tu sa turret postaviť nedá.")
		return

	var pos : Vector3 = _ghost.global_position
	var stats_ref = _placing_stats
	var type : String = _current_turret_type

	_cleanup_ghost()

	var turret : Node3D = _scene_for(type).instantiate()
	get_tree().current_scene.add_child(turret)
	turret.global_position = pos
	placed_turrets.append(turret)

	if stats_ref != null:
		stats_ref.money -= _cost_for(type)

	var am := get_node_or_null("/root/AchievementManager")
	if am:
		am.unlock("turret_owner")

	_placing = false
	_placing_player = null
	_placing_stats = null
	_is_relocating = false

	turret_bought.emit(turret)
	placement_ended.emit(true)

func _cancel_placement() -> void:
	_cleanup_ghost()

	# Ak sme rušili relokáciu → vráť turretu na pôvodné miesto
	if _is_relocating:
		var turret : Node3D = _scene_for(_current_turret_type).instantiate()
		get_tree().current_scene.add_child(turret)
		turret.global_position = _relocation_original_position
		placed_turrets.append(turret)
		_is_relocating = false

	_placing = false
	_placing_player = null
	_placing_stats = null
	turret_purchase_failed.emit("Zrušené.")
	placement_ended.emit(false)

# ------------------------------------ RELOCATION ------------------------------------

## Zdvihne existujúcu turretu a spustí placement mode bez strhávania peňazí.
## Volá sa z player_hud keď hráč namieri a stlačí kláves 3.
func start_relocation(turret: Node3D, player: Node3D) -> bool:
	if _placing: return false
	if not is_instance_valid(turret): return false
	if not (turret in placed_turrets): return false

	# Detekuj typ podľa scene_file_path
	var type : String = "turret1"
	if turret.scene_file_path.contains("turret2"):
		type = "turret2"

	# Odstráň turretu z hry a sleduj jej pôvodnú pozíciu (pre prípad cancel)
	_relocation_original_position = turret.global_position
	placed_turrets.erase(turret)
	turret.queue_free()

	# Spusti placement mode bez money check a bez chargovania
	_placing = true
	_placing_player = player
	_placing_stats = null     # null = relocation, žiadne odpisovanie DC pri confirm
	_current_turret_type = type
	_is_relocating = true

	_ghost = _scene_for(type).instantiate()
	_ghost.name = "TurretGhost"
	_ghost.process_mode = Node.PROCESS_MODE_DISABLED
	if _ghost is CollisionObject3D:
		(_ghost as CollisionObject3D).collision_layer = 0
		(_ghost as CollisionObject3D).collision_mask = 0
	get_tree().current_scene.add_child(_ghost)
	_apply_ghost_material(_ghost, GHOST_COLOR_OK)
	_last_ghost_state = 1

	placement_started.emit()
	return true

func _cleanup_ghost() -> void:
	if _ghost and is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null
	_last_ghost_state = -1

# ------------------------------------ INTERNAL ------------------------------------

func _prune_dead() -> void:
	placed_turrets = placed_turrets.filter(func(t): return is_instance_valid(t))

func _clear_state() -> void:
	_cleanup_ghost()
	_placing = false
	_placing_player = null
	_placing_stats = null
	placed_turrets.clear()
