# Game Studios Framework Integration — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Graft the Claude Code Game Studios agent framework into PainterGame, giving access to 48 agents, 37 skills, and structured workflows — fully configured for Godot 4.6/GDScript.

**Architecture:** Copy the `.claude/` directory wholesale from the Game Studios repo, then customize: rewrite CLAUDE.md, fill in technical preferences, disable hooks, remap all rule paths from `src/` to `scripts/`, fix skill body text paths from `design/gdd/` to `docs/`, and edit structurally incompatible rules for GDScript/Godot.

**Tech Stack:** Godot 4.6, GDScript, Git, Makefile, Claude Code CLI

**Spec:** `docs/superpowers/specs/2026-03-25-game-studios-integration-design.md`

---

## File Map

| Action | File | Responsibility |
|--------|------|---------------|
| Copy | `.claude/` (entire dir, exclude `statusline.sh`) | Task 1 |
| Copy | `docs/engine-reference/godot/` | Task 1 |
| Write | `CLAUDE.md` | Task 2 |
| Write | `.claude/docs/technical-preferences.md` | Task 3 |
| Write | `.claude/settings.json` | Task 4 |
| Write | `.claude/docs/directory-structure.md` | Task 5 |
| Edit | `.claude/rules/gameplay-code.md` | Task 6 |
| Edit | `.claude/rules/engine-code.md` | Task 6 |
| Edit | `.claude/rules/ai-code.md` | Task 6 |
| Edit | `.claude/rules/ui-code.md` | Task 6 |
| Edit | `.claude/rules/shader-code.md` | Task 6 |
| Edit | `.claude/rules/data-files.md` | Task 6 |
| Edit | `.claude/rules/design-docs.md` | Task 6 |
| Edit | `.claude/rules/narrative.md` | Task 6 |
| Edit | `.claude/docs/coding-standards.md` | Task 7 |
| Edit | `.claude/skills/brainstorm/SKILL.md` | Task 8 |
| Edit | `.claude/skills/map-systems/SKILL.md` | Task 8 |
| Edit | `.claude/skills/design-system/SKILL.md` | Task 8 |
| Edit | `.claude/skills/reverse-document/SKILL.md` | Task 8 |
| Edit | `.claude/skills/team-combat/SKILL.md` | Task 8 |
| Edit | `.claude/skills/team-audio/SKILL.md` | Task 8 |
| Edit | `.claude/skills/team-level/SKILL.md` | Task 8 |
| Edit | `.gitignore` | Task 9 |

**Dependency graph:** Task 1 → Tasks 2-9 (all depend on copy) → Task 10 (verification)

Tasks 2-9 are independent of each other and can run in parallel after Task 1 completes.

---

### Task 1: Clone and Copy Framework Files

**Files:**
- Create: `.claude/` (entire directory tree — ~156 files)
- Create: `docs/engine-reference/godot/` (VERSION.md + reference files)

- [ ] **Step 1: Ensure Game Studios repo is cloned**

```bash
cd /tmp
if [ ! -d game-studios-temp ]; then
  git clone https://github.com/Donchitos/Claude-Code-Game-Studios.git game-studios-temp
fi
```

- [ ] **Step 2: Copy .claude/ directory excluding statusline.sh**

```bash
cd <repos>/PainterGame
cp -R /tmp/game-studios-temp/.claude .
rm -f .claude/statusline.sh
```

- [ ] **Step 3: Copy Godot engine reference (godot/ only, not unity/ or unreal/)**

```bash
mkdir -p docs/engine-reference
cp -R /tmp/game-studios-temp/docs/engine-reference/godot docs/engine-reference/
```

- [ ] **Step 4: Verify copy**

```bash
ls .claude/agents/ | wc -l
# Expected: 48
ls .claude/skills/ | wc -l
# Expected: 37
ls .claude/hooks/ | wc -l
# Expected: 8
ls .claude/rules/ | wc -l
# Expected: 11
ls docs/engine-reference/godot/
# Expected: VERSION.md and other reference files
test ! -f .claude/statusline.sh && echo "statusline.sh excluded OK"
```

- [ ] **Step 5: Commit**

```bash
git add .claude/ docs/engine-reference/
git commit -m "Add Game Studios agent framework (48 agents, 37 skills, 11 rules)"
```

---

### Task 2: Write Root CLAUDE.md

**Files:**
- Create: `CLAUDE.md`

- [ ] **Step 1: Write CLAUDE.md**

Write the following content to `CLAUDE.md` in the project root:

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

- [ ] **Step 2: Commit**

```bash
git add CLAUDE.md
git commit -m "Add project CLAUDE.md configured for Hugh's Palette"
```

---

### Task 3: Write Technical Preferences

**Files:**
- Modify: `.claude/docs/technical-preferences.md`

- [ ] **Step 1: Replace technical-preferences.md with PainterGame values**

Overwrite `.claude/docs/technical-preferences.md` with:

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

- [ ] **Step 2: Commit**

```bash
git add .claude/docs/technical-preferences.md
git commit -m "Configure technical preferences for Godot 4.6 GDScript"
```

---

### Task 4: Write Settings.json (Hooks Disabled)

**Files:**
- Modify: `.claude/settings.json`

- [ ] **Step 1: Replace settings.json with hooks-disabled version**

Overwrite `.claude/settings.json` with:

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

- [ ] **Step 2: Commit**

```bash
git add .claude/settings.json
git commit -m "Configure settings with hooks disabled and Makefile permissions"
```

---

### Task 5: Write Directory Structure Doc

**Files:**
- Modify: `.claude/docs/directory-structure.md`

- [ ] **Step 1: Replace directory-structure.md with PainterGame layout**

Overwrite `.claude/docs/directory-structure.md` with:

````markdown
# Directory Structure

```text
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
````

- [ ] **Step 2: Commit**

```bash
git add .claude/docs/directory-structure.md
git commit -m "Update directory structure doc for PainterGame layout"
```

---

### Task 6: Edit Rules (Path Remapping + Body Text Fixes)

**Files:**
- Modify: `.claude/rules/gameplay-code.md`
- Modify: `.claude/rules/engine-code.md`
- Modify: `.claude/rules/ai-code.md`
- Modify: `.claude/rules/ui-code.md`
- Modify: `.claude/rules/shader-code.md`
- Modify: `.claude/rules/data-files.md`
- Modify: `.claude/rules/design-docs.md`
- Modify: `.claude/rules/narrative.md`

- [ ] **Step 1: Edit gameplay-code.md — remap paths + add autoload exception**

Change the frontmatter `paths:` from:

```yaml
paths:
  - "src/gameplay/**"
```

to:

```yaml
paths:
  - "scripts/player/**"
  - "scripts/enemies/**"
  - "scripts/skills/**"
  - "scripts/spells/**"
  - "scripts/pickups/**"
```

And add after the line `- No static singletons for game state — use dependency injection`:

```
- **Godot exception**: Autoloads (PaintManager, BuffSystem, KeybindManager) are the approved singleton pattern. The "no singletons" guideline above does not apply to Godot autoloads.
```

- [ ] **Step 2: Edit engine-code.md — remap paths**

Change frontmatter from:

```yaml
paths:
  - "src/core/**"
```

to:

```yaml
paths:
  - "scripts/systems/**"
```

- [ ] **Step 3: Edit ai-code.md — remap paths**

Change frontmatter from:

```yaml
paths:
  - "src/ai/**"
```

to:

```yaml
paths:
  - "scripts/enemies/**"
```

- [ ] **Step 4: Edit ui-code.md — remap paths + add scope overrides**

Change frontmatter from:

```yaml
paths:
  - "src/ui/**"
```

to:

```yaml
paths:
  - "scripts/ui/**"
```

And append to the end of the file:

```markdown

## PainterGame Overrides

- **Localization**: Deferred — no localization system in place. Hardcoded English strings are acceptable for now.
- **Gamepad**: Out of scope — keyboard/mouse only.
- **Colorblind modes**: Future consideration — not required for current development.
```

- [ ] **Step 5: Edit shader-code.md — remap paths + fix body text**

Change frontmatter from:

```yaml
paths:
  - "assets/shaders/**"
```

to:

```yaml
paths:
  - "shaders/**"
```

And change the body text line:

```
All shader files in `assets/shaders/` must follow these standards
```

to:

```
All shader files in `shaders/` must follow these standards
```

- [ ] **Step 6: Edit data-files.md — remap paths + fix naming convention**

Change frontmatter from:

```yaml
paths:
  - "assets/data/**"
```

to:

```yaml
paths:
  - "data/**"
  - "resources/**"
```

And change the body text line:

```
- File naming: lowercase with underscores only, following `[system]_[name].json` pattern
```

to:

```
- File naming: lowercase with underscores only, `snake_case.json` pattern (e.g., `asset_catalog.json`, `level_01_sunken_gallery.json`)
```

And update the "Incorrect" example violation text from:

```
Violations: uppercase filename, uppercase key, no `[system]_[name]` pattern, missing required fields.
```

to:

```
Violations: uppercase filename, uppercase key, no `snake_case` pattern, missing required fields.
```

- [ ] **Step 7: Edit design-docs.md — remap to future-only path**

Change frontmatter from:

```yaml
paths:
  - "design/gdd/**"
```

to:

```yaml
paths:
  - "docs/systems/**"
```

- [ ] **Step 8: Edit narrative.md — remap to future-only path**

Change frontmatter from:

```yaml
paths:
  - "design/narrative/**"
```

to:

```yaml
paths:
  - "docs/narrative/**"
```

- [ ] **Step 9: Commit all rule edits**

```bash
git add .claude/rules/
git commit -m "Remap rule paths from src/ to scripts/ and fix GDScript incompatibilities"
```

---

### Task 7: Edit Coding Standards

**Files:**
- Modify: `.claude/docs/coding-standards.md`

- [ ] **Step 1: Apply three line replacements**

**Edit 1:** Change:

```
- Every system must have a corresponding architecture decision record in `docs/architecture/`
```

to:

```
- Architecture decisions documented in `docs/` design files and `technical-preferences.md`
```

**Edit 2:** Change:

```
- All public methods must be unit-testable (dependency injection over singletons)
```

to:

```
- Prefer signal-based decoupling over direct autoload calls where feasible. Godot autoloads are the approved singleton pattern.
```

**Edit 3:** Change:

```
- Each mechanic has a dedicated document in `design/gdd/`
```

to:

```
- Each mechanic has a dedicated document in `docs/`
```

- [ ] **Step 2: Commit**

```bash
git add .claude/docs/coding-standards.md
git commit -m "Adapt coding standards for GDScript and PainterGame doc structure"
```

---

### Task 8: Edit Skill Body Text Paths

**Files:**
- Modify: `.claude/skills/brainstorm/SKILL.md`
- Modify: `.claude/skills/map-systems/SKILL.md`
- Modify: `.claude/skills/design-system/SKILL.md`
- Modify: `.claude/skills/reverse-document/SKILL.md`
- Modify: `.claude/skills/team-combat/SKILL.md`
- Modify: `.claude/skills/team-audio/SKILL.md`
- Modify: `.claude/skills/team-level/SKILL.md`

- [ ] **Step 1: Global replace design/gdd/ → docs/ in all 7 skills**

```bash
cd <repos>/PainterGame
for skill in brainstorm map-systems design-system reverse-document team-combat team-audio team-level; do
  sed -i '' 's|design/gdd/|docs/|g' ".claude/skills/${skill}/SKILL.md"
done
```

- [ ] **Step 2: Targeted replace src/ → scripts/ in reverse-document only**

```bash
sed -i '' 's|src/|scripts/|g' .claude/skills/reverse-document/SKILL.md
```

- [ ] **Step 3: Verify replacements**

```bash
# Should return 0 matches:
grep -r 'design/gdd/' .claude/skills/brainstorm/ .claude/skills/map-systems/ .claude/skills/design-system/ .claude/skills/reverse-document/ .claude/skills/team-combat/ .claude/skills/team-audio/ .claude/skills/team-level/ || echo "All design/gdd/ references replaced OK"

# Check reverse-document has no src/ references in file-creation paths:
grep 'src/' .claude/skills/reverse-document/SKILL.md || echo "All src/ references replaced OK"
```

- [ ] **Step 4: Commit**

```bash
git add .claude/skills/brainstorm/ .claude/skills/map-systems/ .claude/skills/design-system/ .claude/skills/reverse-document/ .claude/skills/team-combat/ .claude/skills/team-audio/ .claude/skills/team-level/
git commit -m "Remap skill output paths from design/gdd/ to docs/"
```

---

### Task 9: Update .gitignore

**Files:**
- Modify: `.gitignore`

- [ ] **Step 1: Append Game Studios entries to .gitignore**

Append the following to the end of `.gitignore`:

```

# Game Studios framework (session ephemera)
production/session-logs/
production/session-state/
.claude/settings.local.json
CLAUDE.local.md
```

- [ ] **Step 2: Commit**

```bash
git add .gitignore
git commit -m "Add Game Studios session state paths to gitignore"
```

---

### Task 10: Verification

**Files:** None (read-only checks)

- [ ] **Step 1: Verify @-includes resolve to existing files**

```bash
cd <repos>/PainterGame

# All files referenced by @-includes in CLAUDE.md must exist:
test -f .claude/docs/directory-structure.md && echo "OK: directory-structure.md"
test -f docs/engine-reference/godot/VERSION.md && echo "OK: VERSION.md"
test -f .claude/docs/technical-preferences.md && echo "OK: technical-preferences.md"
test -f .claude/docs/coordination-rules.md && echo "OK: coordination-rules.md"
test -f .claude/docs/coding-standards.md && echo "OK: coding-standards.md"
test -f .claude/docs/context-management.md && echo "OK: context-management.md"
```

Expected: all 6 print "OK"

- [ ] **Step 2: Verify rule frontmatter paths are updated**

```bash
# Spot-check: gameplay-code should reference scripts/, not src/
head -5 .claude/rules/gameplay-code.md
# Expected: paths including "scripts/player/**"

# Spot-check: engine-code should reference scripts/systems/
head -4 .claude/rules/engine-code.md
# Expected: paths including "scripts/systems/**"

# Spot-check: design-docs should reference docs/systems/
head -4 .claude/rules/design-docs.md
# Expected: paths including "docs/systems/**"
```

- [ ] **Step 3: Verify coding-standards.md edits**

```bash
grep 'docs/architecture/' .claude/docs/coding-standards.md && echo "FAIL: old ADR path still present" || echo "OK: ADR path updated"
grep 'dependency injection over singletons' .claude/docs/coding-standards.md && echo "FAIL: old DI line still present" || echo "OK: DI line updated"
grep 'design/gdd/' .claude/docs/coding-standards.md && echo "FAIL: old design/gdd/ path still present" || echo "OK: design path updated"
```

Expected: all 3 print "OK"

- [ ] **Step 4: Verify no stale design/gdd/ in modified skills**

```bash
grep -r 'design/gdd/' .claude/skills/brainstorm/ .claude/skills/map-systems/ .claude/skills/design-system/ .claude/skills/reverse-document/ .claude/skills/team-combat/ .claude/skills/team-audio/ .claude/skills/team-level/ | wc -l
# Expected: 0
```

- [ ] **Step 5: Verify statusline.sh excluded and settings.json has no hooks**

```bash
test ! -f .claude/statusline.sh && echo "OK: statusline.sh excluded"
grep -c '"hooks"' .claude/settings.json && echo "FAIL: hooks still in settings" || echo "OK: no hooks in settings"
```

- [ ] **Step 6: Verify .gitignore has new entries**

```bash
grep 'production/session-logs/' .gitignore && echo "OK: gitignore updated"
```

- [ ] **Step 7: Run make validate to confirm no breakage**

```bash
make validate
```

Expected: Godot imports and runs headless for 5 seconds without errors.

- [ ] **Step 8: Check git status is clean**

```bash
git status
```

Expected: nothing to commit, working tree clean (except pre-existing untracked files like .DS_Store and .uid files).
