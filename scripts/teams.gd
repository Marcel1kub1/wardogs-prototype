class_name Teams
extends RefCounted

## Shared team and control zone data. Used by the terrain, the spawn markers,
## the player, the zone and the HUD so they cannot disagree.

const NAMES := ["Alpha", "Bravo", "Charlie"]
const COLORS := [
	Color(0.20, 0.47, 1.00),  # Alpha: blue
	Color(0.95, 0.24, 0.20),  # Bravo: red
	Color(0.25, 0.82, 0.35),  # Charlie: green
]
const SPAWNS := [
	Vector2(0.0, -300.0),
	Vector2(-260.0, 150.0),
	Vector2(260.0, 150.0),
]
const COUNT := 3
const MEMBER_GROUP := "team_members"

const ZONE_CENTRE := Vector2(0.0, 0.0)
const ZONE_SIZE := 200.0
const WIN_SCORE := 100
const WINNER_TIME := 5.0
