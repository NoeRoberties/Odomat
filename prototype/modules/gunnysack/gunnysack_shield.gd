## Bouclier de GunnySack : maintenu, il pare les coups venant de l'avant
## et renvoie une partie de leurs dégâts à l'attaquant.
extends ArmModule

## Part des dégâts parés qui est renvoyée.
@export_range(0.0, 2.0, 0.05) var reflected_fraction := 0.5
@export var reflected_knockback := 4.0
## Demi-angle protégé, de part et d'autre du regard.
@export_range(0.0, 180.0, 1.0, "degrees") var guard_angle := 80.0
@export var raise_speed := 18.0
## Pose du bras levé : hauteur (x) et rotation devant le corps (y), en degrés.
@export var guard_pose := Vector2(62.0, 78.0)

var _guarding := false
var _raised := 0.0


func _on_pressed() -> void:
	_guarding = true


func _on_released(_held_time: float) -> void:
	_guarding = false


func _on_player_hit(hit: Hit) -> bool:
	if not _guarding or player.facing_direction.angle_to(-hit.direction) > deg_to_rad(guard_angle):
		return false
	FloatingText.spawn(player, "Paré", Color(0.75, 0.85, 1.0))
	_reflect(hit)
	return true


func _reflect(hit: Hit) -> void:
	if hit.source == null:
		return
	var hurtbox := hit.source.get_node_or_null("Hurtbox") as Hurtbox
	if hurtbox == null:
		return
	var reflected := Hit.new()
	reflected.damage = ceili(hit.damage * reflected_fraction)
	reflected.knockback = reflected_knockback
	reflected.direction = -hit.direction
	reflected.source = player
	hurtbox.receive(reflected)
	player.hit_dealt.emit(reflected)


func _animate_walk(gait: Gait) -> void:
	super(gait)
	_raised = lerpf(_raised, 1.0 if _guarding else 0.0, 1.0 - exp(-raise_speed * get_physics_process_delta_time()))
	var side := -1.0 if slot == ModuleData.Slot.LEFT_ARM else 1.0
	_model.rotation.x = lerpf(_model.rotation.x, deg_to_rad(guard_pose.x), _raised)
	_model.rotation.y = side * deg_to_rad(guard_pose.y) * _raised
	_forearm.rotation.x *= 1.0 - _raised
