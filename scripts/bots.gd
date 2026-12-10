class_name BotField
extends Node3D

## Spawns three bots on each team at that team's spawn area.

const PER_TEAM := 3

var bots: Array[Bot] = []


func _ready() -> void:
	var terrain := get_parent().get_node_or_null("Terrain") as GreyboxTerrain
	if terrain == null:
		push_error("Bots needs a GreyboxTerrain sibling named Terrain.")
		return
	var scene := load("res://scenes/bot.tscn") as PackedScene
	for team in Teams.COUNT:
		var centre: Vector2 = Teams.SPAWNS[team]
		for index in PER_TEAM:
			var angle := TAU * float(index) / float(PER_TEAM) + 0.6
			var point := centre + Vector2(cos(angle), sin(angle)) * 4.0
			var ground := terrain.height_at(point.x, point.y)

			var bot := scene.instantiate() as Bot
			bot.team = team
			bot.display_name = "%s %d" % [Teams.NAMES[team], index + 1]
			bot.spawn_position = Vector3(point.x, ground + 0.2, point.y)
			bot.position = bot.spawn_position
			var to_zone := Teams.ZONE_CENTRE - point
			bot.spawn_yaw = atan2(-to_zone.x, -to_zone.y)
			add_child(bot)
			bots.append(bot)
