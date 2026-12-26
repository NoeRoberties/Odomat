# Architecture

## Dossiers

| Dossier | Contenu |
| --- | --- |
| `hub/` | Scène principale `hub.tscn` et zones colorées au sol |
| `player/` | Déplacement, dash et sa traînée, caméra (suivi et mode libre), équipement (`loadout.gd`), corps du robot (`robot/`) |
| `modules/` | `_base/` (classes communes), `default/` (3 modules sans effet, celui des bras sert aux deux côtés) |
| `combat/` | Coups, hitbox et hurtbox, partagés par le joueur et les ennemis ; PV des ennemis |
| `enemies/` | `_base/` et `dummy/` (mannequin passif, mannequin attaquant) |
| `npcs/`, `interactables/`, `puzzles/` | PNJ, éléments interactifs, énigmes |
| `ui/` | HUD, menu des modules, dialogue, panneau de test, textes flottants |
| `autoload/` | `DevTools` (options de test) et `GameEvents` (signaux globaux) |
| `assets/` | `models/` (.glb utilisés par Godot), `blender/` (sources, ignorées par Godot) |
| `tests/` | Test automatique du hub |

## Comment un coup circule

1. L'attaquant appelle `hitbox.activate(durée)`.
2. La `Hitbox` touche une seule fois chaque `Hurtbox` présente et lui transmet un `Hit` (dégâts, recul, vitesse de lancement verticale optionnelle, direction, `is_heavy`).
3. Le propriétaire de la `Hurtbox` écoute `hit_received` et décide de l'effet. `Enemy` applique le lancement dans sa physique ; les autres destinataires l'ignorent s'ils ne le gèrent pas.

Une hitbox n'inflige donc jamais de dégâts elle-même. Un élément d'énigme peut réagir aux coups avec une simple `Hurtbox`.
La vitesse de lancement vaut 0 par défaut et ne nécessite pas de couche de collision supplémentaire.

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

## Attaques spéciales des bras

- Chaque instance de `ArmModule` garde sa propre jauge ; ses hitboxes enfant la remplissent lorsqu'elles touchent un `Enemy`. Les attaques sans hitbox enfant peuvent signaler une touche avec `register_special_hit()`.
- Quand la jauge est pleine, une commande dédiée appelle `_activate_special()` sur le module équipé. La jauge et son remplissage sont communs ; chaque module décide de l'effet et de sa durée.
- Commandes clavier AZERTY par défaut : `C` pour le bras droit, `A` pour le bras gauche.
- Le marteau utilise son spécial pour agrandir son modèle provisoire et renforcer cinq attaques lancées (y compris une attaque qui manque), avec des multiplicateurs réglables de dégâts, de portée et de vitesse d'attaque.

## Dash, esquive parfaite et riposte

- Le dash (`player/dash.gd`) a 2 charges et rend intouchable pendant sa durée.
- Un coup **puissant** (`is_heavy`) reçu au tout début du dash (`perfect_window`) est une esquive parfaite. Une hurtbox « fantôme » reste au point de départ, pour que sortir de la zone au dernier moment compte aussi.
- L'esquive parfaite ouvre une riposte pendant `riposte_duration`. C'est au module de bras de l'utiliser.
- Les charges et la riposte s'affichent au-dessus du robot (`ui/dash_indicator.gd`). La traînée se règle sur le nœud `DashTrail` de `player.tscn`.
- Le joueur n'a pas de PV : un coup le repousse et émet `player.hit_taken(hit)`.
- Un dash coûte 1 charge et l'attaque dashée dépense la seconde, soit 2 au total.
- La ruée du marteau combine attaque et dash : le dash fournit le déplacement, tandis que le module tourne avec une hitbox radiale pendant le temps restant.

## Repères

- 1 unité = 1 mètre = 1 carreau au sol. L'avant du robot est `-Z`.
- Il n'y a pas de visée : le robot regarde où il marche, et `player.facing_direction` donne cette direction.
