# Architecture

## Dossiers

| Dossier | Contenu |
| --- | --- |
| `hub/` | Scène principale `hub.tscn` et zones colorées au sol |
| `player/` | Déplacement, dash et sa traînée, caméra (suivi et mode libre), équipement (`loadout.gd`), corps du robot (`robot/`) |
| `modules/` | `_base/` (classes communes), `default/` (3 modules sans effet, celui des bras sert aux deux côtés), `gunnysack/` (core et modules de son ultime) |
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

## Ultime

Le core définit l'ultime (touche R / LB). Seul GunnySack en a un, dans `modules/gunnysack/` :

1. **Activation :** le robot double de taille (`player.set_size()`), subit moins de recul, et `loadout.override_module()` remplace ses bras et ses jambes par un poing lourd (à droite), un bouclier à épines (à gauche) et des jambes lentes.
2. **Pendant l'ultime :** `player.hit_taken` et `player.hit_dealt` remplissent la jauge. Un coup paré ne compte pas comme pris, mais les dégâts renvoyés comptent comme infligés.
3. **Fin :** une onde de choc part, avec des dégâts et un rayon proportionnels à la jauge. `loadout.restore_module()` rend les modules du joueur, et le temps de recharge commence.

Changer de core pendant l'ultime l'annule, sans onde de choc. Un bras ou des jambes choisis dans le menu pendant l'ultime sont montés à la fin. Les réglages sont sur la racine de `gunnysack_core.tscn` et des scènes voisines.

## Repères

- 1 unité = 1 mètre = 1 carreau au sol. L'avant du robot est `-Z`.
- Il n'y a pas de visée : le robot regarde où il marche, et `player.facing_direction` donne cette direction.
