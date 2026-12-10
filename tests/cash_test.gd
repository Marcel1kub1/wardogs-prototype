extends SceneTree

## Headless cash and shop test: starting cash, kill and zone rewards, cash rules,
## armour, the three shop items, the heavy rifle and the B buy menu.
## Run: godot --headless --path . --script res://tests/cash_test.gd

var _fails := 0


func _initialize() -> void:
	print("=== cash and shop test ===")
	var packed := load("res://scenes/main.tscn") as PackedScene
	_check("main scene loads", packed != null)
	if packed == null:
		_report()
		return

	var main := packed.instantiate()
	root.add_child(main)
	for i in 5:
		await physics_frame

	var player := main.get_node_or_null("Player") as Player
	var terrain := main.get_node_or_null("Terrain") as GreyboxTerrain
	var zone := main.get_node_or_null("ControlZone") as ControlZone
	var team_menu = main.get_node_or_null("TeamMenu")
	var buy_menu := main.get_node_or_null("BuyMenu") as BuyMenu
	var hud := main.get_node_or_null("HUD")
	var field := main.get_node_or_null("Bots") as BotField
	var dummies := main.get_node_or_null("Dummies") as DummyField
	_check("player, terrain, zone, menus, HUD, bots and dummies exist",
			player != null and terrain != null and zone != null and team_menu != null
			and buy_menu != null and hud != null and field != null and dummies != null)
	if player == null or terrain == null or zone == null or team_menu == null \
			or buy_menu == null or hud == null or field == null or dummies == null:
		_report()
		return

	team_menu.choose(0)
	for i in 5:
		await physics_frame
	(main.get_node("Match") as MatchFlow).skip_countdown()
	zone.set_process(false)
	zone.scoring.reset()

	var cash := player.cash
	var shop := player.shop
	var rifle := player.get_rifle()
	_check("player starts with $10000", cash.balance == 10000, "$%d" % cash.balance)
	_check("kill reward is $150", Cash.KILL_REWARD == 150)
	_check("zone pays $60 per second", Cash.ZONE_REWARD_PER_SECOND == 60)

	# --- kill reward -------------------------------------------------------
	cash.reset_for_round()
	var victim := field.bots[8]
	player.teleport_to(Vector3(0.0, terrain.height_at(0.0, 8.0) + 0.1, 8.0), 0.0)
	victim.global_position = Vector3(0.0, terrain.height_at(0.0, 2.0) + 0.2, 2.0)
	victim.health.current = 10.0
	for i in 2:
		await physics_frame
	var fired := rifle.fire_shot()
	_check("rifle fires at the enemy", fired)
	_check("a kill pays $150", cash.balance == 10150, "$%d" % cash.balance)

	# --- cash rules --------------------------------------------------------
	cash.balance = 0
	cash.add(-500)
	_check("cash never goes below 0", cash.balance == 0)
	_check("cash cannot be spent below 0", not cash.spend(1) and cash.balance == 0)

	cash.reset_for_round()
	cash.tick_zone(true, 1.0)
	_check("one second of zone control pays $60", cash.balance == 10060,
			"$%d" % cash.balance)
	cash.tick_zone(true, 0.5)
	_check("half a second pays nothing yet", cash.balance == 10060)
	cash.tick_zone(true, 0.5)
	_check("the next full second pays again", cash.balance == 10120,
			"$%d" % cash.balance)
	cash.tick_zone(false, 1.0)
	_check("no zone control pays nothing", cash.balance == 10120)

	cash.balance = 123
	zone.scoring.reset()
	_check("a new round resets cash to $10000", cash.balance == 10000,
			"$%d" % cash.balance)

	cash.balance = 4321
	player.health.armour = 0.0
	player.take_damage(1000.0)
	_check("player dies from the test hit", player.is_dead())
	player.update_death(4.1)
	_check("cash is kept through death", cash.balance == 4321 and not player.is_dead())

	for i in 3:
		await process_frame
	_check("HUD shows cash with a dollar sign", hud.get_node("Cash").text == "$4321",
			hud.get_node("Cash").text)

	# --- zone ownership pays the player -----------------------------------
	cash.reset_for_round()
	player.teleport_to(Vector3(0.0, terrain.height_at(0.0, 0.0) + 0.1, 0.0), 0.0)
	zone.advance(1.0)
	_check("the player's team owns the zone", zone.scoring.owner_team == 0,
			"owner %d" % zone.scoring.owner_team)
	var before := cash.balance
	for i in 75:
		await physics_frame
	_check("owning the zone pays the player $60 per second",
			cash.balance >= before + 60, "+$%d" % (cash.balance - before))

	# --- armour absorbs damage --------------------------------------------
	var health := Health.new()
	health.armour = 100.0
	health.apply_damage(30.0)
	_check("armour takes damage before health",
			health.armour == 70.0 and health.current == 100.0,
			"armour %.0f health %.0f" % [health.armour, health.current])
	health.apply_damage(80.0)
	_check("damage goes through broken armour to health",
			health.armour == 0.0 and health.current == 90.0,
			"armour %.0f health %.0f" % [health.armour, health.current])

	# --- shop --------------------------------------------------------------
	cash.reset_for_round()
	player.health.reset()
	player.health.armour = 0.0
	var armour_bought := shop.buy(Shop.ARMOUR, player)
	_check("body armour costs $500 and gives 100 armour",
			armour_bought and cash.balance == 9500 and player.health.armour == 100.0,
			"$%d armour %.0f" % [cash.balance, player.health.armour])
	player.take_damage(30.0)
	_check("bought armour absorbs the hit",
			player.health.current == 100.0 and player.health.armour == 70.0,
			"armour %.0f health %.0f" % [player.health.armour, player.health.current])
	player.take_damage(80.0)
	_check("armour breaks and the rest hits health",
			player.health.armour == 0.0 and player.health.current == 90.0,
			"armour %.0f health %.0f" % [player.health.armour, player.health.current])
	player.health.reset()

	rifle.weapon.reserve = 3
	var ammo_bought := shop.buy(Shop.AMMO, player)
	_check("ammo box costs $200 and fills the reserve",
			ammo_bought and cash.balance == 9300 and rifle.weapon.reserve == WeaponStats.RESERVE,
			"$%d reserve %d" % [cash.balance, rifle.weapon.reserve])

	cash.balance = 100
	_check("too little cash refuses a buy",
			not shop.can_buy(Shop.ARMOUR, player) and not shop.buy(Shop.ARMOUR, player)
			and cash.balance == 100)

	cash.balance = 5000
	var heavy_bought := shop.buy(Shop.HEAVY_RIFLE, player)
	_check("heavy rifle costs $1500", heavy_bought and cash.balance == 3500,
			"$%d" % cash.balance)
	_check("heavy rifle does 55 damage", is_equal_approx(rifle.weapon.damage, 55.0),
			"%.0f" % rifle.weapon.damage)
	_check("heavy rifle holds 20 rounds",
			rifle.weapon.magazine_size == 20 and rifle.weapon.magazine == 20,
			"%d" % rifle.weapon.magazine_size)
	_check("heavy rifle fires 48 rounds per minute",
			is_equal_approx(rifle.weapon.fire_interval, 60.0 / 48.0),
			"%.2f s" % rifle.weapon.fire_interval)
	_check("heavy rifle can only be bought once",
			not shop.can_buy(Shop.HEAVY_RIFLE, player)
			and not shop.buy(Shop.HEAVY_RIFLE, player) and cash.balance == 3500)

	var dummy := dummies.targets[2]
	player.teleport_to(dummy.global_position - Vector3(0.0, 0.0, 6.0), PI)
	for i in 2:
		await physics_frame
	rifle.weapon.update(3.0)
	var heavy_fired := rifle.fire_shot()
	_check("heavy rifle fires at a dummy", heavy_fired)
	_check("heavy rifle removes 55 health", is_equal_approx(dummy.health.current, 45.0),
			"health %.0f" % dummy.health.current)

	# --- B opens and closes the buy menu ----------------------------------
	_check("buy menu starts closed", not buy_menu.is_open())
	var key := InputEventKey.new()
	key.physical_keycode = KEY_B
	key.pressed = true
	buy_menu._unhandled_input(key)
	_check("B opens the buy menu", buy_menu.is_open())
	_check("the menu does not pause the game", not paused)
	_check("the menu does not lock the player", player.controls_enabled)
	_check("the menu lists three items", buy_menu.row_count() == 3)
	_check("the menu shows each name and price",
			buy_menu.name_for(Shop.ARMOUR) == "Body armour"
			and buy_menu.price_for(Shop.ARMOUR) == "$500"
			and buy_menu.price_for(Shop.AMMO) == "$200"
			and buy_menu.price_for(Shop.HEAVY_RIFLE) == "$1500")

	rifle.weapon.update(3.0)
	var rounds_before := rifle.weapon.magazine
	Input.action_press("fire")
	for i in 4:
		await process_frame
	Input.action_release("fire")
	_check("the buy menu blocks firing", rifle.weapon.magazine == rounds_before,
			"%d rounds" % rifle.weapon.magazine)

	cash.balance = 100
	buy_menu.refresh()
	_check("a Buy button is disabled when cash is too low",
			buy_menu.button_for(Shop.ARMOUR).disabled)
	cash.balance = 20000
	buy_menu.refresh()
	_check("a Buy button is enabled when cash is enough",
			not buy_menu.button_for(Shop.ARMOUR).disabled)
	_check("the heavy rifle button stays disabled after buying",
			buy_menu.button_for(Shop.HEAVY_RIFLE).disabled)

	player.health.armour = 0.0
	var before_buy := cash.balance
	buy_menu.button_for(Shop.ARMOUR).pressed.emit()
	_check("the Buy button buys the item",
			player.health.armour == 100.0 and cash.balance == before_buy - 500)

	buy_menu._unhandled_input(key)
	_check("B closes the buy menu", not buy_menu.is_open())

	_report()


func _check(label: String, ok: bool, detail: String = "") -> void:
	var line := ("PASS  " if ok else "FAIL  ") + label
	if detail != "":
		line += "  [" + detail + "]"
	print(line)
	if not ok:
		_fails += 1


func _report() -> void:
	if _fails == 0:
		print("=== all checks passed ===")
		quit(0)
	else:
		print("=== %d check(s) failed ===" % _fails)
		quit(1)
