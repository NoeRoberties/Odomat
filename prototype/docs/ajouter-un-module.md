# Ajouter un module

Un module se compose de trois fichiers dans `modules/<nom>/`. Il apparaît tout seul dans le menu (Tab) : il n'y a rien à enregistrer ailleurs.

## 1. Le script

Hériter de la bonne base et surcharger seulement les fonctions utiles :

| Base | Pour |
| --- | --- |
| `ArmModule` | Un bras : il se balance tout seul pendant la marche |
| `LegsModule` | Des jambes qui marchent |
| `Module` | Un core, ou un membre sans animation de marche (roues, lévitation…) |


| Fonction | Moment |
| --- | --- |
| `_on_equipped()` | Le module vient d'être monté |
| `_on_unequipped()` | Il va être retiré : annuler les effets en cours |
| `_on_pressed()` | Bouton enfoncé |
| `_on_held(held_time, delta)` | Chaque frame physique tant que le bouton est maintenu |
| `_on_released(held_time)` | Bouton relâché, ou module retiré pendant l'appui |
| `_try_intercept_module_press(slot)` | Intercepter l'action d'un autre emplacement avant son module |
| `_animate_walk(gait)` | Chaque frame physique, pour une animation de marche sur mesure |

Ne pas lire `Input` dans un module : `Loadout` transmet déjà le bon bouton. Avec `ArmModule` ou `LegsModule`, commencer `_ready()` par `super()`. `player`, `data` et `slot` (emplacement où le module est monté) sont remplis avant `_on_equipped()`, mais **pas encore dans `_init()`**.

Exemple d'attaque de mêlée, `modules/example/example.gd` :

```gdscript
extends ArmModule

@export var damage := 10
@export var dash_damage := 20
@export var riposte_multiplier := 3
@export var cooldown := 0.35

var _cooldown_left := 0.0

@onready var _hitbox: Hitbox = $Hitbox


func _on_equipped() -> void:
	_hitbox.source = player


func _physics_process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)


func _on_pressed() -> void:
	if _cooldown_left > 0.0:
		return
	_cooldown_left = cooldown
	_hitbox.damage = dash_damage if player.dash.try_dash_attack() else damage
	if player.consume_riposte():
		_hitbox.damage *= riposte_multiplier
	_hitbox.activate(0.12)
```

## 2. La scène

1. Créer une scène dont la racine est un `Node3D` portant le script.
2. Ajouter les visuels sous un nœud nommé **`Model`** : c'est lui qui s'anime. L'origine de la scène est le point d'attache sur le robot, l'avant est `-Z`.
3. Pour une attaque de mêlée, ajouter un `Area3D` nommé `Hitbox` avec le script `combat/hitbox.gd`, un `CollisionShape3D`, **couche 0** et **masque `hittable`**. La placer à côté de `Model`, pas dedans, pour qu'elle ne suive pas le balancement du bras.

Les bras sont attachés à l'épaule, à 1,03 m du sol et 0,30 m du centre. Construire la scène **pour le bras droit** : à gauche, `ArmModule` met en miroir `Model` et les nœuds placés à côté (hitbox, point de tir). Décaler la hitbox pour la centrer devant le robot (`x = -0.3`). Un projectile s'ajoute à `get_tree().current_scene`, pas au module, sinon il suivrait le robot.

## 3. La fiche

Clic droit dans le dossier → *Nouvelle ressource* → `ModuleData` :

- `display_name`, `description` : textes du menu ;
- `type` : bras, jambes ou core. Un module de bras se monte à droite, à gauche ou des deux côtés à la fois ;
- `scene` : la scène du module ;
- `is_default` : laisser décoché, un seul module par défaut par type (celui des bras sert aux deux côtés).

## Ce que le joueur met à disposition

| Appel | Effet |
| --- | --- |
| `player.facing_direction` | Direction dans laquelle regarde le robot : c'est celle des attaques |
| `player.get_move_direction()` | Direction de déplacement demandée |
| `player.dash.is_dashing()` | Dash en cours ? |
| `player.dash.try_dash_attack()` | Dépense la seconde charge ; `true` si l'attaque dashée est permise |
| `player.consume_riposte()` | Dépense la riposte ; `true` si elle était prête |
| `player.apply_knockback(vecteur)` | Pousse le joueur (recul d'une arme, propulsion) |
| `player.start_module_propulsion(vitesse, durée)` | Propulse vers le haut puis maintient le joueur en vol |
| `player.release_module_propulsion()` | Rend la gravité au joueur |
| `player.start_module_dive(vitesse)` | Force une descente jusqu'au sol |
| `player.stop_module_vertical_control()` | Annule le contrôle vertical d'un module retiré ou au respawn |

Les jambes propulsives disposent d'une réserve de vol : elle diminue continuellement en l'air, même après avoir relâché le bouton, et se recharge uniquement au sol. La jauge s'affiche au-dessus du joueur près des charges de dash. La capacité et le temps de recharge se règlent dans l'inspecteur du module.

## Vérifier

Équiper le module (Tab), afficher les hitbox (F3), figer les ennemis (F2), puis frapper les mannequins. Lancer aussi le test automatique.
