# Configurer un ennemi

## Modifier un ennemi existant

Ouvrir sa fiche `EnemyData`, par exemple `enemies/dummy/attacking_dummy_data.tres` :

| Champ | Rôle |
| --- | --- |
| `max_health` | Points de vie |
| `knockback_factor` | 0 = insensible au recul, 1 = normal |
| `launch_factor` | 0 = insensible au lancement vertical, 1 = vitesse normale |
| `respawn_delay` | Délai de réapparition ; négatif = disparaît définitivement |
| `move_speed` | Vitesse, à utiliser dans `_ai` |
| `attack_knockback` | Force du recul infligé au joueur |
| `attack_damage` | Dégâts transmis dans le `Hit`. Sans effet pour l'instant : le joueur n'a pas de PV |
| `attack_interval` | Temps entre deux coups, annonce comprise |
| `attack_windup` | Durée de l'annonce, toujours inférieure à `attack_interval` |
| `attack_is_heavy` | Coup puissant : permet l'esquive parfaite |

La **portée** est la taille du `CollisionShape3D` de la hitbox, dans la scène. Pour le mannequin attaquant, ajuster aussi le rayon du disque `Telegraph`.

Pour une variante, dupliquer le `.tres` et l'affecter au champ `data` de l'instance.

## Créer un ennemi

1. Dupliquer `enemies/dummy/dummy.tscn` dans `enemies/<nom>/`. La base attend ces nœuds : `CollisionShape3D`, `Visual`, `Hurtbox`, `HealthLabel`.
2. Créer sa fiche `EnemyData` et l'affecter à `data`.
3. Mettre le modèle sous `Visual`.
4. Remplacer le script de la racine par un script qui hérite de `Enemy` :

```gdscript
extends Enemy


func _ai(_delta: float) -> void:
	var player := get_player()
	if player == null:
		return
	var direction := global_position.direction_to(player.global_position)
	velocity.x = direction.x * data.move_speed
	velocity.z = direction.z * data.move_speed
```

| À surcharger | Rôle |
| --- | --- |
| `_on_ready()` | Initialisation. Ne pas surcharger `_ready()` |
| `_ai(delta)` | Comportement. Remettre `velocity` n'est pas nécessaire : elle repart de 0 à chaque frame |
| `_on_reset()` | Annuler attaques et minuteries, à la mort et à la réinitialisation |

Tout mettre dans `_ai` : c'est ce qui permet à F2 de figer l'ennemi. Éviter `_process` et les `Timer`.

## Ajouter une attaque

Prendre modèle sur `enemies/dummy/attacking_dummy.gd` : annonce visible, puis `hitbox.activate()`. La hitbox a la couche 0 et le masque `player_hurtbox`. Dans `_on_ready()`, lui donner `source = self` et les valeurs de `data`.

## Le placer

Glisser la scène dans `hub/hub.tscn`, sous `Zones/Enemies`. L'ennemi rejoint seul le groupe `enemies` et suit donc F2 et F6.
