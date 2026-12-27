# Pipeline 3D → sprites pixel art (style Dead Cells)

Deux scripts Blender (testés avec Blender 5.3 ; ils restent compatibles avec la 4.x) :

| Étape | Script | Entrée → sortie |
|---|---|---|
| 1. Adapter le modèle | `pixelart_adapt.py` | `player.blend` → `player_pixel.blend` (copie, la source n'est jamais écrasée) |
| 2. Rendre les sprites | `render_sprites.py` | `player_pixel.blend` → `sprites/<variante>/<action>/angle_<deg>/` |

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b art-sources/player-3d/player.blend --python art-sources/player-3d/pixelart_adapt.py
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b art-sources/player-3d/player_pixel.blend --python art-sources/player-3d/render_sprites.py
```

Options en ligne de commande pour le rendu (après `--`) : `--actions idle-loop,attack_sword`, `--angles 0,90`, `--variants sword`, `--res 96` et `--out D:/sprites`.

---

## Partie 1 : adapter le modèle

Tous les réglages sont en haut de `pixelart_adapt.py`.

### 1. Silhouette épaisse, micro-détails supprimés
- **Pourquoi** : à 64–128 px, un pixel couvre environ 3 cm. Les détails plus fins (doigts, sangles, petits biseaux, rivets) clignotent d'une frame à l'autre ; c'est ce qu'on appelle le « pixel shimmer ».
- **Script** :
  - `DROP_MODIFIERS` retire les modificateurs Bevel, Subdivision, Multires et Displace ;
  - `MERGE_DISTANCE` fusionne les sommets en double ;
  - `DECIMATE_RATIO` est une décimation optionnelle ;
  - `MIN_ISLAND_SIZE` supprime les petites pièces détachées.
- **À faire à la main** :
  - fusionner les doigts en une moufle ou une pince de 2 à 3 blocs ;
  - remplacer les sangles fines par une bande d'au moins 2 px de large ;
  - supprimer les détails plus petits qu'environ 2 px (2 × `ortho_scale / RES_X`).

### 2. Proportions exagérées, membres écartés
- `SCALE_PARTS` agrandit la géométrie liée à un os autour de la tête de cet os : tête × 1,18, mains × 1,3 (l'arme tenue en main grossit avec), pieds × 1,15.
- `PUSH_PARTS` déplace un os, ses enfants et leur géométrie. Par défaut, les bras sont écartés de 5 cm et les jambes de 2 cm, pour que les bras ne se fondent jamais dans le torse.
- **Les animations restent intactes** : seule la pose de repos change, aucune clé n'est modifiée.
- **Règle pratique** : rends une frame d'idle en 128 px. Si un bras touche le torse sur plus de 2 px, augmente `PUSH_PARTS`.

### 3. Modules séparés
- `MODULES` range chaque pièce interchangeable dans sa propre collection `MOD_<nom>`, rattachée au rig.
- Le script de rendu choisit les collections visibles pour chaque variante (`VARIANTS`) : épée, canon, etc. Une variante qui ne contient qu'une seule collection produit un calque séparé (par exemple l'arme seule).
- Pour un nouvel équipement, il faut un objet distinct, pondéré à 100 % sur un seul os (en général `hand.L` ou `hand.R`).

### 4. Matériaux en aplats de couleur
- `MATERIAL_MODE = "FLAT"` (par défaut) remplace chaque Principled BSDF par une **Emission** de la couleur de base. On obtient de l'albedo pur, et c'est la normal map qui gère l'éclairage dans le moteur. C'est le choix recommandé pour un éclairage 2D dynamique.
- `"TOON"` garde un éclairage Blender quantifié : Shader to RGB → ColorRamp **Constant** (`TOON_BANDS`) → × couleur.
- Toutes les Image Texture passent en filtrage **Closest**.
- **À faire à la main** :
  - des couleurs bien contrastées entre deux zones voisines (écart de valeur ≥ 20 %) ;
  - pas de texture de bruit ;
  - une palette de 4 à 6 teintes par personnage.

### 5. Timing pose-à-pose
- `STEP_ANIMATION` ré-échantillonne chaque action toutes les `STEP_FRAMES` frames (2 = « en deux ») et passe toutes les clés en **Constant**. Les coups s'enchaînent alors pose par pose au lieu de glisser.
- `STEP_SKIP` laisse certaines actions fluides (par exemple l'idle).
- **À faire à la main**, pour les attaques :
  - un anticipation tenu 2 à 3 frames ;
  - une frame d'impact « smear » (la lame étirée) ;
  - un recovery tenu.

  Ce sont ces poses clés qui donnent le punch, plus que la courbe.

---

## Partie 2 : rendu par lots

Tous les réglages sont en haut de `render_sprites.py` :

- `RES_X`, `RES_Y`
- `ORTHO_SCALE` (`None` = cadrage auto)
- `CAMERA_ANGLE_DEG` (0 = profil, 30 = proche de l'isométrique)
- `DIRECTION_ANGLES` (`[90]` pour un side-scroller, `[0, 90, 180, 270]` ou `range(0, 360, 45)` en vue de dessus)
- `ROOT_OBJECT_NAME`, `OUTPUT_DIR`, `ACTIONS`, `VARIANTS`, `FLIP_GREEN`

**Ce que fait le script :**
- **Caméra orthographique fixe**, centrée sur le personnage. Pour obtenir les directions, c'est le personnage qui tourne autour de Z ; la caméra ne bouge pas. Toutes les planches partagent donc la même échelle, le même pivot et la même grille de pixels. Le pivot est aligné sur un centre de pixel, ce qui évite toute oscillation d'un demi-pixel.
- **Cadrage auto** : boîte englobante et rayon autour du pivot, calculés sur toutes les frames de toutes les actions et variantes, plus `PADDING_PX`.
- **Grille exacte, zéro anticrénelage** :
  - résolution = taille du sprite, à 100 % ;
  - EEVEE à 1 échantillon, filtre de 0,01 px ;
  - film transparent, transformation de vue **Standard** ;
  - alpha seuillé à 0 ou 1 dans le compositeur, donc aucun pixel semi-transparent.
- **Deux passes synchronisées** par frame :
  - `diffuse_####.png` : couleur, avec alpha binaire ;
  - `normal_####.png` : normale **en espace caméra**, remappée de [-1, 1] vers [0, 1], masquée par l'alpha. Rouge = droite, vert = haut (convention OpenGL et Godot ; mettre `FLIP_GREEN = True` pour DirectX), bleu = vers la caméra.
- **Planches** : `diffuse_sheet.png` et `normal_sheet.png` (une bande horizontale par action et par angle) si `PACK_SHEETS` est activé.

**Godot 2D** :
- mettre le `diffuse` dans un `CanvasTexture`, avec `normal_texture` = `normal` ;
- à l'import, désactiver le filtrage (*Filter : Nearest*) et la compression avec perte ;
- éclairer avec des `PointLight2D`.

## Prochaines améliorations possibles
- Contour de 1 px : à ajouter dans le compositeur, par dilatation de l'alpha.
- Frame de smear dédiée pour les attaques.
- Palette indexée en sortie (quantification vers la palette du jeu).
