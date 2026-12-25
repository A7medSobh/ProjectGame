extends CharacterBody2D

signal stamina_changed(current: float, maximum: int)
signal attack_landed(target: Node)
signal stamina_empty   # tried to dash without enough stamina

# All movement values can be tuned in the Inspector (16 px = 1 tile).

@export_group("Run")
@export var run_speed := 120.0
@export var ground_acceleration := 650.0
@export var ground_friction := 850.0
@export var turn_acceleration := 1000.0      # used when reversing direction on the ground
@export var air_acceleration := 480.0
@export var air_turn_acceleration := 950.0   # used when steering back in the air
@export var air_friction := 220.0

@export_group("Jump")
@export var jump_height := 70.0              # full (held) jump, in pixels
@export var time_to_apex := 0.40             # seconds from takeoff to the top
@export var fall_gravity_multiplier := 1.2  # heavier on the way down
@export var jump_cut_multiplier := 1.8       # heavier when jump is released early
@export var apex_gravity_multiplier := 1.0   # below 1.0 adds a floaty hang at the top
@export var apex_speed := 30.0               # vertical speed that counts as "the top"
@export var max_fall_speed := 450.0
@export var coyote_time := 0.10
@export var jump_buffer_time := 0.12
@export var corner_correction := 5           # pixels to nudge around ceiling corners

@export_group("Wall")
@export var wall_slide_speed := 60.0
@export var wall_jump_push := 118.0
@export var wall_jump_height_multiplier := 0.80
@export var wall_jump_lock_time := 0.11      # input is ignored this long after a wall jump
@export var wall_coyote_time := 0.10

@export_group("Dash")
@export var dash_speed := 370.0             # speed at the start of the dash
@export var dash_exit_speed := 230.0        # speed when the dash ends, then it glides down
@export var dash_time := 0.18
@export var dash_cooldown := 0.50
@export var dash_buffer_time := 0.10
@export var dash_glide_time := 0.45         # how long the leftover speed is protected
@export var dash_glide_friction := 500.0    # lower is a longer, softer glide

@export_group("Stamina")
@export var max_stamina := 3                # number of parts, each dash uses one
@export var stamina_refill_time := 2.0     # seconds to refill one part
@export var stamina_regen_delay := 0.8      # wait after a dash before it refills

@export_group("Attack")
@export var attack_damage := 1               # health parts taken from whatever is hit
@export var attack_time := 0.30              # length of the whole move
@export var attack_hit_start := 0.07         # the staff can hit between these two times
@export var attack_hit_end := 0.19
@export var attack_cooldown := 0.20          # short pause before the next attack
@export var attack_buffer_time := 0.12
@export var attack_run_multiplier := 0.45    # slower steps while attacking on the ground
@export var attack_knockback := Vector2(170.0, -90.0)   # pushes the target away and up

@export_group("Weight")
@export var hard_landing_speed := 330.0      # landing faster than this slows the run
@export var hard_landing_slowdown := 0.65    # share of running speed kept after it
@export var landing_squash := 0.16           # 0 turns squash and stretch off
@export var squash_recovery := 11.0          # higher returns to normal shape sooner

@export_group("Damage")
@export var knockback_lock_time := 0.18      # input is ignored this long after a hit

const WALL_CHECK_DISTANCE := 2.0
const FEET_OFFSET := 23.4        # from the sprite's center down to its feet

@onready var AnimatedSprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var health_component: HealthComponent = $HealthComponent
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_effect: AnimatedSprite2D = $AttackEffect
@onready var body_center_x: float = $PlayerCollisionShape2D.position.x
@onready var attack_hitbox_offset: float = attack_hitbox.position.x - body_center_x
@onready var attack_effect_offset: float = attack_effect.position.x - body_center_x

var coyote_timer := 0.0
var jump_buffer_timer := 0.0
var wall_coyote_timer := 0.0
var control_lock_timer := 0.0
var dash_timer := 0.0
var dash_cooldown_timer := 0.0
var dash_buffer_timer := 0.0
var dash_glide_timer := 0.0
var stamina_delay_timer := 0.0
var attack_timer := 0.0
var attack_cooldown_timer := 0.0
var attack_buffer_timer := 0.0
var attack_targets_hit: Array[Node] = []   # each target is hit once per attack

var controls_enabled := true     # off during dialogue, gravity still works
var facing := 1.0
var wall_direction := 0.0        # side of the last touched wall: -1 left, 1 right
var is_jumping := false          # rising from a jump, so releasing the button cuts it short
var is_wall_sliding := false
var can_dash := true
var stamina := 0.0
var is_landing := false
var last_velocity := Vector2.ZERO

var squash := 0.0                # above 0 is squashed, below 0 is stretched
@onready var sprite_scale := AnimatedSprite.scale
@onready var sprite_position := AnimatedSprite.position


func _ready() -> void:
	add_to_group("Player")
	AnimatedSprite.animation_finished.connect(_on_animation_finished)
	health_component.died.connect(_on_player_died)
	_add_dash_input()
	_add_attack_input()
	attack_effect.hide()
	attack_effect.animation_finished.connect(attack_effect.hide)
	stamina = max_stamina

	# Draws movement between physics ticks, so it is smooth on any refresh rate.
	get_tree().physics_interpolation = true

	if SaveManager.has_save_data_to_load:
		position.x = SaveManager.current_player_x
		position.y = SaveManager.current_player_y
		SaveManager.has_save_data_to_load = false
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	_check_knockback()

	var direction := _get_direction()
	_update_timers(delta)
	_update_wall_state(direction)

	if dash_buffer_timer > 0.0 and can_dash and dash_cooldown_timer <= 0.0 and control_lock_timer <= 0.0:
		if stamina >= 1.0:
			_start_dash(direction)
		else:
			dash_buffer_timer = 0.0
			stamina_empty.emit()

	if attack_buffer_timer > 0.0 and attack_timer <= 0.0 and attack_cooldown_timer <= 0.0 \
			and dash_timer <= 0.0 and control_lock_timer <= 0.0 and not is_wall_sliding:
		_start_attack(direction)
	if attack_timer > 0.0:
		_process_attack(delta)

	if dash_timer > 0.0:
		_process_dash(delta)
	else:
		_apply_gravity(delta)
		_apply_run(direction, delta)
		_try_jump()

	if velocity.y < 0.0:
		_correct_corner(delta)

	var was_on_floor := is_on_floor()
	var fall_speed := velocity.y
	move_and_slide()
	last_velocity = velocity

	if is_on_floor():
		is_jumping = false
		if not was_on_floor:
			_land(fall_speed, direction)
	_update_animation(direction)
	_update_squash(delta)


# --- Input and timers ---

func _get_direction() -> float:
	if control_lock_timer > 0.0 or not controls_enabled:
		return 0.0
	var axis := Input.get_axis("ui_left", "ui_right")
	return signf(axis) if absf(axis) > 0.3 else 0.0


func _update_timers(delta: float) -> void:
	control_lock_timer -= delta
	dash_cooldown_timer -= delta
	dash_glide_timer -= delta
	_refill_stamina(delta)

	if is_on_floor():
		coyote_timer = coyote_time
		can_dash = true
	else:
		coyote_timer -= delta

	if controls_enabled and Input.is_action_just_pressed("ui_accept"):
		jump_buffer_timer = jump_buffer_time
	elif dash_timer <= 0.0:   # a jump pressed during a dash is kept until it ends
		jump_buffer_timer -= delta

	if controls_enabled and Input.is_action_just_pressed("dash"):
		dash_buffer_timer = dash_buffer_time
	else:
		dash_buffer_timer -= delta

	attack_cooldown_timer -= delta
	if controls_enabled and Input.is_action_just_pressed("attack"):
		attack_buffer_timer = attack_buffer_time
	else:
		attack_buffer_timer -= delta


# Dialogue and cutscenes use this to take control away and give it back.
func set_controls_enabled(is_enabled: bool) -> void:
	controls_enabled = is_enabled
	jump_buffer_timer = 0.0
	dash_buffer_timer = 0.0
	attack_buffer_timer = 0.0


# --- Run ---

func _apply_run(direction: float, delta: float) -> void:
	if control_lock_timer > 0.0:
		return   # let a wall jump or knockback carry the player

	var rate: float
	if dash_glide_timer > 0.0 and absf(velocity.x) > run_speed * 0.5 and velocity.x * direction >= 0.0 \
			and (direction == 0.0 or absf(velocity.x) > run_speed):
		rate = dash_glide_friction   # ease out of the dash instead of braking
	elif direction == 0.0:
		rate = ground_friction if is_on_floor() else air_friction
	elif velocity.x * direction < 0.0:
		rate = turn_acceleration if is_on_floor() else air_turn_acceleration
	else:
		rate = ground_acceleration if is_on_floor() else air_acceleration
	var speed := run_speed
	if attack_timer > 0.0 and is_on_floor():
		speed *= attack_run_multiplier
	velocity.x = move_toward(velocity.x, direction * speed, rate * delta)

	if direction != 0.0 and attack_timer <= 0.0:   # keep facing the target during an attack
		facing = direction


# --- Gravity and jump ---

func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		return

	# Gravity that reaches exactly jump_height in time_to_apex.
	var gravity := 2.0 * jump_height / (time_to_apex * time_to_apex)
	var holding_jump := Input.is_action_pressed("ui_accept")

	if is_jumping and holding_jump and absf(velocity.y) < apex_speed:
		gravity *= apex_gravity_multiplier
	elif velocity.y >= 0.0:
		gravity *= fall_gravity_multiplier
	elif is_jumping and not holding_jump:
		gravity *= jump_cut_multiplier

	var fall_limit := wall_slide_speed if is_wall_sliding else max_fall_speed
	velocity.y = minf(velocity.y + gravity * delta, fall_limit)


func _try_jump() -> void:
	if jump_buffer_timer <= 0.0 or control_lock_timer > 0.0:
		return

	var jump_velocity := -2.0 * jump_height / time_to_apex
	if coyote_timer > 0.0:
		velocity.y = jump_velocity
	elif wall_coyote_timer > 0.0:
		velocity.y = jump_velocity * sqrt(wall_jump_height_multiplier)
		velocity.x = -wall_direction * wall_jump_push
		facing = -wall_direction
		control_lock_timer = wall_jump_lock_time
	else:
		return

	is_jumping = true
	squash = -landing_squash * 0.6
	is_wall_sliding = false
	is_landing = false
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	wall_coyote_timer = 0.0


# Clipping a ceiling corner by a few pixels slides around it instead of stopping the jump.
func _correct_corner(delta: float) -> void:
	var motion := Vector2(0.0, velocity.y * delta)
	if not test_move(global_transform, motion):
		return
	for distance in range(1, corner_correction + 1):
		for side: float in [facing, -facing]:
			var nudge := Vector2(distance * side, 0.0)
			if not test_move(global_transform, nudge) and not test_move(global_transform.translated(nudge), motion):
				global_position += nudge
				return


# --- Wall ---

func _update_wall_state(direction: float) -> void:
	is_wall_sliding = false
	if is_on_floor():
		wall_coyote_timer = 0.0
		return

	wall_coyote_timer -= get_physics_process_delta_time()
	# Check the side being pressed first, then the other one.
	var first := direction if direction != 0.0 else facing
	for side: float in [first, -first]:
		if test_move(global_transform, Vector2(side * WALL_CHECK_DISTANCE, 0.0)):
			wall_direction = side
			wall_coyote_timer = wall_coyote_time
			is_wall_sliding = direction == side and velocity.y > 0.0 and dash_timer <= 0.0
			break

	if is_wall_sliding:
		can_dash = true
		is_jumping = false


# --- Dash ---

func _start_dash(direction: float) -> void:
	_stop_attack()
	if is_wall_sliding:
		facing = -wall_direction
	elif direction != 0.0:
		facing = direction
	can_dash = false
	is_wall_sliding = false
	is_jumping = false
	is_landing = false
	dash_buffer_timer = 0.0
	dash_timer = dash_time
	_spend_stamina()
	dash_cooldown_timer = dash_time + dash_cooldown


func _process_dash(delta: float) -> void:
	dash_timer -= delta
	# Fast at first, then easing down, so the dash flows into the run.
	var progress := 1.0 - maxf(dash_timer, 0.0) / dash_time
	velocity = Vector2(facing * lerpf(dash_speed, dash_exit_speed, progress * progress), 0.0)
	if test_move(global_transform, Vector2(facing, 0.0)):
		dash_timer = 0.0   # hit a wall
		velocity.x = 0.0
	elif dash_timer <= 0.0:
		dash_glide_timer = dash_glide_time


# --- Stamina ---

func _spend_stamina() -> void:
	stamina = maxf(stamina - 1.0, 0.0)
	stamina_delay_timer = stamina_regen_delay
	stamina_changed.emit(stamina, max_stamina)


func _refill_stamina(delta: float) -> void:
	stamina_delay_timer -= delta
	if stamina_delay_timer > 0.0 or stamina >= max_stamina:
		return
	stamina = minf(stamina + delta / stamina_refill_time, max_stamina)
	stamina_changed.emit(stamina, max_stamina)


# Creates a "dash" action if the project has none. Add your own "dash" action in
# Project Settings > Input Map to override these keys.
func _add_dash_input() -> void:
	if InputMap.has_action("dash"):
		return
	InputMap.add_action("dash")
	for key: Key in [KEY_SHIFT, KEY_C]:
		var key_event := InputEventKey.new()
		key_event.physical_keycode = key
		InputMap.action_add_event("dash", key_event)
	var pad_event := InputEventJoypadButton.new()
	pad_event.button_index = JOY_BUTTON_X
	InputMap.action_add_event("dash", pad_event)


# --- Attack ---

func _start_attack(direction: float) -> void:
	if direction != 0.0:
		facing = direction
	attack_buffer_timer = 0.0
	attack_timer = attack_time
	attack_targets_hit.clear()
	is_landing = false

	attack_hitbox.position.x = body_center_x + attack_hitbox_offset * facing
	attack_effect.position.x = body_center_x + attack_effect_offset * facing
	attack_effect.flip_h = facing < 0.0
	attack_effect.reset_physics_interpolation()   # jump to the new side instead of sliding there

	AnimatedSprite.stop()   # so a second attack starts from the first frame
	AnimatedSprite.play("Attack")


func _process_attack(delta: float) -> void:
	var elapsed := attack_time - attack_timer
	attack_timer -= delta

	if elapsed < attack_hit_start and elapsed + delta >= attack_hit_start:
		attack_effect.show()
		attack_effect.stop()
		attack_effect.play("default")

	if elapsed + delta >= attack_hit_start and elapsed <= attack_hit_end:
		for target: Node in attack_hitbox.get_overlapping_bodies() + attack_hitbox.get_overlapping_areas():
			_hit_target(target)

	if attack_timer <= 0.0:
		attack_cooldown_timer = attack_cooldown


# Hits anything with its own take_hit() function, or with a HitReceiverComponent child.
func _hit_target(target: Node) -> void:
	if target == self or attack_targets_hit.has(target):
		return
	var receiver := target if target.has_method("take_hit") else target.get_node_or_null("HitReceiverComponent")
	if receiver == null:
		return
	attack_targets_hit.append(target)
	receiver.take_hit(attack_damage, attack_knockback.y, attack_knockback.x * facing)
	attack_landed.emit(target)


func _stop_attack() -> void:
	attack_timer = 0.0
	attack_effect.hide()


# Like the dash: add your own "attack" action in the Input Map to override these.
func _add_attack_input() -> void:
	if InputMap.has_action("attack"):
		return
	InputMap.add_action("attack")
	for key: Key in [KEY_X, KEY_J]:
		var key_event := InputEventKey.new()
		key_event.physical_keycode = key
		InputMap.action_add_event("attack", key_event)
	var mouse_event := InputEventMouseButton.new()
	mouse_event.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("attack", mouse_event)
	var pad_event := InputEventJoypadButton.new()
	pad_event.button_index = JOY_BUTTON_B
	InputMap.action_add_event("attack", pad_event)


# --- Damage ---

# HitReceiverComponent sets velocity directly. If it changed since our last move,
# we were hit, so stop the current move and let the knockback play out.
func _check_knockback() -> void:
	if velocity.is_equal_approx(last_velocity):
		return
	_stop_attack()
	dash_timer = 0.0
	dash_glide_timer = 0.0
	is_jumping = false
	coyote_timer = 0.0
	control_lock_timer = knockback_lock_time


# --- Weight ---

func _land(fall_speed: float, direction: float) -> void:
	is_landing = direction == 0.0
	squash = landing_squash * clampf(fall_speed / max_fall_speed, 0.0, 1.0)
	if fall_speed >= hard_landing_speed and dash_glide_timer <= 0.0:
		velocity.x *= hard_landing_slowdown
		last_velocity = velocity   # our own change, not a knockback


# Squashes the sprite on landing and stretches it on takeoff, keeping the feet in place.
func _update_squash(delta: float) -> void:
	squash = lerpf(squash, 0.0, 1.0 - exp(-squash_recovery * delta))
	AnimatedSprite.scale = sprite_scale * Vector2(1.0 + squash, 1.0 - squash)
	AnimatedSprite.position.y = sprite_position.y + FEET_OFFSET * squash


# --- Animation ---

func _update_animation(direction: float) -> void:
	AnimatedSprite.flip_h = facing < 0.0
	AnimatedSprite.speed_scale = 1.0

	if dash_timer > 0.0:
		_play(_first_available("Dash", "Move"))
	elif attack_timer > 0.0:
		is_landing = false
		_play("Attack")
	elif is_wall_sliding:
		is_landing = false
		_play(_first_available("WallSlide", "Fall"))
	elif not is_on_floor():
		is_landing = false
		_play("Jump" if velocity.y < 0.0 else "Fall")
	elif direction != 0.0:
		is_landing = false
		_play("Move")
		# Match the leg speed to the actual running speed.
		AnimatedSprite.speed_scale = clampf(absf(velocity.x) / run_speed, 0.4, 1.0)
	elif is_landing:
		_play("Land")
	else:
		_play("Idle")


# Uses an animation if this character has it, or a stand-in if it does not.
func _first_available(animation_name: StringName, fallback: StringName) -> StringName:
	return animation_name if AnimatedSprite.sprite_frames.has_animation(animation_name) else fallback


func _play(animation_name: StringName) -> void:
	# A finished one-shot animation (jump, dash) holds its last frame.
	var loops := AnimatedSprite.sprite_frames.get_animation_loop(animation_name)
	if AnimatedSprite.animation != animation_name or (loops and not AnimatedSprite.is_playing()):
		AnimatedSprite.play(animation_name)


func _on_animation_finished() -> void:
	if AnimatedSprite.animation == &"Land":
		is_landing = false


func _on_player_died() -> void:
	print("Game Over!")

	_stop_attack()
	set_physics_process(false)
	hide()

	await get_tree().create_timer(3.0).timeout

	get_tree().reload_current_scene()
