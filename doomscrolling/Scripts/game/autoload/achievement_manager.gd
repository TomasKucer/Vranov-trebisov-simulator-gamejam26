extends Node

# ------------------------------------ USAGE ------------------------------------

## AUTOLOAD
## Registers a set of Achievement resources, handles progress/unlocking
## and persists state to user://Data/achievements.cfg.
##
## API:
##   AchievementManager.unlock("id")
##   AchievementManager.add_progress("id", 1)
##   AchievementManager.get_achievement("id")   -> Achievement
##   AchievementManager.all()                   -> Array[Achievement]
##
## Signals:
##   achievement_unlocked(ach: Achievement)
##   achievement_progress(ach: Achievement)

# ------------------------------------ SIGNALS ------------------------------------

signal achievement_unlocked(ach: Achievement)
signal achievement_progress(ach: Achievement)

# ------------------------------------ CONST / VARS ------------------------------------

const SAVE_PATH : String = "user://Data/achievements.cfg"
const POPUP_SCENE := preload("res://Scenes/ui/achievement_popup.tscn")

var achievements : Dictionary = {} # id (String) -> Achievement
var _popup_layer : CanvasLayer

# ------------------------------------ LIFECYCLE ------------------------------------

func _ready() -> void:
	_register_defaults()
	_load()
	_setup_popup_layer()
	achievement_unlocked.connect(_on_unlocked)

# ------------------------------------ REGISTRATION ------------------------------------

func _register_defaults() -> void:
	_add("first_steps",         "Prvé kroky",            "Sprav prvý pohyb v izbe.", 1)
	_add("sprinter",            "Šprintér",              "Vydrž šprintovať 30 sekúnd (celkovo).", 30)
	_add("marathoner",          "Maratonec",             "Šprintuj celkovo 5 minút.", 300)
	_add("fb_opened",           "Pozdrav od Zuckerberga","Otvor Facebook prvýkrát.", 1)
	_add("yt_opened",           "Next episode...",       "Otvor YouTube prvýkrát.", 1)
	_add("ig_opened",           "Instagramák",           "Otvor Instagram prvýkrát.", 1)
	_add("tt_opened",           "For You",               "Otvor TikTok prvýkrát.", 1)
	_add("quadruple_scroller",  "Quadruple Scroller",    "Otvor všetky 4 sociálne siete.", 4)
	_add("doomscroller",        "Doomscroller",          "Scrolluj telefón 2 minúty v kuse.", 120)
	_add("insomniac",           "Insomnia",              "Zostaň hore do polnoci v hre.", 1)
	_add("night_owl",           "Nočná sova",            "Prežiješ tri polnoce po sebe.", 3)
	_add("first_goblin",        "Nie si sám",            "Stretni prvého goblina.", 1)
	_add("first_goblin_kill",   "Prvá krv",              "Zabi prvého goblina.", 1)
	_add("goblin_slayer",       "Goblin Slayer",         "Zabi 25 goblinov.", 25)
	_add("turret_owner",        "Inžinier",              "Kúp si prvú turretu.", 1)
	_add("survivor_1m",         "Ešte dýcham",           "Vydrž nažive 1 minútu kým ťa goblin naháňa.", 60)
	_add("survivor_5m",         "Prežijúci",             "Vydrž nažive 5 minút medzi goblinmi.", 300)
	_add("one_week",            "Týždeň v klietke",      "Prežiješ 7 dní v hre.", 7)
	_add("touch_grass",         "Touch Grass",           "Opusť izbu prvýkrát.", 1)
	_add("broke",               "Bankrot",               "Minieš všetky peniaze.", 1, true)

func _add(id: String, title: String, description: String, target: int = 1, hidden: bool = false) -> void:
	if achievements.has(id):
		return
	var a := Achievement.new()
	a.id = id
	a.title = title
	a.description = description
	a.target_progress = target
	a.hidden = hidden
	achievements[id] = a

# ------------------------------------ PUBLIC API ------------------------------------

func unlock(id: String) -> void:
	var a : Achievement = achievements.get(id)
	if a == null:
		push_warning("Achievement '%s' neexistuje." % id)
		return
	if a.unlocked:
		return
	a.unlocked = true
	a.current_progress = a.target_progress
	achievement_unlocked.emit(a)
	_save()

func add_progress(id: String, amount: int = 1) -> void:
	var a : Achievement = achievements.get(id)
	if a == null:
		push_warning("Achievement '%s' neexistuje." % id)
		return
	if a.unlocked:
		return
	a.current_progress = min(a.current_progress + amount, a.target_progress)
	if a.current_progress >= a.target_progress:
		a.unlocked = true
		achievement_unlocked.emit(a)
	else:
		achievement_progress.emit(a)
	_save()

func set_progress(id: String, value: int) -> void:
	var a : Achievement = achievements.get(id)
	if a == null or a.unlocked: return
	a.current_progress = clamp(value, 0, a.target_progress)
	if a.current_progress >= a.target_progress:
		a.unlocked = true
		achievement_unlocked.emit(a)
	else:
		achievement_progress.emit(a)
	_save()

func get_achievement(id: String) -> Achievement:
	return achievements.get(id)

func all() -> Array:
	return achievements.values()

func unlocked_count() -> int:
	var n := 0
	for a in achievements.values():
		if a.unlocked: n += 1
	return n

# ------------------------------------ PERSISTENCE ------------------------------------

func _save() -> void:
	var cfg := ConfigFile.new()
	for id in achievements.keys():
		var a : Achievement = achievements[id]
		cfg.set_value(id, "unlocked", a.unlocked)
		cfg.set_value(id, "progress", a.current_progress)
	DirAccess.make_dir_recursive_absolute("user://Data")
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("AchievementManager: save zlyhal (%s)" % err)

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for id in achievements.keys():
		var a : Achievement = achievements[id]
		a.unlocked = cfg.get_value(id, "unlocked", false)
		a.current_progress = cfg.get_value(id, "progress", 0)

# ------------------------------------ POPUP ------------------------------------

func _setup_popup_layer() -> void:
	_popup_layer = CanvasLayer.new()
	_popup_layer.layer = 100
	add_child(_popup_layer)

func _on_unlocked(ach: Achievement) -> void:
	if POPUP_SCENE == null or _popup_layer == null:
		print("[ACHIEVEMENT UNLOCKED] %s — %s" % [ach.title, ach.description])
		return
	var p := POPUP_SCENE.instantiate()
	_popup_layer.add_child(p)
	if p.has_method("show_achievement"):
		p.show_achievement(ach)
