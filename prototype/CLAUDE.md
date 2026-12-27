# Odomat, bac à sable de prototypage

Projet Godot 4.6 (GDScript, 3D, vue en plongée). Refonte totale : ne pas s'inspirer de `../godot-project`, et ne rien modifier hors de `prototype/`.

## Lire avant d'agir

| Tâche | Document |
| --- | --- |
| Comprendre le code, les couches de collision | [docs/architecture.md](docs/architecture.md) |
| Module du robot | [docs/ajouter-un-module.md](docs/ajouter-un-module.md) |
| Ennemi ou mannequin | [docs/configurer-un-ennemi.md](docs/configurer-un-ennemi.md) |
| PNJ | [docs/ajouter-un-pnj.md](docs/ajouter-un-pnj.md) |
| Élément interactif | [docs/ajouter-un-element-interactif.md](docs/ajouter-un-element-interactif.md) |
| Énigme | [docs/creer-une-enigme.md](docs/creer-une-enigme.md) |
| Modèle 3D | [docs/assets-3d.md](docs/assets-3d.md) |

## Règles

- **Ne pas inventer de contenu.** Modules, ennemis et énigmes sont décidés par l'équipe : ne créer que ce qui est demandé.
- **Demander avant chaque nouvel asset 3D** : improviser, ou partir d'une turnaround sheet ou d'une image fournie ?
- **Un module = un seul bouton** (appui, enchaînement ou maintien). Exception : la touche du core (R / LB) peut aussi lancer l'attaque spéciale d'un autre module (`_on_special_pressed`). Le core fait exception : il définira l'ultime.
- **Le dash appartient au joueur**, jamais au module de jambes, qui apporte une action en plus.
- **Le robot vise toujours la souris** (ou le stick droit), quelle que soit sa direction de marche. Un module agit dans la direction `player.facing_direction`, sans lire la souris lui-même. À la manette, stick droit relâché, il regarde où il marche.
- **Le joueur n'a pas de PV** : un coup le repousse et émet `hit_taken`. Ne pas ajouter de vie sans demande.
- Pas encore faits, volontairement : momentum et ultime.
- Avancer par petites étapes et garder le code simple.

## Conventions

- GDScript typé, indenté par tabulations. Identifiants en anglais ; commentaires, textes affichés et docs en français.
- Un dossier par fonctionnalité, avec scène, script et données ensemble. `_base/` contient les classes communes.
- Les valeurs d'équilibrage vont dans des `@export` ou des ressources `.tres`, pas en dur dans la logique.
- Versionner les `.gd.uid` créés par Godot.
- Mettre à jour le document concerné quand une API change.

## Vérifier

```sh
godot --headless --path . --import   # après ajout de fichiers ou de class_name
godot --headless --fixed-fps 60 --path . res://tests/smoke_test.tscn
```

Le test doit afficher `TOUS LES TESTS PASSENT`, sans `SCRIPT ERROR`. Ajouter une vérification pour chaque nouvelle mécanique.
