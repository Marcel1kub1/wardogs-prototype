extends CanvasLayer

## On-screen controls hint, control zone scoreboard, health, ammo,
## death screen and a small debug readout.

@export var player_path: NodePath = ^"../Player"
@export var control_zone_path: NodePath = ^"../ControlZone"

@onready var _hint: Label = $Hint
@onready var _debug: Label = $Debug
@onready var _cash: Label = $Cash
@onready var _timer: Label = $Top/Timer
@onready var _zone: Label = $Top/Zone
@onready var _team: Label = $Top/Team
@onready var _winner: Label = $Winner
@onready var _health_fill: ColorRect = $Health/Fill
@onready var _health_number: Label = $Health/Number
@onready var _ammo: Label = $Ammo
@onready var _death: Control = $Death
@onready var _death_countdown: Label = $Death/Countdown
@onready var _score_labels: Array[Label] = [
	$Top/Scores/Alpha,
	$Top/Scores/Bravo,
	$Top/Scores/Charlie,
]

var _player: Player
var _control_zone: ControlZone


func _ready() -> void:
	_hint.text = "CONTROLS\nW A S D    move\nShift      sprint\nCtrl / C   crouch\nSpace      jump\nMouse      look\nLeft click fire\nRight click aim\nR          reload\nB          buy menu\nG          build menu\nE          jeep enter / exit\nEsc        free the cursor"
	_player = get_node_or_null(player_path) as Player
	_control_zone = get_node_or_null(control_zone_path) as ControlZone
	for team in Teams.COUNT:
		_score_labels[team].add_theme_color_override("font_color", Teams.COLORS[team])
	_winner.hide()
	_death.hide()


func _process(_delta: float) -> void:
	if _player != null:
		var position := _player.global_position
		var state := "air"
		if _player.is_dead():
			state = "dead"
		elif _player.is_crouching():
			state = "crouch"
		elif _player.is_on_floor():
			state = "walk"
		_debug.text = "pos   %.1f, %.1f, %.1f\nspeed %.1f m/s\nfps   %d\n%s" % [
			position.x, position.y, position.z,
			_player.horizontal_speed(),
			Engine.get_frames_per_second(),
			state,
		]
		_team.text = "YOU  " + str(Teams.NAMES[_player.team]).to_upper()
		_team.add_theme_color_override("font_color", _player.team_colour())
		_cash.text = "$%d" % _player.cash.balance

		var fraction := _player.health.fraction()
		_health_fill.size = Vector2(236.0 * fraction, 16.0)
		if fraction > 0.5:
			_health_fill.color = Color(0.32, 0.78, 0.36)
		elif fraction > 0.25:
			_health_fill.color = Color(0.92, 0.74, 0.24)
		else:
			_health_fill.color = Color(0.9, 0.3, 0.25)
		_health_number.text = str(int(round(_player.health.current)))

		var rifle := _player.get_rifle()
		if rifle != null:
			if rifle.weapon.is_reloading():
				_ammo.text = "RELOADING"
			else:
				_ammo.text = "%d / %d" % [rifle.weapon.magazine, rifle.weapon.reserve]

		_death.visible = _player.is_dead()
		if _death.visible:
			_death_countdown.text = "Respawning in %d" % int(ceil(_player.respawn_time_left()))

	if _control_zone == null:
		return
	var scoring := _control_zone.scoring
	var seconds := int(scoring.round_time)
	_timer.text = "ROUND  %02d:%02d" % [int(seconds / 60.0), seconds % 60]

	for team in Teams.COUNT:
		_score_labels[team].text = "%s  %d" % [str(Teams.NAMES[team]).to_upper(), scoring.scores[team]]

	if scoring.owner_team >= 0:
		_zone.text = "ZONE  " + str(Teams.NAMES[scoring.owner_team]).to_upper()
		_zone.add_theme_color_override("font_color", Teams.COLORS[scoring.owner_team])
	elif scoring.teams_present() > 1:
		_zone.text = "ZONE  CONTESTED"
		_zone.add_theme_color_override("font_color", ControlZone.NEUTRAL)
	else:
		_zone.text = "ZONE  NEUTRAL"
		_zone.add_theme_color_override("font_color", ControlZone.NEUTRAL)

	if scoring.winner >= 0:
		_winner.show()
		_winner.text = str(Teams.NAMES[scoring.winner]).to_upper() + " WINS THE ROUND"
		_winner.add_theme_color_override("font_color", Teams.COLORS[scoring.winner])
	else:
		_winner.hide()
