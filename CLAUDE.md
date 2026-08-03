# Hugh's Palette — Game Studio Agent Architecture

Paint-themed roguelite built in Godot 4.6 with GDScript.
48 coordinated Claude Code subagents manage domain-specific development.

## Technology Stack

- **Engine**: Godot 4.6 (Forward Plus renderer)
- **Language**: GDScript
- **Version Control**: Git
- **Build System**: Godot Editor + Makefile (see `make help`)
- **Asset Pipeline**: Godot import system + KayKit asset packs

## Project Structure

@.claude/docs/directory-structure.md

## Engine Version Reference

@docs/engine-reference/godot/VERSION.md

## Technical Preferences

@.claude/docs/technical-preferences.md

## Coordination Rules

@.claude/docs/coordination-rules.md

## Game Context

Hugh's Palette is a top-down 3D roguelite where the player restores
color to a corrupted grayscale world using paint-based spells.

Key systems: PaintManager (ground decals), BuffSystem (paint effects),
WaveManager (enemy waves + boss encounters), SkillManager (4-slot loadout).

Design docs live in `docs/` — read them before modifying gameplay systems.

### Autoload Singletons
- `PaintManager` — scripts/systems/paint_manager.gd
- `BuffSystem` — scripts/systems/buff_system.gd
- `KeybindManager` — scripts/systems/keybind_manager.gd
- `AudioManager` — scripts/systems/audio_manager.gd
- `ThanksOrbPool` — scripts/systems/thanks_orb_pool.gd
- `InputDeviceManager` — scripts/systems/input_device_manager.gd
- `SaveManager` — scripts/systems/save_manager.gd
- `DevTools` — scripts/systems/dev_tools.gd (debug-only, docs/devtools.md)

## Collaboration Protocol

**User-driven collaboration, not autonomous execution.**
Every task follows: **Question → Options → Decision → Draft → Approval**

- Agents MUST ask "May I write this to [filepath]?" before using Write/Edit tools
- Agents MUST show drafts or summaries before requesting approval
- Multi-file changes require explicit approval for the full changeset
- No commits without user instruction

## Coding Standards

@.claude/docs/coding-standards.md

## Context Management

@.claude/docs/context-management.md
