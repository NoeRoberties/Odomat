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
	await _frames(20)
	await _test_player()
	await _test_modules()
	await _test_sword()
	await _test_dummy()
	await _test_attacking_dummy()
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
	_check(forward.dot(Vector3.RIGHT) > 0.95, "le robot regarde où il marche")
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


func _test_sword() -> void:
	var data := load("res://modules/sword/sword.tres") as ModuleData
	var dummies: Array[Enemy] = []
	for index in 3:
		dummies.append(_hub.get_node("Zones/Training/Dummy%d" % (index + 1)))
	var first := dummies[0]
	var action := &"module_right_arm"
	DevTools.ai_frozen = true
	_player.loadout.equip(data, ModuleData.Slot.RIGHT_ARM)
	_player.loadout.equip(data, ModuleData.Slot.LEFT_ARM)

	# Entre deux mannequins, écartés de 3 m.
	await _face(Vector3.FORWARD, first.global_position + Vector3(1.5, 0.0, 0.6))
	await _press(action)
	await _frames(20)
	_check(first.health.current == 90 and dummies[1].health.current == 90, "un swoosh touche plusieurs ennemis")
	await _press(&"module_left_arm")
	await _frames(20)
	_check(first.health.current == 80, "l'épée fonctionne aussi à gauche")

	# Hors de portée d'un coup normal, mais pas du coup puissant.
	await _reset_dummies(dummies)
	await _face(Vector3.FORWARD, first.global_position + Vector3(0.0, 0.0, 2.8))
	for index in 4:
		await _press(action)
		await _frames(12)
	_check(first.health.current == 100, "les 4 premiers coups ont une portée normale")
	await _press(action)
	await _frames(20)
	_check(first.health.current == 75, "le 5e coup est plus puissant et plus large")
	await _frames(40)
	for index in 5:
		await _press(action)
		await _frames(50)
	_check(first.health.current == 75, "des coups trop lents ne s'enchaînent pas")

	# Ruée à travers deux mannequins, avec un appui tardif.
	await _reset_dummies(dummies)
	_player.dash.reset()
	await _face(Vector3.RIGHT, first.global_position + Vector3(-1.2, 0.0, 1.0))
	_player.start_dash()
	await _frames(6)
	await _press(action)
	await _frames(30)
	_check(first.health.current == 85, "la ruée blesse une fois, même derrière le robot")
	_check(dummies[1].health.current == 85, "la ruée blesse tous les ennemis du trajet")
	_check(_player.dash.charges == 0, "la ruée dépense la seconde charge")

	await _reset_dummies(dummies)
	_player.dash.reset()
	await _face(Vector3.RIGHT, first.global_position + Vector3(-1.2, 0.0, 0.0))
	_player.start_dash()
	await _press(action)
	await _frames(20)
	_check(_player.global_position.x > first.global_position.x, "la ruée traverse les ennemis")
	_check(_player.get_collision_mask_value(3), "après la ruée, les ennemis bloquent de nouveau")

	# Attaque spéciale : les 3 mannequins sont alignés.
	await _reset_dummies(dummies)
	await _face(Vector3.RIGHT, first.global_position + Vector3(-3.5, 0.0, 0.0))
	await _hold(action, 50)
	await _frames(80)
	for dummy in dummies:
		_check(dummy.health.current == 40, "les 3 swoosh de l'attaque spéciale touchent %s" % dummy.name)

	# Retirer le bras pendant la charge ne lance rien.
	await _reset_dummies(dummies)
	Input.action_press(action)
	_send_press(action)
	await _frames(50)
	for slot: ModuleData.Slot in [ModuleData.Slot.RIGHT_ARM, ModuleData.Slot.LEFT_ARM]:
		_player.loadout.equip(ModuleCatalog.default_for(slot), slot)
	Input.action_release(action)
	await _frames(60)
	_check(first.health.current == 100, "retirer l'épée annule l'attaque spéciale")
	await _reset_dummies(dummies)
	DevTools.ai_frozen = false
	_player.respawn()
	await _frames(10)


func _face(direction: Vector3, from: Vector3) -> void:
	_player.global_position = from
	_player.velocity = Vector3.ZERO
	_player.facing_direction = direction
	await _frames(20)


func _reset_dummies(dummies: Array[Enemy]) -> void:
	for dummy in dummies:
		dummy.reset()
	await _frames(3)


func _hold(action: StringName, frames: int) -> void:
	Input.action_press(action)
	_send_press(action)
	await _frames(frames)
	Input.action_release(action)


func _send_press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)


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
	for pressed: bool in [true, false]:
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
