extends CanvasLayer

## Start menu with one button per team. Team Alpha is the default: press Esc to
## begin without picking, and the player is already on Alpha.

signal team_chosen(team: int)

@export var player_path: NodePath = ^"../Player"
@export var spawns_path: NodePath = ^"../TeamSpawns"

@onready var _root: Control = $Root
@onready var _buttons_box: VBoxContainer = $Root/Center/Panel/Margin/VBox/Buttons

var _player: Player
var _spawns: TeamSpawns
var _buttons: Array[Button] = []


func _ready() -> void:
	_player = get_node_or_null(player_path) as Player
	_spawns = get_node_or_null(spawns_path) as TeamSpawns
	_player.controls_enabled = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	for team in Teams.COUNT:
		var button := Button.new()
		button.text = Teams.NAMES[team].to_upper()
		button.custom_minimum_size = Vector2(420.0, 52.0)
		button.add_theme_font_size_override("font_size", 22)
		button.add_theme_color_override("font_color", Teams.COLORS[team])
		button.add_theme_color_override("font_hover_color", Teams.COLORS[team])
		button.pressed.connect(choose.bind(team))
		_buttons_box.add_child(button)
		_buttons.append(button)


func _unhandled_input(event: InputEvent) -> void:
	if _root.visible and event.is_action_pressed("ui_cancel"):
		choose(0)


func choose(team: int) -> void:
	if _player == null or _spawns == null:
		return
	_player.set_team(team)
	_player.set_spawn(_spawns.spawn_position(team), _spawns.spawn_yaw(team))
	_player.controls_enabled = true
	_root.visible = false
	set_process_unhandled_input(false)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	team_chosen.emit(team)


func team_button_count() -> int:
	return _buttons.size()


func is_open() -> bool:
	return _root.visible
