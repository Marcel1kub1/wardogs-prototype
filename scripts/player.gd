class_name Player
extends CharacterBody3D

## First-person movement: mouse look, walk, sprint, crouch, jump and gravity.
## Also holds health, death and respawn. The node origin is at the feet.

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.0
const CROUCH_SPEED := 2.5

const GROUND_ACCEL := 55.0
const GROUND_DECEL := 65.0
const AIR_ACCEL := 8.0
const AIR_DECEL := 2.5

const GRAVITY := 20.0
const MAX_FALL_SPEED := 45.0
const JUMP_VELOCITY := 6.4

const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.2
const STAND_EYE := 1.62
const CROUCH_EYE := 1.02
const EYE_SPEED := 8.0

const MOUSE_SENSITIVITY := 0.0022
const PITCH_LIMIT := 1.5533  # 89 degrees

const RESPAWN_TIME := 4.0
const WALK_STEP_INTERVAL := 0.5
const SPRINT_STEP_INTERVAL := 0.32

@onready var _head: Node3D = $Head
@onready var _arm: MeshInstance3D = $Head/Camera3D/TeamArm
@onready var _rifle: Rifle = $Head/Camera3D/Rifle
@onready var _collision: CollisionShape3D = $CollisionShape3D
@onready var _capsule: CapsuleShape3D = _collision.shape as CapsuleShape3D
@onready var _zone: ControlZone = get_parent().get_node_or_null("ControlZone") as ControlZone
@onready var build: BuildSystem = $Build as BuildSystem
@onready var _camera: Camera3D = $Head/Camera3D

var health := Health.new()
var cash := Cash.new()
var shop := Shop.new()
var spawn_position := Vector3.ZERO
var spawn_yaw := 0.0
var team := 0
var display_name := "Player"
var kills := 0
var deaths := 0
var last_killer := ""
var controls_enabled := true
var driving := false

var _crouching := false
var _pitch := 0.0
var _dead := false
var _respawn_left := 0.0
var _step_left := 0.0
var _last_step_loud := false


func _ready() -> void:
	# Own capsule resource, so changing height cannot affect another player.
	_capsule = _capsule.duplicate()
	_collision.shape = _capsule
	spawn_position = global_position
	add_to_group(Teams.MEMBER_GROUP)
	add_to_group("player")
	_arm.rotation_degrees = Vector3(-8.0, 16.0, 22.0)
	_arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_team(team)
	if _zone != null:
		_zone.scoring.round_started.connect(_on_round_started)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled or _dead:
		return
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var motion := event as InputEventMouseMotion
			rotate_y(-motion.relative.x * MOUSE_SENSITIVITY)
			_pitch = clampf(_pitch - motion.relative.y * MOUSE_SENSITIVITY,
					-PITCH_LIMIT, PITCH_LIMIT)
			_head.rotation.x = _pitch
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.is_pressed():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if _zone != null:
		cash.tick_zone(_zone.scoring.owner_team == team, delta)
	if _dead:
		_head.rotation.z = move_toward(_head.rotation.z, -1.15, 3.0 * delta)
		_head.position.y = move_toward(_head.position.y, 0.45, 2.5 * delta)
		update_death(delta)
		return
	_head.rotation.z = move_toward(_head.rotation.z, 0.0, 6.0 * delta)
	var eye := CROUCH_EYE if _crouching else STAND_EYE
	_head.position.y = move_toward(_head.position.y, eye, EYE_SPEED * delta)


## Runs the 4 second death timer. Tests call this directly.
func update_death(delta: float) -> bool:
	if not _dead:
		return false
	_respawn_left -= delta
	if _respawn_left <= 0.0:
		respawn()
		return true
	return false


func _physics_process(delta: float) -> void:
	if global_position.y < -40.0:
		respawn()

	var wish := Vector2.ZERO
	var wants_jump := false
	var wants_crouch := false
	if controls_enabled and not _dead:
		wish = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		wants_jump = Input.is_action_just_pressed("jump")
		wants_crouch = Input.is_action_pressed("crouch")

	_update_crouch(wants_crouch)

	if is_on_floor():
		if wants_jump:
			velocity.y = JUMP_VELOCITY
	else:
		velocity.y = maxf(velocity.y - GRAVITY * delta, -MAX_FALL_SPEED)

	var direction := transform.basis * Vector3(wish.x, 0.0, wish.y)
	direction.y = 0.0
	if direction.length_squared() > 0.0:
		direction = direction.normalized()

	var target := direction * _target_speed(wish)
	var rate := GROUND_ACCEL if not direction.is_zero_approx() else GROUND_DECEL
	if not is_on_floor():
		rate = AIR_ACCEL if not direction.is_zero_approx() else AIR_DECEL

	velocity.x = move_toward(velocity.x, target.x, rate * delta)
	velocity.z = move_toward(velocity.z, target.z, rate * delta)

	move_and_slide()
	_update_footsteps(delta)


func _target_speed(wish: Vector2) -> float:
	if _crouching:
		return CROUCH_SPEED
	if _sprint_allowed(wish):
		return SPRINT_SPEED
	return WALK_SPEED


func _sprint_allowed(wish: Vector2) -> bool:
	return wish.y < -0.1 and Input.is_action_pressed("sprint")


func _update_crouch(wants_crouch: bool) -> void:
	if wants_crouch and not _crouching:
		_set_crouching(true)
	elif not wants_crouch and _crouching:
		var rise := STAND_HEIGHT - CROUCH_HEIGHT
		if not test_move(global_transform, Vector3.UP * rise):
			_set_crouching(false)


func _set_crouching(value: bool) -> void:
	_crouching = value
	var height := CROUCH_HEIGHT if value else STAND_HEIGHT
	_capsule.height = height
	_collision.position.y = height * 0.5


func set_team(index: int) -> void:
	team = clampi(index, 0, Teams.COUNT - 1)
	display_name = str(Teams.NAMES[team]) + " Player"
	var colour: Color = Teams.COLORS[team]
	var material := _arm.material_override as StandardMaterial3D
	if material == null:
		material = StandardMaterial3D.new()
		material.roughness = 0.6
		_arm.material_override = material
	material.albedo_color = colour


func team_colour() -> Color:
	var material := _arm.material_override as StandardMaterial3D
	if material == null:
		return Teams.COLORS[team]
	return material.albedo_color


func set_spawn(point: Vector3, yaw: float = 0.0) -> void:
	spawn_position = point
	spawn_yaw = yaw
	global_position = point
	rotation.y = yaw
	velocity = Vector3.ZERO
	_pitch = 0.0
	_head.rotation = Vector3.ZERO
	reset_physics_interpolation()


## Moves the player without changing the team spawn (used by tests and tools).
func teleport_to(point: Vector3, yaw: float = 0.0) -> void:
	global_position = point
	rotation.y = yaw
	velocity = Vector3.ZERO
	_pitch = 0.0
	_head.rotation = Vector3.ZERO
	_head.position.y = STAND_EYE


func respawn() -> void:
	_dead = false
	_respawn_left = 0.0
	last_killer = ""
	health.reset()
	global_position = spawn_position
	rotation.y = spawn_yaw
	velocity = Vector3.ZERO
	_pitch = 0.0
	_head.rotation = Vector3.ZERO
	_head.position.y = STAND_EYE
	_set_crouching(false)
	controls_enabled = true
	_rifle.reset()
	reset_physics_interpolation()


func _on_round_started() -> void:
	cash.reset_for_round()


## New round: team spawn, full health, no armour, $10000 and full ammo.
func reset_for_round() -> void:
	_dead = false
	_respawn_left = 0.0
	health.reset()
	health.armour = 0.0
	cash.reset_for_round()
	kills = 0
	deaths = 0
	last_killer = ""
	var rifle := get_rifle()
	if rifle != null:
		rifle.reset()
	driving = false
	visible = true
	_collision.set_deferred("disabled", false)
	set_physics_process(true)
	global_position = spawn_position
	rotation.y = spawn_yaw
	velocity = Vector3.ZERO
	_pitch = 0.0
	_head.rotation = Vector3.ZERO
	_head.position.y = STAND_EYE
	_set_crouching(false)
	controls_enabled = false
	_camera.current = true
	reset_physics_interpolation()


func enter_vehicle(jeep: Node3D) -> void:
	driving = true
	controls_enabled = false
	visible = false
	velocity = Vector3.ZERO
	set_physics_process(false)
	_collision.set_deferred("disabled", true)
	global_position = jeep.global_position + Vector3(0.0, 0.4, 0.0)
	_pitch = 0.0
	_head.rotation = Vector3.ZERO


func leave_vehicle(at: Vector3, yaw: float) -> void:
	driving = false
	global_position = at
	rotation.y = yaw
	velocity = Vector3.ZERO
	visible = true
	_collision.set_deferred("disabled", false)
	set_physics_process(true)
	controls_enabled = true
	_pitch = 0.0
	_head.rotation = Vector3.ZERO
	_head.position.y = STAND_EYE
	_camera.current = true
	reset_physics_interpolation()


func is_driving() -> bool:
	return driving


func last_step_loud() -> bool:
	return _last_step_loud


func _update_footsteps(delta: float) -> void:
	if not controls_enabled or _dead or driving or not is_on_floor():
		_step_left = 0.0
		return
	var speed := horizontal_speed()
	if speed < 1.0:
		_step_left = 0.0
		return
	_step_left -= delta
	if _step_left > 0.0:
		return
	var loud := speed > WALK_SPEED + 0.6
	_step_left = SPRINT_STEP_INTERVAL if loud else WALK_STEP_INTERVAL
	_last_step_loud = loud
	var audio := get_tree().get_first_node_in_group("audio") as AudioManager
	if audio != null:
		audio.play_2d("step_loud" if loud else "step_soft",
				-7.0 if loud else -12.0, 1.05 if loud else 0.95)


func take_damage(amount: float, attacker: Node = null) -> void:
	if _dead:
		return
	if health.apply_damage(amount):
		_die(attacker)


func _die(attacker: Node = null) -> void:
	if _dead:
		return
	_dead = true
	_respawn_left = RESPAWN_TIME
	controls_enabled = false
	velocity = Vector3.ZERO
	deaths += 1
	last_killer = ""
	if attacker != null and attacker != self:
		var killer_name = attacker.get("display_name")
		if typeof(killer_name) == TYPE_STRING:
			last_killer = str(killer_name)
		var killer_count = attacker.get("kills")
		if typeof(killer_count) == TYPE_INT:
			attacker.set("kills", int(killer_count) + 1)
		var match_node := get_tree().get_first_node_in_group("match")
		if match_node != null and match_node.has_method("record_kill"):
			match_node.record_kill(attacker, self)


func add_recoil(degrees: float) -> void:
	if _dead:
		return
	_pitch = clampf(_pitch + deg_to_rad(degrees), -PITCH_LIMIT, PITCH_LIMIT)
	_head.rotation.x = _pitch


func is_dead() -> bool:
	return _dead


func respawn_time_left() -> float:
	return _respawn_left


func pitch_degrees() -> float:
	return rad_to_deg(_pitch)


func get_rifle() -> Rifle:
	return _rifle


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func capsule_height() -> float:
	return _capsule.height


func is_crouching() -> bool:
	return _crouching
