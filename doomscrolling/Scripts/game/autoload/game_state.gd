extends Node

# ------------------------------------ USAGE ------------------------------------

## AUTOLOAD
## Used to store state about the game. Settings, world and other...

# ------------------------------------ SIGNALS ------------------------------------

signal world_loaded # Triggered when world loads in
signal quit_game
signal day_changed(new_day: int)         # Pri midnight rollovera (24:00 → 00:00)
signal hour_changed(new_hour: int)       # Každú in-game hodinu
signal player_awoke(day: int)            # Po dokončení spánku — sem sa hookujú denné questy
signal sleep_started()
signal sleep_ended()
signal level_changed(new_level: int)     # Po prepnutí úrovne
signal request_level_switch(level: int)  # Posielané zo scriptov, chytá to game_handler
signal new_game_started                  # Iba pri skutočne novej hre (reset questov atď.)

# ------------------------------------ VARS / CONST ------------------------------------

# Session data
var days : int = 1
var time_of_day : float = 9.0 # Start at 09:00

# Time options
var hours_per_real_second : float = 1.0 / 20.0 # 1 real sec = 3 game min → 1 day = 8 min real time
var time_scale : float = 1.0 # 1.0 = Normal, 0.5 = Half time, 2.0 = Double time
var time_freeze : bool = false # Freezes time

# Game data
var fb : bool = false
var yt : bool = false
var ig : bool = false
var tt : bool = false
var current_level : int = 1

# ------------------------------------ LIFECYCLE ------------------------------------

func _process(delta: float) -> void:
	if not time_freeze:
		var prev_hour : int = int(time_of_day)
		# Time passing by
		time_of_day += delta * hours_per_real_second * time_scale

		# Pri polnoci čas wrapne, ale day NEinkrementujeme — day rastie iba pri sleep_until_morning().
		# Tým je narácia: "Day N" = jedna prebudená session od ranka do spánku.
		if time_of_day >= 24.0:
			time_of_day -= 24.0
		var new_hour : int = int(time_of_day)
		if new_hour != prev_hour:
			hour_changed.emit(new_hour)

# ------------------------------------ SLEEP API ------------------------------------

var _is_sleeping : bool = false

func is_sleeping() -> bool:
	return _is_sleeping

## Spustí sleep sekvenciu — posunie čas na 6:00 ďalšieho dňa, day++.
## Emituje day_changed (vždy) + player_awoke.
func sleep_until_morning() -> void:
	if _is_sleeping: return
	_is_sleeping = true
	sleep_started.emit()

	# Spánok = vždy nový deň, bez ohľadu na presnú hodinu kedy spíš.
	days += 1
	time_of_day = 9.0
	day_changed.emit(days)

	_is_sleeping = false
	sleep_ended.emit()
	player_awoke.emit(days)

# ------------------------------------ FUNCTIONS ------------------------------------

# Save Handlers
func create_game(player: CharacterBody3D) -> void:
	# Initialize new save data
	var save := SaveData.new()

	# Attach player defaults
	var player_stats : PlayerStats = player.stats
	
	# Save game data
	save.player_stats = player_stats.duplicate(true)
	save.days = days
	save.current_time = time_of_day
	save.fb = fb
	save.yt = yt
	save.ig = ig
	save.tt = tt
	
	# Save file to disk
	DirAccess.make_dir_recursive_absolute("user://Data/saves")
	var path := "user://Data/saves/save.tres"
	var err := ResourceSaver.save(save, path)
	if err != OK:
		push_warning("Failed to create new save file: %s" % path)
		return

func load_game(path: String, player: CharacterBody3D) -> void:
	if not FileAccess.file_exists(path):
		push_warning("Save file not found: %s" % path)
		return
	
	var save := load(path) as SaveData
	if save == null:
		push_warning("Failed to load save: %s" % path)
		return
	
	# Restore stats
	player.stats = save.player_stats.duplicate(true)
	player.stats.player = player
	days = save.days
	time_of_day = save.current_time
	fb = save.fb
	yt = save.yt
	ig = save.ig
	tt = save.tt
	
func save_game(player_stats: PlayerStats) -> void:
	var save_path := "user://Data/saves/save.tres"
	var save := SaveData.new()
	
	# Copy over player stats
	save.player_stats = player_stats.duplicate(true)
	save.days = days
	save.current_time = time_of_day
	save.fb = fb
	save.yt = yt
	save.ig = ig
	save.tt = tt
	
	# Save to disk
	DirAccess.make_dir_recursive_absolute("user://Data/saves")
	var err := ResourceSaver.save(save, save_path)
	if err != OK:
		push_warning("Failed to save game at: %s" % save_path)
