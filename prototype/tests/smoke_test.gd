## Vérifie les mécaniques du hub sans affichage :
## godot --headless --fixed-fps 60 --path . res://tests/smoke_test.tscn
extends Node

var _failures := 0
var _hub: Node3D
var _player: Player
var _hits_taken := 0


func _ready() -> void:
	_hub = (load("res://hub/hub.tscn") as PackedScene).instantiate()
	add_child(_hub)
	_player = _hub.get_node("Player")
	_player.hit_taken.connect(func(_hit: Hit) -> void: _hits_taken += 1)
	_use_gamepad()
	await _frames(20)
	await _test_player()
	await _test_look()
	await _test_modules()
	await _test_dummy()
	await _test_attacking_dummy()
	await _test_explosive_arm()
	await _test_npc()
	await _test_module_menu()
	await _test_free_camera()
	await _test_puzzle()
	print("ÉCHECS : %d" % _failures if _failures > 0 else "TOUS LES TESTS PASSENT")
	get_tree().quit(1 if _failures > 0 else 0)


func _test_player() -> void:
	_check(_player.is_on_floor(), "le joueur est posé au sol")
	var start := _player.global_position
	Input.action_press("move_right")
	await _frames(30)
	Input.action_release("move_right")
	_check(_player.global_position.x > start.x + 1.0, "le joueur se déplace")
	var forward := -(_player.get_node("Robot") as Node3D).global_basis.z
	_check(forward.dot(Vector3.RIGHT) > 0.95, "à la manette, le robot regarde où il marche")
	await _frames(60)
	_check(_is_standing(), "les jambes se reposent à l'arrêt")
	Input.action_press("move_down")
	var moved := false
	for i in 20:
		await _frames(1)
		moved = moved or not _is_standing()
	Input.action_release("move_down")
	_check(moved, "les jambes s'animent pendant la marche")

	_player.dash.reset()
	_player.start_dash()
	_check(_player.dash.is_dashing() and _player.dash.charges == 1, "un dash coûte une charge")
	await _frames(3)
	var trail := _player.get_node("DashTrail") as DashTrail
	_check(trail.is_showing(), "le dash laisse une traînée")
	_check(_player.dash.try_dash_attack() and _player.dash.charges == 0, "l'attaque dashée coûte la seconde")
	await _frames(15)
	_player.start_dash()
	_check(not _player.dash.is_dashing(), "pas de dash sans charge")
	await _frames(130)
	_check(_player.dash.charges == 2, "les charges reviennent")
	_check(not trail.is_showing(), "la traînée disparaît")


func _test_look() -> void:
	var robot := _player.get_node("Robot") as Node3D
	_player.respawn()
	await _frames(60)
	_move_mouse(_player.global_position + Vector3(-4.0, 0.85, 0.0))
	await _frames(40)
	_check(_player.facing_direction.dot(Vector3.LEFT) > 0.99 and -robot.global_basis.z.x < -0.95, "le robot se tourne vers la souris")
	Input.action_press("move_right")
	await _frames(10)
	_check(_player.velocity.x > 1.0 and _player.facing_direction.x < -0.9, "il vise la souris même en marchant à l'opposé")
	_player.start_dash()
	await _frames(3)
	_check(_player.dash.direction.x > 0.9 and _player.facing_direction.x < -0.9, "le dash suit les touches, pas la souris")
	Input.action_release("move_right")
	await _frames(100)
	_move_mouse(_player.global_position + Vector3(0.0, 0.85, 3.0))
	await _frames(2)
	_player.start_dash()
	_check(_player.dash.direction.z > 0.95, "sans déplacement, le dash part vers la souris")
	_use_gamepad()
	await _frames(100)

	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_RIGHT_Y
	stick.axis_value = -1.0
	Input.parse_input_event(stick)
	Input.action_press("move_right")
	await _frames(5)
	_check(_player.facing_direction.z < -0.95, "à la manette, le stick droit oriente le robot")
	Input.action_release("move_right")
	stick.axis_value = 0.0
	Input.parse_input_event(stick)
	await _frames(100)
	_player.respawn()


## Passe en mode manette : le robot ne suit plus la souris.
func _use_gamepad() -> void:
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_MISC1
	Input.parse_input_event(button)


## Place la souris sur un point du monde.
func _move_mouse(point: Vector3) -> void:
	var mouse := InputEventMouseMotion.new()
	# Un événement brut s'exprime en pixels de la fenêtre.
	mouse.position = get_window().get_final_transform() * get_viewport().get_camera_3d().unproject_position(point)
	mouse.global_position = mouse.position
	Input.parse_input_event(mouse)


func _is_standing() -> bool:
	var parts: Array[Node] = []
	for part: String in ["RightThigh", "LeftThigh", "RightShin", "LeftShin"]:
		parts.append(_player.find_child(part, true, false))
	for slot: ModuleData.Slot in [ModuleData.Slot.RIGHT_ARM, ModuleData.Slot.LEFT_ARM]:
		parts.append(_player.loadout.get_module(slot).find_child("*Forearm", true, false))
	for part in parts:
		var node := part as Node3D
		if node == null or node.rotation.length() > 0.02:
			return false
	return true


func _test_modules() -> void:
	for slot: ModuleData.Slot in Loadout.ACTIONS:
		var module := _player.loadout.get_module(slot)
		_check(module != null and module.data.is_default, "module par défaut, emplacement %d" % slot)

	var root := Module.new()
	root.set_script(load("res://tests/test_weapon.gd"))
	var scene := PackedScene.new()
	scene.pack(root)
	root.free()
	var data := ModuleData.new()
	data.scene = scene
	var arms: Array[ModuleData.Slot] = [ModuleData.Slot.RIGHT_ARM, ModuleData.Slot.LEFT_ARM]
	for slot in arms:
		_player.loadout.equip(data, slot)
	for slot in arms:
		var weapon := _player.loadout.get_module(slot)
		await _press(Loadout.ACTIONS[slot])
		_check(weapon.get("calls") == ["equipped", "pressed", "released"], "le bouton atteint le module, emplacement %d" % slot)
	for slot in arms:
		_player.loadout.equip(ModuleCatalog.default_for(slot), slot)
	_check(ModuleCatalog.for_slot(arms[0]) == ModuleCatalog.for_slot(arms[1]), "les deux bras proposent les mêmes modules")
	_check(not data.fits(ModuleData.Slot.LEGS) and not data.fits(ModuleData.Slot.CORE), "un bras ne va que sur un bras")
	_test_arm_mirror()


func _test_arm_mirror() -> void:
	var arm := ArmModule.new()
	var model := Node3D.new()
	model.name = "Model"
	arm.add_child(model)
	var hitbox := Node3D.new()
	hitbox.position = Vector3(-0.3, 0.0, -1.0)
	arm.add_child(hitbox)
	arm.slot = ModuleData.Slot.LEFT_ARM
	add_child(arm)
	var gait := Gait.new()
	gait.amount = 1.0
	arm._animate_walk(gait)
	_check(model.basis.determinant() < 0.0, "le modèle est en miroir à gauche")
	_check(hitbox.position.is_equal_approx(Vector3(0.3, 0.0, -1.0)) and hitbox.basis.determinant() > 0.0,
		"la hitbox passe de l'autre côté, sans échelle négative")
	arm.queue_free()


func _test_dummy() -> void:
	var dummy := _hub.get_node("Zones/Training/Dummy1") as Enemy
	var hitbox := Hitbox.new()
	hitbox.collision_layer = 0
	hitbox.collision_mask = 16
	hitbox.damage = 30
	var collision := CollisionShape3D.new()
	collision.shape = SphereShape3D.new()
	hitbox.add_child(collision)
	_hub.add_child(hitbox)
	hitbox.global_position = dummy.global_position + Vector3.UP
	await _frames(3)
	hitbox.activate(0.2)
	await _frames(20)
	_check(dummy.health.current == 70, "une activation touche une seule fois")
	hitbox.damage = 999
	hitbox.activate()
	await _frames(10)
	_check(dummy.health.is_dead() and not dummy.visible, "le mannequin meurt")
	await _frames(140)
	_check(dummy.health.current == 100 and dummy.visible, "le mannequin réapparaît")
	hitbox.queue_free()


func _test_attacking_dummy() -> void:
	var dummy := _hub.get_node("Zones/Training/AttackingDummy") as Enemy
	var hitbox := dummy.get_node("Hitbox") as Hitbox
	var near := dummy.global_position + Vector3(1.8, 0.0, 0.0)

	DevTools.ai_frozen = true
	dummy.reset()
	_player.global_position = near
	await _frames(200)
	_check(_hits_taken == 0, "un ennemi figé n'attaque pas")

	DevTools.ai_frozen = false
	await _until_strike(hitbox)
	await _frames(5)
	_check(_hits_taken == 1, "le mannequin attaquant touche le joueur")
	_check(_player.global_position.distance_to(near) > 0.1, "le coup repousse le joueur")

	# Dash au dernier moment, vers l'extérieur de la zone.
	_player.respawn()
	dummy.reset()
	_player.global_position = near
	await _frames(int((dummy.data.attack_interval - 0.07) * 60.0))
	Input.action_press("move_right")
	_player.start_dash()
	Input.action_release("move_right")
	await _frames(15)
	_check(_hits_taken == 1, "le dash évite le coup")
	_check(_player.riposte_time_left > 0.0, "l'esquive parfaite prépare la riposte")
	_check(_player.consume_riposte() and not _player.consume_riposte(), "la riposte sert une seule fois")


func _test_explosive_arm() -> void:
	var slot := ModuleData.Slot.LEFT_ARM
	DevTools.ai_frozen = true
	DevTools.reset_enemies()
	_player.loadout.equip(load("res://modules/explosives/explosive_arm.tres") as ModuleData, slot)
	var arm := _player.loadout.get_module(slot)
	var dummy := _hub.get_node("Zones/Training/Dummy1") as Enemy
	var other := _hub.get_node("Zones/Training/Dummy3") as Enemy
	await _place_facing(dummy, 4.0)
	other.global_position = dummy.global_position + Vector3(0.0, 0.0, 1.5)

	await _press("module_left_arm")
	await _frames(40)
	_check(dummy.health.current == 80 and other.health.current == 80, "la roquette explose et touche une zone")

	# Visée au stick droit : la zone part de 5 m devant et recule vers le joueur.
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_RIGHT_X
	stick.axis_value = -1.0
	await _send("module_left_arm", true)
	await _frames(5)
	_check(not _player.ground_aim.is_aiming(), "un appui bref ne vise pas")
	Input.parse_input_event(stick)
	await _frames(15)
	_check(_player.ground_aim.is_aiming(), "le maintien affiche la zone visée")
	var before := _player.ground_aim.target
	await _frames(3)
	_check(_player.ground_aim.target.x < before.x - 0.3, "le stick droit déplace la zone")
	stick.axis_value = 0.0
	Input.parse_input_event(stick)
	await _frames(2)
	_player.ground_aim._offset = Vector3(30.0, 0.0, 0.0)
	await _frames(2)
	_check(is_equal_approx(_player.ground_aim.target.distance_to(_player.global_position), 10.0), "la zone reste à portée")
	_move_mouse(dummy.global_position)
	await _frames(3)
	_check(_player.ground_aim.target.distance_to(dummy.global_position) < 0.3, "la souris place la zone")
	var curve := arm.get_node("BombCurve") as BombCurve
	var bounds := curve.get_aabb()
	_check(curve.is_visible_in_tree() and bounds.end.y > 3.0
		and absf(bounds.end.x - _player.ground_aim.target.x) < 0.5, "la trajectoire va jusqu'à la zone")
	await _send("module_left_arm", false)
	_check(not _player.ground_aim.is_aiming(), "relâcher termine la visée")
	_check(not curve.visible, "la trajectoire disparaît")
	_check(dummy.health.current == 80, "la bombe met du temps à arriver")
	await _frames(50)
	_check(dummy.health.current == 35, "la bombe fait plus de dégâts que la roquette")
	other.health.reset()
	other.global_position = _player.global_position + Vector3(0.0, 0.0, 4.0)
	_move_mouse(other.global_position + Vector3.UP * 0.85)
	await _frames(30)
	await _press("module_left_arm")
	await _frames(40)
	_check(other.health.current == 80, "la roquette part vers la souris")
	_use_gamepad()

	# Explosion dashée : dégâts tout autour, seconde charge dépensée, pas de roquette.
	DevTools.reset_enemies()
	await _place_facing(dummy, 1.6)
	_player.dash.reset()
	var pushed: Array[Hit] = []
	var record := func(hit: Hit) -> void: pushed.append(hit)
	dummy.hit_taken.connect(record)
	_player.dash.try_start(Vector3.LEFT)
	await _press("module_left_arm")
	await _frames(40)
	dummy.hit_taken.disconnect(record)
	_check(pushed.size() == 1 and pushed[0].damage == 25 and _player.dash.charges <= 1, "l'attaque dashée explose au corps à corps")
	_check(pushed.size() == 1 and pushed[0].direction.x > 0.9 and pushed[0].knockback == 18.0, "elle repousse les ennemis")

	# Pluie : touche du core, zone devant le robot.
	DevTools.reset_enemies()
	# Au centre du hub : à gauche du mannequin, il y a un mur.
	dummy.global_position = Vector3(5.5, 0.0, 3.0)
	await _place_facing(dummy, 5.5)
	await _send("module_core", true)
	await _frames(60)
	var zones := get_children().filter(func(node: Node) -> bool: return node is RocketRain)
	_check(zones.size() == 1 and dummy.health.current == 100 and arm.rain_cooldown_left == 0.0,
		"maintenir la touche du core affiche la zone sans tirer")
	_check(zones.size() == 1 and zones[0].global_position.distance_to(dummy.global_position) < 0.2, "la zone est devant le robot")
	_player.facing_direction = Vector3.BACK
	await _frames(3)
	_check(zones.size() == 1 and zones[0].global_position.z > _player.global_position.z + 5.0, "la zone suit la visée")
	_player.facing_direction = Vector3.RIGHT
	await _frames(3)
	await _send("module_core", false)
	_check(arm.rain_cooldown_left > 0.0, "relâcher lance la pluie de roquettes")
	await _frames(140)
	_check(dummy.health.current < 100, "la pluie touche la zone devant le robot")
	_check(_hub.get_parent().find_children("*", "RocketRain", false, false).is_empty(), "la pluie se termine")
	_check(not arm._on_special_pressed(), "la pluie se recharge")
	arm.rain_cooldown_left = 0.0
	await _send("module_core", true)
	_player.loadout.equip(ModuleCatalog.default_for(slot), slot)
	await _frames(3)
	_check(not get_children().any(func(node: Node) -> bool: return node is RocketRain), "retirer le bras annule la zone")
	await _send("module_core", false)

	_player.loadout.equip(ModuleCatalog.default_for(slot), slot)
	DevTools.ai_frozen = false
	DevTools.reset_enemies()
	_player.respawn()


## Place le joueur à gauche d'un ennemi, tourné vers lui.
func _place_facing(enemy: Enemy, distance: float) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = enemy.global_position + Vector3.LEFT * distance
	_player.facing_direction = Vector3.RIGHT
	await _frames(40)


func _test_npc() -> void:
	var npc := _hub.get_node("Zones/Npcs/ExampleNpc") as Npc
	var box := _hub.get_node("DialogueBox") as CanvasLayer
	_player.global_position = npc.global_position + Vector3(0.0, 0.0, 1.3)
	await _frames(5)
	_check(_player.focused_interactable != null, "le PNJ est détecté")
	await _press("interact")
	_check(box.visible and get_tree().paused, "le dialogue s'ouvre")
	for line in npc.data.lines:
		await _press("interact")
	_check(not box.visible and not get_tree().paused, "le dialogue se ferme")


func _test_module_menu() -> void:
	var menu := _hub.get_node("ModuleMenu") as CanvasLayer
	await _press("open_modules")
	_check(menu.visible and get_tree().paused, "le menu des modules s'ouvre")
	await _press("open_modules")
	_check(not menu.visible and not get_tree().paused, "le menu des modules se ferme")


func _test_free_camera() -> void:
	var camera := _hub.get_node("Camera") as CameraRig
	await _frames(30)
	var player_start := _player.global_position
	var camera_start := camera.global_position
	DevTools.free_camera = true
	Input.action_press("move_left")
	await _press("dash")
	await _frames(30)
	Input.action_release("move_left")
	_check(camera.global_position.x < camera_start.x - 1.0, "la caméra libre se déplace")
	_check(_player.global_position.distance_to(player_start) < 0.05, "le joueur ne bouge pas en caméra libre")
	DevTools.free_camera = false
	await _frames(120)
	_check(camera.global_position.distance_to(_player.global_position + camera.offset) < 0.1, "la caméra revient sur le joueur")


func _test_puzzle() -> void:
	var puzzle := Puzzle.new()
	var first := PuzzleElement.new()
	var second := PuzzleElement.new()
	puzzle.elements = [first, second]
	puzzle.add_child(first)
	puzzle.add_child(second)
	add_child(puzzle)
	first.set_active(true)
	_check(not puzzle.is_solved, "énigme incomplète")
	second.set_active(true)
	_check(puzzle.is_solved, "énigme résolue")


func _until_strike(hitbox: Hitbox) -> void:
	for i in 300:
		if hitbox.is_active():
			return
		await get_tree().physics_frame
	_check(false, "le mannequin aurait dû frapper")


func _press(action: StringName) -> void:
	await _send(action, true)
	await _send(action, false)


func _send(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)
	await _frames(3)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	print("%s  %s" % ["ok    " if condition else "ÉCHEC ", label])
	if not condition:
		_failures += 1
