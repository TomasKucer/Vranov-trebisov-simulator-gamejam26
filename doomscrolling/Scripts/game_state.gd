extends Node

# ------------------------------------ READ ME ------------------------------------

## SCRIPT: game_state.gd
## AUTHOR: Kikop777
## All rights reserved. 
## You may NOT copy, modify, or distribute this file without permission.

# ------------------------------------ USAGE ------------------------------------

## AUTOLOAD
## Used to store state about the game. Settings, world and other...

# ------------------------------------ SIGNALS ------------------------------------

# World
signal world_loaded # Triggered when world loads in
signal loading(state: bool) # When loading starts/ends
signal day_passed # After day ends

# Shift
signal shift_action(state: bool) # False = Ended, True = Started, When shift starts / ends
signal overtime_started(exhausted: bool) # When player enters overtime

# Site
signal site_entered # When player enters the site

# Player
signal toggle_blinking(state: bool) # When we want blinking
signal reputation_action(value: int) # When player gets/loses

# World
signal load_map(type: String) # Room / Street / Bus / Site / Menu
signal load_last_save(slot_id: int)

# ------------------------------------ VARS / CONST ------------------------------------

# Game session data
var current_save_loaded : String = ""
var current_save_id : int
var world_settings : WorldSettings
var event_happened : bool = false

# Current time and variables
var time_of_day : float = 6.0 # Start at 06:00
var hours_per_real_second : float = 12.0 / (40.0 * 60.0) # = 0.005
var time_scale : float = 1.0 # 1.0 = Normal, 0.5 = Half time, 2.0 = Double time
var time_freeze : bool = true # Freezes time
var overtime : bool = false # When player enters overtime = overworking
var on_site : bool = false # Alows time to continue when not on shift

# ------------------------------------ LIFECYCLE ------------------------------------

func _ready() -> void:
	site_entered.connect(set_on_site)

func _process(delta: float) -> void:
	if not time_freeze:
		# Time passing by
		time_of_day += delta * hours_per_real_second * time_scale
		
		# Wrap at 23:00 when on site
		if time_of_day >= 23.0 and on_site:
			time_of_day = 23.0
			time_freeze = true
			overtime_started.emit(true)
		
		# When time reaches 20:00, overtime starts
		if time_of_day >= 20.0 and not overtime and on_site:
			overtime = true
			overtime_started.emit(false)
		
		if time_of_day >= 8.0 and not on_site:
			reputation_action.emit(-5) # -5 reputation for late arrival

# ------------------------------------ FUNCTIONS ------------------------------------

# When player starts a new day
func start_new_day() -> void:
	overtime = false
	event_happened = false
	day_passed.emit()
	# Saving will be done in the BED script (because we need player data)
	world_settings.current_day += 1
	TaskManager.generate_tasks_for_day(world_settings.current_day)
	
	# Generate dream if 3 days passed.
	if world_settings.current_day % 3 == 0: 
		# TODO Logic for picking "random" dream
		start_part_of_day("dream")
	else:
		start_part_of_day("morning")

func set_time(hour: float) -> void:
	time_of_day = clamp(hour, 0.0, 24.0)

func set_on_site(state: bool) -> void:
	on_site = state

func start_part_of_day(part: String) -> void:
	match part:
		"morning":
			time_freeze = false
			time_scale = 2.0
			set_time(6.0)
		"shift":
			time_freeze = false
			time_scale = 1.0
			if time_of_day <= 8.0:
				set_time(8.0)
			shift_action.emit(1)
		"night":
			time_freeze = false
			time_scale = 2.0
			set_time(23.0)
			shift_action.emit(0)
		"dream":
			time_freeze = true
			set_time(0.0)

# Save Handlers
func create_game(slot_id: int, slot_name: String, difficulty: int, site: String, player: CharacterBody3D) -> void:
	# Initialize new world settings
	world_settings = WorldSettings.new()
	world_settings.difficulty = difficulty
	world_settings.site = site

	# Initialize new save data
	var save := SaveData.new()
	save.slot_name = slot_name
	save.slot_date = Time.get_datetime_string_from_system(true, true) # readable save timestamp
	save.world_settings = world_settings

	# Attach player defaults
	var player_inventory : PlayerInventory = player.get_node("PlayerInventory")
	var player_stats : PlayerStats = player.stats
	
	save.player_stats = player_stats.duplicate(true) # deep copy
	save.inventory_data = player_inventory.inventory_data.duplicate(true)
	save.head_inventory_data = player_inventory.head_inventory_data.duplicate(true)
	save.face_inventory_data = player_inventory.face_inventory_data.duplicate(true)
	save.armor_inventory_data = player_inventory.armor_inventory_data.duplicate(true)
	save.primary_inventory_data = player_inventory.primary_inventory_data.duplicate(true)
	save.secondary_inventory_data = player_inventory.secondary_inventory_data.duplicate(true)
	save.keycard_inventory_data = player_inventory.keycard_inventory_data.duplicate(true)
	save.trinket_inventory_data = player_inventory.trinket_inventory_data.duplicate(true)
	save.scp_document_inventory_data = player_inventory.scp_document_inventory_data.duplicate(true)
	save.site_document_inventory_data = player_inventory.site_document_inventory_data.duplicate(true)
	
	# Setting up Tasks
	TaskManager.generate_tasks_for_day(1)
	for task_instance in TaskManager.next_day_tasks:
		save.next_day_tasks_data.append(task_instance.data)
	
	# Save file to disk
	DirAccess.make_dir_recursive_absolute("user://Data/saves")
	var path := "user://Data/saves/slot_%d.tres" % slot_id
	var err := ResourceSaver.save(save, path)
	if err != OK:
		push_warning("Failed to create new save file: %s" % path)
		return
	
	current_save_loaded = "slot_%d" % slot_id

func load_game(slot_id: int, path: String, player_inventory: PlayerInventory) -> void:
	if not FileAccess.file_exists(path):
		push_warning("Save file not found: %s" % path)
		return
	
	var save := load(path) as SaveData
	if save == null:
		push_warning("Failed to load save: %s" % path)
		return
	
	# Restore inventories
	player_inventory.inventory_data = save.inventory_data.duplicate(true)
	player_inventory.head_inventory_data = save.head_inventory_data.duplicate(true)
	player_inventory.face_inventory_data = save.face_inventory_data.duplicate(true)
	player_inventory.armor_inventory_data = save.armor_inventory_data.duplicate(true)
	player_inventory.primary_inventory_data = save.primary_inventory_data.duplicate(true)
	player_inventory.secondary_inventory_data = save.secondary_inventory_data.duplicate(true)
	player_inventory.keycard_inventory_data = save.keycard_inventory_data.duplicate(true)
	player_inventory.trinket_inventory_data = save.trinket_inventory_data.duplicate(true)
	player_inventory.scp_document_inventory_data = save.scp_document_inventory_data.duplicate(true)
	player_inventory.site_document_inventory_data = save.site_document_inventory_data.duplicate(true)
	
	# Restore stats
	player_inventory.player.stats = save.player_stats.duplicate(true)
	player_inventory.player.stats.player = player_inventory.player
	
	# Restore world settings
	world_settings = save.world_settings.duplicate(true)
	current_save_loaded = "slot_%d" % slot_id
	current_save_id = slot_id
	
	# Restore tasks
	for data in save.next_day_tasks_data:
		var task_instance : TaskInstance = TaskInstance.new()
		task_instance.start_task(data)
		TaskManager.next_day_tasks.append(task_instance)
	
	# Restore room states — must happen after rooms have registered
	if save.room_states.size() > 0:
		RoomStreamingManager.deserialize_all(save.room_states)
	
	# Restore external inventories
	for ext in get_tree().get_nodes_in_group("external_inventory"):
		if save.external_inventories.has(ext.inventory_id):
			ext.inventory_data = save.external_inventories[ext.inventory_id].duplicate(true)

func save_game(player_inventory: PlayerInventory, player_stats: PlayerStats) -> void:
	if current_save_loaded == "":
		push_warning("No save slot loaded")
		return
	
	var save_path := "user://Data/saves/%s.tres" % current_save_loaded
	var save := SaveData.new()
	
	# Copy over player stats
	save.player_stats = player_stats.duplicate(true)
	
	# Copy over player inventories
	save.inventory_data = player_inventory.inventory_data.duplicate(true)
	save.head_inventory_data = player_inventory.head_inventory_data.duplicate(true)
	save.face_inventory_data = player_inventory.face_inventory_data.duplicate(true)
	save.armor_inventory_data = player_inventory.armor_inventory_data.duplicate(true)
	save.primary_inventory_data = player_inventory.primary_inventory_data.duplicate(true)
	save.secondary_inventory_data = player_inventory.secondary_inventory_data.duplicate(true)
	save.keycard_inventory_data = player_inventory.keycard_inventory_data.duplicate(true)
	save.trinket_inventory_data = player_inventory.trinket_inventory_data.duplicate(true)
	save.scp_document_inventory_data = player_inventory.scp_document_inventory_data.duplicate(true)
	save.site_document_inventory_data = player_inventory.site_document_inventory_data.duplicate(true)
	
	# Copy world settings
	save.world_settings = world_settings
	save.slot_name = current_save_loaded
	save.slot_date = Time.get_datetime_string_from_system(true, true)
	
	# Copy external inventories
	save.external_inventories.clear()
	for ext in get_tree().get_nodes_in_group("external_inventory"):
		if ext.inventory_id != "":
			save.external_inventories[ext.inventory_id] = ext.inventory_data.duplicate(true)
	
	# Save assigned tasks
	for task_instance in TaskManager.next_day_tasks:
		save.next_day_tasks_data.append(task_instance.data)
	
	# Save room states
	save.room_states = RoomStreamingManager.serialize_all()
	
	# Save to disk
	DirAccess.make_dir_recursive_absolute("user://Data/saves")
	var err := ResourceSaver.save(save, save_path)
	if err != OK:
		push_warning("Failed to save game at: %s" % save_path)
