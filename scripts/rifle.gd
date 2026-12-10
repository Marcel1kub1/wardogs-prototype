class_name Rifle
extends Node3D

## First-person rifle: box model, hitscan ray, ammo, aim zoom and effects.

const HIP_POSITION := Vector3(0.28, -0.19, -0.55)
const AIM_POSITION := Vector3(0.02, -0.105, -0.45)
const HIP_FOV := 75.0
const AIM_FOV := 55.0
const RECOIL_DEGREES := 0.6
const FLASH_TIME := 0.05

var weapon := WeaponStats.new()
var enabled := true

var _player: Player
var _buy_menu: BuyMenu
var _camera: Camera3D
var _muzzle: Marker3D
var _muzzle_flash: MeshInstance3D
var _flash_left := 0.0
var _kick := 0.0
var _aiming := false
var _tracer_material: StandardMaterial3D
var _spark_material: StandardMaterial3D


func _ready() -> void:
	_player = get_node("../../..") as Player
	_buy_menu = _player.get_parent().get_node_or_null("BuyMenu") as BuyMenu
	_camera = get_parent() as Camera3D
	_build_model()
	_build_effects_materials()
	reset()


func _process(delta: float) -> void:
	weapon.update(delta)

	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_muzzle_flash.visible = false

	var usable := enabled and _player != null and _player.controls_enabled and not _player.is_dead()
	if usable and _buy_menu != null and _buy_menu.is_open():
		usable = false
	if usable and _player.build != null and _player.build.is_active():
		usable = false
	if not usable:
		_aiming = false
	else:
		_aiming = Input.is_action_pressed("aim")
		if Input.is_action_pressed("fire"):
			fire_shot()
		if Input.is_action_just_pressed("reload"):
			reload()

	_update_pose(delta)


func _update_pose(delta: float) -> void:
	var target := AIM_POSITION if _aiming else HIP_POSITION
	target.z += _kick
	position = position.lerp(target, minf(1.0, 14.0 * delta))
	rotation.x = lerpf(rotation.x, -_kick * 1.5, minf(1.0, 14.0 * delta))
	_kick = move_toward(_kick, 0.0, 0.9 * delta)
	if _camera != null:
		var fov := AIM_FOV if _aiming else HIP_FOV
		_camera.fov = lerpf(_camera.fov, fov, minf(1.0, 12.0 * delta))


## One shot if the ammo and cooldown allow it. Returns true when it fired.
func fire_shot() -> bool:
	if not weapon.fire():
		return false
	var heavy := weapon.damage > WeaponStats.DAMAGE
	var audio := _audio()
	if audio != null:
		audio.play_2d("heavy_shot" if heavy else "rifle_shot",
				-5.0 if heavy else -6.0, 0.85 if heavy else 1.0)
	_muzzle_flash.visible = true
	_flash_left = FLASH_TIME
	_kick = minf(_kick + 0.06, 0.16)
	_shoot_ray()
	if _player != null:
		_player.add_recoil(RECOIL_DEGREES)
	return true


## Starts a reload and plays its two mechanical clicks.
func reload() -> bool:
	if not weapon.start_reload():
		return false
	var audio := _audio()
	if audio != null:
		audio.play_2d("reload_click", -10.0)
	return true


func reset() -> void:
	weapon.reset()
	_flash_left = 0.0
	_kick = 0.0
	_aiming = false
	position = HIP_POSITION
	rotation = Vector3.ZERO
	if _muzzle_flash != null:
		_muzzle_flash.visible = false
	if _camera != null:
		_camera.fov = HIP_FOV


func is_muzzle_flash_visible() -> bool:
	return _muzzle_flash != null and _muzzle_flash.visible


func _shoot_ray() -> void:
	if _camera == null or _player == null:
		return
	var from := _camera.global_position
	var direction := -_camera.global_basis.z
	var to := from + direction * WeaponStats.RANGE
	var space := _player.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.exclude = [_player.get_rid()]
	var hit := space.intersect_ray(query)

	var end := to
	if not hit.is_empty():
		end = hit["position"]
		var collider = hit["collider"]
		if collider != null and collider.has_method("take_damage"):
			var was_alive := true
			if collider.has_method("is_dead"):
				was_alive = not collider.is_dead()
			var enemy := false
			var other_team = collider.get("team")
			if typeof(other_team) == TYPE_INT and _player != null:
				enemy = int(other_team) != _player.team
			collider.take_damage(weapon.damage, _player)
			var killed_now: bool = was_alive and collider.has_method("is_dead") \
					and collider.is_dead()
			if enemy:
				var audio := _audio()
				if audio != null:
					audio.play_2d("kill_thud" if killed_now else "hit_click",
							-8.0 if killed_now else -12.0)
			if killed_now:
				_award_kill()
		_spawn_spark(end)

	_spawn_tracer(_muzzle.global_position, end)


func _audio() -> AudioManager:
	return get_tree().get_first_node_in_group("audio") as AudioManager


func _award_kill() -> void:
	if _player != null:
		_player.cash.add(Cash.KILL_REWARD)


func _spawn_tracer(start: Vector3, end: Vector3) -> void:
	var length := start.distance_to(end)
	if length < 0.1 or _player == null or _player.get_parent() == null:
		return
	var direction := (end - start) / length
	var up := Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT

	var instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.03, 0.03, length)
	instance.mesh = box
	instance.material_override = _tracer_material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_player.get_parent().add_child(instance)
	instance.global_transform = Transform3D(
			Basis.looking_at(direction, up), (start + end) * 0.5)
	get_tree().create_timer(0.06).timeout.connect(instance.queue_free)


func _spawn_spark(at: Vector3) -> void:
	if _player == null or _player.get_parent() == null:
		return
	var instance := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.07
	sphere.height = 0.14
	sphere.radial_segments = 6
	sphere.rings = 3
	instance.mesh = sphere
	instance.material_override = _spark_material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_player.get_parent().add_child(instance)
	instance.global_position = at
	get_tree().create_timer(0.12).timeout.connect(instance.queue_free)


func _build_model() -> void:
	var body := _material(Color(0.16, 0.17, 0.18), 0.6)
	var metal := _material(Color(0.09, 0.10, 0.11), 0.4)
	var accent := _material(Color(0.27, 0.29, 0.31), 0.55)

	_add_box(Vector3(0.07, 0.10, 0.46), Vector3(0.0, 0.0, 0.0), body)
	_add_box(Vector3(0.055, 0.055, 0.32), Vector3(0.0, 0.005, -0.37), accent)
	_add_box(Vector3(0.032, 0.032, 0.42), Vector3(0.0, 0.02, -0.63), metal)
	_add_box(Vector3(0.06, 0.10, 0.26), Vector3(0.0, -0.02, 0.33), body)
	_add_box(Vector3(0.05, 0.17, 0.09), Vector3(0.0, -0.12, 0.10), body)
	_add_box(Vector3(0.05, 0.20, 0.10), Vector3(0.0, -0.13, -0.06), metal)
	_add_box(Vector3(0.026, 0.055, 0.15), Vector3(0.0, 0.075, -0.10), metal)

	_muzzle = Marker3D.new()
	_muzzle.position = Vector3(0.0, 0.02, -0.86)
	add_child(_muzzle)

	_muzzle_flash = MeshInstance3D.new()
	var flash_mesh := BoxMesh.new()
	flash_mesh.size = Vector3(0.14, 0.14, 0.22)
	_muzzle_flash.mesh = flash_mesh
	_muzzle_flash.material_override = _unshaded(Color(1.0, 0.75, 0.25))
	_muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_muzzle_flash.position = _muzzle.position
	_muzzle_flash.visible = false
	add_child(_muzzle_flash)


func _build_effects_materials() -> void:
	_tracer_material = _unshaded(Color(1.0, 0.9, 0.5))
	_spark_material = _unshaded(Color(1.0, 0.55, 0.2))


func _add_box(size: Vector3, at: Vector3, material: StandardMaterial3D) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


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
