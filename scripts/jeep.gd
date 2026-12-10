class_name Jeep
extends CharacterBody3D

## Arcade jeep: box body, four wheels, a chase camera and a driver seat.
## The player drives; the passenger seat is left empty for now.

const LENGTH := 5.0
const WIDTH := 2.2
const HEIGHT := 1.9
const WHEEL_RADIUS := 0.45

const TOP_SPEED := 22.0
const REVERSE_SPEED := 8.0
const ACCEL := 12.0
const COAST := 6.0
const BRAKE := 28.0
const STEER_RATE := 1.8
const GRAVITY := 22.0

const MAX_HEALTH := 800.0
const RESPAWN_TIME := 15.0
const ENTER_RANGE := 7.0
const HIT_FLASH := 0.12
const BREAK_FLASH_TIME := 0.25

var team := 0
var health := MAX_HEALTH
var max_health := MAX_HEALTH
var spawn_position := Vector3.ZERO
var spawn_yaw := 0.0
var passenger: Node3D = null

var _terrain: GreyboxTerrain
var _driver: Player
var _speed := 0.0
var _broken := false
var _respawn_left := 0.0
var _hit_flash := 0.0
var _flash_left := 0.0
var _flash_node: MeshInstance3D
var _camera: Camera3D
var _collider: CollisionShape3D
var _body_material: StandardMaterial3D
var _team_colour := Color.WHITE
var _wheels: Array[MeshInstance3D] = []
var _front_pivots: Array[Node3D] = []
var _spin := 0.0
var _steer_visual := 0.0
var _engine: AudioStreamPlayer3D


func setup(team_index: int, at: Vector3, yaw: float, terrain: GreyboxTerrain) -> void:
	team = team_index
	add_to_group("jeeps")
	spawn_position = at
	spawn_yaw = yaw
	_terrain = terrain
	_team_colour = Teams.COLORS[team]
	collision_layer = 1
	collision_mask = 3
	floor_snap_length = 0.8
	floor_max_angle = 0.9
	up_direction = Vector3.UP
	_build()


func _create_engine() -> void:
	if _engine != null:
		return
	var audio := get_tree().get_first_node_in_group("audio") as AudioManager
	if audio == null:
		return
	var stream := audio.stream("engine_loop")
	if stream == null:
		return
	_engine = AudioStreamPlayer3D.new()
	_engine.stream = stream
	_engine.bus = "Master"
	_engine.unit_size = 18.0
	_engine.max_distance = 120.0
	_engine.volume_db = -60.0
	add_child(_engine)


func _process(delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash -= delta
		if _hit_flash <= 0.0:
			_body_material.albedo_color = _team_colour
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0 and _flash_node != null:
			_flash_node.queue_free()
			_flash_node = null
	if _broken:
		update_respawn(delta)
		return
	if _driver != null:
		_update_camera(delta)


func _physics_process(delta: float) -> void:
	if _broken:
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	if _driver != null:
		var throttle := Input.get_axis("move_back", "move_forward")
		var steer := Input.get_axis("move_right", "move_left")
		var handbrake := Input.is_action_pressed("jump")
		var target := 0.0
		if not handbrake:
			target = throttle * TOP_SPEED if throttle > 0.0 else throttle * REVERSE_SPEED
		var rate := ACCEL
		if handbrake:
			rate = BRAKE
		elif absf(throttle) < 0.01:
			rate = COAST
		_speed = move_toward(_speed, target, rate * delta)

		var direction := 1.0 if _speed >= 0.0 else -1.0
		var grip := clampf(absf(_speed) / 6.0, 0.0, 1.0)
		rotation.y = wrapf(rotation.y + steer * STEER_RATE * delta * grip * direction,
				-PI, PI)
		_steer_visual = lerpf(_steer_visual, steer * 0.5, minf(1.0, 8.0 * delta))
		_driver.global_position = global_position + Vector3(0.0, 0.35, 0.0)
	else:
		_speed = move_toward(_speed, 0.0, COAST * delta)
		_steer_visual = lerpf(_steer_visual, 0.0, minf(1.0, 8.0 * delta))

	var forward := -global_transform.basis.z
	velocity.x = forward.x * _speed
	velocity.z = forward.z * _speed
	move_and_slide()

	_spin += _speed * delta / WHEEL_RADIUS
	for wheel in _wheels:
		wheel.rotation.x = _spin
	for pivot in _front_pivots:
		pivot.rotation.y = _steer_visual
	_update_engine()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact"):
		return
	var team_menu := get_parent().get_node_or_null("TeamMenu")
	if team_menu != null and team_menu.has_method("is_open") and team_menu.is_open():
		return
	if _broken:
		return
	if _driver != null:
		_exit_vehicle()
		get_viewport().set_input_as_handled()
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null or player.is_driving() or player.is_dead():
		return
	if player.global_position.distance_to(global_position) > ENTER_RANGE:
		return
	_enter_vehicle(player)
	get_viewport().set_input_as_handled()


func take_damage(amount: float, _attacker: Node = null) -> void:
	if _broken or amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	_hit_flash = HIT_FLASH
	_body_material.albedo_color = Color(1.0, 0.55, 0.15)
	if health <= 0.0:
		_break()


## Runs the 15 second respawn timer. Tests call this directly.
func update_respawn(delta: float) -> bool:
	if not _broken:
		return false
	_respawn_left -= delta
	if _respawn_left > 0.0:
		return false
	respawn()
	return true


func respawn() -> void:
	_broken = false
	_respawn_left = 0.0
	health = max_health
	global_position = spawn_position
	rotation.y = spawn_yaw
	velocity = Vector3.ZERO
	visible = true
	_collider.set_deferred("disabled", false)
	set_physics_process(true)
	reset_physics_interpolation()


func _enter_vehicle(player: Player) -> void:
	_driver = player
	player.enter_vehicle(self)
	_speed = 0.0
	var behind := global_position + global_basis.z * 7.0 + Vector3.UP * 3.2
	_camera.global_position = behind
	_camera.look_at(global_position + Vector3.UP)
	_camera.current = true


## Clears the driver without moving the player. A new round calls this.
func force_exit() -> void:
	if _driver == null:
		return
	_driver = null
	_camera.current = false
	if _engine != null:
		_engine.stop()


func _exit_vehicle() -> void:
	if _driver == null:
		return
	var player := _driver
	_driver = null
	_camera.current = false
	var at := global_position + global_basis.x * 2.6
	at.y = _ground_at(at)
	player.leave_vehicle(at, rotation.y)


func _break() -> void:
	if _broken:
		return
	_broken = true
	health = 0.0
	_respawn_left = RESPAWN_TIME
	if _driver != null:
		_exit_vehicle()
	_spawn_break_flash()
	var field := get_tree().get_first_node_in_group("debris_field")
	if field != null and field.has_method("spawn"):
		field.spawn(global_position + Vector3(0.0, 1.0, 0.0),
				Color(0.95, 0.45, 0.10), 6)
	visible = false
	_collider.set_deferred("disabled", true)
	set_physics_process(false)
	if _engine != null:
		_engine.stop()
	var audio := get_tree().get_first_node_in_group("audio") as AudioManager
	if audio != null:
		audio.play_3d("jeep_break", global_position + Vector3.UP, -5.0)


func _update_camera(delta: float) -> void:
	var behind := global_position + global_basis.z * 7.0 + Vector3.UP * 3.2
	_camera.global_position = _camera.global_position.lerp(behind,
			minf(1.0, 6.0 * delta))
	_camera.look_at(global_position + Vector3.UP)


func _spawn_break_flash() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var flash := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(WIDTH + 0.6, HEIGHT + 0.8, LENGTH + 0.6)
	flash.mesh = box
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.45, 0.10, 0.75)
	flash.material_override = material
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(flash)
	flash.global_position = global_position + Vector3(0.0, HEIGHT * 0.5, 0.0)
	_flash_node = flash
	_flash_left = BREAK_FLASH_TIME


func _update_engine() -> void:
	if _engine == null:
		_create_engine()
	if _engine == null:
		return
	if _broken or _driver == null:
		if _engine.playing:
			_engine.stop()
		return
	if not _engine.playing:
		_engine.play()
	var ratio := clampf(absf(_speed) / TOP_SPEED, 0.0, 1.0)
	_engine.pitch_scale = 0.7 + ratio * 0.8
	_engine.volume_db = -16.0 + ratio * 8.0


func engine_playing() -> bool:
	return _engine != null and _engine.playing


func engine_pitch() -> float:
	return _engine.pitch_scale if _engine != null else 1.0


func engine_volume_db() -> float:
	return _engine.volume_db if _engine != null else -60.0


func _ground_at(at: Vector3) -> float:
	if _terrain != null:
		return _terrain.height_at(at.x, at.z) + 0.1
	return at.y


func _build() -> void:
	_collider = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 1.7, 4.6)
	_collider.shape = shape
	_collider.position = Vector3(0.0, 1.05, 0.0)
	add_child(_collider)

	_body_material = _material(_team_colour, 0.55)
	var dark := _material(Color(0.12, 0.12, 0.14), 0.7)
	var metal := _material(Color(0.32, 0.33, 0.35), 0.4)

	_add_box(Vector3(2.0, 0.55, 4.4), Vector3(0.0, 0.85, 0.0), _body_material)
	_add_box(Vector3(1.8, 0.5, 1.6), Vector3(0.0, 1.35, 1.1), _body_material)
	_add_box(Vector3(1.9, 0.3, 1.5), Vector3(0.0, 1.25, -1.5), _body_material)
	_add_box(Vector3(2.2, 0.22, 0.25), Vector3(0.0, 0.65, -2.35), dark)
	_add_box(Vector3(2.2, 0.22, 0.25), Vector3(0.0, 0.65, 2.35), dark)

	_add_box(Vector3(0.1, 0.35, 0.1), Vector3(-0.85, 1.72, 0.75), metal)
	_add_box(Vector3(0.1, 0.35, 0.1), Vector3(0.85, 1.72, 0.75), metal)
	_add_box(Vector3(1.8, 0.1, 0.1), Vector3(0.0, 1.9, 0.75), metal)

	var light := _unshaded(Color(1.0, 0.95, 0.7))
	_add_box(Vector3(0.22, 0.15, 0.06), Vector3(-0.68, 1.1, -2.21), light)
	_add_box(Vector3(0.22, 0.15, 0.06), Vector3(0.68, 1.1, -2.21), light)

	for x in [-1.0, 1.0]:
		for z in [-1.55, 1.55]:
			var pivot := Node3D.new()
			pivot.position = Vector3(x, WHEEL_RADIUS, z)
			add_child(pivot)
			var wheel := MeshInstance3D.new()
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = WHEEL_RADIUS
			cylinder.bottom_radius = WHEEL_RADIUS
			cylinder.height = 0.35
			cylinder.radial_segments = 12
			cylinder.rings = 1
			wheel.mesh = cylinder
			wheel.material_override = dark
			wheel.rotation.z = PI * 0.5
			pivot.add_child(wheel)
			_wheels.append(wheel)
			if z < 0.0:
				_front_pivots.append(pivot)

	_camera = Camera3D.new()
	_camera.name = "ChaseCamera"
	_camera.fov = 70.0
	_camera.current = false
	_camera.top_level = true
	add_child(_camera)


func _add_box(size: Vector3, at: Vector3, material: StandardMaterial3D) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = at
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)


func _material(colour: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	return material


func _unshaded(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


func team_colour() -> Color:
	return _team_colour


func speed() -> float:
	return _speed


func driver() -> Player:
	return _driver


func is_occupied() -> bool:
	return _driver != null


func is_driving() -> bool:
	return _driver != null


func is_broken() -> bool:
	return _broken


func flash_visible() -> bool:
	return _flash_node != null and is_instance_valid(_flash_node)
