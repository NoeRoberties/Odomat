# Journal des modifications du prototype

Ce journal regroupe les changements du prototype liés au marteau et au combat afin de faciliter leur revue. Les valeurs d'équilibrage indiquées sont des valeurs de départ, pas un équilibrage final.

## 2026-12-26 — Marteau, combat et ruée

### Module marteau

- Ajout du module sous `modules/melee/marteau/` : script, scène et fiche `ModuleData`. Le catalogue le découvre automatiquement comme module de bras non-default.
- Le modèle visible réutilise temporairement le bras robot standard ; aucun asset de marteau n'a été créé.
- Appui bref : frappe en zone devant le robot. Maintien puis relâchement : frappe en zone autour du joueur. Le rayon, les dégâts et le recul augmentent avec la charge.
- Ajout d'une animation de préparation, d'impact et de récupération. La charge anime la préparation du bras.
- Ajout d'un disque translucide indiquant la zone d'effet pendant la charge et l'attaque.
- Ajout de l'attaque de ruée : si l'attaque est pressée pendant le dash, ou si le dash démarre alors que l'attaque est maintenue, le module effectue une rotation pendant le déplacement du dash. La hitbox suit le joueur, frappe chaque cible une fois, et utilise les dégâts et le recul de base du marteau.
- Le dash fournit la direction et le déplacement ; la ruée utilise `try_dash_attack()` et dépense la seconde charge. Le déclenchement est vérifié à l'appui, pendant le maintien et au relâchement afin de gérer l'ordre des événements d'entrée.
- La charge maximale transmet une vitesse de lancement verticale ; les attaques simples et les charges partielles n'en transmettent pas.

### Combat et déplacement

- `Hit` transporte désormais `launch_velocity` (m/s), avec `0` comme valeur neutre.
- `Hitbox` transmet ce champ à chaque cible sans changer son masque de collision.
- `Enemy` met la vitesse de lancement en attente et l'applique dans sa physique, sans que la remise à zéro de la vitesse au sol l'annule.
- `EnemyData.launch_factor` règle séparément la résistance verticale de chaque type d'ennemi.
- `Dash.get_remaining_duration()` fournit aux modules le temps restant, pour synchroniser l'attaque et la fin du dash.
- Aucun layer de collision n'a été ajouté. Les coups ordinaires restent inchangés avec `launch_velocity = 0`.

### Vérifications et documentation

- Le smoke test couvre l'attaque brève, la charge, la zone affichée, le lancement maximal, le coût en charges de la ruée, la rotation, les dégâts et le recul.
- Documentation mise à jour dans `docs/architecture.md`, `docs/ajouter-un-module.md` et `docs/configurer-un-ennemi.md`.
- **Tests non exécutés après ces modifications** : l'utilisateur effectuera les essais dans Godot.

### Fichiers concernés

- `modules/melee/marteau/hammer.gd`
- `modules/melee/marteau/hammer.tscn`
- `modules/melee/marteau/hammer.tres`
- `combat/hit.gd`
- `combat/hitbox.gd`
- `enemies/_base/enemy.gd`
- `enemies/_base/enemy_data.gd`
- `player/dash.gd`
- `tests/smoke_test.gd`
- `docs/architecture.md`
- `docs/ajouter-un-module.md`
- `docs/configurer-un-ennemi.md`

## 2026-12-26 — Jauge commune et spécial du marteau

### Mécanique commune aux modules de bras

- Chaque instance de `ArmModule` possède une jauge indépendante, donc le bras droit et le bras gauche progressent séparément même s'ils portent le même module.
- La jauge gagne un point par ennemi touché par une `Hitbox` enfant du module ; toucher plusieurs ennemis peut donc donner plusieurs points. Le seuil provisoire est de 5 touches et se règle par module.
- Les attaques sans hitbox enfant peuvent notifier une touche confirmée avec `register_special_hit()`.
- Une commande dédiée par bras active le spécial seulement lorsque sa jauge est pleine. `ArmModule` remet alors sa jauge à zéro ; `_activate_special()` décide du comportement propre au module et peut refuser une activation.
- Ajout des commandes clavier AZERTY `C` (bras droit) et `A` (bras gauche), routées par `Loadout`. La touche `E` reste réservée à l'interaction.
- Ajout de deux jauges distinctes au-dessus du joueur dans le HUD.

### Comportement propre au marteau

- À l'activation, le modèle provisoire du bras grossit ; le futur sprite du marteau pourra remplacer ce visuel.
- Cinq attaques de marteau sont renforcées : dégâts et rayon d'impact augmentés, délai de récupération et animations raccourcis. Une attaque compte dès son lancement, même si elle manque ; frappe chargée et ruée consomment aussi une utilisation.
- Valeurs initiales réglables dans l'inspecteur : jauge de 5 touches, dégâts ×1,5, rayon ×1,5, vitesse d'attaque ×1,5 et échelle visuelle ×1,35. Ce sont des valeurs de prototypage, à équilibrer.
- Les multiplicateurs n'augmentent pas le recul et ne changent pas la vitesse de déplacement du dash. La charge maximale conserve son effet de lancement vertical.

### Vérifications et documentation

- Smoke tests ajoutés pour le routage des touches, le remplissage distinct des jauges, le filtrage des touches reçues par le joueur, l'activation, les améliorations du marteau et la consommation de cinq attaques même sans cible.
- Documentation mise à jour dans `README.md`, `docs/architecture.md` et `docs/ajouter-un-module.md`.
- **Tests Godot non exécutés**, conformément à la demande de l'utilisateur ; vérification statique du diff seulement.

### Fichiers concernés

- `project.godot`
- `modules/_base/module.gd`
- `modules/_base/arm_module.gd`
- `modules/melee/marteau/hammer.gd`
- `modules/melee/marteau/hammer.tres`
- `player/loadout.gd`
- `ui/dash_indicator.gd`
- `ui/hud.gd`
- `README.md`
- `docs/architecture.md`
- `docs/ajouter-un-module.md`
- `tests/test_weapon.gd`
- `tests/smoke_test.gd`
