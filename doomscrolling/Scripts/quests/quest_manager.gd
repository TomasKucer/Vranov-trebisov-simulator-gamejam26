extends Node

# ------------------------------------ USAGE ------------------------------------

## AUTOLOAD. Drží zoznam všetkých questov, ktoré sa odomýkajú podľa
## Day-by-day naratívu (pozri walkthrough). Ostatné systémy volajú:
##
##   QuestManager.add_progress("quest_id", amount=1)
##   QuestManager.complete("quest_id")
##   QuestManager.get_active_quests() -> Array[Dictionary]
##
## Quest = Dictionary:
##   {id, title, description, target, current, completed, reward_dc, next}

# ------------------------------------ SIGNALS ------------------------------------

signal quest_started(q: Dictionary)
signal quest_progress(q: Dictionary)
signal quest_completed(q: Dictionary)

# ------------------------------------ VARS ------------------------------------

var quests : Dictionary = {}      # id -> Dictionary
var active_ids : Array = []       # poradie aktívnych

# ------------------------------------ LIFECYCLE ------------------------------------

func _ready() -> void:
	_register_all()
	GameState.world_loaded.connect(_on_world_loaded)
	GameState.new_game_started.connect(_on_new_game_started)
	GameState.player_awoke.connect(_on_player_awoke)
	GameState.level_changed.connect(_on_level_changed)

## world_loaded sa emituje aj pri level switch — tu chceme LEN re-hookovať
## money_earned signál na aktuálneho hráča, BEZ resetu questov.
func _on_world_loaded() -> void:
	await get_tree().process_frame
	var player = get_tree().get_first_node_in_group("player")
	if player and player.stats:
		if not player.stats.money_earned.is_connected(_on_money_earned):
			player.stats.money_earned.connect(_on_money_earned)

## new_game_started sa emituje IBA pri skutočne novej hre z menu.
## Tu resetujeme všetky questy a štartujeme tutorial.
func _on_new_game_started() -> void:
	for id in quests.keys():
		quests[id].current = 0
		quests[id].completed = false
	active_ids.clear()
	_start("tutorial_move")

# ------------------------------------ REGISTRATION ------------------------------------

func _register_all() -> void:
	# ---------- DAY 1 — Tutorial ----------
	_add({
		"id": "tutorial_move",
		"title": "Postav sa",
		"description": "Pohni sa pomocou WASD.",
		"target": 1, "reward_dc": 0.0,
		"next": "tutorial_phone"
	})
	_add({
		"id": "tutorial_phone",
		"title": "Otvor telefón",
		"description": "Stlač TAB na otvorenie telefónu.",
		"target": 1, "reward_dc": 0.0,
		"next": "tutorial_apps"
	})
	_add({
		"id": "tutorial_apps",
		"title": "Otvor Apps",
		"description": "Klikni na ikonu Apps v telefóne.",
		"target": 1, "reward_dc": 0.0,
		"next": "tutorial_buy_fb"
	})
	_add({
		"id": "tutorial_buy_fb",
		"title": "Kúp FakeBook",
		"description": "Investuj do prvej social siete.",
		"target": 1, "reward_dc": 0.5,
		"next": "tutorial_watch"
	})
	_add({
		"id": "tutorial_watch",
		"title": "Pozri 5 videí",
		"description": "Scrolluj kolieskom myši v otvorenej appke.",
		"target": 5, "reward_dc": 0.3,
		"next": "tutorial_sleep"
	})
	_add({
		"id": "tutorial_sleep",
		"title": "Choď spať",
		"description": "Stlač Z pre spánok. Preskočíš na nasledujúce ráno.",
		"target": 1, "reward_dc": 0.0,
		"next": "day2_earn"
	})

	# ---------- DAY 2 ----------
	_add({
		"id": "day2_earn",
		"title": "Zarob 1 DC",
		"description": "Algoritmus sa prebúdza. Potrebuješ peniaze na obranu.",
		"target": 100, "reward_dc": 0.0,    # 100 = 1.00 DC v centoch
		"display_money": true,
		"next": "day2_buy_turret"
	})
	_add({
		"id": "day2_buy_turret",
		"title": "Postav turretu",
		"description": "Otvor Obrana v telefóne a kúp turretu.",
		"target": 1, "reward_dc": 0.0,
		"next": "day2_survive"
	})
	_add({
		"id": "day2_survive",
		"title": "Preži noc",
		"description": "Vydrž do rána. Stlač Z keď chceš ísť spať.",
		"target": 1, "reward_dc": 1.0,
		"next": "day3_two_turrets"
	})

	# ---------- DAY 3 ----------
	_add({
		"id": "day3_two_turrets",
		"title": "Postav 2. turretu",
		"description": "Jedna nestačí. Algoritmus tlačí.",
		"target": 1, "reward_dc": 0.0,
		"next": "day3_kill"
	})
	_add({
		"id": "day3_kill",
		"title": "Zabi 3 goblinov",
		"description": "Doomscroll-prejavy musia padnúť.",
		"target": 3, "reward_dc": 0.5,
		"next": "day3_survive"
	})
	_add({
		"id": "day3_survive",
		"title": "Preži tretiu noc",
		"description": "Tri goblini ťa hľadajú. Stlač Z na spánok.",
		"target": 1, "reward_dc": 1.5,
		"next": "day4_endure"
	})

	# ---------- DAY 4 — Posledný deň v Level 1 ----------
	_add({
		"id": "day4_endure",
		"title": "Posledný deň v izbe",
		"description": "Algoritmus zosilnel. Stlač Z keď si pripravený opustiť izbu.",
		"target": 1, "reward_dc": 0.0,
		"next": "day5_arrival"
	})

	# ---------- DAY 5 — Level 2 entry ----------
	_add({
		"id": "day5_arrival",
		"title": "Prebudenie inde",
		"description": "Niečo sa stalo. Si v inom priestore. Zorientuj sa.",
		"target": 1, "reward_dc": 0.5,
		"next": "day5_survive"
	})
	_add({
		"id": "day5_survive",
		"title": "Preži 5. noc v zóne 2",
		"description": "Algoritmus ťa našiel aj tu. Stlač Z na spánok.",
		"target": 1, "reward_dc": 1.5,
		"next": "day6_kill5"
	})

	# ---------- DAY 6 — Resistance ----------
	_add({
		"id": "day6_kill5",
		"title": "Zničiť 5 prejavov",
		"description": "Goblini si tu robia vlastnú armádu. Zlikviduj 5 z nich.",
		"target": 5, "reward_dc": 1.0,
		"next": "day6_survive"
	})
	_add({
		"id": "day6_survive",
		"title": "Posledná noc",
		"description": "Predposledná. Vydrž do rána. Stlač Z keď si pripravený.",
		"target": 1, "reward_dc": 2.0,
		"next": "day7_escape"
	})

	# ---------- DAY 7 — Escape ----------
	_add({
		"id": "day7_escape",
		"title": "Únikový bod",
		"description": "Si na konci. Posledný spánok ťa odpojí natrvalo.",
		"target": 1, "reward_dc": 0.0,
		"next": ""
	})

func _add(data: Dictionary) -> void:
	# Zadefaultni chýbajúce polia
	if not data.has("current"): data["current"] = 0
	if not data.has("completed"): data["completed"] = false
	if not data.has("reward_dc"): data["reward_dc"] = 0.0
	if not data.has("next"): data["next"] = ""
	quests[data.id] = data

# ------------------------------------ PUBLIC API ------------------------------------

func add_progress(id: String, amount: int = 1) -> void:
	var q = quests.get(id)
	if q == null or q.completed: return
	if not (id in active_ids): return       # neaktívne questy ignorujú progress
	q.current += amount
	if q.current >= q.target:
		_complete(q)
	else:
		quest_progress.emit(q)

func complete(id: String) -> void:
	var q = quests.get(id)
	if q == null or q.completed: return
	q.current = q.target
	_complete(q)

func get_active_quests() -> Array:
	var out : Array = []
	for id in active_ids:
		var q = quests.get(id)
		if q and not q.completed:
			out.append(q)
	return out

func is_active(id: String) -> bool:
	return id in active_ids and not quests.get(id, {}).get("completed", false)

# ------------------------------------ INTERNAL ------------------------------------

func _start(id: String) -> void:
	var q = quests.get(id)
	if q == null or q.completed: return
	if id in active_ids: return
	active_ids.append(id)
	quest_started.emit(q)

func _complete(q: Dictionary) -> void:
	q.completed = true
	if q.current < q.target:
		q.current = q.target
	if q.reward_dc > 0.0:
		_pay_reward(q.reward_dc)
	quest_completed.emit(q)
	if active_ids.has(q.id):
		active_ids.erase(q.id)
	if q.next != "":
		_start(q.next)

func _pay_reward(amount: float) -> void:
	var player = get_tree().get_first_node_in_group("player")
	if player and player.stats:
		player.stats.earn_money(amount, 1.0)

# ------------------------------------ EVENT HANDLERS ------------------------------------

func _on_money_earned(_amount: float, total: float) -> void:
	# Money questy: target je v centoch, current = floor(total * 100)
	for id in active_ids.duplicate():
		var q = quests.get(id)
		if q == null: continue
		if id == "day2_earn":
			q.current = int(total * 100)
			if q.current >= q.target:
				_complete(q)
			else:
				quest_progress.emit(q)

func _on_player_awoke(day: int) -> void:
	# Dokončenie "preži noc" / "preži deň" pri prebudení
	if day >= 2 and is_active("tutorial_sleep"):
		complete("tutorial_sleep")
	if day >= 3 and is_active("day2_survive"):
		complete("day2_survive")
	if day >= 4 and is_active("day3_survive"):
		complete("day3_survive")
	# Level 1 → Level 2 transition (day 5 wake)
	if day >= 5 and is_active("day4_endure"):
		complete("day4_endure")
	# Level 2 progression
	if day >= 6 and is_active("day5_survive"):
		complete("day5_survive")
	if day >= 7 and is_active("day6_survive"):
		complete("day6_survive")
	# day7_escape win screen sa rieši v player_hud._on_player_awoke

func _on_level_changed(new_level: int) -> void:
	# Príchod do Level 2 → dokonči arrival quest
	if new_level >= 2 and is_active("day5_arrival"):
		complete("day5_arrival")
