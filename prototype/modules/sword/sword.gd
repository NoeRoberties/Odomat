## Bras épée. Un seul bouton :
## - appui : un swoosh devant le robot ; le 5e coup enchaîné est plus fort et plus large ;
## - appui pendant un dash : la ruée, un long swoosh sur tout son trajet ;
## - maintien puis relâchement : l'attaque spéciale, 3 énormes swoosh lancés devant soi.
extends ArmModule

## Hauteur des swoosh par rapport aux pieds du robot.
const SWOOSH_HEIGHT := 0.9

@export_group("Enchaînement")
@export var damage := 10
@export var knockback := 3.0
@export var attack_range := 1.9
@export_range(10.0, 180.0, 1.0, "degrees") var attack_angle := 140.0
## Durée d'un coup.
@export var attack_duration := 0.16
## Temps minimal entre deux coups.
@export var cooldown := 0.28
## Temps maximal entre deux coups pour qu'ils s'enchaînent.
@export var combo_window := 0.65
## Numéro du coup puissant.
@export var combo_length := 5

@export_group("Coup puissant")
@export var finisher_damage := 25
@export var finisher_knockback := 8.0
@export var finisher_range := 2.9
@export_range(10.0, 180.0, 1.0, "degrees") var finisher_angle := 180.0
@export var finisher_cooldown := 0.5

@export_group("Ruée")
@export var dash_damage := 15
@export var dash_knockback := 4.0
@export var dash_width := 2.4

@export_group("Attaque spéciale")
## Durée du maintien nécessaire.
@export var charge_time := 0.6
@export var special_count := 3
## Temps entre deux swoosh.
@export var special_interval := 0.16
## Dégâts de chaque swoosh.
@export var special_damage := 20
@export var special_knockback := 6.0
@export var special_range := 2.6
@export_range(10.0, 180.0, 1.0, "degrees") var special_angle := 130.0
@export var special_speed := 16.0
@export var special_duration := 0.6

@export_group("Visuel")
## Longueur de la lame au repos, par rapport à la lame déployée.
@export_range(0.1, 1.0, 0.05) var folded_blade := 0.45
@export var charge_glow_energy := 1.5

var _combo := 0
var _cooldown_left := 0.0
var _since_attack := INF
## Un appui pendant le temps de recharge est retenu pour ne pas casser l'enchaînement.
var _attack_queued := false
var _was_dashing := false
var _dash_start := Vector3.ZERO
var _special_left := 0
var _special_wait := 0.0
var _special_direction := Vector3.FORWARD
var _swing_left := 0.0
var _swing_reversed := false
var _pose_weight := 0.0

@onready var _glow: OmniLight3D = $ChargeGlow
@onready var _upper_arm: Node3D = $Model.find_child("RightUpperArm", true, false)
@onready var _blade: Node3D = $Model.find_child("Blade", true, false)


## Retirer le bras relâche son bouton : ne pas lancer l'attaque spéciale pour autant.
func _on_unequipped() -> void:
	_special_left = 0
	_attack_queued = false


func _on_pressed() -> void:
	if player.dash.is_dashing():
		_track_dash()
		if player.dash.try_dash_attack():
			_dash_attack()
			return
	_attack_queued = true


func _on_held(held_time: float, _delta: float) -> void:
	_glow.light_energy = charge_glow_energy * (1.0 if held_time >= charge_time else 0.3 * held_time / charge_time)


func _on_released(held_time: float) -> void:
	_glow.light_energy = 0.0
	if held_time < charge_time or DevTools.free_camera:
		return
	_attack_queued = false
	_combo = 0
	_special_left = special_count
	_special_wait = 0.0
	_special_direction = player.facing_direction


func _physics_process(delta: float) -> void:
	_track_dash()
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	_swing_left = maxf(_swing_left - delta, 0.0)
	_since_attack += delta
	if _special_left > 0:
		_update_special(delta)
	elif _attack_queued and _cooldown_left <= 0.0:
		_attack()


func _track_dash() -> void:
	var dashing := player.dash.is_dashing()
	if dashing and not _was_dashing:
		_dash_start = player.global_position
	_was_dashing = dashing


func _attack() -> void:
	_attack_queued = false
	_combo = _combo + 1 if _since_attack <= combo_window else 1
	_since_attack = 0.0
	var reversed := _next_side()
	var swoosh: Swoosh
	if _combo >= combo_length:
		_combo = 0
		_cooldown_left = finisher_cooldown
		swoosh = Swoosh.new(player, finisher_damage, finisher_knockback, finisher_range,
				finisher_angle, attack_duration, reversed)
	else:
		_cooldown_left = cooldown
		swoosh = Swoosh.new(player, damage, knockback, attack_range, attack_angle,
				attack_duration, reversed)
	player.add_child(swoosh)
	_place(swoosh, player.facing_direction)


func _dash_attack() -> void:
	_attack_queued = false
	_combo = 0
	_cooldown_left = cooldown
	_next_side()
	get_tree().current_scene.add_child(
			DashSwoosh.new(player, _dash_start, dash_damage, dash_knockback, dash_width))


func _update_special(delta: float) -> void:
	_special_wait -= delta
	if _special_wait > 0.0:
		return
	_special_wait = special_interval
	_special_left -= 1
	_cooldown_left = cooldown
	var swoosh := Swoosh.new(player, special_damage, special_knockback, special_range,
			special_angle, special_duration, _next_side())
	swoosh.launch(_special_direction * special_speed)
	get_tree().current_scene.add_child(swoosh)
	_place(swoosh, _special_direction)


func _place(swoosh: Swoosh, direction: Vector3) -> void:
	swoosh.global_position = player.global_position + Vector3.UP * SWOOSH_HEIGHT
	swoosh.global_basis = Basis.looking_at(direction)


## Alterne le sens des coups et lance le geste du bras. Le premier part du côté du bras.
func _next_side() -> bool:
	if _since_attack > combo_window or _combo == 1:
		_swing_reversed = slot == ModuleData.Slot.LEFT_ARM
	else:
		_swing_reversed = not _swing_reversed
	_swing_left = attack_duration
	return _swing_reversed


## Pendant un coup, le bras se tend à l'horizontale et balaie devant le robot.
func _animate_walk(gait: Gait) -> void:
	super(gait)
	var attacking := _swing_left > 0.0
	_pose_weight = 1.0 if attacking else move_toward(_pose_weight, 0.0, 0.12)
	var ratio := 1.0 - _swing_left / attack_duration
	var yaw := lerpf(-0.5, 0.5, 1.0 - ratio if _swing_reversed else ratio) * deg_to_rad(attack_angle)
	_model.rotation.x = lerpf(_model.rotation.x, PI / 2.0, _pose_weight)
	_model.rotation.y = yaw * _pose_weight
	_forearm.rotation.x *= 1.0 - _pose_weight
	# Met la lame à plat.
	_upper_arm.rotation.y = PI / 2.0 * _pose_weight
	_blade.scale.y = lerpf(folded_blade, 1.0, _pose_weight)
