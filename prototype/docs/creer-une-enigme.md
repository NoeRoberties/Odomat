# Créer une énigme

Aucune énigme n'est encore faite : seul le socle existe, dans `puzzles/`.

- **`PuzzleElement`** : un élément à deux états, qui appelle `set_active(true/false)`.
- **`Puzzle`** : surveille ses éléments et émet `solved` quand tous sont actifs **en même temps**.

## 1. Créer un élément

Racine `Node3D` avec un script qui hérite de `PuzzleElement`. Exemple d'une cible à frapper, avec un enfant `Hurtbox` (couche `hittable`, masque 0) :

```gdscript
extends PuzzleElement


func _ready() -> void:
	($Hurtbox as Hurtbox).hit_received.connect(_on_hit_received)


func _on_hit_received(_hit: Hit) -> void:
	set_active(true)


func _on_state_changed() -> void:
	FloatingText.spawn(self, "Activée" if is_active else "Désactivée", Color.WHITE)
```

Autres déclencheurs possibles :

- **une touche** : enfant `Interactable` et son signal `interacted` ;
- **une présence** : enfant `Area3D` avec `body_entered` et `body_exited`, masque `player_body`.

Toujours donner un retour visuel dans `_on_state_changed()` : le joueur doit comprendre sans texte d'explication.

## 2. Assembler l'énigme

1. Scène `puzzles/<nom>/<nom>.tscn`, racine `Node3D` avec un script qui hérite de `Puzzle`.
2. Placer les éléments, puis les ajouter à la liste `elements` dans l'inspecteur.
3. Réagir à la résolution :

```gdscript
extends Puzzle


func _ready() -> void:
	super()
	solved.connect(func() -> void: $Door.queue_free())
```

`super()` est obligatoire : c'est lui qui branche les éléments. `reset()` remet l'énigme à zéro.

## 3. La placer

Glisser la scène dans `hub/hub.tscn`, sous `Zones/Puzzles`.
