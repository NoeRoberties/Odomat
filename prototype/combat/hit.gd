## Description d'un coup, transmise par une Hitbox à une Hurtbox.
class_name Hit
extends RefCounted

var damage := 0
var knockback := 0.0
## Vitesse verticale ascendante demandée, en m/s. 0 = aucun lancement.
var launch_velocity := 0.0
## Direction horizontale du recul (normalisée).
var direction := Vector3.ZERO
## Un coup puissant peut déclencher une esquive parfaite.
var is_heavy := false
var source: Node = null
