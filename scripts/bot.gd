class_name Bot
extends CharacterBody3D

## Simple AI soldier. Walks to the control zone, holds it, and shoots enemies
## that come within 60 m and in front. Scans for targets four times a second.

const SPEED := 5.5
const ACCEL := 24.0
const GRAVITY := 20.0
const TURN_SPEED := 9.0

const SCAN_INTERVAL := 0.25
const VIEW_RANGE := 60.0
const HOLD_RADIUS := 35.0
const RESPAWN_TIME := 5.0
const FIRE_INTERVAL := 0.6
const SPREAD_DEGREES := 1.6
const BODY_HEIGHT := 1.8

const FLASH_COLOUR := Color(1.0, 0.82, 0.72)

var team := 0
var display_name := "Bot"
var kills := 0
var deaths := 0
var cash := Cash.new()
var locked := false
var health := Health.new()
var weapon := WeaponStats.new()
var spread := SPREAD_DEGREES
var spawn_position := Vector3.ZERO
var spawn_yaw := 0.0

var _target: Node3D
var _scan_left := 0.0
var _hold_goal := Vector3.ZERO
var _hold_left := 0.0
var _push_left := 0.0
var _push_sign := 1.0
var _stuck_time := 0.0

var _dead := false
var _respawn_left := 0.0
var _muzzle_flash_left := 0.0
var _hit_flash_left := 0.0

var _visual: Node3D
var _muzzle_flash: MeshInstance3D
var _team_material: StandardMaterial3D
var _base_colour := Color.WHITE
var _tracer_material: StandardMaterial3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	collision_layer = 1
	collision_mask = 3
	_rng.seed = int(global_position.x * 31.0 + global_position.z * 17.0 + float(team) * 101.0)
	weapon.fire_interval = FIRE_INTERVAL
	health.reset()
	weapon.reset()
	rotation.y = spawn_yaw
	add_to_group(Teams.MEMBER_GROUP)
	_build_visual()


func _physics_process(delta: float) -> void:
	weapon.update(delta)
	_update_flashes(delta)

	if _dead:
		update_respawn(delta)
		return

	if locked:
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y = maxf(velocity.y - GRAVITY * delta, -45.0)
			move_and_slide()
		return

	if not is_on_floor():
		velocity.y = maxf(velocity.y - GRAVITY * delta, -45.0)

	_scan_left -= delta
	if _scan_left <= 0.0:
		_scan_left = SCAN_INTERVAL
		_scan_for_target()
	_update_aim(delta)
	_update_movement(delta)

	move_and_slide()

	if _target != null and _can_shoot():
		_try_fire()


## Drives only the respawn timer. Tests call this directly.
func update_respawn(delta: float) -> bool:
	if not _dead:
		return false
	_respawn_left -= delta
	if _respawn_left <= 0.0:
		_respawn()
		return true
	return false


func take_damage(amount: float, attacker: Node = null) -> void:
	if _dead:
		return
	health.apply_damage(amount)
	_hit_flash_left = 0.12
	_team_material.albedo_color = FLASH_COLOUR
	if health.is_dead():
		_die(attacker)


## New round: team spawn, full health, full ammo and $10000.
func reset_for_round() -> void:
	_dead = false
	_respawn_left = 0.0
	locked = true
	_target = null
	_scan_left = 0.0
	_hold_left = 0.0
	_stuck_time = 0.0
	_push_left = 0.0
	health.reset()
	weapon.reset()
	cash.reset_for_round()
	kills = 0
	deaths = 0
	_team_material.albedo_color = _base_colour
	global_position = spawn_position
	rotation.y = spawn_yaw
	velocity = Vector3.ZERO
	_visual.visible = true
	var collision := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collision != null:
		collision.set_deferred("disabled", false)


func is_dead() -> bool:
	return _dead


func is_alive() -> bool:
	return not _dead


func body_visible() -> bool:
	return _visual.visible


func team_colour() -> Color:
	return _base_colour


func respawn_time_left() -> float:
	return _respawn_left


func _update_flashes(delta: float) -> void:
	if _muzzle_flash_left > 0.0:
		_muzzle_flash_left -= delta
		if _muzzle_flash_left <= 0.0:
			_muzzle_flash.visible = false
	if _hit_flash_left > 0.0:
		_hit_flash_left -= delta
		if _hit_flash_left <= 0.0 and not _dead:
			_team_material.albedo_color = _base_colour


# --- looking ------------------------------------------------------------

func _scan_for_target() -> void:
	var best: Node3D = null
	var best_distance := VIEW_RANGE
	var eye := global_position + Vector3(0.0, 1.45, 0.0)
	var forward := -global_basis.z

	for member in get_tree().get_nodes_in_group(Teams.MEMBER_GROUP):
		var candidate := member as Node3D
		if candidate == null or candidate == self:
			continue
		var team_value = candidate.get("team")
		if typeof(team_value) != TYPE_INT or team_value == team:
			continue
		if candidate.has_method("is_dead") and candidate.is_dead():
			continue
		var point := candidate.global_position + Vector3(0.0, 1.2, 0.0)
		var offset := point - eye
		var distance := offset.length()
		if distance < 1.0 or distance > VIEW_RANGE:
			continue
		var flat := Vector3(offset.x, 0.0, offset.z)
		if flat.length_squared() > 0.001 and forward.dot(flat.normalized()) < 0.25:
			continue
		if not _can_see(candidate, eye, point):
			continue
		if distance < best_distance:
			best_distance = distance
			best = candidate

	_target = best


func _can_see(candidate: Node3D, eye: Vector3, point: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(eye, point, 3)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit["collider"] == candidate


func _can_shoot() -> bool:
	if _target == null or _target.has_method("is_dead") and _target.is_dead():
		return false
	var offset := _target.global_position - global_position
	if Vector3(offset.x, 0.0, offset.z).length() > VIEW_RANGE:
		return false
	var flat := Vector3(offset.x, 0.0, offset.z)
	if flat.length_squared() < 0.01:
		return true
	return (-global_basis.z).dot(flat.normalized()) > 0.9


func _update_aim(delta: float) -> void:
	if _target == null:
		return
	var offset := _target.global_position - global_position
	offset.y = 0.0
	if offset.length_squared() > 0.01:
		var yaw := atan2(-offset.x, -offset.z)
		rotation.y = lerp_angle(rotation.y, yaw, TURN_SPEED * delta)


# --- moving -------------------------------------------------------------

func _update_movement(delta: float) -> void:
	var wish := Vector3.ZERO
	var goal := _goal_position(delta)
	var to_goal := Vector3(goal.x - global_position.x, 0.0, goal.z - global_position.z)
	if to_goal.length() > 1.2:
		wish = to_goal.normalized()
		if _target == null:
			var yaw := atan2(-wish.x, -wish.z)
			rotation.y = lerp_angle(rotation.y, yaw, 6.0 * delta)

	if _push_left > 0.0:
		_push_left -= delta
		var side := global_basis.x * _push_sign
		wish = (wish + side).normalized() if wish.length_squared() > 0.01 else side.normalized()

	if is_on_wall() and _push_left <= 0.0:
		_begin_push()

	if wish.length_squared() > 0.01 and is_on_floor():
		if Vector2(velocity.x, velocity.z).length() < 1.0:
			_stuck_time += delta
			if _stuck_time > 0.8:
				_stuck_time = 0.0
				_begin_push()
		else:
			_stuck_time = 0.0

	# Keep pushing towards the zone while fighting, just slower.
	var speed := SPEED if _target == null else SPEED * 0.55
	var desired := wish * speed
	velocity.x = move_toward(velocity.x, desired.x, ACCEL * delta)
	velocity.z = move_toward(velocity.z, desired.z, ACCEL * delta)


func _begin_push() -> void:
	_push_left = 0.7
	_push_sign = 1.0 if _rng.randf() < 0.5 else -1.0


func _goal_position(delta: float) -> Vector3:
	var flat := Vector2(global_position.x, global_position.z)
	var centre := Teams.ZONE_CENTRE
	if flat.distance_to(centre) > Teams.ZONE_SIZE * 0.5:
		return Vector3(centre.x, global_position.y, centre.y)

	_hold_left -= delta
	if _hold_left <= 0.0:
		var angle := _rng.randf() * TAU
		var radius := _rng.randf_range(3.0, HOLD_RADIUS)
		var spot := centre + Vector2(cos(angle), sin(angle)) * radius
		_hold_goal = Vector3(spot.x, global_position.y, spot.y)
		_hold_left = _rng.randf_range(3.0, 6.0)
	return _hold_goal


# --- shooting -----------------------------------------------------------

func _try_fire() -> void:
	if weapon.magazine <= 0:
		weapon.start_reload()
		return
	if not weapon.fire():
		return

	var audio := get_tree().get_first_node_in_group("audio") as AudioManager
	if audio != null:
		audio.play_3d("rifle_shot", global_position + Vector3(0.0, 1.35, 0.0),
				-11.0, 0.9 + _rng.randf() * 0.08)

	var eye := global_position + Vector3(0.0, 1.45, 0.0)
	var aim := _target.global_position + Vector3(0.0, 1.2, 0.0)
	var direction := (aim - eye).normalized()
	direction = _with_spread(direction)
	var end := eye + direction * VIEW_RANGE

	var query := PhysicsRayQueryParameters3D.create(eye, end, 3)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		end = hit["position"]
		var collider = hit["collider"]
		if collider != null and collider.has_method("take_damage") and not _is_friendly(collider):
			collider.take_damage(WeaponStats.DAMAGE, self)

	_show_muzzle_flash()
	_spawn_tracer(global_transform * Vector3(0.26, 1.32, -0.6), end)


func _with_spread(direction: Vector3) -> Vector3:
	if spread <= 0.0:
		return direction
	var yaw := deg_to_rad(_rng.randf_range(-spread, spread))
	var pitch := deg_to_rad(_rng.randf_range(-spread, spread))
	var right := direction.cross(Vector3.UP)
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	return direction.rotated(Vector3.UP, yaw).rotated(right.normalized(), pitch)


func _is_friendly(other: Object) -> bool:
	var other_team = other.get("team")
	return typeof(other_team) == TYPE_INT and other_team == team


# --- death and respawn --------------------------------------------------

func _die(attacker: Node = null) -> void:
	if _dead:
		return
	_dead = true
	deaths += 1
	_respawn_left = RESPAWN_TIME
	_target = null
	velocity = Vector3.ZERO
	_visual.visible = false
	_muzzle_flash.visible = false
	if attacker != null and attacker != self:
		var killer_count = attacker.get("kills")
		if typeof(killer_count) == TYPE_INT:
			attacker.set("kills", int(killer_count) + 1)
		var match_node := get_tree().get_first_node_in_group("match")
		if match_node != null and match_node.has_method("record_kill"):
			match_node.record_kill(attacker, self)
	var collision := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collision != null:
		collision.set_deferred("disabled", true)


func _respawn() -> void:
	_dead = false
	_respawn_left = 0.0
	_scan_left = 0.0
	_target = null
	_hold_left = 0.0
	_stuck_time = 0.0
	_push_left = 0.0
	health.reset()
	weapon.reset()
	_team_material.albedo_color = _base_colour
	global_position = spawn_position
	rotation.y = spawn_yaw
	velocity = Vector3.ZERO
	_visual.visible = true
	var collision := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collision != null:
		collision.set_deferred("disabled", false)


# --- looks --------------------------------------------------------------

func _show_muzzle_flash() -> void:
	_muzzle_flash.visible = true
	_muzzle_flash_left = 0.05


func _spawn_tracer(start: Vector3, end: Vector3) -> void:
	var length := start.distance_to(end)
	if length < 0.1 or get_parent() == null:
		return
	var direction := (end - start) / length
	var up := Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.03, 0.03, length)
	instance.mesh = box
	instance.material_override = _tracer_material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(instance)
	instance.global_transform = Transform3D(
			Basis.looking_at(direction, up), (start + end) * 0.5)
	get_tree().create_timer(0.06).timeout.connect(instance.queue_free)


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	_base_colour = Teams.COLORS[team]
	_team_material = StandardMaterial3D.new()
	_team_material.albedo_color = _base_colour
	_team_material.roughness = 0.85

	var dark := StandardMaterial3D.new()
	dark.albedo_color = _base_colour.darkened(0.45)
	dark.roughness = 0.9

	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.19, 0.20, 0.22)
	grey.roughness = 0.8

	var torso := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.27
	capsule.height = 1.0
	capsule.radial_segments = 10
	capsule.rings = 4
	torso.mesh = capsule
	torso.material_override = _team_material
	torso.position = Vector3(0.0, 1.1, 0.0)
	_visual.add_child(torso)

	_mesh_box(Vector3(0.17, 0.76, 0.2), Vector3(-0.13, 0.38, 0.0), dark)
	_mesh_box(Vector3(0.17, 0.76, 0.2), Vector3(0.13, 0.38, 0.0), dark)
	_mesh_box(Vector3(0.14, 0.7, 0.16), Vector3(-0.34, 1.15, 0.0), dark)
	_mesh_box(Vector3(0.14, 0.7, 0.16), Vector3(0.34, 1.15, 0.0), dark)
	_mesh_box(Vector3(0.24, 0.24, 0.24), Vector3(0.0, 1.66, 0.0), grey)
	_mesh_box(Vector3(0.29, 0.09, 0.29), Vector3(0.0, 1.8, 0.0), _team_material)
	_mesh_box(Vector3(0.06, 0.08, 0.58), Vector3(0.26, 1.32, -0.28), grey)
	_mesh_box(Vector3(0.03, 0.03, 0.3), Vector3(0.26, 1.32, 0.05), dark)

	_tracer_material = StandardMaterial3D.new()
	_tracer_material.albedo_color = Color(1.0, 0.9, 0.5)
	_tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_muzzle_flash = MeshInstance3D.new()
	var flash := BoxMesh.new()
	flash.size = Vector3(0.12, 0.12, 0.2)
	_muzzle_flash.mesh = flash
	var flash_material := StandardMaterial3D.new()
	flash_material.albedo_color = Color(1.0, 0.75, 0.25)
	flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_muzzle_flash.material_override = flash_material
	_muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_muzzle_flash.position = Vector3(0.26, 1.32, -0.6)
	_muzzle_flash.visible = false
	_visual.add_child(_muzzle_flash)


func _mesh_box(size: Vector3, at: Vector3, material: StandardMaterial3D) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	_visual.add_child(instance)
