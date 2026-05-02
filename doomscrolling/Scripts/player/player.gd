extends CharacterBody3D

# ------------------------------------ EXPORTS ------------------------------------

@export var look_sensitivity : float = 0.006
@export var camera_acceleration : float = 8.0 # higher = faster snapping (DEFAULT: 10.0)

# Walk settings
@export var walk_speed : float = 3.3
@export var sprint_speed : float = 5.1
@export var ground_accel : float = 28.0 # Video: 14.0
@export var ground_decel : float = 5.0 # Video: 10.0
@export var ground_friction : float = 6.0 # Video: 6.0

@export var sprint_drain_rate : float = 15.0
@export var sprint_regen_idle : float = 15.0
@export var sprint_regen_moving : float = 5.0
@export var sprint_regen_delay : float = 3.0

# Air settings
@export var jump_velocity : float = 6.0
@export var air_cap : float = 0.5 # Video: 0.85
@export var air_accel : float = 60.0 # Video: 800.0
@export var air_move_speed : float = 5.0 # Video: 500.0

@export var stats : PlayerStats

# ------------------------------------ ONREADY ------------------------------------

@onready var camera: Camera3D = $Head/Camera3D
@onready var footstep_audio_3d: AudioStreamPlayer3D = $FootstepAudio3D
@onready var accepted: AudioStreamPlayer = $Head/Accepted
@onready var denied: AudioStreamPlayer = $Head/Denied

# ------------------------------------ VARS / CONST ------------------------------------

var sensitivity_h : float = 1.0
var sensitivity_v : float = 1.0

# Headbob settings
var headbob_time : float = 0.0
const HEADBOB_MOVE_AMOUNT : float = 0.03 # Video: 0.06
const HEADBOB_FREQUENCY : float = 4.0 # Video: 2.4

# Speed / Sprint
var speed_multiplier : float = 1.0
var sprint_regen_multiplier : float = 1.0

# Footsteps
var footsteps_can_play : bool = true
var footsteps_landed

var wish_dir := Vector3.ZERO
var sprint_regen_cooldown : float = 0.0
var stop_input : bool = false
var _first_move_reported : bool = false

# ------------------------------------ LIFECYCLE ------------------------------------

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	add_to_group("player")
	for child in %Model.find_children("*", "VisualInstance3D"):
		child.set_layer_mask_value(1, false)
		child.set_layer_mask_value(2, true)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * look_sensitivity)
		camera.rotate_x(-event.relative.y * look_sensitivity)
		camera.rotation.x = clamp(camera.rotation.x, deg_to_rad(-90), deg_to_rad(90))

func _physics_process(delta: float) -> void:
	if stop_input: return
	
	var input_dir = Input.get_vector("left", "right", "up", "down").normalized()
	wish_dir = self.global_transform.basis * Vector3(input_dir.x, 0., input_dir.y)
	if is_on_floor():
		if Input.is_action_just_pressed("jump"):
			self.velocity.y = jump_velocity
		_handle_ground_physics(delta)
	else:
		_handle_air_physics(delta)

	move_and_slide()

	# Quest hook: tutorial_move pri prvom pohybe
	if not _first_move_reported and input_dir.length_squared() > 0.01:
		_first_move_reported = true
		var qm := get_node_or_null("/root/QuestManager")
		if qm:
			qm.add_progress("tutorial_move", 1)

func _process(delta: float) -> void:
	if stop_input: return
	
	# ---------- Footsteps ----------
	if not footsteps_landed and is_on_floor():
		footstep_audio_3d.play()
	elif footsteps_landed and not is_on_floor():
		footstep_audio_3d.play()
	footsteps_landed = is_on_floor()
	
	handle_stamina(delta)

# ------------------------------------ FUNCTIONS ------------------------------------

func _update_settings() -> void:
	sensitivity_h = LocalSettingsManager.data.sensitivity_h
	sensitivity_v = LocalSettingsManager.data.sensitivity_v

# Stamina handling
func handle_stamina(delta: float) -> void:
	if not stats: return
	var is_sprinting : bool = Input.is_action_pressed("sprint")
	var is_moving : bool = velocity.length() > 0.1
	if is_sprinting:
		# Drain stamina
		stats.current_stamina -= sprint_drain_rate * delta
		stats.current_stamina = max(stats.current_stamina, 0.0) # Clamp to 0
		sprint_regen_cooldown = sprint_regen_delay
	else:
		if stats.current_stamina <= 0:
			if sprint_regen_cooldown > 0:
				sprint_regen_cooldown -= delta
			else:
				stats.current_stamina += sprint_regen_moving * delta * sprint_regen_multiplier
		else:
			if sprint_regen_cooldown - 2.5 > 0:
				sprint_regen_cooldown -= delta
			else:
				var regen_rate = sprint_regen_moving if is_moving else sprint_regen_idle
				stats.current_stamina += regen_rate * delta * sprint_regen_multiplier
				stats.current_stamina = min(stats.current_stamina, stats.max_stamina)

# Sprint / Walk decider
func get_move_speed() -> float:
	if stats.current_stamina == 0.0:
		return walk_speed * 0.65 * speed_multiplier
	return sprint_speed * speed_multiplier if Input.is_action_pressed("sprint") else walk_speed * speed_multiplier

func _headbob_effect(delta: float):
	headbob_time += delta * (self.velocity.length() / 1.3) if Input.is_action_pressed("sprint") else delta * self.velocity.length()
	
	var headbob_y = sin(headbob_time * HEADBOB_FREQUENCY) * HEADBOB_MOVE_AMOUNT
	
	# Apply offset to camera
	camera.transform.origin = Vector3(
		cos(headbob_time * HEADBOB_FREQUENCY * 0.5) * HEADBOB_MOVE_AMOUNT,
		headbob_y,
		0
	)
	
	var footstep_threshold = -HEADBOB_MOVE_AMOUNT + 0.002
	if headbob_y > footstep_threshold:
		footsteps_can_play = true
	elif headbob_y < footstep_threshold and footsteps_can_play:
		footsteps_can_play = false
		footstep_audio_3d.play()

func _handle_air_physics(delta: float) -> void:
	self.velocity.y -= ProjectSettings.get_setting("physics/3d/default_gravity") * delta
	
	var cur_speed_in_wish_dir = self.velocity.dot(wish_dir)
	var capped_speed = min((air_move_speed * wish_dir).length(), air_cap)
	
	var add_speed_till_cap = capped_speed - cur_speed_in_wish_dir
	if add_speed_till_cap > 0:
		var accel_speed = air_accel * air_move_speed * delta
		accel_speed = min(accel_speed, add_speed_till_cap)
		self.velocity += accel_speed * wish_dir

func _handle_ground_physics(delta: float) -> void:
	var cur_speed_in_wish_dir = self.velocity.dot(wish_dir)
	var add_speed_till_cap = get_move_speed() - cur_speed_in_wish_dir
	if add_speed_till_cap > 0:
		var accel_speed = ground_accel * delta * get_move_speed()
		accel_speed = min(accel_speed, add_speed_till_cap)
		self.velocity += accel_speed * wish_dir
	
	# Apply friction
	var control = max(self.velocity.length(), ground_decel)
	var drop = control * ground_friction * delta
	var new_speed = max(self.velocity.length() - drop, 0.0)
	if self.velocity.length() > 0:
		new_speed /= self.velocity.length()
	self.velocity *= new_speed
	
	_headbob_effect(delta)
