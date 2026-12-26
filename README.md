# Amberwild: Dawn of the Relics

**December 25, 2026 expansion** — an expanded island, dynamic lighting, enhanced creative building and two treasure ruins.

An original, small creative voxel sandbox built in Godot 4.6. Explore an island from dawn to midnight, discover roofed treasure chambers, create structures with preview and blueprint tools, and save your changes locally.

This is a self-contained prototype in the block-building genre, not a full Minecraft recreation. It uses original source code, procedural terrain and block colors, and an original interface. It does not include Minecraft assets or branding.

![Amberwild gameplay: amber forest and stone ruins](captures/Gameplay.png)

*Actual screenshot of the original prototype. The Dawn of the Relics expansion adds the day/night cycle, building tools and new ruins described below; updated graphical captures are pending.*

**Windows portable builds:** see [GitHub Releases](https://github.com/tblakex01/Amberwild/releases). Once a version is published, download and extract `Amberwild-Windows-x64.zip`, then run `Amberwild.exe` (no editor needed). Automated Windows startup testing gates every release.

**Play from source:** clone or download this repository, import `project.godot` in Godot 4.8, and press F5.

## Start playing

1. Install **Godot 4.8** (this expansion was tested with 4.8 stable on Linux). The original build used Godot 4.6.3.
2. In Godot's Project Manager, choose **Import**, select this folder's `project.godot`, and open the project.
3. Press **F5** to run the project. Alternatively, open `scenes/main.tscn` and press **F6** to run that scene.
4. Select **ENTER THE WILD**. The game captures the mouse; press **Escape** to release it and open the menu.

The project uses Godot's GL Compatibility renderer. No external asset downloads, third-party addons, accounts, or network connection are needed to play once Godot is installed.

From a terminal with Godot on your PATH:

```sh
godot --path /path/to/amberwild
```

F5 has different meanings depending on focus: it starts the project in the editor, and saves the world when the running game has focus.

## Controls

| Input | Action |
| --- | --- |
| W A S D or arrow keys | Move |
| Mouse | Look around |
| Space | Jump while walking; rise while flying |
| Shift or Ctrl | Sprint while walking |
| F | Toggle creative flight |
| N | Jump to the next time-of-day phase (dawn, noon, dusk, midnight) |
| Ctrl+Z | Undo last creative edit or paste |
| Ctrl+Y / Ctrl+Shift+Z | Redo an undone edit |
| B, then B | Select two opposite corners of a blueprint |
| V | Paste copied blocks against the aimed face |
| Shift | Descend while flying |
| Left mouse button | Remove the targeted block |
| Right mouse button | Place the selected block against the targeted face |
| Middle mouse button | Pick the targeted block type |
| 1–8 or mouse wheel | Select a hotbar block |
| Escape | Open the menu / resume |
| F5 | Save the current world |
| F9 | Load the saved world |
| F11 | Toggle fullscreen |

The white outline marks the block within reach. The translucent green/red block marks a valid/blocked placement cell. Holding left or right mouse repeats the action every 0.16 seconds. Reach is seven blocks. Blocks cannot be placed inside the player, and the bottom foundation layer cannot be removed. Falling below the island returns the player to spawn.

The menu also offers **Save world**, **Load saved world**, **Return to spawn**, and **Quit**.

## What's included

- A deterministic island with hills, beaches, amber-leaved trees, stone ruins, and crystal outcrops
- Eight building materials: Meadow, Earth, Slate, Sand, Timber, Amber leaves, Clay brick, and Crystal
- First-person walking, jumping, sprinting, and free flight
- Editable voxel terrain with chunked meshes and collision updates
- A block hotbar, target outline, position display, and mouse-release menu
- Persistent amber unsaved block-edits indicator while exploring
- Local save/load, fullscreen switching, and return to spawn
- Procedural lighting, sky, water, clouds, and an original interface
- Eight-minute continuous day/night cycle, dawn and sunset palettes, moonlight, and local mint crystal lights
- Undo/redo for real creative edits and grouped blueprint pastes
- Two ruins on the outer island shelves with four collectible relic crystals; the HUD tracks heading, nearest uncleared ruin and treasure remaining

The finite world is **112 × 112 blocks horizontally and 40 blocks vertically**: X and Z range from −56 through 55; Y ranges from 0 through 39. The playable island uses seed **240619**. There is no infinite chunk streaming.

## Saving and loading

There is **one local save slot**, stored at Godot's `user://island_world.save`. Saving again overwrites that slot. The file stores the world seed, block edits, player position, and viewing direction. Hotbar selection, flight mode, lighting time and blueprint/undo history are session-only. The expansion reads the original 80×80 version-1 save and translates edit coordinates to the enlarged world. New saves use version 2 with dimension metadata. Back up the existing `island_world.save` before saving from this version if you want to return to the earlier build; old builds do not understand version 2. The original central voxel terrain is unchanged.

Saving shows **World saved** only after the file has been written, flushed, read back, and moved into the save slot. If saving fails, the HUD and menu report **Save failed**. Check available disk space and folder permissions, then try again. A failed staged write leaves the previous save in place. During replacement, the old slot is kept as `island_world.save.bak` until the new save is installed. If replacement and rollback both fail, loading falls back to that backup when the main slot is absent. This is not a guarantee against sudden power loss or hardware failure.

The amber **UNSAVED BLOCK EDITS · F5 TO SAVE** badge appears below the Amberwild title after a real placement or removal. Invalid or unchanged block operations do not activate it. The badge stays on after a failed save or load, and disappears only when the world is saved or a saved world is successfully restored. It tracks block edits, not movement, hotbar choices, or camera changes.

Use **F5** or **Save world** before quitting. There is **no automatic save on exit**, and the game starts with a fresh island until you explicitly load the saved world using **F9** or **Load saved world**. Loading replaces the current unsaved world edits.

To find the file, use **Project → Open User Data Folder** in the Godot editor. Default platform locations are:

- Linux: `~/.local/share/godot/app_userdata/Amberwild · Voxel Sandbox/`
- Windows: `%APPDATA%\Godot\app_userdata\Amberwild · Voxel Sandbox\`
- macOS: `~/Library/Application Support/Godot/app_userdata/Amberwild · Voxel Sandbox/`

The directory can differ when system data-path variables such as `XDG_DATA_HOME` are set. Copy `island_world.save` elsewhere if you want to preserve another version before overwriting it.

## Deliberate limits

This is a desktop keyboard-and-mouse creative prototype. It has no multiplayer, crafting, recipes, resource inventory, survival needs, health or combat, mobs, fluid simulation, infinite worlds, mobile controls, or account/cloud saving. Water is decorative. The menu releases movement controls but does not freeze the world simulation.

## Checks

Run the editor import once to register script classes, then run the headless checks:

```sh
godot --headless --path . --editor --quit
godot --headless --path . --script tests/test_project.gd
godot --headless --path . --script tests/test_player.gd
godot --headless --path . --script tests/test_world.gd
godot --headless --path . --script tests/test_save.gd
godot --headless --path . --script tests/test_unsaved_edits.gd
godot --headless --path . --script tests/test_day_night.gd
godot --headless --path . --script tests/test_build_tools.gd
godot --headless --path . --script tests/test_ruins.gd
godot --headless --path . --script tests/test_expansion_integration.gd
python3 tests/test_write_failure.py
python3 tests/run_quit_tests.py
```

`test_player.gd` runs 32 checks against the production player and generated `VoxelWorld`, including real collision ray targeting, block interactions, placement safety, hotbar signaling, flight transitions, and respawn. These are automated behavior checks; they do not replace a visual keyboard-and-mouse playtest.

`test_save.gd` uses a disposable save slot and checks real open and final-replacement failures, injected installation/rollback errors, successful and repeated saves, both F5 and menu feedback, recovery after failure, preservation of the previous save, and block/player-state round trips. `test_write_failure.py` runs Godot with a small process file-size limit on Linux to test real buffered and direct write failures; it skips those checks on other platforms. It requires Python 3 and accepts `--godot /path/to/godot`. Warnings about deliberately failed saves are expected.

In restricted containers, Godot needs writable `HOME`, `XDG_DATA_HOME`, `XDG_CONFIG_HOME`, and `XDG_CACHE_HOME` locations. Regular desktop installations normally require no environment changes.

## Project layout

- `scenes/main.tscn`: startup scene
- `scripts/main.gd`: environment, menu, HUD, and save/load controls
- `scripts/voxel_world.gd`: procedural terrain, chunk meshes, block edits, and persistence
- `scripts/player.gd`: first-person movement and block interaction
- `assets/icon.svg`: project icon
- `tests/`: headless behavior checks

## License

The original project source and included original assets are licensed under the **MIT License**; see [LICENSE](LICENSE). Godot itself is a separate dependency covered by its own license and third-party notices.

## Screenshot shortcut

Press **F12** to save a PNG in `captures/` beside the project when running with the Godot editor binary. An exported build stores captures beneath its user-data folder. The next screenshot replaces the previous screenshot file.

## Verification performed

Original prototype: tested with Godot 4.6.3 on Linux for clean editor import, startup/menu flow, 32 player behavior checks, and exhaustive world mesh/collision/save checks. A live desktop playtest also checked flight, movement, hotbar switching, block targeting, crystal placement/removal, pause/resume, and save/load. Original gameplay and title screenshots are included in `captures/` for historical reference, not as screenshots of this expansion.

Save-feedback update, 9 November 2026: reran clean import and all existing checks in Godot 4.6.3 on Linux, plus 46 save regression checks and two real write-failure cases (buffered and direct writes). No fresh visual playtest, native Windows/macOS run, or standalone executable export was performed for this update; export templates are not bundled.

## Safe quit (November 13, 2026)

The menu's Quit button and the desktop window close action now ask before exiting:
- **Save and quit** writes through the existing verified-save path, then exits only on success.
- **Quit without saving** exits without writing a save.
- **Cancel** returns to the previous menu/game state.

If saving fails, the dialog stays open with an error. Retry or cancel to continue;
the previous save remains protected by the existing staged-write/backup handling.
Keyboard shortcuts and world controls are blocked while the confirmation is open.
The dialog still appears on every quit request, even when the HUD has no unsaved block edits.
Force-killing the process or shutting down the machine cannot be intercepted reliably.

Additional integration checks: `python3 tests/run_quit_tests.py` with `godot` on PATH.
These launch real processes and exercise menu/window cancel, actual save-and-exit,
discard, a real filesystem save failure, and retry. Existing tests remain included.

## Unsaved block edits indicator (December 25, 2026)

The world signals changes to its pending-block-edit state; the HUD subscribes rather than polling. Real mutations mark it dirty; successful persistence or restoration clears it. At the time of that update, the save format and quit confirmation were unchanged. The subsequent expansion uses a versioned save reader to support the larger island.

`test_unsaved_edits.gd` checks initial visibility, no-op and invalid edits, real placement and removal, failed write and missing save, successful save and load, pause/resume, direct world save, and backup recovery. It uses a disposable slot and the production scene. The test must fail on the old project (no indicator), and pass on the updated one.

## Dawn of the Relics: quick adventure

1. Select **ENTER THE WILD**. Fly with **F** if you need to cross water. The world runs an eight-minute cycle. Press **N** to cycle through noon, sunset, midnight and dawn without waiting. Crystal blocks provide local light in the dark; the eight nearest exposed crystals within 12 blocks can illuminate the terrain.
2. Follow the compass heading and distance in the upper-left relic hunt toward **The Sunken Archive** or **The Amber Vault**. The tucked-away doorway leads to a roofed, walkable chamber. Each holds two mint crystal treasure blocks. Break them; the count updates, and the waypoint moves to the next site when a ruin is emptied. Replacing one of these blocks or undoing its removal restores that treasure to the count. There is no separate loot inventory.
3. Build with right-click: green ghost = legal placement, red = blocked. Undo with **Ctrl+Z**, redo with **Ctrl+Y** or **Ctrl+Shift+Z**, up to 64 actions. Aim at opposite corners and press **B** at each corner to copy a region up to 8×8×8 blocks (air isn't copied). Aim at an adjacent empty face and press **V** to paste. The entire footprint is checked before any block changes, and one undo reverses the whole paste. Validity guards refuse occupied or out-of-bounds cells, foundation changes, and player overlap.
4. Press **F5** in the running game to save. The same single-slot save/quit flow remains. **F9** restores the saved terrain and clears session-only creative history and blueprint.

The new tests validate lighting/time phases and light cap, building transactions/preview/blueprint guards, expanded procedural terrain and chamber accessibility, treasure restoration and legacy save migration, and integration of these systems in the production scene.

Expansion verification: Godot 4.8 stable clean editor import; 10 day/night, 30 build-tools, 52 ruins/legacy migration and 20 combined scene checks; 32 original player, 46 original save, 23 unsaved-edit checks; startup and world geometry/collision/determinism tests; two real write failure cases and six safe-quit integrations all passed. Fresh graphical rendering and native Windows/macOS playtesting are not verified.

## Building a Windows release

Use **Actions → Windows release → Run workflow**, on `main`. Leave `release_tag` blank to build and test without publishing, or enter a new version such as `v0.1.0` to publish after validation. A version-tag push also triggers this workflow. The workflow verifies pinned Godot downloads, runs the headless tests in Linux, exports an embedded Windows x64 executable, verifies the ZIP, then launches it headlessly on a Windows runner. Only after those jobs pass does it publish the ZIP and SHA256SUMS.txt. It cannot replace a release that already exists. The executable is unsigned; desktop visual playtesting is separate.
