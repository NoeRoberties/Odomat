## Réglages d'un ennemi. Un fichier .tres par variante.
class_name EnemyData
extends Resource

@export var display_name := "Ennemi"

@export_group("Résistance")
@export var max_health := 50
## 0 = insensible au recul, 1 = recul normal.
@export_range(0.0, 2.0, 0.05) var knockback_factor := 1.0
## 0 = insensible au lancement vertical, 1 = vitesse normale.
@export_range(0.0, 2.0, 0.05) var launch_factor := 1.0
## Secondes avant réapparition. Négatif = ne réapparaît pas.
@export var respawn_delay := 2.0

@export_group("Déplacement")
@export var move_speed := 0.0

@export_group("Attaque")
@export var attack_damage := 10
@export var attack_knockback := 6.0
## Temps total entre deux coups, annonce comprise.
@export var attack_interval := 2.5
## Durée de l'annonce visuelle avant le coup.
@export var attack_windup := 0.8
## Un coup puissant peut déclencher une esquive parfaite.
@export var attack_is_heavy := false
