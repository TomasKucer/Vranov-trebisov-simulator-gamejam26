extends Node

# ------------------------------------ USAGE ------------------------------------

## Used as a Main script for Main scene. Doesn't store anything, just loads stuff...

# ------------------------------------ ONREADY ------------------------------------

@onready var main_menu: Control = $MainMenu
@onready var world_environment: WorldEnvironment = $WorldEnvironment

# ------------------------------------ VAR / CONST ------------------------------------

# Preload instances
var player_instance : Node3D
var main_menu_instance : Control
var room_instance : Node3D

# Preloads
const PLAYER_SCENE = preload("res://Scenes/game/player.tscn")
const MAIN_MENU = preload("res://Scenes/game/main_menu.tscn")
const ROOM_SCENE = preload("res://Scenes/game/room.tscn")
const ROOM2_SCENE = preload("res://Scenes/game/room2.tscn")

## Level index → PackedScene mapping
static func scene_for_level(level: int) -> PackedScene:
	match level:
		2: return ROOM2_SCENE
		_: return ROOM_SCENE

# ------------------------------------ LIFECYCLE ------------------------------------

func _ready() -> void:
	main_menu.new_game.connect(create_game)
	main_menu.load_game.connect(load_game)
	GameState.quit_game.connect(quit_to_menu)
	GameState.request_level_switch.connect(switch_level)

func _unhandled_input(event: InputEvent) -> void:
	# Debug: F3 prepína medzi Level 1 a Level 2
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3 and room_instance != null:
			var target_level : int = 2 if GameState.current_level == 1 else 1
			switch_level(target_level)
			get_viewport().set_input_as_handled()

# ------------------------------------ FUNCTIONS ------------------------------------

func create_game() -> void:
	print("NEW GAMEEE")
	# Reset session state — bez toho by leftover hodnoty z predchádzajúcej hry spôsobili
	# predčasné víťazstvo (napr. days = 7 zdedené z minulej session).
	GameState.days = 1
	GameState.time_of_day = 9.0
	GameState.fb = false
	GameState.yt = false
	GameState.ig = false
	GameState.tt = false
	GameState.current_level = 1

	# Emit new_game_started PRED vytvorením player-a / izby,
	# aby QuestManager resetoval questy skôr ako sa zapnú hooky.
	GameState.new_game_started.emit()

	# Setup player
	player_instance = PLAYER_SCENE.instantiate()
	add_child(player_instance)

	# Setup room — podľa aktuálneho level-u
	room_instance = scene_for_level(GameState.current_level).instantiate()
	add_child(room_instance)
	
	var player_stats = PlayerStats.new()
	player_instance.stats = player_stats
	player_instance.stats.player = player_instance
	
	var spawn_point = room_instance.get_node_or_null("PlayerSpawn")
	if spawn_point == null:
		push_error("PlayerSpawn not found in the loaded Site!")
		return
	player_instance.global_position = spawn_point.global_position
	
	await get_tree().process_frame
	GameState.world_loaded.emit()
	main_menu.queue_free()

func load_game() -> void:
	var path : String = "user://Data/saves/save.tres"
	# Verify the save
	if not FileAccess.file_exists(path):
		push_warning("Save file not found: %s" % path)
		return
	
	var save := load(path) as SaveData
	if save == null:
		push_warning("Failed to load save: %s" % path)
		return
	
	await get_tree().process_frame
	GameState.world_loaded.emit()

func quit_to_menu() -> void:
	await get_tree().process_frame
	room_instance.queue_free()
	player_instance.queue_free()
	main_menu_instance = MAIN_MENU.instantiate()
	add_child(main_menu_instance)

## Vymaže všetky turrety zo scény
func clear_turrets() -> void:
	var turrets = get_tree().get_nodes_in_group("turret")
	for turret in turrets:
		turret.queue_free()

## Prepne aktuálnu úroveň. Hráč sa teleportuje na PlayerSpawn novej izby.
## Goblini a turrety z predchádzajúcej úrovne sa zničia.
func switch_level(new_level: int) -> void:
	if new_level == GameState.current_level: return

	# Vymaž všetky turrety pred zmenou levelu
	clear_turrets()

	# Zruš starú izbu (vrátane goblinov a turret, ktoré sú jej deti)
	if room_instance and is_instance_valid(room_instance):
		room_instance.queue_free()

	await get_tree().process_frame

	GameState.current_level = new_level
	room_instance = scene_for_level(new_level).instantiate()
	add_child(room_instance)

	await get_tree().process_frame

	# Teleport hráča na nový PlayerSpawn
	var spawn : Node3D = room_instance.get_node_or_null("PlayerSpawn")
	if spawn and player_instance:
		player_instance.global_position = spawn.global_position

	GameState.level_changed.emit(new_level)
	GameState.world_loaded.emit()
