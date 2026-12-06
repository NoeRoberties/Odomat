# CLAUDE.md

# Odomat — notes for Claude
 
Odomat is a 2D isometric action-RPG (Hades-style combat, Zelda-style puzzles,
Undertale-style linear room-by-room progression), made in Godot by a team of 5
students as a graduation project.
 
Design and lore live in docs/design/project-context.md. Read it only when a
task involves story, dialogue, modules or level content. It is not needed
for pure code tasks.
 
# Engine and language
- Godot 4.6.2, GDScript only (no C#).
- Use Godot 4 APIs only. Never use Godot 3 APIs (no `yield`, no `KinematicBody2D`,
  no `export var`; use `await`, `CharacterBody2D`, `@export`).
 
# Commands
- Run the game headless to catch script errors:
  `godot --headless --path . --quit-after 300`
- No automated tests yet. To check a change, use the headless run above, then
  launch the game through the Godot MCP and read the debug output for errors.
 
# Conventions (edit to match what the team already does)
- Static typing everywhere: `var speed: float = 120.0`, typed function signatures.
- snake_case for files, functions and variables; PascalCase for class_name and nodes.
- Signals are named in the past tense: `health_changed`, `module_equipped`.
- One scene = one responsibility. Prefer composition (child components) over deep inheritance.
- Gameplay numbers (damage, speed, cooldowns) go in Resources (.tres) or @export
  variables, never hard-coded, so designers can tune them in the editor.
- Modules (right arm, left arm, legs, head chip) all follow the same base
  structure in <FILL IN: path to the base module script>.
 
# Rules for editing files
- Prefer editing .gd scripts. Edit .tscn / .tres files only when necessary and
  keep the change minimal; never rewrite a whole scene file.
- Never edit or delete anything under assets/ (art and audio made by the team).
- Never touch .godot/ or *.import files.
- Never create or change a `uid://` by hand.
- Do not rename or move existing scenes or scripts without asking first:
  teammates' scenes reference them.
 
# Workflow
- Work on a git branch, never directly on main.
- Before finishing a task: run the headless check and launch the game through
  the Godot MCP, and report any errors or warnings. If something can only be checked by playing, say exactly what
  a human should test in the editor.
- Keep commits small, with a clear message.

## Conventions

- **Layout**: `Assets/`, `Scenes/`, and `Scripts/` use the same subfolder tree (`Player/`, `Enemies/<Name>/`, `UI/<Menu>/`, `HUD/`, `Maps/`, `NPCs/`). Assets for each player module go in their own module subfolder.
- **Naming** (enforced in `project.godot` and by recent cleanup commits): scenes and folders use `PascalCase` (`ChargerBoss.tscn`), scripts use `snake_case` (`charger_boss.gd`). Asset file names follow one shared format. When renaming, keep scene/script references and `.uid` files consistent.
- **Commit messages** start with a tag: `[ADD]`, `[UPT]`, `[DEL]`, `[FIX]`, `[EDIT]`, `[MERGE]`.
- Some older doc comments are in French. New code is mostly in English.
- Several items in the code use the spelling "Euclyde" (NPC and map, formerly "old man"), and `Scripts/Player/WeaponEfffects/` has three f's. Keep these names as they are unless you are doing a deliberate rename.

## Architecture

**Scene flow**: `MainMenu.tscn` (main scene) → `Maps/EuclydeHouse.tscn` → `Maps/World.tscn`. Scenes change through `get_tree().change_scene_to_file`. `World` builds its isometric grid in code (`world.gd`, `cart_to_iso`, `IsoTile` instances). Menus (`EquipmentMenu`, `InGameMenu`), the dialog box, and the player HUD are instantiated and added to `get_tree().root`, not to the current scene.

**Modular player (the core system)**:
- `ModulesInventory` (`Scripts/Player/Modules/modules_inventory.gd`) is the only autoload. At startup it scans `res://Scenes/Player/Modules/{Chips,LeftArms,RightArms,Legs}/` for `.tscn` files and loads them into `inventory`. It then equips one default module for each slot. Inventory and equipment are stored as `PackedScene`s, not instances. Slot keys are the strings `right_arm`, `left_arm`, `legs`, `brain_chip`, which `slot_key()` maps from `ModuleData.Slot`. It emits `module_equipped` and `module_unequipped`.
- Each module is a scene whose root script extends `Module` (`module.gd`, a `Node` with an `AnimatedSprite2D` child) and has a `ModuleData` resource exported on it (name, slot, description, icon, stat fields for the UI). To add a module, drop a new scene into the right folder. It is discovered automatically.
- `Player` (`player.gd`) listens to `ModulesInventory` signals. For each changed slot it frees the old module instance, instantiates the new one as a child, and calls `on_equip`/`on_unequip`. The player has no movement or attack logic of its own. The modules provide it: legs handle movement and dash (`legs_basic.gd`), arms handle the sword combo and the cannon. The player itself handles health, regen, i-frames, knockback, menu and NPC input, and forwards `update_animation` and the damage blink to every module.

**Enemies**: `Enemy` (`Scripts/Enemies/Enemy/enemy.gd`, a `CharacterBody2D`) is the base class. It handles health, the health bar, immunity, red-blink feedback, and the drop shadow. Subclasses must not override `_ready` or `_physics_process`. They override the hooks instead: `_on_ready`, `_on_physics_process`, `_on_damage`, `_place_health_bar`, `_get_shadow_offset`, and `_get_shadow_radii`. AI is usually a `State` enum state machine (see `beetle.gd`, `charger_boss.gd`).

**Damage contract**: anything that can be hit implements `take_damage(damage, attacker_position, knockback_force)`. Hit detection uses the groups `"player"` and `"enemies"` (the latter is a global group in `project.godot`) together with `has_method("take_damage")`.

**Shared utilities**: `DropShadow.attach(node, offset, radii)` (`Scripts/Effects/drop_shadow.gd`) adds a procedural ellipse shadow to any entity. Every entity is expected to have one. Reusable UI pieces are in `Scenes/UI/Common/`. Equipment-menu slots are configured with `EquipmentSlotConfig` resources.

**Input**: use the custom actions from `project.godot`: `move_*`, `dash`, `sword_attack`, `cannon_fire`, `open_inventory`, `escape_inventory`, `interact_npc`, plus the remapped `ui_*`. Keyboard bindings are AZERTY-aware (physical keycodes). Every action also has a gamepad binding.
