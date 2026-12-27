## Bras à explosifs. Appui : roquette. Maintien : bombe sur une zone visée.
## Pendant un dash : explosion au corps à corps. Touche du core : zone visible
## pendant l'appui, puis pluie de roquettes au relâchement.
extends ArmModule

@export_group("Roquette")
@export var rocket_scene: PackedScene
@export var rocket_cooldown := 0.45

@export_group("Bombe")
@export var bomb_scene: PackedScene
@export var bomb_cooldown := 1.2
## Durée d'appui à partir de laquelle on vise une bombe.
@export var hold_threshold := 0.22
@export var bomb_max_distance := 10.0
@export var bomb_damage := 45
@export var bomb_radius := 3.2
@export var bomb_knockback := 9.0
## Hauteur de la trajectoire en cloche.
@export var bomb_arc_height := 3.5

@export_group("Explosion dashée")
@export var explosion_scene: PackedScene
@export var dash_damage := 25
@export var dash_radius := 2.4
@export var dash_knockback := 18.0

@export_group("Pluie de roquettes")
@export var rain_scene: PackedScene
@export var rain_cooldown := 8.0
## Distance entre le robot et le centre de la zone.
@export var rain_distance := 5.5

@export_group("Animation")
@export_range(0.0, 180.0, 1.0, "degrees") var fire_angle := 80.0
@export_range(0.0, 180.0, 1.0, "degrees") var aim_angle := 125.0

var rain_cooldown_left := 0.0

var _cooldown_left := 0.0
## L'appui en cours attend d'être relâché pour tirer.
var _armed := false
## Ce bras est en train de viser (l'autre peut être identique).
var _aiming := false
## Temps pendant lequel le bras reste levé après un tir.
var _pose_left := 0.0
var _raised := 0.0
## Zone affichée tant que la touche du core est maintenue.
var _pending_rain: RocketRain = null

@onready var _muzzle: Marker3D = $Muzzle
@onready var _curve: BombCurve = $BombCurve
## Roquettes visibles dans le bac de l'épaule : absentes pendant la recharge.
@onready var _warheads: Node3D = $Model.find_child("Warheads", true, false)


func _on_unequipped() -> void:
	_cancel_aim()
	if _pending_rain != null:
		_pending_rain.queue_free()
		_pending_rain = null


func _physics_process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	rain_cooldown_left = maxf(rain_cooldown_left - delta, 0.0)
	_pose_left = maxf(_pose_left - delta, 0.0)
	_warheads.visible = rain_cooldown_left <= 0.0
	if _pending_rain != null:
		_place_rain()


## Après la physique, pour que la trajectoire et la zone visée restent synchronisées.
func _process(_delta: float) -> void:
	if _aiming:
		_curve.draw_arc(_muzzle.global_position, player.ground_aim.target, bomb_arc_height)


func _on_pressed() -> void:
	if player.dash.try_dash_attack():
		_blast()
	else:
		_armed = _cooldown_left <= 0.0


func _on_held(held_time: float, _delta: float) -> void:
	if _armed and held_time >= hold_threshold and not player.ground_aim.is_aiming():
		player.ground_aim.start(bomb_radius, bomb_max_distance)
		_aiming = true


func _on_released(_held_time: float) -> void:
	if not _armed:
		return
	_armed = false
	_pose_left = 0.25
	if _aiming:
		_throw_bomb(player.ground_aim.target)
		_cancel_aim()
	else:
		_fire_rocket()


func _on_special_pressed() -> bool:
	if rain_cooldown_left > 0.0:
		return false
	_pending_rain = rain_scene.instantiate() as RocketRain
	_pending_rain.source = player
	_pending_rain.rocket_scene = rocket_scene
	get_tree().current_scene.add_child(_pending_rain)
	_place_rain()
	return true


func _on_special_released() -> void:
	_place_rain()
	_pending_rain.launch()
	_pending_rain = null
	rain_cooldown_left = rain_cooldown


## La zone reste devant le robot, dans la direction visée.
func _place_rain() -> void:
	var direction := player.facing_direction
	_pending_rain.global_position = player.global_position + direction * rain_distance
	_pending_rain.rotation.y = atan2(-direction.x, -direction.z)


func _fire_rocket() -> void:
	_cooldown_left = rocket_cooldown
	var rocket := rocket_scene.instantiate() as Rocket
	rocket.source = player
	rocket.direction = player.facing_direction
	_spawn(rocket, _muzzle.global_position)


func _throw_bomb(target: Vector3) -> void:
	_cooldown_left = bomb_cooldown
	var bomb := bomb_scene.instantiate() as Bomb
	bomb.target = target
	bomb.arc_height = bomb_arc_height
	bomb.explosion = _make_explosion(bomb_damage, bomb_radius, bomb_knockback)
	_spawn(bomb, _muzzle.global_position)


func _blast() -> void:
	_pose_left = 0.25
	_spawn(_make_explosion(dash_damage, dash_radius, dash_knockback), player.global_position + Vector3.UP * 0.8)


func _make_explosion(damage: int, radius: float, knockback: float) -> Explosion:
	var explosion := explosion_scene.instantiate() as Explosion
	explosion.source = player
	explosion.damage = damage
	explosion.radius = radius
	explosion.knockback = knockback
	return explosion


func _spawn(node: Node3D, at: Vector3) -> void:
	node.position = at
	get_tree().current_scene.add_child(node)


func _cancel_aim() -> void:
	if _aiming:
		_aiming = false
		player.ground_aim.stop()
		_curve.visible = false


## Seul l'avant-bras se lève : le bac de l'épaule reste tourné vers le ciel.
func _animate_walk(gait: Gait) -> void:
	super(gait)
	var active := _aiming or _pose_left > 0.0
	_raised = lerpf(_raised, 1.0 if active else 0.0, 1.0 - exp(-22.0 * get_physics_process_delta_time()))
	_model.rotation.x *= 1.0 - _raised
	_forearm.rotation.x = lerpf(_forearm.rotation.x, deg_to_rad(aim_angle if _aiming else fire_angle), _raised)
