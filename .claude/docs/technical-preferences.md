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
