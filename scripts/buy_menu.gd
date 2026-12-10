class_name BuyMenu
extends CanvasLayer

## Cash shop. B opens and closes it. It pauses nothing, so the round keeps
## running and the player can still be shot while it is open.

@export var player_path: NodePath = ^"../Player"

@onready var _root: Control = $Root
@onready var _items_box: VBoxContainer = $Root/Center/Panel/Margin/VBox/Items
@onready var _cash_label: Label = $Root/Center/Panel/Margin/VBox/Cash
@onready var _volume: HSlider = $Root/Center/Panel/Margin/VBox/Settings/Volume
@onready var _test_beep: Button = $Root/Center/Panel/Margin/VBox/Settings/TestBeep

var _player: Player
var _audio: AudioManager
var _buttons := {}
var _names := {}
var _prices := {}
var _rows := 0


func _ready() -> void:
	_player = get_node_or_null(player_path) as Player
	_audio = get_tree().get_first_node_in_group("audio") as AudioManager
	if _audio != null:
		_volume.value = _audio.master_volume
	_volume.value_changed.connect(_on_volume_changed)
	_test_beep.pressed.connect(_on_test_beep)
	_build_rows()
	_root.visible = false
	set_process(false)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("buy_menu"):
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


func volume_slider() -> HSlider:
	return _volume


func test_beep_button() -> Button:
	return _test_beep


func _on_volume_changed(value: float) -> void:
	if _audio != null:
		_audio.set_master_volume(value)


func _on_test_beep() -> void:
	if _audio != null:
		_audio.play_2d("test_beep", -8.0)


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


## Updates the cash line and the Buy buttons from the current cash and stock.
func refresh() -> void:
	if _player == null:
		return
	_cash_label.text = "CASH  $%d" % _player.cash.balance
	for id in _buttons:
		var button := _buttons[id] as Button
		button.disabled = not _player.shop.can_buy(id, _player)


func _set_open(open: bool) -> void:
	_root.visible = open
	set_process(open)
	if open:
		var build_menu := get_parent().get_node_or_null("BuildMenu")
		if build_menu != null and build_menu.is_open():
			build_menu.toggle()
		if _player != null and _player.build != null and _player.build.is_active():
			_player.build.cancel()
		refresh()
	if DisplayServer.get_name() == "headless":
		return
	if open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif _player != null and not _player.is_dead():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _buy(id: String) -> void:
	if _player == null:
		return
	if _player.shop.buy(id, _player):
		refresh()


func _build_rows() -> void:
	if _player == null:
		return
	for item in _player.shop.items():
		var id: String = item["id"]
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
		button.text = "Buy"
		button.custom_minimum_size = Vector2(110.0, 42.0)
		button.add_theme_font_size_override("font_size", 18)
		button.pressed.connect(_buy.bind(id))

		row.add_child(name_label)
		row.add_child(price_label)
		row.add_child(button)
		_items_box.add_child(row)

		_rows += 1
		_buttons[id] = button
		_names[id] = name_label
		_prices[id] = price_label
