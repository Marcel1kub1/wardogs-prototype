class_name DummyTarget
extends StaticBody3D

## Simple human-height target. Takes 34 damage per rifle hit, flashes when hit,
## and comes back 5 seconds after it dies.

const RESPAWN_TIME := 5.0
const FLASH_TIME := 0.12
const BASE_COLOUR := Color(0.62, 0.60, 0.54)
const FLASH_COLOUR := Color(1.0, 0.32, 0.22)

var health := Health.new()

var _dead := false
var _respawn_left := 0.0
var _flash_left := 0.0
var _material: StandardMaterial3D
var _collision: CollisionShape3D


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	_material = StandardMaterial3D.new()
	_material.albedo_color = BASE_COLOUR
	_material.roughness = 0.85
	_build()
	health.reset()


func _process(delta: float) -> void:
	update_target(delta)


## Drives the flash and respawn timers. Tests call this with their own timing.
func update_target(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0 and not _dead:
			_material.albedo_color = BASE_COLOUR
	if _dead:
		_respawn_left -= delta
		if _respawn_left <= 0.0:
			_respawn()


func take_damage(amount: float, _attacker: Node = null) -> void:
	if _dead:
		return
	health.apply_damage(amount)
	_flash_left = FLASH_TIME
	_material.albedo_color = FLASH_COLOUR
	if health.is_dead():
		_die()


func is_alive() -> bool:
	return not _dead


func is_flashing() -> bool:
	return _flash_left > 0.0


func respawn_left() -> float:
	return _respawn_left


func current_colour() -> Color:
	return _material.albedo_color


func _die() -> void:
	_dead = true
	_respawn_left = RESPAWN_TIME
	visible = false
	_collision.set_deferred("disabled", true)


func _respawn() -> void:
	_dead = false
	_respawn_left = 0.0
	_flash_left = 0.0
	health.reset()
	_material.albedo_color = BASE_COLOUR
	visible = true
	_collision.set_deferred("disabled", false)


func _build() -> void:
	_collision = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.9, 1.8, 0.5)
	_collision.shape = shape
	_collision.position = Vector3(0.0, 0.9, 0.0)
	add_child(_collision)

	_add_box(Vector3(0.55, 0.85, 0.3), Vector3(0.0, 1.2, 0.0))
	_add_box(Vector3(0.14, 0.65, 0.14), Vector3(-0.36, 1.15, 0.0))
	_add_box(Vector3(0.14, 0.65, 0.14), Vector3(0.36, 1.15, 0.0))
	_add_box(Vector3(0.16, 0.7, 0.18), Vector3(-0.14, 0.42, 0.0))
	_add_box(Vector3(0.16, 0.7, 0.18), Vector3(0.14, 0.42, 0.0))

	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.17
	sphere.height = 0.34
	sphere.radial_segments = 8
	sphere.rings = 4
	head.mesh = sphere
	head.material_override = _material
	head.position = Vector3(0.0, 1.78, 0.0)
	add_child(head)

	var base := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.3
	disc.bottom_radius = 0.38
	disc.height = 0.1
	disc.radial_segments = 12
	disc.rings = 1
	base.mesh = disc
	base.material_override = _material
	base.position = Vector3(0.0, 0.05, 0.0)
	add_child(base)


func _add_box(size: Vector3, at: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _material
	instance.position = at
	add_child(instance)
