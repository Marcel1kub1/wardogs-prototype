class_name TeamSpawns
extends Node3D

## Builds the three team spawn areas: a coloured ground circle and simple poles.
## Nothing here has collision, so the player never snags on a marker.

const CIRCLE_RADIUS := 12.0
const POLE_COUNT := 6
const POLE_HEIGHT := 4.5

var _terrain: GreyboxTerrain
var _materials := {}


func _ready() -> void:
	_terrain = get_parent().get_node_or_null("Terrain") as GreyboxTerrain
	if _terrain == null:
		push_error("TeamSpawns needs a GreyboxTerrain sibling named Terrain.")
		return
	for team in Teams.COUNT:
		_build_marker(team)


func spawn_position(team: int) -> Vector3:
	var point: Vector2 = Teams.SPAWNS[team]
	return Vector3(point.x, _terrain.height_at(point.x, point.y), point.y)


func spawn_yaw(team: int) -> float:
	var point: Vector2 = Teams.SPAWNS[team]
	var to_zone: Vector2 = Teams.ZONE_CENTRE - point
	return atan2(-to_zone.x, -to_zone.y)


func _build_marker(team: int) -> void:
	var point: Vector2 = Teams.SPAWNS[team]
	var ground := _terrain.height_at(point.x, point.y)
	var colour: Color = Teams.COLORS[team]

	var circle := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = CIRCLE_RADIUS
	disc.bottom_radius = CIRCLE_RADIUS
	disc.height = 0.08
	disc.radial_segments = 40
	disc.rings = 1
	circle.mesh = disc
	circle.position = Vector3(point.x, ground + 0.05, point.y)
	circle.material_override = _material("circle", colour, true, 0.55)
	add_child(circle)

	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.10
	pole_mesh.bottom_radius = 0.13
	pole_mesh.height = POLE_HEIGHT
	pole_mesh.radial_segments = 6
	pole_mesh.rings = 1

	var banner_mesh := BoxMesh.new()
	banner_mesh.size = Vector3(0.9, 0.6, 0.06)

	for index in POLE_COUNT:
		var angle := TAU * float(index) / float(POLE_COUNT)
		var offset := Vector2(cos(angle), sin(angle)) * (CIRCLE_RADIUS - 0.8)
		var base := Vector3(point.x + offset.x, ground, point.y + offset.y)

		var pole := MeshInstance3D.new()
		pole.mesh = pole_mesh
		pole.position = base + Vector3(0.0, POLE_HEIGHT * 0.5, 0.0)
		pole.material_override = _material("pole", colour, false, 1.0)
		add_child(pole)

		var banner := MeshInstance3D.new()
		banner.mesh = banner_mesh
		banner.position = base + Vector3(0.0, POLE_HEIGHT - 0.6, 0.0)
		banner.rotation.y = -angle
		banner.material_override = _material("banner", colour, true, 1.0)
		add_child(banner)


func _material(kind: String, colour: Color, unshaded: bool, alpha: float) -> StandardMaterial3D:
	var key := "%s_%s_%.2f" % [kind, colour.to_html(), alpha]
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(colour.r, colour.g, colour.b, alpha)
	material.roughness = 0.7
	if unshaded:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_materials[key] = material
	return material
