class_name BuildSystem
extends Node3D

## Wall building for one player: item choice, the ghost, the spot checks that
## colour it green or red, the cash spend and the five piece limit.
## Bots know nothing about this; they only collide with the finished walls.

const GRID := 4.0
const AHEAD := 4.0
const MAX_DISTANCE := 8.0
const MAX_PIECES := 5
const FLAT_TOLERANCE := 0.35

const SAND_BAG := "sandbag_wall"
const CONCRETE := "concrete_wall"

const ITEMS := {
	SAND_BAG: {"name": "Sandbag wall", "price": 300},
	CONCRETE: {"name": "Concrete wall", "price": 600},
}
const ORDER := [SAND_BAG, CONCRETE]

const VALID_COLOUR := Color(0.25, 0.95, 0.35, 0.45)
const INVALID_COLOUR := Color(0.95, 0.20, 0.20, 0.45)

var _player: Player
var _terrain: GreyboxTerrain
var _ghost: MeshInstance3D
var _ghost_material: StandardMaterial3D
var _pieces: Array[BuildWall] = []
var _active := false
var _item := ""
var _base := Vector3.ZERO
var _base_ok := false
var _yaw := 0.0
var _ghost_yaw := 0.0


func _ready() -> void:
	_player = get_parent() as Player
	if _player != null:
		var world := _player.get_parent()
		if world != null:
			_terrain = world.get_node_or_null("Terrain") as GreyboxTerrain


func _process(_delta: float) -> void:
	if not _active:
		return
	if _player == null or _player.is_dead():
		cancel()
		return
	update_ghost()


func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return
	if event is InputEventMouseButton and event.pressed:
		var button := event as InputEventMouseButton
		match button.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				turn_ghost(PI * 0.5)
			MOUSE_BUTTON_WHEEL_DOWN:
				turn_ghost(-PI * 0.5)
			MOUSE_BUTTON_LEFT:
				place()
			MOUSE_BUTTON_RIGHT:
				cancel()
			_:
				return
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		cancel()
		get_viewport().set_input_as_handled()


## Starts a ghost for one of the build items. Used by the build menu.
func select(id: String) -> bool:
	if _player == null or not ITEMS.has(id):
		return false
	_item = id
	_active = true
	_yaw = roundf(_player.rotation.y / (PI * 0.5)) * (PI * 0.5)
	if _ghost == null:
		_build_ghost()
	_ghost.visible = true
	update_ghost()
	return true


func cancel() -> void:
	_active = false
	_item = ""
	_base_ok = false
	if _ghost != null:
		_ghost.visible = false


func is_active() -> bool:
	return _active


func current_item() -> String:
	return _item


func price() -> int:
	if ITEMS.has(_item):
		return ITEMS[_item]["price"]
	return 0


func turn_ghost(step: float) -> void:
	if not _active:
		return
	_yaw = wrapf(_yaw + step, -PI, PI)
	update_ghost()


## Moves the ghost 4 m ahead, snaps it to the grid and colours it.
func update_ghost() -> void:
	if not _active or _player == null:
		return
	if _ghost == null:
		_build_ghost()

	var forward := -_player.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.01:
		forward = Vector3.FORWARD
	forward = forward.normalized()

	var target := _player.global_position + forward * AHEAD
	var x := roundf(target.x / GRID) * GRID
	var z := roundf(target.z / GRID) * GRID
	_ghost_yaw = _yaw

	if _terrain != null:
		_base = Vector3(x, _terrain.height_at(x, z) + 0.01, z)
		_base_ok = true
	else:
		var hit := _ray_down(x, z)
		_base_ok = not hit.is_empty()
		if _base_ok:
			var point: Vector3 = hit["position"]
			_base = Vector3(x, point.y + 0.01, z)
		else:
			_base = Vector3(x, _player.global_position.y, z)

	_ghost.global_position = _base + Vector3(0.0, BuildWall.HEIGHT * 0.5, 0.0)
	_ghost.rotation.y = _ghost_yaw
	_ghost_material.albedo_color = VALID_COLOUR if can_place() else INVALID_COLOUR


func can_place() -> bool:
	if not _active or not _base_ok or _player == null or _player.is_dead():
		return false
	var flat := Vector2(_base.x - _player.global_position.x, _base.z - _player.global_position.z)
	var distance := flat.length()
	if distance < 1.0 or distance > MAX_DISTANCE:
		return false
	if _player.cash.balance < price():
		return false
	if not _ground_is_flat():
		return false
	return not _overlaps()


## Places the wall at the ghost spot. Takes the cash only when the spot is good.
func place() -> bool:
	if not can_place():
		return false
	var world := _player.get_parent()
	if world == null:
		return false
	if not _player.cash.spend(price()):
		return false

	var wall := BuildWall.new()
	wall.setup(_item)
	wall.transform = Transform3D(Basis(Vector3.UP, _ghost_yaw), _base)
	world.add_child(wall)
	wall.reset_physics_interpolation()
	wall.broken.connect(_on_piece_broken)
	_pieces.append(wall)

	while _pieces.size() > MAX_PIECES:
		var oldest: BuildWall = _pieces.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()

	update_ghost()
	return true


func _on_piece_broken(wall: BuildWall) -> void:
	_pieces.erase(wall)


func piece_count() -> int:
	return _pieces.size()


func piece_nodes() -> Array[BuildWall]:
	return _pieces.duplicate()


func ghost_visible() -> bool:
	return _ghost != null and _ghost.visible


func ghost_position() -> Vector3:
	return _base


func ghost_yaw() -> float:
	return _ghost_yaw


func ghost_colour() -> Color:
	if _ghost_material == null:
		return Color.WHITE
	return _ghost_material.albedo_color


func _ray_down(x: float, z: float) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(
			Vector3(x, 80.0, z), Vector3(x, -20.0, z), 1)
	query.exclude = [_player.get_rid()]
	return _player.get_world_3d().direct_space_state.intersect_ray(query)


func _ground_is_flat() -> bool:
	var basis := Basis(Vector3.UP, _ghost_yaw)
	var low := 1.0e9
	var high := -1.0e9
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var corner := _base + basis * Vector3(1.9 * sx, 0.0, 0.15 * sz)
			var y: float
			if _terrain != null:
				y = _terrain.height_at(corner.x, corner.z)
			else:
				var hit := _ray_down(corner.x, corner.z)
				if hit.is_empty():
					return false
				y = hit["position"].y
			low = minf(low, y)
			high = maxf(high, y)
	return high - low <= FLAT_TOLERANCE


func _overlaps() -> bool:
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.6, 2.2, 0.28)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis(Vector3.UP, _ghost_yaw),
			_base + Vector3(0.0, 1.3, 0.0))
	query.collision_mask = 1
	query.exclude = [_player.get_rid()]
	var hits := _player.get_world_3d().direct_space_state.intersect_shape(query)
	return not hits.is_empty()


func _build_ghost() -> void:
	_ghost = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(BuildWall.WIDTH, BuildWall.HEIGHT, BuildWall.THICKNESS)
	_ghost.mesh = box
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ghost_material.albedo_color = VALID_COLOUR
	_ghost.material_override = _ghost_material
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.top_level = true
	_ghost.visible = false
	add_child(_ghost)
