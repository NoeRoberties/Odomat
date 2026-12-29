# Assets 3D

**Avant chaque nouvel asset, demander à l'équipe** : improviser, partir d'une turnaround sheet, ou s'inspirer d'une image ?

## État actuel

| Asset | Source |
| --- | --- |
| Mannequins | Blender, `assets/blender/dummies.blend` |
| Robot et modules par défaut | Blender, `assets/blender/robot.blend`, d'après la turnaround sheet de l'équipe |
| Coffre | Blender, `assets/blender/chest.blend`, d'après la turnaround sheet et le sprite de l'équipe |
| Décor, borne et PNJ | Primitives Godot |
| Albert (PNJ) | Blender, `assets/blender/albert.blend`, d'après la turnaround sheet de l'équipe, en version adulte |
| Euclyde (PNJ) | Blender, `assets/blender/euclyde.blend`, d'après la turnaround sheet de l'équipe |
| Décor, borne et PNJ d'exemple | Primitives Godot |

## De Blender à Godot

1. Garder les sources (`.blend`) dans `assets/blender/`, que Godot ignore.
2. Exporter en `.glb` dans `assets/models/`, en se limitant à la sélection et à la scène active.
3. Instancier le `.glb` sous le nœud visuel de la scène de jeu. Ne pas mettre de logique dans le `.glb`.

Pour retoucher un modèle : modifier le `.blend`, réexporter le `.glb` sous le même nom, puis versionner les deux fichiers ensemble.

Les fichiers `.import` ne sont **pas versionnés** (`.gitignore` à la racine du dépôt). Les réglages d'import faits dans Godot sont donc perdus pour les autres : régler l'échelle, l'axe et les matériaux dans Blender.

## Conventions

- 1 unité = 1 mètre, origine au sol, entre les pieds.
- Le robot regarde `-Z` dans Godot, soit `+Y` dans Blender. Les mannequins et les PNJ regardent `+Z`, face à la caméra.

## Le robot et ses modules

Le robot est fait de `robot_body.glb` et d'un `.glb` par module par défaut. `robot_arm.glb` sert aux deux bras : l'exporter depuis l'objet `robot_right_arm` du `.blend`. L'origine de chaque module est son point d'attache, et sa position correspond à un repère de `player/robot/robot.tscn` :

| Repère | Position (x, y, z) | Emplacement |
| --- | --- | --- |
| `MountRightArm` | 0,303 / 1,033 / 0,033 | Épaule droite |
| `MountLeftArm` | -0,303 / 1,033 / 0,033 | Épaule gauche |
| `MountLegs` | 0 / 0,579 / 0 | Bassin |
| `MountCore` | 0 / 0,905 / -0,23 | Torse |

Pour modéliser un nouveau module, partir de `assets/blender/robot.blend` : remplacer la pièce, garder la même origine, puis exporter avec l'objet ramené en (0, 0, 0). Un bras se modélise une seule fois, **côté droit** : le jeu le met en miroir à gauche. Activer *Backface Culling* sur ses matériaux dans Blender : en double face, le bras en miroir est mal éclairé dans Godot. Ne pas renommer les repères. Si un point d'attache change dans le `.blend`, reporter sa position dans `robot.tscn` : (x, y, z) dans Blender devient (x, z, -y) dans Godot.

### Lueur

L'écran de la visière et l'énergie du core brillent grâce à trois réglages :

- **l'émission** des matériaux `RobotVisor`, `RobotEnergy` et `RobotEnergyHot`, dans `robot.blend` ; les yeux et le bandeau sont dessinés sur l'image `RobotVisor`, incluse dans le `.blend` ;
- **le halo** (*Glow*) du nœud `WorldEnvironment` de `hub/hub.tscn`. Une nouvelle scène de test doit l'activer aussi. Pour plus ou moins de halo, régler `glow_intensity`. Garder les surfaces blanches sous `glow_hdr_threshold`, sinon elles brillent à leur tour ;
- **deux lumières** violettes : `ScreenGlow` dans `robot.tscn` et `EnergyGlow` dans `core_default.tscn`. Celle du core fait partie du module : chaque nouveau core peut avoir la sienne.

### Animation de marche

Il n'y a ni squelette ni `AnimationPlayer` : le robot est fait de pièces rigides, tournées par le code selon la vitesse réelle.

| Fichier | Rôle |
| --- | --- |
| `player/robot/robot.gd` | Cycle de marche, inclinaison et rebond du corps. Réglages : `stride_length`, `walk_lean`, `dash_lean`, `bob_height` |
| `player/robot/gait.gd` | État de la marche transmis aux modules |
| `modules/_base/legs_module.gd` | Cuisses, genoux et pieds |
| `modules/_base/arm_module.gd` | Balancement des bras et pli du coude |

Pour qu'un nouveau modèle s'anime, garder ces noms d'objets dans le `.glb`, avec l'origine de chaque pièce sur son articulation :

- **jambes :** `RightThigh` > `RightShin` > `RightFoot`, avec `RightKneeCap` (facultatif) sous `RightThigh`, et pareil avec `Left` ;
- **bras :** un objet dont le nom finit par `Forearm`, facultatif. Sans lui, le bras se balance d'un bloc.

## Le coffre

`chest.glb` mesure environ 1,2 m de large, 0,83 m de haut et 0,7 m de profondeur. Ouvert, il occupe environ 2 m de large : laisser de la place de chaque côté. La serrure regarde `+Z`, face à la caméra. Il n'est pas encore branché au jeu : le `.glb` ne contient ni collision ni logique.

Les panneaux sont orange, et non bleu-gris comme sur la turnaround sheet : le bleu se confondait avec le sol, et l'orange fait ressortir la lumière cyan.

Le style est volontairement simple, pour s'accorder au robot : formes arrondies, sans usure ni rivets, et **aucune texture**. Chaque couleur est un matériau uni : `ChestOrange`, `ChestRed`, `ChestNavy`, `ChestGold`, `ChestGrey` et `ChestDark`.

Une seule animation, `open` (3,9 s, jouée une fois) :

| Temps | Action |
| --- | --- |
| 0 à 0,95 s | Le coffre se tasse, saute et retombe |
| 0,95 à 1,75 s | Il vibre fort, de la lumière fuit par la fente |
| 1,8 s | Bref arrêt, exactement dans la pose fermée |
| 1,9 à 2,25 s | Les deux moitiés du couvercle glissent à l'horizontale vers l'extérieur, la lumière jaillit |
| 2,2 à 2,65 s | Elles basculent et finissent à la verticale, contre les côtés du coffre ; les moyeux sortent pour les tenir |
| 2,65 à 3,1 s | Petits rebonds, les éclats de lumière montent |
| 3,1 à 3,9 s | La lumière se calme. Le coffre reste ouvert, avec une lueur douce |

```gdscript
animation_player.play("open")                          # ouvrir
animation_player.play_section_backwards("open", 1.8)   # refermer, sans rejouer le saut ni la vibration
```

Pour afficher un coffre déjà ouvert : `play("open")`, puis `advance(animation_player.current_animation_length)`.

Dans le `.blend`, le squelette `ChestRig` porte des pièces rigides : `LidL` et `LidR` (couvercle), `WheelL/R` (moyeux), `GlowRim` et `GlowL/R` (bandes lumineuses, cachées dans la matière quand le coffre est fermé), `Pool`, `Beam`, `RaysA/B` et `Spark01` à `Spark16` (lumière qui jaillit) et `Tongue`, une languette noire qui bouche la fente centrale tant que le coffre est fermé.

L'objet `ChestCables` contient les câbles. Chacun a un bout fixé au coffre et l'autre au couvercle, et 11 os (`CableRedL01` à `CableBlueR11`) qui le déforment. Leur mouvement est une simulation de corde déjà calculée, image par image : si le mouvement du couvercle change, il faut refaire celui des câbles.

L'objet `ChestLight` contient toute la lumière qui jaillit. Au repos, il est réduit et caché dans la cuve ; ce sont les os qui l'agrandissent.

Les matériaux `ChestGlow`, `ChestLight` et `ChestBeam` (transparent) sont émissifs : leur halo dépend du *Glow* de la scène, comme pour le robot.
## Albert

`albert.glb` contient un seul maillage, `AlbertBody`, porté par le squelette `AlbertRig`. Il mesure environ 1,90 m sans la queue de cheval, contre 1,70 m pour le robot.

- **Animation `idle` :** 8 s en boucle : main sur la hanche, respiration, regard, hochement de tête, clignements, sans sourire. L'action s'appelle `idle-loop` dans Blender : ce suffixe fait boucler l'animation à l'import, puis Godot le retire. La lancer avec `AnimationPlayer.play("idle")`.
- **Animation `laugh` :** 3,3 s, jouée une fois : tête en arrière, éclats de rire dents serrées, main sur le ventre. Elle part de la première image d'`idle` et y revient. Pour enchaîner : `play("laugh")` puis `queue("idle")`.
- **Animation `wink` :** 2,8 s, jouée une fois : clin d'œil de l'œil gauche, étoiles qui jaillissent, grand sourire dents serrées. Mêmes règles d'enchaînement que `laugh`.
- **Pose de repos :** bras le long du corps. La pose assurée vient de l'animation, pas du maillage : une nouvelle animation doit la reprendre.
- **Visage :** volontairement simple, pour s'accorder au robot et à Euclyde : yeux en ovales sombres (matériau `AlbertFace`, sans texture) et **pas de bouche au repos**. Elle n'apparaît que dans `laugh` et `wink` : toujours mâchoire fermée, en une seule forme blanche sans contour (matériau `AlbertTeeth`).
- **Os du visage :** `Eye`, `Lid`, `Brow` (`.L/.R`) et `Mouth`. Pour fermer un œil, aplatir `Eye` en Z, descendre `Lid` (le trait de l'œil fermé) et l'avancer de 0,035. `Lid`, le sourire (`Mouth`), les dents (`MouthGrin`) et les étoiles (`Star1` à `Star5`) sont cachés dans la tête au repos : leur os les avance. Garder leurs petits décalages, et ceux de `Eye`, dans `idle-loop` : ils remettent tout en place si une animation est interrompue. Les étoiles brillent grâce à l'émission du matériau `AlbertStar`.
- **Textures :** couleurs, ombres et grain du tissu sont cuits dans deux images incluses dans le `.blend`. Un changement de forme important demande de les recuire.
- **Export :** sélectionner `AlbertRig` et `AlbertBody`, images en JPEG, animations limitées à la plage de lecture (0 à 240).
## Euclyde

`euclyde.glb` contient deux maillages, `EuclydeRobe` (tissu) et `EuclydeGear` (visage, moustache, sac, bras mécaniques), portés par le squelette `EuclydeRig`.

- **Animation `idle` :** 8 s en boucle : respiration, regard, clignements, moustache et pinces. L'action s'appelle `idle-loop` dans Blender : ce suffixe fait boucler l'animation à l'import, puis Godot le retire. La lancer avec `AnimationPlayer.play("idle")`.
- **Animation `happy` :** 2,6 s, jouée une fois : yeux rieurs, petit saut, pinces qui claquent. Elle part de la première image d'`idle` et y revient. Pour enchaîner : `play("happy")` puis `queue("idle")`.
- **Yeux rieurs :** les os `EyeHappy.L/R` gardent des arcs cachés dans la tête et les avancent pendant `happy`. Garder les clés de `Root` et `EyeHappy` dans `idle-loop`, même si elles semblent inutiles : elles remettent la pose à zéro si `happy` est interrompue.
- **Textures :** couleurs, ombres des plis et usure sont cuites dans trois images incluses dans le `.blend`. Un changement de forme important demande de les recuire.
- **Export :** sélectionner `EuclydeRig` et ses deux maillages, images en JPEG, animations limitées à la plage de lecture (0 à 240).
