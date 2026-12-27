# Architecture

## Dossiers

| Dossier | Contenu |
| --- | --- |
| `hub/` | Scène principale `hub.tscn` et zones colorées au sol |
| `player/` | Déplacement, dash et sa traînée, caméra (suivi et mode libre), visée à la souris ou au stick droit (`ground_aim.gd`), équipement (`loadout.gd`), corps du robot (`robot/`) |
| `modules/` | `_base/` (classes communes), `default/` (3 modules sans effet, celui des bras sert aux deux côtés), `explosives/` (bras à explosifs) |
| `combat/` | Coups, hitbox et hurtbox, partagés par le joueur et les ennemis ; PV des ennemis |
| `enemies/` | `_base/` et `dummy/` (mannequin passif, mannequin attaquant) |
| `npcs/`, `interactables/`, `puzzles/` | PNJ, éléments interactifs, énigmes |
| `ui/` | HUD, menu des modules, dialogue, panneau de test, textes flottants |
| `autoload/` | `DevTools` (options de test) et `GameEvents` (signaux globaux) |
| `assets/` | `models/` (.glb utilisés par Godot), `blender/` (sources, ignorées par Godot) |
| `tests/` | Test automatique du hub |

## Comment un coup circule

1. L'attaquant appelle `hitbox.activate(durée)`.
2. La `Hitbox` touche une seule fois chaque `Hurtbox` présente et lui transmet un `Hit` (dégâts, recul, direction, `is_heavy`).
3. Le propriétaire de la `Hurtbox` écoute `hit_received` et décide de l'effet.

Une hitbox n'inflige donc jamais de dégâts elle-même. Un élément d'énigme peut réagir aux coups avec une simple `Hurtbox`.

## Couches de collision

| N° | Nom | Valeur | Utilisée par |
| --- | --- | --- | --- |
| 1 | `world` | 1 | Sols, murs, PNJ |
| 2 | `player_body` | 2 | Corps du joueur |
| 3 | `enemy_body` | 4 | Corps des ennemis |
| 4 | `player_hurtbox` | 8 | Hurtbox du joueur |
| 5 | `hittable` | 16 | Hurtbox des ennemis et du décor |
| 6 | `interactable` | 32 | Éléments interactifs |

Hitbox du joueur : couche 0, masque `hittable`. Hitbox ennemie : couche 0, masque `player_hurtbox`.

## Dash, esquive parfaite et riposte

- Le dash (`player/dash.gd`) a 2 charges et rend intouchable pendant sa durée.
- Un coup **puissant** (`is_heavy`) reçu au tout début du dash (`perfect_window`) est une esquive parfaite. Une hurtbox « fantôme » reste au point de départ, pour que sortir de la zone au dernier moment compte aussi.
- L'esquive parfaite ouvre une riposte pendant `riposte_duration`. C'est au module de bras de l'utiliser.
- Les charges et la riposte s'affichent au-dessus du robot (`ui/dash_indicator.gd`). La traînée se règle sur le nœud `DashTrail` de `player.tscn`.
- Le joueur n'a pas de PV : un coup le repousse et émet `player.hit_taken(hit)`.
- Un dash coûte 1 charge et l'attaque dashée dépense la seconde, soit 2 au total.

## Bras à explosifs

| Commande | Effet |
| --- | --- |
| Appui bref | Roquette tout droit, qui explose au contact d'un ennemi ou d'un mur |
| Maintien, puis relâchement | Zone visée au sol et trajectoire en pointillés, puis bombe en cloche : rayon et dégâts plus élevés |
| Appui pendant un dash | Explosion autour du robot, qui repousse ; dépense la seconde charge de dash |
| R / LB, maintien puis relâchement | Zone rectangulaire affichée devant le robot, qui suit la visée ; la pluie de roquettes part au relâchement, puis se recharge |

Toutes ces attaques utilisent `explosion.tscn`, une `Hitbox` sphérique qui repousse depuis son centre (`push_from_center`). Les réglages sont sur la racine de `explosive_arm.tscn`, `rocket.tscn`, `bomb.tscn` et `rocket_rain.tscn`. Les roquettes du bac de l'épaule disparaissent pendant la recharge de la pluie.

La touche R / LB va d'abord au core, puis à l'attaque spéciale du premier module disponible.

## Repères

- 1 unité = 1 mètre = 1 carreau au sol. L'avant du robot est `-Z`.
- Le robot regarde toujours vers la souris, même s'il marche ou dashe ailleurs : `player.facing_direction` donne cette direction. À la manette, il regarde vers le stick droit ou, s'il est relâché, là où il marche. Le calcul est dans `player/ground_aim.gd`.
- Un dash suit les touches de déplacement ; sans elles, il part vers la souris.
