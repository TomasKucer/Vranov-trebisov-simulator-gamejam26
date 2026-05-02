extends Control

# ------------------------------------ ONREADY ------------------------------------

@onready var player : CharacterBody3D = $".."
@onready var game_menu: Control = $GameMenu
@onready var pause_menu: Control = $GameMenu/PauseMenu

@onready var phone: Control = $Phone
@onready var phone_case: Panel = $Phone/PhoneCase

# Display
@onready var phone_display: Panel = $Phone/PhoneCase/PhoneDisplay
@onready var timer: RichTextLabel = $Phone/PhoneCase/PhoneDisplay/Timer

# Apps
@onready var apps: Panel = $Phone/PhoneCase/Apps
@onready var phones: Panel = $Phone/PhoneCase/Phones
@onready var crypto: Panel = $Phone/PhoneCase/Crypto
@onready var vallet_info: RichTextLabel = $Phone/PhoneCase/Crypto/ValletInfo

# Internet upgrade UI
@onready var internet_purchase_btn: Button = get_node_or_null("Phone/PhoneCase/Phones/Internet/Purchase")
@onready var internet_price_label: Label = get_node_or_null("Phone/PhoneCase/Phones/Internet/Price")
@onready var internet_name_label: Label = get_node_or_null("Phone/PhoneCase/Phones/Internet/Name")

# Socials
@onready var fake_book: Panel = $Phone/PhoneCase/FakeBook
@onready var youtube_longs: Panel = $Phone/PhoneCase/YoutubeLongs
@onready var instant_gram: Panel = $Phone/PhoneCase/InstantGram
@onready var tik_tak: Panel = $Phone/PhoneCase/TikTak

# Prices
@onready var price_fb: Label = $Phone/PhoneCase/Apps/FB/PriceFB
@onready var price_yt: Label = $Phone/PhoneCase/Apps/YT/PriceYT
@onready var price_ig: Label = $Phone/PhoneCase/Apps/IG/PriceIG
@onready var price_tt: Label = $Phone/PhoneCase/Apps/TT/PriceTT

@onready var purchase_fb: Button = $Phone/PhoneCase/Apps/FB/PurchaseFB
@onready var purchase_yt: Button = $Phone/PhoneCase/Apps/YT/PurchaseYT
@onready var purchase_ig: Button = $Phone/PhoneCase/Apps/IG/PurchaseIG
@onready var purchase_tt: Button = $Phone/PhoneCase/Apps/TT/PurchaseTT

@onready var locked_fb: Button = $Phone/PhoneCase/PhoneDisplay/LockedFB
@onready var locked_yt: Button = $Phone/PhoneCase/PhoneDisplay/LockedYT
@onready var locked_ig: Button = $Phone/PhoneCase/PhoneDisplay/LockedIG
@onready var locked_tt: Button = $Phone/PhoneCase/PhoneDisplay/LockedTT

# Video Player
@onready var video_container: Control = $Phone/PhoneCase/VideoContainer
@onready var video_current: VideoStreamPlayer = $Phone/PhoneCase/VideoContainer/VideoCurrent
@onready var video_next: VideoStreamPlayer = $Phone/PhoneCase/VideoContainer/VideoNext

# ------------------------------------ VARS / CONST ------------------------------------

# Player settings
var player_stats : PlayerStats
var stop_input : bool = false
var phone_equipped : bool = false
var can_equip : bool = true

# Aktuálne otvorená appka (sleduje SpawnManager kvôli scroll spawn)
var current_app : String = ""

# Better Internet upgrade
const INTERNET_PRICES : Array = [1.0, 2.5, 5.0]   # cena za level 1, 2, 3
const INTERNET_MAX_LEVEL : int = 3
var internet_upgrade_level : int = 0

# Phone settings
var visible_y = 100
var hidden_y : float
var hours : int
var minutes : int

# Video settings
var scrolling_enabled : bool = false
var is_transitioning : bool = false
var videos : Array = []
var current_index : int = 0

# Timing system
var scroll_cooldown : float = 0.5 # Time between scrolls
var load_time : float = 1.0 # Delay before video starts
var can_scroll : bool = true
var is_loading : bool = false

# Watch tracking
var video_start_time : float = 0.0
var video_length : float = 1.0
var base_reward : float = 0.05

# Money settings
var current_multiplier : float = 1.0
var reward_given : bool = false

# ------------------------------------ LIFECYCLE ------------------------------------

func _ready() -> void:
	GameState.world_loaded.connect(_on_world_loaded)
	GameState.player_awoke.connect(_on_player_awoke)
	hidden_y = phone_case.size.y * 2
	video_current.position = Vector2(0, 0)
	video_next.position = Vector2(0, video_container.size.y)
	_setup_damage_overlay()
	_setup_healthbar()
	_setup_money_banner()
	_setup_quest_indicator()
	_setup_turret_shop()
	_setup_quests_panel()
	_setup_win_screen()
	_setup_turret_relocate_hint()
	unequip()

func _process(_delta: float) -> void:
	hours = int(GameState.time_of_day)
	minutes = int((GameState.time_of_day - hours) * 60)
	timer.text = "%02d:%02d" % [hours, minutes]
	vallet_info.text = "[b]Vallet: %.3f Doom Coins[/b]\nEarnings: 0.05 DC per Full video" % player_stats.money
	_process_healthbar_pulse(_delta)
	_refresh_turret_button()
	_refresh_internet_ui()
	_refresh_money_banner()
	_process_turret_aim_detection()

func _unhandled_input(event: InputEvent) -> void:
	if stop_input: return
	# Turret relocation — key 3 alebo physical 3
	var is_relocate_key : bool = event.is_action_pressed("relocate_turret")
	if not is_relocate_key and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_3 or event.keycode == KEY_3:
			is_relocate_key = true
	if is_relocate_key:
		if turret_relocate_debug:
			print("[Relocate] pressed. aimed=%s  phone_equipped=%s  is_placing=%s" % [str(_aimed_turret), phone_equipped, TurretManager.is_placing()])
		if _aimed_turret and not phone_equipped and not TurretManager.is_placing():
			var ok : bool = TurretManager.start_relocation(_aimed_turret, player)
			if turret_relocate_debug:
				print("[Relocate] start_relocation returned: %s" % ok)
			_aimed_turret = null
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("pause"):
		game_menu.mouse_filter = Control.MOUSE_FILTER_STOP
		pause_menu.show()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().paused = true
	if Input.is_action_just_pressed("phone"):
		if not can_equip: return
		can_equip = false
		phone_equipped = !phone_equipped
		if phone_equipped:
			equip()
		else:
			unequip()
	if event is InputEventMouseButton:
		if not scrolling_enabled or is_transitioning or not can_scroll:
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			next_video()

# ------------------------------------ FUNCTIONS ------------------------------------

func _on_world_loaded() -> void:
	player_stats = player.stats
	if player_stats:
		if not player_stats.took_damage.is_connected(_on_player_damaged):
			player_stats.took_damage.connect(_on_player_damaged)
		if not player_stats.died.is_connected(_on_player_died):
			player_stats.died.connect(_on_player_died)
		if not player_stats.health_changed.is_connected(_on_health_changed):
			player_stats.health_changed.connect(_on_health_changed)
		_refresh_healthbar()
	# Refresh quest indicator po načítaní sveta (aj pre load-game path)
	call_deferred("_refresh_quest_indicator")
	call_deferred("_refresh_internet_ui")
	call_deferred("_update_app_locks")
	# Napojenie na level zmenu, aby sa apps znova zamkli/odomkli
	if not GameState.level_changed.is_connected(_on_level_changed):
		GameState.level_changed.connect(_on_level_changed)
	if GameState.fb: buy_app("FB", 0.0)
	if GameState.yt: buy_app("YT", 0.0)
	if GameState.ig: buy_app("IG", 0.0)
	if GameState.tt: buy_app("TT", 0.0)

# ------------------------------------ DAMAGE FEEDBACK ------------------------------------

var damage_overlay : ColorRect

func _setup_damage_overlay() -> void:
	damage_overlay = ColorRect.new()
	damage_overlay.name = "DamageOverlay"
	damage_overlay.color = Color(0.85, 0.05, 0.05, 0.0)
	damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_overlay.z_index = 100
	add_child(damage_overlay)

func _on_player_damaged(_amount: float) -> void:
	if player and player.has_node("Head/Denied"):
		player.denied.play()
	_flash_damage()

func _flash_damage() -> void:
	if damage_overlay == null: return
	var tween := create_tween()
	damage_overlay.color = Color(1.0, 0.15, 0.15, 0.65)
	tween.tween_property(damage_overlay, "color:a", 0.0, 0.3)

# ------------------------------------ HEALTHBAR ------------------------------------

var health_container : Control
var health_panel : PanelContainer
var health_bar : ProgressBar
var health_label : Label
var _low_hp_pulse_t : float = 0.0

const HP_COLOR_HIGH := Color(0.4, 1.0, 0.45)    # bright green
const HP_COLOR_MID  := Color(1.0, 0.85, 0.2)    # bright yellow
const HP_COLOR_LOW  := Color(1.0, 0.2, 0.25)    # bright red# red

func _setup_healthbar() -> void:
	health_container = Control.new()
	health_container.name = "Healthbar"
	health_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_container.anchor_left = 0.0
	health_container.anchor_top = 1.0
	health_container.anchor_right = 0.0
	health_container.anchor_bottom = 1.0
	health_container.offset_left = 20.0
	health_container.offset_top = -76.0
	health_container.offset_right = 280.0
	health_container.offset_bottom = -20.0
	add_child(health_container)

	health_panel = PanelContainer.new()
	health_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	health_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.12, 0.11, 0.15, 0.95)
	bg.border_width_left = 3
	bg.border_width_top = 3
	bg.border_width_right = 3
	bg.border_width_bottom = 3
	bg.border_color = Color(0.85, 0.85, 0.9, 1.0)
	bg.corner_radius_top_left = 0
	bg.corner_radius_top_right = 0
	bg.corner_radius_bottom_right = 0
	bg.corner_radius_bottom_left = 0
	bg.content_margin_left = 10
	bg.content_margin_top = 8
	bg.content_margin_right = 10
	bg.content_margin_bottom = 8
	health_panel.add_theme_stylebox_override("panel", bg)
	health_container.add_child(health_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_panel.add_child(vbox)

	health_label = Label.new()
	health_label.text = "HP 100/100"
	health_label.add_theme_font_size_override("font_size", 16)
	health_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	vbox.add_child(health_label)

	health_bar = ProgressBar.new()
	health_bar.min_value = 0.0
	health_bar.max_value = 100.0
	health_bar.value = 100.0
	health_bar.show_percentage = false
	health_bar.custom_minimum_size = Vector2(0, 16)
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_healthbar_styles(HP_COLOR_HIGH)
	vbox.add_child(health_bar)

func _apply_healthbar_styles(fill_color: Color) -> void:
	if health_bar == null: return
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.2, 0.18, 0.22, 1.0)
	bar_bg.corner_radius_top_left = 0
	bar_bg.corner_radius_top_right = 0
	bar_bg.corner_radius_bottom_right = 0
	bar_bg.corner_radius_bottom_left = 0

	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = fill_color
	bar_fill.corner_radius_top_left = 0
	bar_fill.corner_radius_top_right = 0
	bar_fill.corner_radius_bottom_right = 0
	bar_fill.corner_radius_bottom_left = 0

	health_bar.add_theme_stylebox_override("background", bar_bg)
	health_bar.add_theme_stylebox_override("fill", bar_fill)
	
func _on_health_changed(current_health: float) -> void:
	_refresh_healthbar(current_health)

func _refresh_healthbar(current_health: float = -1.0) -> void:
	if health_bar == null or player_stats == null: return
	var hp : float = current_health if current_health >= 0.0 else player_stats.current_health
	var max_hp : float = maxf(1.0, player_stats.max_health)
	health_bar.max_value = max_hp
	health_bar.value = hp
	if health_label:
		health_label.text = "HP %d / %d" % [int(round(hp)), int(round(max_hp))]

	var pct : float = hp / max_hp
	var col : Color
	if pct > 0.6:
		col = HP_COLOR_HIGH
	elif pct > 0.3:
		col = HP_COLOR_MID
	else:
		col = HP_COLOR_LOW
	_apply_healthbar_styles(col)

func _process_healthbar_pulse(delta: float) -> void:
	# Subtle pulse when HP is low
	if health_container == null or player_stats == null: return
	var pct : float = player_stats.current_health / maxf(1.0, player_stats.max_health)
	if pct <= 0.3 and player_stats.current_health > 0.0:
		_low_hp_pulse_t += delta * 6.0
		var s : float = 1.0 + sin(_low_hp_pulse_t) * 0.04
		health_container.scale = Vector2(s, s)
		health_container.pivot_offset = health_container.size * 0.5
	else:
		_low_hp_pulse_t = 0.0
		if health_container.scale != Vector2.ONE:
			health_container.scale = Vector2.ONE

# ------------------------------------ OBRANA (TURRET SHOP) ------------------------------------

var obrana_panel : Panel
var obrana_open_button : Button
var turret_shop_button : Button
var turret2_shop_button : Button
var turret_shop_status : Label

func _setup_turret_shop() -> void:
	if phone_case == null or phone_display == null: return

	var app_theme = load("res://Materials/Themes/Phone_App_Theme.tres")

	# 1) Nový panel "Obrana" — súrodenec s Apps / Phones / Crypto vnútri PhoneCase
	obrana_panel = Panel.new()
	obrana_panel.name = "Obrana"
	obrana_panel.offset_left = 7.0
	obrana_panel.offset_top = 7.0
	obrana_panel.offset_right = 293.0
	obrana_panel.offset_bottom = 443.0
	if app_theme: obrana_panel.theme = app_theme
	obrana_panel.hide()
	phone_case.add_child(obrana_panel)

	var content := VBoxContainer.new()
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 16.0
	content.offset_top = 16.0
	content.offset_right = -16.0
	content.offset_bottom = -16.0
	content.add_theme_constant_override("separation", 10)
	obrana_panel.add_child(content)

	var title := Label.new()
	title.text = "OBRANA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.3))
	content.add_child(title)

	var desc := Label.new()
	desc.text = "Automatická turreta, ktorá sama strieľa po goblinoch v izbe."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(desc)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 14)
	content.add_child(spacer)

	# Shop karta pre turretu
	var card := PanelContainer.new()
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.1, 0.12, 0.15, 0.9)
	card_style.border_width_left = 2
	card_style.border_width_top = 2
	card_style.border_width_right = 2
	card_style.border_width_bottom = 2
	card_style.border_color = Color(0.98, 0.55, 0.2, 0.9)
	card_style.corner_radius_top_left = 8
	card_style.corner_radius_top_right = 8
	card_style.corner_radius_bottom_right = 8
	card_style.corner_radius_bottom_left = 8
	card_style.content_margin_left = 14
	card_style.content_margin_top = 12
	card_style.content_margin_right = 14
	card_style.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", card_style)
	content.add_child(card)

	var card_vbox := VBoxContainer.new()
	card_vbox.add_theme_constant_override("separation", 8)
	card.add_child(card_vbox)

	var card_title := Label.new()
	card_title.text = "Auto-Turret MK-I"
	card_title.add_theme_font_size_override("font_size", 16)
	card_title.add_theme_color_override("font_color", Color(1, 0.7, 0.25))
	card_vbox.add_child(card_title)

	var stats_label := Label.new()
	stats_label.text = "Damage: 15   |   Rate: 1.2/s   |   Dosah: 18m"
	stats_label.add_theme_font_size_override("font_size", 11)
	stats_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
	card_vbox.add_child(stats_label)

	turret_shop_button = Button.new()
	turret_shop_button.text = "Kúpiť turretu"
	turret_shop_button.custom_minimum_size = Vector2(0, 46)
	turret_shop_button.pressed.connect(buy_turret)
	card_vbox.add_child(turret_shop_button)

	# --- Turret2 karta (drahšia, silnejšia) ---
	var card2 := PanelContainer.new()
	var card2_style := StyleBoxFlat.new()
	card2_style.bg_color = Color(0.08, 0.1, 0.15, 0.9)
	card2_style.border_width_left = 2
	card2_style.border_width_top = 2
	card2_style.border_width_right = 2
	card2_style.border_width_bottom = 2
	card2_style.border_color = Color(0.35, 0.75, 1.0, 0.9)
	card2_style.corner_radius_top_left = 8
	card2_style.corner_radius_top_right = 8
	card2_style.corner_radius_bottom_right = 8
	card2_style.corner_radius_bottom_left = 8
	card2_style.content_margin_left = 14
	card2_style.content_margin_top = 12
	card2_style.content_margin_right = 14
	card2_style.content_margin_bottom = 12
	card2.add_theme_stylebox_override("panel", card2_style)
	content.add_child(card2)

	var card2_vbox := VBoxContainer.new()
	card2_vbox.add_theme_constant_override("separation", 8)
	card2.add_child(card2_vbox)

	var card2_title := Label.new()
	card2_title.text = "Plasma Turret MK-II"
	card2_title.add_theme_font_size_override("font_size", 16)
	card2_title.add_theme_color_override("font_color", Color(0.45, 0.85, 1.0))
	card2_vbox.add_child(card2_title)

	var stats2_label := Label.new()
	stats2_label.text = "Damage: 28   |   Rate: 1.6/s   |   Dosah: 22m"
	stats2_label.add_theme_font_size_override("font_size", 11)
	stats2_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
	card2_vbox.add_child(stats2_label)

	turret2_shop_button = Button.new()
	turret2_shop_button.text = "Kúpiť turretu MK-II"
	turret2_shop_button.custom_minimum_size = Vector2(0, 46)
	turret2_shop_button.pressed.connect(buy_turret2)
	card2_vbox.add_child(turret2_shop_button)

	turret_shop_status = Label.new()
	turret_shop_status.text = ""
	turret_shop_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turret_shop_status.add_theme_font_size_override("font_size", 11)
	turret_shop_status.add_theme_color_override("font_color", Color(0.85, 0.85, 0.95))
	turret_shop_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(turret_shop_status)

	# Roztiahne priestor tak, aby späť tlačidlo išlo dolu
	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(bottom_spacer)

	var back_btn := Button.new()
	back_btn.text = "← Späť"
	back_btn.custom_minimum_size = Vector2(0, 36)
	back_btn.pressed.connect(func(): _on_app_closed("OBRANA"))
	content.add_child(back_btn)

	# 2) Tlačidlo "Obrana" na phone_display — otvára Obrana panel
	obrana_open_button = Button.new()
	obrana_open_button.name = "ObranaOpen"
	obrana_open_button.text = "Obrana"
	obrana_open_button.position = Vector2(106, 346)
	obrana_open_button.size = Vector2(74, 74)
	obrana_open_button.pressed.connect(func(): _on_app_opened("OBRANA"))
	phone_display.add_child(obrana_open_button)

	_setup_placement_hint()

	# Napojenie signálov z TurretManager-a
	TurretManager.turret_bought.connect(_on_turret_bought)
	TurretManager.turret_purchase_failed.connect(_on_turret_purchase_failed)
	TurretManager.placement_started.connect(_on_placement_started)
	TurretManager.placement_ended.connect(_on_placement_ended)

func buy_turret() -> void:
	_buy_turret_type("turret1")

func buy_turret2() -> void:
	_buy_turret_type("turret2")

func _buy_turret_type(type: String) -> void:
	if player_stats == null:
		if turret_shop_status: turret_shop_status.text = "Hra ešte nie je načítaná."
		return
	if not TurretManager.can_afford(player_stats, type):
		play_audio("denied")
		if turret_shop_status: turret_shop_status.text = "Nemáš dosť Doom Coins."
		return
	if TurretManager.remaining_capacity() <= 0:
		play_audio("denied")
		if turret_shop_status: turret_shop_status.text = "Maximálny počet turret dosiahnutý."
		return

	# Zatvor telefón a začni placement po dobehnutí animácie
	if phone_equipped:
		unequip()
	await get_tree().create_timer(0.35).timeout
	TurretManager.buy_and_place(player, player_stats, type)

func _on_turret_bought(_turret: Node3D) -> void:
	play_audio("accepted")
	if turret_shop_status:
		turret_shop_status.text = "Turreta rozmiestnená."
	_refresh_turret_button()
	# Quest hooks
	var qm = get_node_or_null("/root/QuestManager")
	if qm:
		qm.add_progress("day2_buy_turret", 1)
		qm.add_progress("day3_two_turrets", 1)

func _on_turret_purchase_failed(reason: String) -> void:
	play_audio("denied")
	if turret_shop_status:
		turret_shop_status.text = reason
	_refresh_turret_button()

func _refresh_turret_button() -> void:
	if turret_shop_button == null: return
	var capacity : int = TurretManager.remaining_capacity()
	var is_placing : bool = TurretManager.is_placing()

	var affordable1 : bool = TurretManager.can_afford(player_stats, "turret1")
	turret_shop_button.disabled = (capacity <= 0) or (not affordable1) or is_placing
	turret_shop_button.text = "Kúpiť MK-I (%.2f DC)   |   Sloty: %d" % [TurretManager.turret_cost, capacity]

	if turret2_shop_button:
		var affordable2 : bool = TurretManager.can_afford(player_stats, "turret2")
		turret2_shop_button.disabled = (capacity <= 0) or (not affordable2) or is_placing
		turret2_shop_button.text = "Kúpiť MK-II (%.2f DC)" % TurretManager.turret2_cost

# ------------------------------------ PLACEMENT HUD HINT ------------------------------------

var placement_hint : Label

func _setup_placement_hint() -> void:
	placement_hint = Label.new()
	placement_hint.name = "PlacementHint"
	placement_hint.text = "LMB: Umiestniť    |    RMB / Esc: Zrušiť"
	placement_hint.add_theme_font_size_override("font_size", 18)
	placement_hint.add_theme_color_override("font_color", Color(0.98, 0.85, 0.25))
	placement_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	placement_hint.add_theme_constant_override("outline_size", 4)
	placement_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	placement_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	placement_hint.anchor_left = 0.5
	placement_hint.anchor_right = 0.5
	placement_hint.anchor_top = 1.0
	placement_hint.anchor_bottom = 1.0
	placement_hint.offset_left = -240
	placement_hint.offset_right = 240
	placement_hint.offset_top = -140
	placement_hint.offset_bottom = -110
	placement_hint.hide()
	add_child(placement_hint)

func _on_placement_started() -> void:
	if placement_hint: placement_hint.show()

func _on_placement_ended(_placed: bool) -> void:
	if placement_hint: placement_hint.hide()

func _on_player_died() -> void:
	# For now: fade screen to black and return to the menu (save is handled by quit_to_menu path)
	stop_input = true
	if phone_equipped:
		unequip()
	var tween := create_tween()
	damage_overlay.color = Color(0.0, 0.0, 0.0, 0.0)
	tween.tween_property(damage_overlay, "color", Color(0.0, 0.0, 0.0, 1.0), 1.2)
	await tween.finished
	await get_tree().create_timer(0.5).timeout
	GameState.quit_game.emit()

func play_audio(type: String) -> void:
	match type:
		"denied":
			player.denied.play()
		"accepted":
			player.accepted.play()

# Phone
func equip() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	phone.show()
	var tween = create_tween()
	tween.tween_property(phone_case, "position:y", visible_y, 0.25)
	await get_tree().create_timer(0.3).timeout
	can_equip = true
	if video_container.visible:
		video_current.paused = false
	# Quest hook: tutorial_phone
	if Engine.has_singleton("QuestManager") or get_node_or_null("/root/QuestManager") != null:
		get_node("/root/QuestManager").add_progress("tutorial_phone", 1)

func unequip() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var tween = create_tween()
	tween.tween_property(phone_case, "position:y", hidden_y, 0.25)
	await get_tree().create_timer(0.3).timeout
	phone.hide()
	can_equip = true
	if video_container.visible:
		video_current.paused = true

func _on_app_opened(app_name: String) -> void:
	current_app = app_name
	# Quest hooks
	var qm = get_node_or_null("/root/QuestManager")
	if qm:
		if app_name == "APPS":
			qm.add_progress("tutorial_apps", 1)
	phone_display.hide()
	match app_name:
		"APPS":
			apps.show()
		"PHONES":
			phones.show()
		"CRYPTO":
			crypto.show()
		"OBRANA":
			if obrana_panel:
				obrana_panel.show()
				_refresh_turret_button()
		"ULOHY":
			if quests_panel:
				quests_panel.show()
				_refresh_quest_list()
		"FB":
			fake_book.show()
			current_multiplier = 1.0
			load_videos(app_name)
			video_container.show()
			scrolling_enabled = true
			play_video(randi() % videos.size())
		"YT":
			youtube_longs.show()
			current_multiplier = 1.5
			load_videos(app_name)
			video_container.show()
			scrolling_enabled = true
			play_video(randi() % videos.size())
		"IG":
			instant_gram.show()
			current_multiplier = 2.0
			load_videos(app_name)
			video_container.show()
			scrolling_enabled = true
			play_video(randi() % videos.size())
		"TT":
			tik_tak.show()
			current_multiplier = 2.5
			load_videos(app_name)
			video_container.show()
			scrolling_enabled = true
			play_video(randi() % videos.size())

func _on_app_closed(app_name: String) -> void:
	if current_app == app_name:
		current_app = ""
	video_container.hide()
	phone_display.show()
	match app_name:
		"APPS":
			apps.hide()
		"PHONES":
			phones.hide()
		"CRYPTO":
			crypto.hide()
		"OBRANA":
			if obrana_panel: obrana_panel.hide()
		"ULOHY":
			if quests_panel: quests_panel.hide()
		"FB":
			fake_book.hide()
		"YT":
			youtube_longs.hide()
		"IG":
			instant_gram.hide()
		"TT":
			tik_tak.hide()
	scrolling_enabled = false
	video_current.stop()

# Video system — auto-scan .ogv súborov z priečinka per appka.
# Drop .ogv súbor do res://Data/videos/{fb|yt|ig|tt}/ a automaticky sa načíta.
const VIDEO_BASE_PATH : String = "res://Data/videos/"
const DEFAULT_VIDEO_LENGTH : float = 5.5

func load_videos(app_name: String) -> void:
	videos = []
	var folder_map : Dictionary = {
		"FB": "fb",
		"YT": "yt",
		"IG": "ig",
		"TT": "tt"
	}
	if not folder_map.has(app_name):
		return
	var folder : String = VIDEO_BASE_PATH + folder_map[app_name]
	videos = _scan_video_folder(folder)
	if videos.is_empty():
		push_warning("Žiadne .ogv videá v %s. Pridaj nejaké do tohto priečinka." % folder)

func _scan_video_folder(path: String) -> Array:
	var out : Array = []
	var dir : DirAccess = DirAccess.open(path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var fname : String = dir.get_next()
	while fname != "":
		if not dir.current_is_dir():
			var lower : String = fname.to_lower()
			# .ogv ale nie .tmp.ogv (leftover od re-encode)
			if lower.ends_with(".ogv") and not lower.ends_with(".tmp.ogv"):
				var full_path : String = path.path_join(fname)
				# Preload — VideoStream raz v pamäti, pri play robíme duplicate(true)
				# aby každý player mal vlastný stav (žiadny shared-state bug)
				var stream : Resource = load(full_path)
				out.append({
					"path": full_path,
					"length": DEFAULT_VIDEO_LENGTH,
					"stream": stream
				})
		fname = dir.get_next()
	dir.list_dir_end()
	out.sort_custom(func(a, b): return String(a.path) < String(b.path))
	return out

# Helper — vždy vráti FRESH stream (duplicate alebo load fallback)
func _get_video_stream(data: Dictionary) -> Resource:
	if data.has("stream") and data.stream != null:
		return data.stream.duplicate(true)
	return load(data.path)

func play_video(index):
	var data = videos[index]

	video_current.stream = _get_video_stream(data)
	video_current.expand = true
	video_current.play()
	video_current.paused = true

	current_index = index

	_fit_video_to_container(video_current)
	start_video_loading()
	#reward_given = false

# ------------------------------------ VIDEO FIT (aspect-preserving) ------------------------------------

## Po načítaní videa zistí jeho aspect ratio a prispôsobí VideoStreamPlayer
## veľkosti + pozíciu v containeri tak, aby bolo vidno celé video bez distorzie.
## Čierne pásy hore/dole (portrait v landscape kontajneri) alebo vľavo/vpravo
## (landscape v portrait) sú akceptovateľný letterbox.
func _fit_video_to_container(vp: VideoStreamPlayer) -> void:
	if vp == null or video_container == null: return
	# Čakanie na prvú dekódovanú snímku (video_texture sa nastaví až po play)
	var attempts : int = 0
	while attempts < 30:
		await get_tree().process_frame
		var tex = vp.get_video_texture()
		if tex != null:
			var sz : Vector2 = tex.get_size()
			if sz.x > 0 and sz.y > 0:
				_apply_video_fit(vp, sz.x / sz.y)
				return
		attempts += 1
	# Fallback — predpokladaj portrait
	_apply_video_fit(vp, 9.0 / 16.0)

func _apply_video_fit(vp: VideoStreamPlayer, aspect: float) -> void:
	var cw : float = video_container.size.x
	var ch : float = video_container.size.y
	var target_w : float
	var target_h : float
	# Contain-fit: pomer container (cw/ch) vs video (aspect)
	if aspect > cw / ch:
		# video je "širšie" ako container → scale na šírku, letterbox hore/dole
		target_w = cw
		target_h = cw / aspect
	else:
		# video je "užšie" → scale na výšku, pillarbox vľavo/vpravo
		target_h = ch
		target_w = ch * aspect
	# Reset anchor aby sme mohli kontrolovať size + position priamo
	vp.anchor_left = 0
	vp.anchor_top = 0
	vp.anchor_right = 0
	vp.anchor_bottom = 0
	vp.size = Vector2(target_w, target_h)
	# Vertikálne vycentrované — ale y budeme manuálne manipulovať pri scroll tween-e
	vp.position = Vector2((cw - target_w) * 0.5, (ch - target_h) * 0.5)
	vp.expand = true

## Minimum čas, ktorý musí video bežať pred tým, ako scroll grant-uje reward.
## Bez tohto by spam-scroll farmil DC bez skutočného pozerania.
const MIN_WATCH_TIME_FOR_REWARD : float = 0.3

func next_video() -> void:
	if videos.is_empty() or is_loading:
		return

	# Quest hook: tutorial_watch
	var qm = get_node_or_null("/root/QuestManager")
	if qm:
		qm.add_progress("tutorial_watch", 1)

	# Reward iba ak video reálne bežalo aspoň MIN_WATCH_TIME_FOR_REWARD
	# (aj ochrana proti scroll-spam exploitu)
	var now : float = Time.get_ticks_msec() / 1000.0
	var watched_so_far : float = now - video_start_time
	if watched_so_far >= MIN_WATCH_TIME_FOR_REWARD:
		reward_for_watch_time()
	else:
		reward_given = true   # ignoruj spam-scroll, žiadne peniaze

	can_scroll = false
	is_transitioning = true
	is_loading = true

	start_scroll_cooldown()

	var next_index = randi() % videos.size()
	var data = videos[next_index]

	# Prepare next video — fresh stream copy (žiadny shared-state)
	video_next.stream = _get_video_stream(data)
	video_next.expand = true
	video_next.play()
	video_next.paused = true

	# Nechaj video_next zistiť aspect a resize — beží paralelne s tween-om
	_fit_video_to_container(video_next)
	# Kým sa aspect ešte nezistí, pozícia sa bude ladiť dynamicky; štart pod containerom
	var ch : float = video_container.size.y
	video_next.position.y = ch

	# Animate instantly
	var tween = create_tween()
	tween.tween_property(video_current, "position:y", -ch, 0.25)
	tween.parallel().tween_property(video_next, "position:y", (ch - video_next.size.y) * 0.5, 0.25)

	await tween.finished

	# Stop old
	video_current.stop()
	video_current.position.y = ch

	# Swap
	var temp = video_current
	video_current = video_next
	video_next = temp

	current_index = next_index

	is_transitioning = false

	# Ensure final centered Y (fit may have resolved during tween)
	video_current.position.y = (ch - video_current.size.y) * 0.5

	start_video_loading()

func start_video_loading():
	await get_tree().create_timer(load_time).timeout
	
	video_current.paused = false   # ▶️ start video
	
	# Start tracking AFTER loading finishes
	video_start_time = Time.get_ticks_msec() / 1000.0
	video_length = videos[current_index].length
	reward_given = false
	
	is_loading = false

func start_scroll_cooldown():
	await get_tree().create_timer(scroll_cooldown).timeout
	can_scroll = true

# Money system
func buy_app(app_name: String, price: float) -> void:
	if player_stats.money < price:
		play_audio("denied")
		return
	var selected_button : Button
	var selected_buy_button : Button
	var selected_price : Label
	match app_name:
		"FB":
			selected_button = locked_fb
			selected_buy_button = purchase_fb
			selected_price = price_fb
		"YT":
			selected_button = locked_yt
			selected_buy_button = purchase_yt
			selected_price = price_yt
		"IG":
			selected_button = locked_ig
			selected_buy_button = purchase_ig
			selected_price = price_ig
		"TT":
			selected_button = locked_tt
			selected_buy_button = purchase_tt
			selected_price = price_tt
	if selected_button: selected_button.queue_free()
	if selected_buy_button: selected_buy_button.queue_free()
	if selected_price: selected_price.queue_free()
	player_stats.money -= price
	play_audio("accepted")
	# Quest hook
	var qm = get_node_or_null("/root/QuestManager")
	if qm and app_name == "FB":
		qm.add_progress("tutorial_buy_fb", 1)

## Odmena = base_reward × (odsledované sekundy / referenčná dĺžka) × multiplier.
## Tým dlhšie videá zarobia viac (per video) a multiplier funguje per sekunda,
## nie per video. YT (9s, 1.5×) je teraz výnosnejšie ako FB (5.5s, 1.0×).
const REWARD_REFERENCE_SEC : float = 5.5
const VIDEO_HEAL_AMOUNT : float = 2.0   # HP regen za každé dokončené video (scroll alebo end)

func reward_for_watch_time():
	if reward_given:
		return

	var current_time : float = Time.get_ticks_msec() / 1000.0
	var watched_time : float = current_time - video_start_time
	# Žiadny percent cap — kto pozerá dlhšie, zarobí viac
	var reward_units : float = watched_time / REWARD_REFERENCE_SEC
	var reward : float = base_reward * reward_units
	player_stats.earn_money(reward, current_multiplier)
	# HP regen — doomscroll liečí (sarkasticky)
	if player_stats:
		player_stats.heal(VIDEO_HEAL_AMOUNT)
	reward_given = true

func _on_video_current_finished():
	if reward_given:
		return

	# Full reward podľa skutočne odsledovaného času (rovnaký vzorec ako reward_for_watch_time)
	var current_time : float = Time.get_ticks_msec() / 1000.0
	var watched_time : float = current_time - video_start_time
	var reward_units : float = watched_time / REWARD_REFERENCE_SEC
	var reward : float = base_reward * reward_units
	player_stats.earn_money(reward, current_multiplier)
	if player_stats:
		player_stats.heal(VIDEO_HEAL_AMOUNT)
	reward_given = true

	# Auto next (optional)
	if scrolling_enabled:
		next_video()

# Upgrades — Better Internet (max 3 levels)
func upgrade_internet_speed(_legacy_price: float = 1.0):
	# Max level dosiahnutý
	if internet_upgrade_level >= INTERNET_MAX_LEVEL:
		play_audio("denied")
		return
	var actual_price : float = INTERNET_PRICES[internet_upgrade_level]
	if player_stats == null or player_stats.money < actual_price:
		play_audio("denied")
		return

	player_stats.money -= actual_price
	internet_upgrade_level += 1
	# Skutočný efekt — kratší load delay pred play (predtým 1.0s)
	load_time = maxf(0.05, load_time * 0.5)
	play_audio("accepted")
	_refresh_internet_ui()

func _refresh_internet_ui() -> void:
	if internet_purchase_btn == null: return
	if internet_upgrade_level >= INTERNET_MAX_LEVEL:
		internet_purchase_btn.disabled = true
		internet_purchase_btn.text = "MAXED"
		if internet_price_label:
			internet_price_label.text = "—"
		if internet_name_label:
			internet_name_label.text = "Better Internet (MAX)"
	else:
		var next_cost : float = INTERNET_PRICES[internet_upgrade_level]
		internet_purchase_btn.disabled = (player_stats != null and player_stats.money < next_cost)
		internet_purchase_btn.text = "Purchase"
		if internet_price_label:
			internet_price_label.text = "%.1f DC" % next_cost
		if internet_name_label:
			if internet_upgrade_level == 0:
				internet_name_label.text = "Better Internet"
			else:
				internet_name_label.text = "Better Internet (Lvl %d)" % internet_upgrade_level

# Pause menu
func unpause() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	pause_menu.hide()
	game_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _quit_to_title() -> void:
	GameState.save_game(player_stats)
	GameState.quit_game.emit()

func _quit_to_desktop() -> void:
	GameState.save_game(player_stats)
	get_tree().quit()

# ------------------------------------ ÚLOHY (QUEST PANEL) ------------------------------------

var quests_panel : Panel
var quests_open_button : Button
var quests_list_vbox : VBoxContainer

# ------------------------------------ QUEST INDICATOR (HUD) ------------------------------------

var quest_indicator : PanelContainer
var quest_indicator_title : Label
var quest_indicator_progress : Label

func _setup_quest_indicator() -> void:
	quest_indicator = PanelContainer.new()
	quest_indicator.name = "QuestIndicator"
	quest_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_indicator.anchor_left = 0.0
	quest_indicator.anchor_top = 0.0
	quest_indicator.anchor_right = 0.0
	quest_indicator.anchor_bottom = 0.0
	quest_indicator.offset_left = 20.0
	quest_indicator.offset_top = 20.0
	quest_indicator.offset_right = 320.0
	quest_indicator.offset_bottom = 100.0
 
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.12, 0.08, 0.95)
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.border_color = Color(0.5, 0.95, 0.5, 1.0)  # bright green
	sb.corner_radius_top_left = 0  # OSTRÉ
	sb.corner_radius_top_right = 0
	sb.corner_radius_bottom_right = 0
	sb.corner_radius_bottom_left = 0
	sb.content_margin_left = 10
	sb.content_margin_top = 8
	sb.content_margin_right = 10
	sb.content_margin_bottom = 8
	quest_indicator.add_theme_stylebox_override("panel", sb)
	add_child(quest_indicator)
 
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_indicator.add_child(v)
 
	var label_header := Label.new()
	label_header.text = "ÚLOHA"
	label_header.add_theme_font_size_override("font_size", 11)
	label_header.add_theme_color_override("font_color", Color(0.5, 0.95, 0.5))
	v.add_child(label_header)
 
	quest_indicator_title = Label.new()
	quest_indicator_title.text = "—"
	quest_indicator_title.add_theme_font_size_override("font_size", 15)
	quest_indicator_title.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	quest_indicator_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(quest_indicator_title)
 
	quest_indicator_progress = Label.new()
	quest_indicator_progress.text = ""
	quest_indicator_progress.add_theme_font_size_override("font_size", 12)
	quest_indicator_progress.add_theme_color_override("font_color", Color(0.8, 1.0, 0.8))
	v.add_child(quest_indicator_progress)
 
	quest_indicator.hide()
 
	var qm = get_node_or_null("/root/QuestManager")
	if qm:
		qm.quest_started.connect(_refresh_quest_indicator)
		qm.quest_progress.connect(_refresh_quest_indicator)
		qm.quest_completed.connect(_refresh_quest_indicator)

func _refresh_quest_indicator(_q = null) -> void:
	if quest_indicator == null: return
	var qm = get_node_or_null("/root/QuestManager")
	if qm == null:
		quest_indicator.hide()
		return
	var actives : Array = qm.get_active_quests()
	if actives.is_empty():
		quest_indicator.hide()
		return
	var current = actives[0]
	quest_indicator_title.text = String(current.title)
	quest_indicator_progress.text = _format_quest_progress(current)
	quest_indicator.show()

func _format_quest_progress(q: Dictionary) -> String:
	# Money questy (target v centoch) → zobraziť ako DC s dvoma desatinnými miestami
	if q.get("display_money", false):
		var cur_dc : float = float(q.current) / 100.0
		var tar_dc : float = float(q.target) / 100.0
		return "%.2f / %.2f DC" % [cur_dc, tar_dc]
	# Viackrokové questy
	if int(q.target) > 1:
		return "Postup: %d / %d" % [int(q.current), int(q.target)]
	# Binárne questy — zobraz description
	return String(q.description)

func _setup_quests_panel() -> void:
	if phone_case == null or phone_display == null: return
	var app_theme = load("res://Materials/Themes/Phone_App_Theme.tres")

	# Panel — súrodenec apps/phones/crypto/obrana
	quests_panel = Panel.new()
	quests_panel.name = "Ulohy"
	quests_panel.offset_left = 7.0
	quests_panel.offset_top = 7.0
	quests_panel.offset_right = 293.0
	quests_panel.offset_bottom = 443.0
	if app_theme: quests_panel.theme = app_theme
	quests_panel.hide()
	phone_case.add_child(quests_panel)

	var content := VBoxContainer.new()
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 16.0
	content.offset_top = 16.0
	content.offset_right = -16.0
	content.offset_bottom = -16.0
	content.add_theme_constant_override("separation", 10)
	quests_panel.add_child(content)

	var title := Label.new()
	title.text = "ÚLOHY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.4, 0.95, 0.4))
	content.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(scroll)

	quests_list_vbox = VBoxContainer.new()
	quests_list_vbox.add_theme_constant_override("separation", 8)
	quests_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(quests_list_vbox)

	var back_btn := Button.new()
	back_btn.text = "← Späť"
	back_btn.custom_minimum_size = Vector2(0, 36)
	back_btn.pressed.connect(func(): _on_app_closed("ULOHY"))
	content.add_child(back_btn)

	# Tlačidlo na phone_display — pravá kolóna spodného riadku (vedľa Obrana)
	quests_open_button = Button.new()
	quests_open_button.name = "UlohyOpen"
	quests_open_button.text = "Úlohy"
	quests_open_button.position = Vector2(196, 346)
	quests_open_button.size = Vector2(74, 74)
	quests_open_button.pressed.connect(func(): _on_app_opened("ULOHY"))
	phone_display.add_child(quests_open_button)

	# Napojenie signálov
	var qm = get_node_or_null("/root/QuestManager")
	if qm:
		qm.quest_started.connect(_refresh_quest_list)
		qm.quest_progress.connect(_refresh_quest_list)
		qm.quest_completed.connect(_refresh_quest_list)

func _refresh_quest_list(_q = null) -> void:
	if quests_list_vbox == null: return
	for c in quests_list_vbox.get_children():
		c.queue_free()

	var qm = get_node_or_null("/root/QuestManager")
	if qm == null: return

	var actives : Array = qm.get_active_quests()
	if actives.is_empty():
		var empty := Label.new()
		empty.text = "Žiadne aktívne úlohy."
		empty.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
		quests_list_vbox.add_child(empty)
		return

	for q in actives:
		var card := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.08, 0.1, 0.13, 0.85)
		sb.border_color = Color(0.4, 0.95, 0.4, 0.6)
		sb.border_width_left = 2
		sb.border_width_top = 2
		sb.border_width_right = 2
		sb.border_width_bottom = 2
		sb.corner_radius_top_left = 6
		sb.corner_radius_top_right = 6
		sb.corner_radius_bottom_right = 6
		sb.corner_radius_bottom_left = 6
		sb.content_margin_left = 8
		sb.content_margin_top = 6
		sb.content_margin_right = 8
		sb.content_margin_bottom = 6
		card.add_theme_stylebox_override("panel", sb)

		var inner := VBoxContainer.new()
		inner.add_theme_constant_override("separation", 2)
		card.add_child(inner)

		var t := Label.new()
		t.text = String(q.title)
		t.add_theme_font_size_override("font_size", 14)
		t.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
		inner.add_child(t)

		var d := Label.new()
		d.text = String(q.description)
		d.add_theme_font_size_override("font_size", 11)
		d.add_theme_color_override("font_color", Color(0.8, 0.85, 0.85))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inner.add_child(d)

		var p := Label.new()
		if q.get("display_money", false):
			p.text = "%.2f / %.2f DC" % [float(q.current) / 100.0, float(q.target) / 100.0]
		else:
			p.text = "Postup: %d / %d" % [int(q.current), int(q.target)]
		p.add_theme_font_size_override("font_size", 11)
		p.add_theme_color_override("font_color", Color(0.4, 0.95, 0.4))
		inner.add_child(p)

		quests_list_vbox.add_child(card)

# ------------------------------------ WIN SCREEN ------------------------------------

var win_layer : CanvasLayer

func _setup_win_screen() -> void:
	win_layer = CanvasLayer.new()
	win_layer.layer = 110
	add_child(win_layer)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.92)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win_layer.add_child(bg)

	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 24)
	win_layer.add_child(v)

	var t := Label.new()
	t.text = "Si offline."
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 64)
	t.add_theme_color_override("font_color", Color(1, 1, 1))
	v.add_child(t)

	var s := Label.new()
	s.text = "Konečne."
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.add_theme_font_size_override("font_size", 24)
	s.add_theme_color_override("font_color", Color(0.7, 0.95, 0.7))
	v.add_child(s)

	win_layer.visible = false

func _show_win_screen() -> void:
	if win_layer:
		win_layer.visible = true
	stop_input = true

# ------------------------------------ MONEY BANNER (TOP-RIGHT) ------------------------------------

var money_banner : PanelContainer
var money_banner_label : Label

func _setup_money_banner() -> void:
	money_banner = PanelContainer.new()
	money_banner.name = "MoneyBanner"
	money_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	money_banner.anchor_left = 1.0
	money_banner.anchor_top = 0.0
	money_banner.anchor_right = 1.0
	money_banner.anchor_bottom = 0.0
	money_banner.offset_left = -200.0
	money_banner.offset_top = 20.0
	money_banner.offset_right = -20.0
	money_banner.offset_bottom = 60.0
 
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.15, 0.12, 0.08, 0.95)
	sb.border_color = Color(1.0, 0.85, 0.2, 1.0)  # bright gold
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.corner_radius_top_left = 0  # OSTRÉ
	sb.corner_radius_top_right = 0
	sb.corner_radius_bottom_right = 0
	sb.corner_radius_bottom_left = 0
	sb.content_margin_left = 12
	sb.content_margin_top = 6
	sb.content_margin_right = 12
	sb.content_margin_bottom = 6
	money_banner.add_theme_stylebox_override("panel", sb)
	add_child(money_banner)
 
	money_banner_label = Label.new()
	money_banner_label.text = "0.000 DC"
	money_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	money_banner_label.add_theme_font_size_override("font_size", 20)
	money_banner_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
	money_banner.add_child(money_banner_label)

func _refresh_money_banner() -> void:
	if money_banner_label == null or player_stats == null: return
	money_banner_label.text = "%.3f DC" % player_stats.money

# ------------------------------------ APP LOCKING (Level 1 vs 2) ------------------------------------

## V Level 1 sú odomknuté iba FB a YT. IG a TT sa odomykajú od Level 2.
func _update_app_locks() -> void:
	var level : int = GameState.current_level
	var ig_unlocked : bool = level >= 2
	var tt_unlocked : bool = level >= 2

	if purchase_ig and is_instance_valid(purchase_ig):
		purchase_ig.disabled = not ig_unlocked
		purchase_ig.text = "Purchase" if ig_unlocked else "Level 2"
	if purchase_tt and is_instance_valid(purchase_tt):
		purchase_tt.disabled = not tt_unlocked
		purchase_tt.text = "Purchase" if tt_unlocked else "Level 2"
	if price_ig and is_instance_valid(price_ig) and not ig_unlocked:
		price_ig.text = "—"
	if price_tt and is_instance_valid(price_tt) and not tt_unlocked:
		price_tt.text = "—"

func _on_level_changed(_new_level: int) -> void:
	_update_app_locks()

# ------------------------------------ TURRET AIM / RELOCATION ------------------------------------

@export var turret_aim_max_distance : float = 10.0
@export var turret_aim_dot_threshold : float = 0.80  # cos(~37°), širší zorný kužeľ
@export var turret_proximity_distance : float = 3.0  # v rádiuse toho od turrety netreba presne mieriť
@export var turret_relocate_debug : bool = false

var turret_relocate_hint : PanelContainer
var turret_relocate_hint_label : Label
var _aimed_turret : Node3D = null

func _setup_turret_relocate_hint() -> void:
	turret_relocate_hint = PanelContainer.new()
	turret_relocate_hint.name = "TurretRelocateHint"
	turret_relocate_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Centered, slightly under the screen center
	turret_relocate_hint.anchor_left = 0.5
	turret_relocate_hint.anchor_top = 0.5
	turret_relocate_hint.anchor_right = 0.5
	turret_relocate_hint.anchor_bottom = 0.5
	turret_relocate_hint.offset_left = -160.0
	turret_relocate_hint.offset_top = 30.0
	turret_relocate_hint.offset_right = 160.0
	turret_relocate_hint.offset_bottom = 70.0

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.12, 0.88)
	sb.border_color = Color(0.95, 0.55, 0.18, 0.9)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_right = 6
	sb.corner_radius_bottom_left = 6
	sb.content_margin_left = 12
	sb.content_margin_top = 6
	sb.content_margin_right = 12
	sb.content_margin_bottom = 6
	turret_relocate_hint.add_theme_stylebox_override("panel", sb)
	add_child(turret_relocate_hint)

	turret_relocate_hint_label = Label.new()
	turret_relocate_hint_label.text = "[3] Premiestniť turretu"
	turret_relocate_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turret_relocate_hint_label.add_theme_font_size_override("font_size", 14)
	turret_relocate_hint_label.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	turret_relocate_hint.add_child(turret_relocate_hint_label)

	turret_relocate_hint.hide()

func _process_turret_aim_detection() -> void:
	# Skry hint ak je telefón v ruke alebo prebieha placement
	if phone_equipped or TurretManager.is_placing() or player == null:
		_aimed_turret = null
		if turret_relocate_hint: turret_relocate_hint.hide()
		return

	var camera : Camera3D = player.get_node_or_null("Head/Camera3D")
	if camera == null:
		_aimed_turret = null
		if turret_relocate_hint: turret_relocate_hint.hide()
		return

	var cam_pos : Vector3 = camera.global_position
	var cam_forward : Vector3 = -camera.global_transform.basis.z

	# Nájdi najbližšiu turretu v zornom kuželi alebo veľmi blízko
	var best : Node3D = null
	var best_dist : float = INF
	var turrets : Array = get_tree().get_nodes_in_group("turret")
	for t in turrets:
		if not (t is Node3D): continue
		var aim_pt : Vector3 = t.global_position + Vector3(0, 0.5, 0)
		var to_t : Vector3 = aim_pt - cam_pos
		var dist : float = to_t.length()
		if dist > turret_aim_max_distance or dist < 0.05: continue
		var dir : Vector3 = to_t / dist
		# Proximity (veľmi blízko) ALEBO v kuželi
		var in_proximity : bool = dist <= turret_proximity_distance
		var in_cone : bool = dir.dot(cam_forward) >= turret_aim_dot_threshold
		if not (in_proximity or in_cone): continue
		if dist < best_dist:
			best = t
			best_dist = dist

	# Line-of-sight check — nevidno turretu cez stenu (preskočíme pre blízku proximity)
	if best != null and best.global_position.distance_to(cam_pos) > turret_proximity_distance:
		var space : PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
		var to_pos : Vector3 = best.global_position + Vector3(0, 0.5, 0)
		var query := PhysicsRayQueryParameters3D.create(cam_pos, to_pos, 1)
		query.exclude = [player.get_rid()]
		query.collide_with_areas = false
		var hit : Dictionary = space.intersect_ray(query)
		if hit.has("collider"):
			var c : Node = hit.collider
			if c != best:
				best = null

	_aimed_turret = best
	if turret_relocate_hint:
		turret_relocate_hint.visible = (_aimed_turret != null)

	if turret_relocate_debug and Engine.get_process_frames() % 60 == 0:
		print("[TurretAim] turrets=%d, aimed=%s" % [turrets.size(), str(_aimed_turret)])

func _on_player_awoke(day: int) -> void:
	# Day 5+ → automaticky prejdi do Level 2 (ak ešte nie si)
	if day >= 5 and GameState.current_level < 2:
		GameState.request_level_switch.emit(2)

	# Day 7 = víťazstvo (preži celý týždeň)
	if day >= 7:
		var qm = get_node_or_null("/root/QuestManager")
		if qm:
			qm.complete("day7_escape")
		_show_win_screen()
		return

	# Refresh UI po prebudení
	_refresh_quest_list()
	_update_app_locks()
