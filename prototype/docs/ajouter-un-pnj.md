# Ajouter un PNJ

Aucun code n'est nécessaire.

1. Dans `npcs/`, clic droit → *Nouvelle ressource* → `NpcData`.
2. Remplir `display_name`, `lines` (une entrée = un écran de dialogue) et `color`.
3. Glisser `npcs/npc.tscn` dans `hub/hub.tscn`, sous `Zones/Npcs`.
4. Affecter la fiche au champ `data` de l'instance.

`npcs/example_npc.tres` sert de modèle.

## Limites actuelles

Le dialogue est linéaire, sans choix ni condition, et met le jeu en pause.

## Aller plus loin

- **Modèle 3D :** remplacer les enfants de `Visual`. Le nœud `Visual/Body` doit rester un `MeshInstance3D`, ou adapter `npc.gd` qui le colore.
- **Dialogue sans PNJ** (panneau, objet) : `GameEvents.dialogue_requested.emit("Nom", ["Ligne 1", "Ligne 2"])`.
