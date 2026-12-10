class_name Breakable
extends StaticBody3D

## Shared damage, hit flash, crack look and break for walls and props.
## A broken piece hides, loses its collision, throws debris and frees itself.

signal broken(piece)

const FLASH_TIME := 0.12
const FLASH_COLOUR := Color(1.0, 0.88, 0.65)

var health := 100.0
var max_health := 100.0
var crack_size := Vector3(1.0, 1.0, 0.2)

var _material: StandardMaterial3D
var _base_colour := Color.WHITE
var _cracked_colour := Color(0.2, 0.2, 0.2)
var _debris_colour := Color.GRAY
var _flash_left := 0.0
var _broken := false
var _cracked := false
var _crack_nodes: Array[MeshInstance3D] = []


func configure(hp: float, colour: Color, debris: Color, size: Vector3) -> void:
	max_health = hp
	health = hp
	_base_colour = colour
	_debris_colour = debris
	_cracked_colour = colour.darkened(0.45)
	crack_size = size


func _process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_flash_left = 0.0
			_apply_colour()


func take_damage(amount: float, _attacker: Node = null) -> void:
	if _broken or amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	_flash_left = FLASH_TIME
	if health > 0.0 and health <= max_health * 0.5 and not _cracked:
		_cracked = true
		_show_cracks()
	_apply_colour()
	if health <= 0.0:
		_break()


func is_broken() -> bool:
	return _broken


func is_cracked() -> bool:
	return _cracked


func is_flashing() -> bool:
	return _flash_left > 0.0


func colour() -> Color:
	if _material == null:
		return Color.WHITE
	return _material.albedo_color


func _apply_colour() -> void:
	if _material == null:
		return
	if _flash_left > 0.0:
		_material.albedo_color = FLASH_COLOUR
	elif _cracked:
		_material.albedo_color = _cracked_colour
	else:
		_material.albedo_color = _base_colour


func _show_cracks() -> void:
	if not _crack_nodes.is_empty():
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.07, 0.06, 0.05)
	material.roughness = 1.0
	for i in 3:
		var bar := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(crack_size.x * 0.26, 0.07, 0.03)
		bar.mesh = box
		bar.material_override = material
		bar.position = Vector3(
			randf_range(-0.22, 0.22) * crack_size.x,
			crack_size.y * 0.5 + randf_range(-0.22, 0.22) * crack_size.y,
			crack_size.z * 0.5 + 0.03)
		bar.rotation.z = randf_range(-0.8, 0.8)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bar)
		_crack_nodes.append(bar)


func _break() -> void:
	if _broken:
		return
	_broken = true
	health = 0.0
	collision_layer = 0
	visible = false

	var field := get_tree().get_first_node_in_group("debris_field")
	if field != null and field.has_method("spawn"):
		var lift := clampf(crack_size.y * 0.4, 0.3, 1.2)
		field.spawn(global_position + Vector3(0.0, lift, 0.0), _debris_colour,
				randi_range(4, 6))

	var audio := get_tree().get_first_node_in_group("audio") as AudioManager
	if audio != null:
		audio.play_3d("break_rumble", global_position + Vector3.UP * 0.6, -8.0)

	broken.emit(self)
	queue_free()
