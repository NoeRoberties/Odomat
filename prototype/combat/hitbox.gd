## Zone qui inflige des coups pendant une durée limitée.
## Le masque de collision choisit les cibles : hittable (joueur) ou player_hurtbox (ennemi).
class_name Hitbox
extends Area3D

signal hit_landed(hurtbox: Hurtbox, hit: Hit)

@export var damage := 10
@export var knockback := 4.0
## Vitesse ascendante transmise aux cibles compatibles, en m/s.
@export_range(0.0, 20.0, 0.5) var launch_velocity := 0.0
@export var is_heavy := false

## Auteur du coup, transmis à la cible.
var source: Node = null

var _time_left := 0.0
var _already_hit: Array[Hurtbox] = []
var _debug_meshes: Array[MeshInstance3D] = []


func _ready() -> void:
	_debug_meshes = DebugShape.attach(self, Color(1.0, 0.15, 0.1, 0.45))
	_set_debug_active(false)


## Active la zone. Chaque cible est touchée une seule fois par activation.
func activate(duration := 0.15) -> void:
	_already_hit.clear()
	_time_left = duration
	_set_debug_active(true)


func deactivate() -> void:
	_time_left = 0.0
	_set_debug_active(false)


func is_active() -> bool:
	return _time_left > 0.0


func _physics_process(delta: float) -> void:
	if not is_active():
		return
	for area in get_overlapping_areas():
		var hurtbox := area as Hurtbox
		if hurtbox != null and hurtbox not in _already_hit:
			_already_hit.append(hurtbox)
			_strike(hurtbox)
	_time_left -= delta
	if not is_active():
		deactivate()


func _strike(hurtbox: Hurtbox) -> void:
	var hit := Hit.new()
	hit.damage = damage
	hit.knockback = knockback
	hit.launch_velocity = launch_velocity
	hit.is_heavy = is_heavy
	hit.source = source
	var origin := (source as Node3D).global_position if source is Node3D else global_position
	var offset := hurtbox.global_position - origin
	offset.y = 0.0
	hit.direction = offset.normalized()
	hurtbox.receive(hit)
	hit_landed.emit(hurtbox, hit)


func _set_debug_active(active: bool) -> void:
	for mesh in _debug_meshes:
		mesh.transparency = 0.0 if active else 0.75
