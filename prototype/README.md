# Odomat : bac à sable de prototypage

Projet Godot 4.6 en 3D, indépendant du jeu 2D, pour tester modules, ennemis, énigmes et PNJ dans un hub.

## Lancer

Ouvrir `project.godot` dans Godot 4.6, puis F5. En ligne de commande, depuis ce dossier :

```sh
godot --path .            # jouer
godot --editor --path .   # éditer
```

Après un clone, ouvrir l'éditeur une première fois (ou lancer `godot --headless --path . --import`) pour importer les assets.

## Commandes

| Action | Clavier + souris (AZERTY) | Manette (Xbox) |
| --- | --- | --- |
| Se déplacer | ZQSD | Stick gauche |
| Dash | Maj | A |
| Bras droit / bras gauche | Clic gauche / clic droit | X / Y |
| Spécial bras droit / bras gauche | C / A | — |
| Jambes / core | Espace / R | B / LB |
| Interagir | E | RB |
| Changer de modules | Tab | Back |
| Outils de test | F1 | Start |
| Caméra libre | F4 | Clic stick droit |

Raccourcis de test : **F2** figer les ennemis, **F3** hitbox, **F4** caméra libre, **F5** ralenti, **F6** réinitialiser les ennemis.

En **caméra libre**, le jeu continue mais les commandes pilotent la caméra : ZQSD pour bouger, souris pour regarder, E / A pour monter / descendre (RB / LB), Maj pour accélérer, molette pour la vitesse. F4 ou Échap pour revenir. Combinée à F2 ou F5, elle sert à examiner un coup ou une animation.

## Documentation

- [Architecture](docs/architecture.md)
- [Ajouter un module](docs/ajouter-un-module.md)
- [Configurer un ennemi](docs/configurer-un-ennemi.md)
- [Ajouter un PNJ](docs/ajouter-un-pnj.md)
- [Ajouter un élément interactif](docs/ajouter-un-element-interactif.md)
- [Créer une énigme](docs/creer-une-enigme.md)
- [Assets 3D](docs/assets-3d.md)
