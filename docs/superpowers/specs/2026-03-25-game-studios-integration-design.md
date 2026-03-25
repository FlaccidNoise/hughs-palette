# Game Studios Framework Integration — Design Spec

**Date:** 2026-03-25
**Project:** Hugh's Palette (PainterGame)
**Goal:** Graft the Claude Code Game Studios agent framework into the existing Godot 4.6 project, giving access to 48 specialized agents, 37 skills, and structured development workflows.

---

## 1. Copy Manifest

### What Gets Copied

| Source (game-studios repo) | Destination (PainterGame) | Notes |
|---|---|---|
| `.claude/` (entire directory) | `.claude/` | 48 agents, 37 skills, 8 hooks, 11 rules, 15 docs |
| `CLAUDE.md` | `CLAUDE.md` | Rewritten for PainterGame (see Section 3) |
| `docs/engine-reference/godot/` | `docs/engine-reference/godot/` | Godot 4.6 only — Unity/UE reference trees excluded |

### What Gets Excluded

| File | Reason |
|---|---|
| `.claude/statusline.sh` | Inert — global settings handle statusline. Dead weight. |
| `docs/COLLABORATIVE-DESIGN-PRINCIPLE.md` | Protocol already inlined in CLAUDE.md. Reference removed. |
| Game Studios `src/`, `design/`, `tests/`, `prototypes/`, `production/`, `tools/` | Template scaffolding — PainterGame has its own structure |

### What Stays Untouched in PainterGame

All 32 scripts, 14 scenes, 8 design docs, Makefile, project.godot, shaders/, data/, resources/, addons/, assets/, HANDOFF.md, .gitignore (updated per Section 10 only).

---

## 2. Structure Mapping

PainterGame's directory layout differs from Game Studios' expected structure. All path references must be remapped.

| Game Studios expects | PainterGame actual | Remapped in |
|---|---|---|
| `src/` | `scripts/` | Rules frontmatter, 7 file-writing skills, directory-structure.md |
| `src/gameplay/` | `scripts/player/`, `scripts/enemies/`, `scripts/skills/`, `scripts/spells/`, `scripts/pickups/` | Rules frontmatter, skill body text |
| `src/core/` | `scripts/systems/` | Rules frontmatter |
| `src/ai/` | `scripts/enemies/` | Rules frontmatter |
| `src/ui/` | `scripts/ui/` | Rules frontmatter |
| `design/gdd/` | `docs/` | 7 file-writing skills |
| `design/narrative/` | `docs/narrative/` (future) | Rules frontmatter |
| `assets/shaders/` | `shaders/` | Rules frontmatter + body text |
| `assets/` | `assets/` + `addons/` | directory-structure.md |
| `docs/architecture/` | `docs/` (existing design files serve this role) | coding-standards.md |

---

## 3. Root CLAUDE.md

Rewritten from the Game Studios template. Key changes: engine/language filled in, Game Context section added, autoloads documented, COLLABORATIVE-DESIGN-PRINCIPLE.md reference removed.

```markdown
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
```

---

## 4. Technical Preferences

Replaces the placeholder template with PainterGame's actual values.

```markdown
# Technical Preferences

## Engine & Language

- **Engine**: Godot 4.6
- **Language**: GDScript
- **Rendering**: Forward Plus
- **Physics**: Godot built-in 3D physics (Jolt not used)

## Naming Conventions

- **Classes**: PascalCase (e.g., `BlobEnemy`, `PaintManager`)
- **Variables**: snake_case (e.g., `max_hp`, `move_speed`)
- **Signals**: snake_case past tense (e.g., `health_changed`, `enemy_died`)
- **Files**: snake_case.gd / snake_case.tscn (e.g., `blob_enemy.gd`)
- **Scenes**: snake_case matching script name (e.g., `blob_enemy.tscn`)
- **Constants**: UPPER_SNAKE_CASE (e.g., `MAX_PAINT_DECALS`)

## Performance Budgets

- **Target Framerate**: 60 FPS
- **Frame Budget**: 16.6ms
- **Draw Calls**: No hard limit yet (monitor with Godot profiler)
- **Memory Ceiling**: No hard limit yet (monitor paint decal count)

> Note: Performance budgets are targets, not enforced constraints.
> Use `make validate` for basic smoke testing (5-second headless run).

## Testing

- **Framework**: Makefile targets (`make validate`, `make run-headless`)
- **Minimum Coverage**: Not enforced yet
- **Required Tests**: Headless 5-second run without crashes

## Forbidden Patterns

- Hardcoded gameplay values — use exported variables or data files
- Direct singleton state mutation from UI scripts
- Calling `queue_free()` on enemies without going through restoration lifecycle
- Paint decay (design decision: paint persists indefinitely)

## Allowed Libraries / Addons

- KayKit Character Pack Adventures (character models)
- KayKit Character Pack Skeletons (skeleton variants)
- KayKit Dungeon Remastered (environment)
- KayKit Medieval Hexagon Pack (tiles, props)

## Architecture Decisions Log

- Roguelite structure: Thanks (in-run XP, resets) + Color (meta, persists)
- Paint system: decal-based, no decay, same-color stacking does nothing
- Spell loadout: pick 4 before run, locked for run, no duplicates
- Boss channels: all non-interruptible, counterplay = free damage window
- Corruption: only inverts existing player paint, cannot create on bare ground
```

---

## 5. Settings (Hooks Disabled)

Hooks removed entirely from settings.json. Hook scripts preserved in `.claude/hooks/` for future enablement but **require path rewrites before re-enabling** (see Section 10).

```json
{
  "$schema": "https://json.schemastore.org/claude-code-settings.json",
  "permissions": {
    "allow": [
      "Bash(git status*)",
      "Bash(git diff*)",
      "Bash(git log*)",
      "Bash(git branch*)",
      "Bash(git rev-parse*)",
      "Bash(ls *)",
      "Bash(make *)"
    ],
    "deny": [
      "Bash(rm -rf *)",
      "Bash(git push --force*)",
      "Bash(git push -f *)",
      "Bash(git reset --hard*)",
      "Bash(git clean -f*)",
      "Bash(sudo *)",
      "Bash(chmod 777*)",
      "Bash(*>.env*)",
      "Bash(cat *.env*)",
      "Bash(type *.env*)",
      "Read(**/.env*)"
    ]
  }
}
```

---

## 6. Rules Path Remapping

All 11 rule files get their `paths:` frontmatter updated. Rules that are structurally incompatible with GDScript/Godot also get body text edits.

| Rule file | New `paths:` | Body text edits |
|---|---|---|
| `gameplay-code.md` | `scripts/player/**`, `scripts/enemies/**`, `scripts/skills/**`, `scripts/spells/**`, `scripts/pickups/**` | Add: "Godot autoloads (PaintManager, BuffSystem, KeybindManager) are the approved pattern. The 'no singletons' guideline does not apply to Godot autoloads." |
| `engine-code.md` | `scripts/systems/**` | None |
| `ai-code.md` | `scripts/enemies/**` | None |
| `ui-code.md` | `scripts/ui/**` | Add: "Localization: deferred. Gamepad: out of scope. Colorblind: future consideration." |
| `shader-code.md` | `shaders/**` | Change `assets/shaders/` → `shaders/` in body text |
| `data-files.md` | `data/**`, `resources/**` | Change naming convention from `[system]_[name].json` to `snake_case.json` to match existing files |
| `design-docs.md` | `docs/systems/**` | Only applies to future structured system docs, not existing freeform design docs in `docs/` |
| `network-code.md` | *(leave original `src/networking/**`)* | Never fires — no networking code exists. Kept for completeness. |
| `narrative.md` | `docs/narrative/**` | Future-activated only. Won't fire until directory is created. |
| `prototype-code.md` | `prototypes/**` | Future-activated. Same path, won't fire until directory exists. |
| `test-standards.md` | `tests/**` | Future-activated. Same path, won't fire until directory exists. |

---

## 7. Coding Standards Edits

The copied `coding-standards.md` requires three edits to be compatible with GDScript/Godot:

**Original line:** "Every system must have a corresponding architecture decision record in `docs/architecture/`."
**Replacement:** "Architecture decisions documented in `docs/` design files and `technical-preferences.md`."

**Original line:** "All public methods must be unit-testable (dependency injection over singletons)."
**Replacement:** "Prefer signal-based decoupling over direct autoload calls where feasible. Godot autoloads are the approved singleton pattern."

**Original line:** "Each mechanic has a dedicated document in `design/gdd/`"
**Replacement:** "Each mechanic has a dedicated document in `docs/`"

---

## 8. Skill Body Text Path Fixes

7 skills that *write files* to hardcoded paths need targeted find/replace. The remaining 50+ reference-only mentions are left as-is (agents adapt from CLAUDE.md context).

**Global replacement** applied to all 7 skills below: `design/gdd/` → `docs/` (covers all occurrences in each file).

Per-skill additional replacements:

### brainstorm/SKILL.md
- `design/gdd/game-concept.md` → `docs/game-concept.md` (4 occurrences)
- `design/gdd/game-pillars.md` → `docs/game-pillars.md` (1 occurrence)

### map-systems/SKILL.md
- `design/gdd/game-concept.md` → `docs/game-concept.md` (2 occurrences)
- `design/gdd/game-pillars.md` → `docs/game-pillars.md` (1 occurrence)
- `design/gdd/systems-index.md` → `docs/systems-index.md` (1 occurrence)
- `design/gdd/*.md` → `docs/*.md` (1 occurrence — glob pattern)

### design-system/SKILL.md
- `design/gdd/game-concept.md` → `docs/game-concept.md` (2 occurrences)
- `design/gdd/systems-index.md` → `docs/systems-index.md` (2 occurrences)
- `design/gdd/game-pillars.md` → `docs/game-pillars.md` (1 occurrence)
- `design/gdd/*.md` → `docs/*.md` (1 occurrence — glob pattern)
- `design/gdd/[system-name].md` → `docs/[system-name].md` (multiple occurrences)

### reverse-document/SKILL.md
- `design/gdd/[system-name].md` → `docs/[system-name].md` (multiple occurrences)
- `src/` → `scripts/` in file-creation paths

### team-combat/SKILL.md, team-audio/SKILL.md, team-level/SKILL.md
- `design/gdd/` → `docs/` (all occurrences — covered by global replacement)

**Implementation note:** The simplest approach is `sed -i '' 's|design/gdd/|docs/|g'` across all 7 SKILL.md files, which handles all occurrences including globs and template paths. Then a targeted `sed -i '' 's|src/|scripts/|g'` on `reverse-document/SKILL.md`.

---

## 9. Directory Structure Doc

Replaces the generic Game Studios structure with PainterGame's actual layout.

```markdown
# Directory Structure

/
├── CLAUDE.md                    # Master configuration
├── .claude/                     # Agent definitions, skills, hooks, rules, docs
├── project.godot                # Godot project config
├── Makefile                     # Build targets (make help)
├── scripts/                     # GDScript source code
│   ├── main.gd                  # Entry point
│   ├── camera/                  # Camera controller
│   ├── player/                  # Player, skill manager, wand
│   ├── enemies/                 # Base enemy, blob, ranged, megablob, spawner
│   ├── skills/                  # Skill implementations (7 of 36)
│   ├── spells/                  # Projectile physics
│   ├── pickups/                 # Thanks orbs
│   ├── systems/                 # Autoloads (paint, buff, keybind) + non-autoload systems (wave, post-process)
│   ├── level/                   # Arena construction
│   ├── ui/                      # HUD, skill bar
│   └── tools/                   # Asset import utilities
├── scenes/                      # Godot .tscn scene files (mirror scripts/ structure)
├── shaders/                     # GLSL/Godot shaders
├── assets/                      # Art, textures, models
├── addons/                      # KayKit asset packs (4 packs)
├── data/                        # Level configs, balance data
├── resources/                   # Godot .tres resource files
├── docs/                        # Design documents (8 docs + boss plans)
│   ├── decisions/               # Architecture decision log
│   ├── engine-reference/godot/  # VERSION.md for agent version awareness
│   ├── plans/                   # Implementation plans
│   └── superpowers/specs/       # Design specs
├── tests/                       # Test suites (future)
├── prototypes/                  # Throwaway prototypes (future)
└── production/                  # Session state & logs (gitignored, future)
```

---

## 10. Gitignore Additions

Append to PainterGame's `.gitignore`:

```
# Game Studios framework (session ephemera)
production/session-logs/
production/session-state/
.claude/settings.local.json
CLAUDE.local.md
```

---

## 11. Hook Re-enablement Guide

Hooks are disabled in `settings.json` but scripts are preserved in `.claude/hooks/`. Before re-enabling, the following changes are required:

### Path Rewrites

**detect-gaps.sh** — Has 12+ path references. Effectively dead for PainterGame without a full rewrite. Recommended: disable this hook separately even when re-enabling others, or perform the following comprehensive replacements:

| Find | Replace |
|---|---|
| `src/` (source code check) | `scripts/` |
| `design/gdd/game-concept.md` | `docs/game-concept.md` |
| `design/gdd` (glob checks) | `docs` |
| `src/core` / `src/engine` | `scripts/systems` |
| `src/gameplay` | `scripts/player` (or broader check) |

**validate-commit.sh:**

| Find | Replace |
|---|---|
| `^design/gdd/` | `^docs/systems/` |
| `^src/gameplay/` | `^scripts/(player\|enemies\|skills\|spells\|pickups)/` |
| `^src/` | `^scripts/` |
| `^assets/data/.*\.json$` | `^data/.*\.json$` |

**validate-assets.sh:**

| Find | Replace |
|---|---|
| `assets/data/` (JSON path filter) | `data/` |

### Permission Dependencies

When re-enabling hooks, also restore to `settings.json` permissions.allow:
- `"Bash(python -m json.tool*)"` — used by `validate-assets.sh` and `validate-commit.sh` for JSON validation

### Settings.json Hook Entries

Re-add the hook configuration from the original Game Studios `settings.json` (preserved in git history or in the game-studios repo).

---

## 12. Engine Reference

Copy `docs/engine-reference/godot/` only (not `unity/` or `unreal/`). The tree contains Godot 4.6 reference files that Godot specialist agents check before suggesting APIs. The `VERSION.md` includes:

- Godot 4.6 version pin
- Key APIs in use (Decal, CharacterBody3D, Area3D, AnimationPlayer, autoloads)
- APIs not in use (MultiplayerSynchronizer, RenderingServer direct calls, GDExtension, C#)
- Godot 4.6-specific compatibility flags

---

## 13. Unchanged Components

The following are copied verbatim with no modifications:

- **48 agent definitions** (`.claude/agents/`) — includes Godot, Unity, UE, and cross-cutting specialists. Non-Godot agents are inert but preserved for future project reuse.
- **37 skill definitions** (`.claude/skills/`) — except the 7 file-writing skills noted in Section 8
- **8 hook scripts** (`.claude/hooks/`) — disabled but preserved per Section 11
- **Coordination rules** (`.claude/docs/coordination-rules.md`) — 5 delegation rules, project-agnostic
- **Context management** (`.claude/docs/context-management.md`) — session continuity guidance
- **Agent roster & coordination map** — reference docs

---

## Audit Trail

### Round 1 (Pre-spec)
Auditor identified 21 findings (4 CRITICAL, 9 HIGH, 5 MEDIUM, 3 LOW). Key fixes:
1. **Incomplete copy** → Added `docs/engine-reference/` to manifest, excluded dead files
2. **Path remapping stopped at frontmatter** → Extended to file-writing skills and rule body text
3. **Structurally incompatible rules** → Edited `gameplay-code.md`, `coding-standards.md`, `ui-code.md`, `data-files.md` for GDScript/Godot compatibility

### Round 2 (Post-spec)
Auditor identified 17 findings (7 HIGH, 5 MEDIUM, 5 LOW). Key fixes applied:
1. **Section 8 undercounted skill substitutions** → Expanded from 6 skills/partial refs to 7 skills with all `design/gdd/` occurrences enumerated. Added `reverse-document/SKILL.md`.
2. **Section 8 false instruction** → Removed claim that `src/gameplay/` appears in the 6 original skills (it doesn't). Kept targeted `src/` → `scripts/` fix for `reverse-document` only.
3. **Section 7 missed coding-standards.md line 15** → Added third edit: `design/gdd/` → `docs/`
4. **Section 11 hook rewrites incomplete** → Expanded `detect-gaps.sh` to document all 12 path references and recommend separate disablement. Added `validate-commit.sh` `assets/data/` fix and `validate-assets.sh` fix.
5. **Copy scope ambiguity** → Clarified `docs/engine-reference/godot/` only (not unity/unreal)
6. **Count corrections** → 15 docs (not 16), 8 design docs (not 9), 14 scenes (not 13), `src/engine/` row removed from mapping table
7. **Directory tree updated** → Added `docs/decisions/`, `docs/superpowers/`, fixed `systems/` comment to distinguish autoloads from non-autoload systems
8. **Missing deny entry** → Restored `Bash(type *.env*)` to settings deny list
