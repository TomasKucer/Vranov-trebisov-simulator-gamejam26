extends Node

# ------------------------------------ USAGE ------------------------------------

## AUTOLOAD. Riadi spawn goblinov v Level 1 podľa naratívu.
##
## Tri vrstvy:
##   1) PASÍVNE — každú in-game hodinu šanca spawnúť (závisí od dňa)
##   2) SCROLL  — kým má hráč otvorený telefón na social appke, každých
##                15 reálnych sekúnd šanca podľa appky (TT > IG > YT > FB)
##   3) WAVE    — od 22:00 nočná vlna, počet = current_day, postupne
##
## Cap počtu živých goblinov = 3 + day, aby sa to nestalo nezvládnuteľné.

# ------------------------------------ SIGNALS ------------------------------------

signal goblin_spawned(g: Node3D)
signal night_wave_started(count: int)
signal night_wave_ended()

# ------------------------------------ EXPORTS ------------------------------------

@export var passive_check_interval_hours : float = 0.25   # každých 15 game minút
@export var scroll_check_interval_seconds : float = 8.0    # real seconds pri otvorenej appke
@export var night_wave_start_hour : float = 22.0
@export var night_wave_end_hour : float = 5.0       # nočná zóna končí o 5:00 (sleep handler ráno)
@export var max_alive_base : int = 3

## Base chance per passive check (%). Final = min(cap, this * day).
@export_range(0.0, 1.0) var passive_chance_per_day : float = 0.22
@export_range(0.0, 1.0) var passive_chance_cap : float = 0.85

## Večerné okno (po 18:00) — agresívne spawny, jeden za fixný interval.
@export var evening_start_hour : float = 18.0
@export var evening_spawn_interval_seconds : float = 4.0   # spawn každé 4 real sec
var _evening_accum : float = 0.0

const GOBLIN_SCENE : PackedScene = preload("res://Scenes/enemies/goblin.tscn")
const GOBLIN_KERMIT_SCENE : PackedScene = preload("res://Scenes/enemies/goblin_kermit.tscn")

## Level → goblin scene mapping. V L1 = John_pork, v L2 = Kermit.
func _goblin_scene_for_current_level() -> PackedScene:
	match GameState.current_level:
		2: return GOBLIN_KERMIT_SCENE
		_: return GOBLIN_SCENE

# ------------------------------------ VARS ------------------------------------

var _passive_accum_hours : float = 0.0
var _scroll_accum : float = 0.0
var _wave_active : bool = false
var _wave_remaining : int = 0
var _wave_next_spawn : float = 0.0
var _last_seen_day : int = -1
var _wave_done_for_day : int = -1
var _alive : Array = []

var _player : Node3D
var _player_hud : Node

# ------------------------------------ LIFECYCLE ------------------------------------

func _ready() -> void:
	GameState.world_loaded.connect(_on_world_loaded)
	GameState.quit_game.connect(_clear)

func _on_world_loaded() -> void:
	_last_seen_day = GameState.days
	await get_tree().process_frame
	_player = get_tree().get_first_node_in_group("player")
	if _player:
		_player_hud = _player.get_node_or_null("PlayerHud")

func _process(delta: float) -> void:
	_prune_dead()

	# Track day change interne (na pasívnu kalibráciu)
	if GameState.days != _last_seen_day:
		_last_seen_day = GameState.days

	var t : float = GameState.time_of_day
	var in_evening : bool = (t >= evening_start_hour) and (t < night_wave_end_hour or t < 24.0)
	# evening = 18:00 → 24:00 (alebo do night_wave_end skoro ráno)
	if t < evening_start_hour and t >= night_wave_end_hour:
		in_evening = false  # cez deň žiadne evening boost

	# 1) Pasívne — počítadlo v in-game hodinách (vypnuté počas evening, lebo evening je rýchlejší)
	if not in_evening:
		_passive_accum_hours += delta * GameState.hours_per_real_second * GameState.time_scale
		if _passive_accum_hours >= passive_check_interval_hours:
			_passive_accum_hours = 0.0
			_try_passive_spawn()
	else:
		_passive_accum_hours = 0.0

	# 2) Scroll — počítadlo v reálnych sekundách (kým telefón aktívny)
	if _is_phone_equipped():
		_scroll_accum += delta
		if _scroll_accum >= scroll_check_interval_seconds:
			_scroll_accum = 0.0
			_try_scroll_spawn()
	else:
		_scroll_accum = 0.0

	# 3) Evening rush — od 18:00 každé 4s nový goblin
	if in_evening and GameState.days >= 2:
		_evening_accum += delta
		if _evening_accum >= evening_spawn_interval_seconds:
			_evening_accum = 0.0
			_spawn_goblin()
	else:
		_evening_accum = 0.0

	# 4) Nočná vlna
	var in_night_window : bool = (t >= night_wave_start_hour) or (t < night_wave_end_hour)
	if in_night_window and not _wave_active and _wave_done_for_day != GameState.days:
		_start_night_wave()

	if _wave_active:
		_update_wave(delta)

# ------------------------------------ PASSIVE ------------------------------------

func _try_passive_spawn() -> void:
	var day : int = GameState.days
	if day <= 1: return    # tutorial deň — žiadny pasívny spawn
	var chance : float = minf(passive_chance_cap, passive_chance_per_day * float(day))
	if randf() < chance:
		_spawn_goblin()

# ------------------------------------ SCROLL ------------------------------------

func _try_scroll_spawn() -> void:
	if GameState.days < 2: return        # od 2. dňa
	if not _is_phone_equipped(): return
	var app : String = _current_app_name()
	var chance : float = 0.0
	match app:
		"FB": chance = 0.10
		"YT": chance = 0.18
		"IG": chance = 0.26
		"TT": chance = 0.38
	if chance > 0.0 and randf() < chance:
		_spawn_goblin()

func _is_phone_equipped() -> bool:
	if _player_hud == null: return false
	return _player_hud.get("phone_equipped") == true

func _current_app_name() -> String:
	if _player_hud == null: return ""
	return String(_player_hud.get("current_app"))

# ------------------------------------ NIGHT WAVE ------------------------------------

func _start_night_wave() -> void:
	if GameState.days <= 1: return       # deň 1: bez waves
	_wave_active = true
	_wave_remaining = GameState.days     # počet = aktuálny deň
	_wave_next_spawn = 1.0
	_wave_done_for_day = GameState.days
	night_wave_started.emit(_wave_remaining)

func _update_wave(delta: float) -> void:
	_wave_next_spawn -= delta
	if _wave_remaining <= 0:
		_end_wave()
		return
	if _wave_next_spawn <= 0.0:
		var spawned : bool = _spawn_goblin()
		if spawned:
			_wave_remaining -= 1
		_wave_next_spawn = randf_range(8.0, 14.0)

func _end_wave() -> void:
	_wave_active = false
	_wave_remaining = 0
	night_wave_ended.emit()

# ------------------------------------ SPAWNING ------------------------------------

func _spawn_goblin() -> bool:
	if not _can_spawn_more():
		return false
	var room : Node = _find_room()
	if room == null: return false
	var spawn : Marker3D = _pick_spawn_marker(room)
	if spawn == null: return false

	var g : Node3D = _goblin_scene_for_current_level().instantiate()
	room.add_child(g)
	g.global_transform = spawn.global_transform
	_alive.append(g)
	goblin_spawned.emit(g)
	return true

func _can_spawn_more() -> bool:
	_prune_dead()
	return _alive.size() < (max_alive_base + GameState.days)

func _pick_spawn_marker(room: Node) -> Marker3D:
	var spawns : Array = []
	for child in room.get_children():
		if child is Marker3D and String(child.name).begins_with("GoblinSpawn"):
			spawns.append(child)
	if spawns.is_empty(): return null
	return spawns[randi() % spawns.size()]

func _find_room() -> Node:
	return get_tree().root.find_child("Room", true, false)

func _prune_dead() -> void:
	_alive = _alive.filter(func(g): return is_instance_valid(g))

func _clear() -> void:
	_alive.clear()
	_wave_active = false
	_wave_remaining = 0
	_passive_accum_hours = 0.0
	_scroll_accum = 0.0
	_wave_done_for_day = -1
	_last_seen_day = -1
