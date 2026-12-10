class_name ControlZone
extends Node3D

## 200 x 200 m control zone: four tall thin marker walls you can walk through,
## a flag in the middle, and the scoring driver.

const BORDER_HEIGHT := 12.0
const BORDER_THICKNESS := 0.6
const NEUTRAL := Color(0.85, 0.88, 0.92)

var scoring := ControlScoring.new()

var _border_material: StandardMaterial3D
var _post_material: StandardMaterial3D
var _flag_material: StandardMaterial3D
var _shown_owner := -2


func _ready() -> void:
	var terrain := get_parent().get_node_or_null("Terrain") as GreyboxTerrain
	if terrain != null:
		var centre := Teams.ZONE_CENTRE
		global_position = Vector3(centre.x, terrain.height_at(centre.x, centre.y), centre.y)
	scoring.centre = global_position
	scoring.half_size = Teams.ZONE_SIZE * 0.5
	_build_border()
	_build_flag()
	_apply_colour(scoring.owner_team, true)


func _process(delta: float) -> void:
	advance(delta)


## One scoring step. Tests call this directly, with their own timing.
func advance(delta: float) -> void:
	scoring.update(delta, get_tree().get_nodes_in_group(Teams.MEMBER_GROUP))
	_apply_colour(scoring.owner_team)


## Colour currently shown on the flag and the border (team colour or neutral).
func display_colour() -> Color:
	return _flag_material.albedo_color


func _build_border() -> void:
	_border_material = StandardMaterial3D.new()
	_border_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_border_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_border_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_border_material.albedo_color = Color(NEUTRAL.r, NEUTRAL.g, NEUTRAL.b, 0.22)

	_post_material = StandardMaterial3D.new()
	_post_material.albedo_color = NEUTRAL
	_post_material.roughness = 0.6

	var side := Teams.ZONE_SIZE
	var half := side * 0.5
	for index in 4:
		var wall := MeshInstance3D.new()
		var box := BoxMesh.new()
		if index < 2:
			box.size = Vector3(BORDER_THICKNESS, BORDER_HEIGHT, side)
			wall.position = Vector3(-half if index == 0 else half, BORDER_HEIGHT * 0.5, 0.0)
		else:
			box.size = Vector3(side, BORDER_HEIGHT, BORDER_THICKNESS)
			wall.position = Vector3(0.0, BORDER_HEIGHT * 0.5, -half if index == 2 else half)
		wall.mesh = box
		wall.material_override = _border_material
		wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wall)

	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.25
	post_mesh.bottom_radius = 0.25
	post_mesh.height = BORDER_HEIGHT + 2.0
	post_mesh.radial_segments = 8
	post_mesh.rings = 1
	for x_sign in [-1, 1]:
		for z_sign in [-1, 1]:
			var post := MeshInstance3D.new()
			post.mesh = post_mesh
			post.position = Vector3(half * x_sign, (BORDER_HEIGHT + 2.0) * 0.5, half * z_sign)
			post.material_override = _post_material
			add_child(post)


func _build_flag() -> void:
	var pole_material := StandardMaterial3D.new()
	pole_material.albedo_color = Color(0.52, 0.53, 0.55)
	pole_material.roughness = 0.5

	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.10
	pole_mesh.bottom_radius = 0.16
	pole_mesh.height = 9.0
	pole_mesh.radial_segments = 8
	pole_mesh.rings = 1
	pole.mesh = pole_mesh
	pole.position = Vector3(0.0, 4.5, 0.0)
	pole.material_override = pole_material
	add_child(pole)

	_flag_material = StandardMaterial3D.new()
	_flag_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flag_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flag_material.albedo_color = NEUTRAL

	var flag := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(4.0, 2.4)
	flag.mesh = quad
	flag.position = Vector3(2.1, 7.4, 0.0)
	flag.material_override = _flag_material
	flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flag)


func _apply_colour(team: int, force := false) -> void:
	if team == _shown_owner and not force:
		return
	_shown_owner = team
	var colour: Color = NEUTRAL
	if team >= 0:
		colour = Teams.COLORS[team]
	_border_material.albedo_color = Color(colour.r, colour.g, colour.b, 0.22)
	_post_material.albedo_color = colour
	_flag_material.albedo_color = colour
