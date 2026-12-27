## Corps visuel du robot, points d'attache des modules et animation de marche.
## L'avant est -Z.
class_name Robot
extends Node3D

## Distance parcourue pendant un cycle complet (deux pas).
@export var stride_length := 1.7
## Vitesse de transition entre arrêt et marche.
@export var blend_speed := 10.0
@export_range(0.0, 0.2, 0.005) var bob_height := 0.06
@export_range(0.0, 30.0, 0.5, "degrees") var walk_lean := 4.0
@export_range(0.0, 30.0, 0.5, "degrees") var dash_lean := 12.0

var gait := Gait.new()
## Mis à true par un module à roues : ni pas ni rebond, et l'inclinaison suit la vitesse.
var is_rolling := false

var _lean := Vector2.ZERO

@onready var _pose: Node3D = $Pose


func get_mount(slot: ModuleData.Slot) -> Node3D:
	match slot:
		ModuleData.Slot.RIGHT_ARM:
			return $Pose/MountRightArm
		ModuleData.Slot.LEFT_ARM:
			return $Pose/MountLeftArm
		ModuleData.Slot.LEGS:
			return $Pose/MountLegs
		_:
			return $Pose/MountCore


## Met à jour la marche d'après la vitesse réelle : le robot s'arrête contre un mur.
func animate(world_velocity: Vector3, full_speed: float, dashing: bool, delta: float) -> void:
	var local := global_basis.inverse() * Vector3(world_velocity.x, 0.0, world_velocity.z)
	var planar := Vector2(local.x, -local.z)
	var speed := planar.length()
	var weight := 1.0 - exp(-blend_speed * delta)

	# Pendant un dash, le robot glisse penché au lieu de courir sur place.
	var target_amount := 0.0 if dashing or is_rolling else clampf(speed / full_speed, 0.0, 1.0)
	gait.amount = lerpf(gait.amount, target_amount, weight)
	if speed > 0.1:
		gait.direction = gait.direction.lerp(planar / speed, weight)
		if not dashing:
			gait.phase = fposmod(gait.phase + TAU * speed * delta / stride_length, TAU)

	var lean_amount := speed / full_speed if is_rolling else target_amount
	var target_lean := gait.direction * deg_to_rad(dash_lean if dashing else walk_lean * lean_amount)
	_lean = _lean.lerp(target_lean, weight)
	_pose.rotation = Vector3(-_lean.y, 0.0, -_lean.x)
	_pose.position.y = -bob_height * gait.amount * sin(gait.phase) ** 2

	for slot: ModuleData.Slot in ModuleData.Slot.values():
		for child in get_mount(slot).get_children():
			if child is Module:
				(child as Module)._animate_walk(gait)
