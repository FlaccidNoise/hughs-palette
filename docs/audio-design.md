# Audio Design — Hugh's Palette

## 1. Overview

Hugh's Palette is a paint-themed roguelite where color is the core mechanic. The audio
system reinforces the paint fantasy: every spell cast, enemy hit, and paint splatter
should feel tactile, colorful, and satisfying. The architecture uses a pooled
`AudioManager` autoload with procedural placeholder tones that prove the pipeline works;
real assets drop in by replacing `AudioStream` references in `audio_manager.gd` with no
other code changes required.

The bus layout (`resources/audio/default_bus_layout.tres`) must be assigned in
Project Settings > Audio > Bus Layout. `AudioManager` must be registered in
Project Settings > Autoload as `"AudioManager"` pointing to
`res://scripts/systems/audio_manager.gd`. Both are manual editor steps — `project.godot`
is not modified by code.

---

## 2. Player Fantasy

The player should feel like a painter wielding color as a weapon. Audio reinforces this:

- **Casting a spell** feels like flinging a loaded brush — a sharp, color-specific ping
  that is distinct per paint type so the player can identify their loadout by ear alone.
- **Paint hitting the ground** sounds wet and satisfying — a splat with physical weight.
- **Enemies taking damage** gives immediate, unambiguous feedback — a quick hit
  confirmation that never gets lost in the mix.
- **The boss** should feel genuinely threatening — its roar on death is a moment of
  release after sustained tension.
- **Player getting hit** should sting — a heavy, low-frequency impact that signals danger
  without being annoying to hear repeatedly.

---

## 3. Detailed Rules

### When Each Sound Plays

| Trigger | Sound Name | Code Location |
|---------|-----------|---------------|
| Skill activated (base class) | `cast_sound` (per-skill) | `skill.gd` → `_play_cast_sound()` |
| Projectile hits enemy body | `spell_impact` | `paint_projectile.gd` → `_handle_hit()` |
| Projectile hits ground or expires | `paint_splat` | `paint_projectile.gd` → `_handle_hit()` + lifetime expiry |
| Enemy takes damage (non-fatal) | `enemy_hit` | `base_enemy.gd` → `take_damage()` |
| Enemy dies | `enemy_death` | `base_enemy.gd` → `_die()` |
| Megablob takes damage | `enemy_hit` | `megablob.gd` → `take_damage()` |
| Megablob dies | `boss_roar` | `megablob.gd` → `_die()` |
| Player takes damage | `player_hit` | `player.gd` → `take_damage()` |

### Per-Skill Cast Sound Assignment

Each skill sets `cast_sound` in its `_init()`. Skills that have not yet set this property
default to `""` (silent). The following skills are wired:

| Skill | cast_sound |
|-------|-----------|
| PaintBoltSkill (red) | `"spell_cast_red"` |
| GreenHealSkill | `"spell_cast_green"` |
| PurpleBoltSkill | `"spell_cast_purple"` |

Pending wiring (other agents own these files):
- BlueBoltSkill → `"spell_cast_blue"`
- OrangeBlastSkill → `"spell_cast_orange"`
- YellowSpeedSkill → `"spell_cast_yellow"`
- PaintNovaSkill → `"spell_cast_red"` (or a dedicated key if the Nova gets its own sound)

### Overlap and Priority Rules

- **Rapid hits on a single enemy**: `enemy_hit` plays on every `take_damage()` call. The
  pool's round-robin allocation handles concurrent sounds — no deduplication is applied
  because hit feedback is always desired.
- **Simultaneous enemy deaths**: Each death emits independently. With a 12-slot pool this
  handles up to 12 simultaneous deaths without dropping audio.
- **Spell rapid-fire** (e.g. PaintBolt at 0.5s cooldown): Each cast gets its own pool
  slot. The pitch randomization (±5%) prevents stacking identical sounds.
- **Boss roar vs. enemy hits**: No special priority; the pool handles both. The boss roar
  at 0.6s duration will persist naturally over subsequent hits.

---

## 4. Formulas

### Volume Falloff (3D Spatial)

Uses Godot's `ATTENUATION_INVERSE_DISTANCE` model:

```
attenuation = unit_size / max(distance, unit_size)
effective_volume = base_volume * attenuation
```

Configured values: `unit_size = 10.0`, `max_distance = 50.0`. At 10 m the sound is at
full volume; at 50 m it is inaudible.

### Pitch Randomization

Applied per play call:

```
pitch_scale = 1.0 + uniform(-PITCH_VARIANCE, PITCH_VARIANCE)
PITCH_VARIANCE = 0.05  # ±5%
```

A ±5% pitch shift covers approximately ±85 cents — just enough to break repetition
without sounding detuned.

### Procedural Tone Generation (Placeholders Only)

Fixed tone (most sounds):
```
sample[i] = sin(i/sample_rate * frequency * 2π) * volume * envelope(i)
envelope(i) = clamp(1.0 - (i/num_samples), 0, 1)   # linear fade out
```

Sweep tone (`enemy_death`):
```
freq(t) = lerp(start_freq, end_freq, t/duration)
phase accumulates: phase += freq(t) / sample_rate
sample[i] = sin(phase * 2π) * volume * envelope(i)
```

---

## 5. Edge Cases

| Situation | Behavior |
|-----------|---------|
| `AudioManager` not registered as autoload | `play_sfx()` calls fail silently (Godot `null` node check). Skill/enemy scripts guard with `if AudioManager:` where appropriate. |
| Unknown sound name passed to `play_sfx()` | `push_warning()` is emitted; no crash. |
| All 12 pool slots busy | Round-robin index wraps; oldest actively-playing slot is interrupted and reused. |
| Boss roar overlapping with its own death splatter sounds | Both play; no special handling needed. The roar's 0.6s duration and low frequency sits under the splatter sounds naturally. |
| Megablob phase transitions | No audio trigger on phase change currently. Add a `"boss_phase"` sound key when a real audio asset exists. |
| Player dying (hp == 0) | `take_damage()` fires `player_hit` on the killing blow, then the player is marked dead. Subsequent `take_damage()` calls guard against `is_dead` so no double-trigger. |
| Paint splatter on areas outside world bounds | `PaintManager` silently discards out-of-bounds positions. `AudioManager.play_sfx("paint_splat", position)` still plays — the splat sound is tied to the projectile impact, not PaintManager success. |
| Bus layout not assigned in project settings | Godot falls back to default bus layout (Master only). SFX still plays on Master. No crash, but sub-bus routing is lost. |

---

## 6. Dependencies

| System | Dependency Type | Notes |
|--------|----------------|-------|
| `PaintManager` | Sibling autoload | Paint splatter triggers audio in `paint_projectile.gd` |
| `BuffSystem` | None currently | Future: buff activation sounds |
| `SkillManager` | Indirect | Skills call `_play_cast_sound()` via `skill.gd` base class |
| `EnemySpawner` / `WaveManager` | None currently | Future: wave-start / boss-spawn stings |
| `AudioServer` (engine) | Direct | Bus volume/mute control via `set_bus_volume()` / `set_bus_mute()` |

---

## 7. Tuning Knobs

All values are constants or exported properties — no hardcoded magic numbers in call sites.

| Knob | Location | Default | Effect |
|------|---------|---------|--------|
| `SFX_POOL_SIZE` | `audio_manager.gd` | `12` | Max concurrent 3D sounds |
| `PITCH_VARIANCE` | `audio_manager.gd` | `0.05` | Pitch randomization range (±5%) |
| `max_distance` | `audio_manager.gd` `_create_sfx_pool()` | `50.0` | Spatial falloff cutoff in metres |
| `unit_size` | `audio_manager.gd` `_create_sfx_pool()` | `10.0` | Distance at which sound is full volume |
| Bus volumes | Project Settings > Audio > Buses | `0 dB` each | Per-category volume control |
| Per-call `volume_db` | `play_sfx()` argument | `0.0` | Per-event volume offset |
| Placeholder tone frequencies | `audio_manager.gd` `_register_sounds()` | See SFX table | Adjust for placeholder character |

---

## 8. Acceptance Criteria

- [ ] Every skill `activate()` call produces an audible sound (once individual skills set
      `cast_sound` in `_init()`).
- [ ] Every projectile impact on an enemy produces `spell_impact`.
- [ ] Every projectile ground hit or lifetime expiry produces `paint_splat`.
- [ ] Every enemy `take_damage()` call produces `enemy_hit`.
- [ ] Every enemy death produces `enemy_death`.
- [ ] Megablob death produces `boss_roar` (distinct from regular `enemy_death`).
- [ ] Player `take_damage()` produces `player_hit`.
- [ ] No audio clipping: all placeholder tones use a linear amplitude fade envelope.
- [ ] No crash when pool is fully occupied: oldest slot is recycled.
- [ ] Pitch varies audibly between repeated casts of the same spell.
- [ ] Bus layout loads without error (verify in Godot editor Output panel).
- [ ] `AudioManager` autoload registers without error on scene load.

---

## SFX Specification Table

| Event | Sound Name | Description | Pitch Range | Priority |
|-------|-----------|-------------|-------------|----------|
| Red spell cast | `spell_cast_red` | Sharp crystalline ping, like striking a wine glass | 0.95–1.05 | High |
| Blue spell cast | `spell_cast_blue` | Crisp ice crack, frosty whisper | 0.95–1.05 | High |
| Green spell cast | `spell_cast_green` | Warm organic burst, like a seed pod popping | 0.95–1.05 | High |
| Yellow spell cast | `spell_cast_yellow` | Quick electric zap, bright and brief | 0.95–1.05 | High |
| Purple spell cast | `spell_cast_purple` | Deep ominous low tone, resonant | 0.95–1.05 | High |
| Orange spell cast | `spell_cast_orange` | Fiery snap, dry and percussive | 0.95–1.05 | High |
| Projectile hits enemy | `spell_impact` | Thud of paint hitting a solid surface | 0.95–1.05 | High |
| Projectile hits ground / expires | `paint_splat` | Wet paint splat, lower and wetter than impact | 0.95–1.05 | Medium |
| Enemy takes damage | `enemy_hit` | Quick hit confirmation, mid-frequency | 0.95–1.05 | High |
| Enemy dies | `enemy_death` | Descending sweep tone, one octave drop | 0.95–1.05 | Medium |
| Megablob takes damage | `enemy_hit` | Same hit confirmation as regular enemies | 0.95–1.05 | High |
| Megablob dies | `boss_roar` | Deep 100 Hz rumble, 0.6s, bass-heavy | 0.95–1.05 | Critical |
| Player takes damage | `player_hit` | Heavy low-frequency impact, signals danger | 0.95–1.05 | Critical |
