# Megablob Boss — Implementation Design

## Decisions

- **Architecture**: Megablob extends `BaseEnemy` directly. Override `_die()` for custom death.
- **Wave system**: Full `WaveManager` with configurable wave definitions, state machine, UI.
- **VFX pass**: Gameplay-first. Placeholder visuals (tweens, simple meshes). Polish later.
- **Paint erasure**: Clear to transparent `Color(0,0,0,0)`. Buff system already treats transparent as NONE.
- **Boss arena**: Clear all enemies before spawning boss. Clean 1v1 transition.
- **Attack AI**: Weighted random per phase. No same attack twice in a row (reroll once).

---

## Component 1: WaveManager

New node in main scene. Owns game flow.

### States

```
SPAWNING → CLEARING → BOSS → VICTORY → NEXT_WAVE
```

- **SPAWNING**: Runs `EnemySpawner`. Wave timer counts down (configurable per wave, default ~120s). On expiry → CLEARING.
- **CLEARING**: Stops spawner. Remaining enemies get a few seconds, then force-killed (shrink + queue_free). → BOSS.
- **BOSS**: Spawns the wave's boss scene. Connects `enemy_died`. On boss death → VICTORY.
- **VICTORY**: ~3s pause for orb collection. → NEXT_WAVE.
- **NEXT_WAVE**: Increment wave counter, reconfigure spawner with harder params. → SPAWNING.

### Wave Definitions

Array of dictionaries on WaveManager:

```gdscript
var waves := [
    { duration = 120.0, max_enemies = 15, spawn_interval = 3.0,
      min_interval = 0.8, boss_scene = preload("res://scenes/enemies/megablob.tscn") },
    { duration = 120.0, max_enemies = 20, spawn_interval = 2.5,
      min_interval = 0.6, boss_scene = null },  # placeholder wave 2
]
```

### Signals

`wave_started(wave_num)`, `boss_spawned(boss)`, `boss_defeated`, `wave_completed(wave_num)`

### Spawner Integration

Existing `enemy_spawner.gd` stays mostly as-is. WaveManager calls `configure()` per wave and toggles processing via `set_process()`. Add a `stop()` method to spawner.

---

## Component 2: Megablob Boss Script

`megablob.gd extends BaseEnemy`

### State Machine

```
IDLE → CHOOSING → STALK_LUNGE → SEISMIC_HOP → COLOR_DRAIN → DEAD
```

- **IDLE**: 0.5-1.0s pause between attacks.
- **CHOOSING**: Weighted random attack selection. Transition immediately.
- **STALK_LUNGE**: Sub-states: APPROACH → WINDUP → LUNGE → COOLDOWN. Speed 1.5, windup 0.6s, range 7 units, cooldown 1.5s. Lunge stamps erase trail via `PaintManager.erase_line()`.
- **SEISMIC_HOP**: Sub-states: CROUCH → AIRBORNE → SLAM → (repeat N) → EXHAUSTION. Tween Y up/down, slight player tracking while airborne, spawn shockwave Area3D on slam. 4-6 hops, 2.0s exhaustion.
- **COLOR_DRAIN**: Sub-states: TELEGRAPH → DRAINING → EXHALE. Stationary 5s total. Progressive `PaintManager.erase_radius()` calls during drain.
- **DEAD**: Override `_die()`. Freeze, splatter paint radially, spawn Thanks orbs, queue_free.

### Phase System

Three phases based on HP percentage:

```gdscript
var phases := [
    { hp_threshold = 0.6, weights = {LUNGE=60, HOP=30, DRAIN=10},
      windup = 0.6, cooldown = 1.5, hop_count = [2, 3], drain_radius = 10.0 },
    { hp_threshold = 0.3, weights = {LUNGE=40, HOP=35, DRAIN=25},
      windup = 0.4, cooldown = 1.0, hop_count = [4, 6], drain_radius = 15.0 },
    { hp_threshold = 0.0, weights = {LUNGE=30, HOP=35, DRAIN=35},
      windup = 0.3, cooldown = 0.7, hop_count = [6, 8], drain_radius = 20.0 },
]
```

Phase checked on `take_damage()`. Parameters apply at start of next attack, not mid-attack.

### Attack Selection

After each attack completes → IDLE → CHOOSING. Roll random float against phase weights. Reroll once if same as previous attack.

### Visuals (Gameplay-First)

- Scaled-up blob mesh (3-4x standard)
- Squash tween for windup telegraph
- Position.y tween for hops
- Flat cylinder mesh scaling outward for shockwave
- Mesh scale-up during Color Drain
- Big paint splatter + orbs on death

---

## Component 3: PaintManager Additions

### `erase_radius(world_pos: Vector3, radius: float)`

Clears all paint within a circle to `Color(0,0,0,0)`. Same pixel-iteration as `_stamp_circle`. Used by Color Drain (called repeatedly with expanding radius during the 3s channel).

### `erase_line(start: Vector3, end: Vector3, width: float)`

Clears paint along a line segment. Iterates pixels within `width` distance of the segment in UV space. Used by Megablob lunge trail.

No changes to existing methods. `identify_color` already returns NONE for transparent.

---

## Component 4: Shockwave

Standalone scene `scenes/enemies/shockwave.tscn`:

- `Area3D` + `CollisionShape3D` (cylinder, starts radius 0)
- Script tweens collision radius 0 → max over 0.3s
- On `body_entered` with player: 30 damage within 2 units, 15 within 4 units
- Flat cylinder `MeshInstance3D` scales with collision for visual
- `queue_free` after 0.5s
- Spawned by Megablob on each slam. Stateless, self-contained.

---

## Component 5: Thanks Orbs

New scene `scenes/pickups/thanks_orb.tscn`:

- `Area3D` + small gold sphere mesh
- Drifts toward player when within ~3 units (magnetic pickup)
- On pickup: disappear (no XP system yet — cosmetic placeholder)
- Megablob death spawns 15-20 in radial burst (random angles, 2-8 unit distances)

---

## Component 6: Main Scene Changes

- Replace direct `EnemySpawner` management with `WaveManager`
- WaveManager gets refs to `EnemySpawner` and player
- Connect WaveManager signals to UI (wave label, boss health bar)
- Add boss health bar (`ProgressBar`, hidden until boss phase)
- Contact damage works automatically (boss in "enemies" group)

---

## New Files

| File | Type | Purpose |
|---|---|---|
| `scripts/systems/wave_manager.gd` | Script | Wave state machine, spawner control, boss spawning |
| `scripts/enemies/megablob.gd` | Script | Boss AI, 3 attacks, phase system |
| `scenes/enemies/megablob.tscn` | Scene | Boss CharacterBody3D + mesh + collision |
| `scenes/enemies/shockwave.tscn` | Scene | Expanding AoE damage ring |
| `scripts/enemies/shockwave.gd` | Script | Shockwave expand + damage logic |
| `scenes/pickups/thanks_orb.tscn` | Scene | Collectible orb |
| `scripts/pickups/thanks_orb.gd` | Script | Drift toward player, pickup, disappear |

## Modified Files

| File | Changes |
|---|---|
| `scripts/systems/paint_manager.gd` | Add `erase_radius()`, `erase_line()` |
| `scripts/main.gd` | Replace spawner management with WaveManager, add boss health bar |
| `scenes/main.tscn` | Add WaveManager node, boss health bar, wave label |
| `scripts/enemies/enemy_spawner.gd` | Add `stop()` method, `set_process(false)` support |
