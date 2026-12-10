class_name BuildMenu
extends CanvasLayer

## Small build menu. G opens and closes it. Picking a wall closes the menu and
## starts the ghost. It pauses nothing, like the buy menu.

@export var player_path: NodePath = ^"../Player"

@onready var _root: Control = $Root
@onready var _items_box: VBoxContainer = $Root/Center/Panel/Margin/VBox/Items

var _player: Player
var _buttons := {}
var _names := {}
var _prices := {}
var _rows := 0


func _ready() -> void:
	_player = get_node_or_null(player_path) as Player
	_build_rows()
	_root.visible = false
	set_process(false)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("build_menu"):
		return
	var team_menu := get_parent().get_node_or_null("TeamMenu")
	if team_menu != null and team_menu.has_method("is_open") and team_menu.is_open():
		return
	toggle()
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	refresh()


func toggle() -> void:
	_set_open(not _root.visible)


func is_open() -> bool:
	return _root.visible


func button_for(id: String) -> Button:
	return _buttons.get(id) as Button


func name_for(id: String) -> String:
	var label := _names.get(id) as Label
	return label.text if label != null else ""


func price_for(id: String) -> String:
	var label := _prices.get(id) as Label
	return label.text if label != null else ""


func row_count() -> int:
	return _rows


func refresh() -> void:
	if _player == null:
		return
	for id in _buttons:
		var button := _buttons[id] as Button
		var price: int = BuildSystem.ITEMS[id]["price"]
		button.disabled = _player.cash.balance < price


func _set_open(open: bool) -> void:
	_root.visible = open
	set_process(open)
	if open:
		var buy_menu := get_parent().get_node_or_null("BuyMenu")
		if buy_menu != null and buy_menu.is_open():
			buy_menu.toggle()
		if _player != null and _player.build != null and _player.build.is_active():
			_player.build.cancel()
		refresh()
	if DisplayServer.get_name() == "headless":
		return
	if open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif _player != null and not _player.is_dead():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _pick(id: String) -> void:
	if _player == null:
		return
	_set_open(false)
	_player.build.select(id)


func _build_rows() -> void:
	if _player == null:
		return
	for id in BuildSystem.ORDER:
		var item: Dictionary = BuildSystem.ITEMS[id]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)

		var name_label := Label.new()
		name_label.text = item["name"]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.add_theme_font_size_override("font_size", 20)

		var price_label := Label.new()
		price_label.text = "$%d" % item["price"]
		price_label.custom_minimum_size = Vector2(110.0, 0.0)
		price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price_label.add_theme_font_size_override("font_size", 20)

		var button := Button.new()
		button.text = "Build"
		button.custom_minimum_size = Vector2(110.0, 42.0)
		button.add_theme_font_size_override("font_size", 18)
		button.pressed.connect(_pick.bind(id))

		row.add_child(name_label)
		row.add_child(price_label)
		row.add_child(button)
		_items_box.add_child(row)

		_rows += 1
		_buttons[id] = button
		_names[id] = name_label
		_prices[id] = price_label
