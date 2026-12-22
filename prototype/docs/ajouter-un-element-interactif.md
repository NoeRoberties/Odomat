# Ajouter un élément interactif

Un élément interactif est un `Area3D` portant `interactables/interactable.gd`. Le joueur détecte le plus proche et affiche son texte.

## Créer la scène

1. Racine `Area3D`, couche `interactable`, masque 0.
2. Un `CollisionShape3D` qui couvre l'objet. Le joueur le détecte dans un rayon de 1,6 m.
3. Les visuels et, pour bloquer le passage, un `StaticBody3D` avec sa propre collision.
4. Un script qui hérite d'`Interactable` :

```gdscript
extends Interactable


func _on_interact(_player: Player) -> void:
	enabled = false  # une seule utilisation
	FloatingText.spawn(self, "Activé", Color.WHITE)
```

Dans l'inspecteur, régler `prompt` (« Ouvrir », « Activer »…) et `enabled`. `interactables/reset_terminal.tscn` est un exemple complet.

## Sans script dédié

Mettre un `Interactable` simple en enfant d'un autre objet et écouter son signal `interacted(player)`. C'est ce que fait `npcs/npc.gd`.

## Réagir à un coup plutôt qu'à une touche

Utiliser une `Hurtbox` (couche `hittable`, masque 0) et son signal `hit_received(hit)`. Voir [Créer une énigme](creer-une-enigme.md).
