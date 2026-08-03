# Master Implementation Plan — Hugh's Palette

Milestone-ordered. The game is playable at every gate from M1 on, and
shippable-in-principle from M1 on — later milestones add content and polish,
never repair. No timeline estimates. Every number cited here lives in
[combat-math.md](../combat-math.md) or the doc named at the task.

Design doc set (all complete, 2026-08-02): combat-math, color-economy,
paint-tech, save-and-settings, controller-input, steam-release, art-sourcing,
audio-design (rewritten), spell-system-design + player-stats + enemy-design +
thanks-system + 4 boss docs (all reconciled).

---

## M0 — Foundations: make the codebase match the docs

No new features. Every task fixes a verified defect or retrofits an
architectural decision the content milestones depend on.

1. **Cut LevelBuilder + JSON room levels.** One authored arena scene replaces
   them (per-boss dressing comes in M3). Delete `scripts/level/`,
   `data/levels/`, mesh-library tooling that serves only them.
2. **Paint grid + GPU stamping** per [paint-tech.md](../paint-tech.md): 256²
   logical grid (color/corrupted/spent bits), SubViewport render path,
   pre-authored brush textures, corruption mask layer, erase brushes. Grid
   queries: cell read, area count/clear/dilate,
   `painted_fraction()` (audio ambient), `find_densest_color_centroid()`
   (Eruption snap). Migrate `buff_system.gd` and `base_enemy.gd` to grid
   reads. Delete `identify_color()` and the pixel query path.
3. **CastContext refactor** per [controller-input.md](../controller-input.md):
   `Skill.activate(owner, ctx)` replacing `(owner, target_pos)`; migrate all
   13 existing skills in the same changeset; TargetingSystem node +
   InputDeviceManager autoload; reticle implementation.
4. **Skill renames to canon**: `paint_bolt_skill.gd` → Splat Shot naming, and
   every skill file/scene renamed to its spell-system-design.md name.
5. **KeybindManager rework** (3 verified bugs): joypad event serialization,
   per-action keyboard AND gamepad bindings (not events[0] only), rebind that
   doesn't erase the other device's binding. Deadzone via
   `InputMap.action_set_deadzone`, no device-index persistence, format version.
6. **Stat engine to canon**: dash i-frames (documented, unimplemented), player
   fields for magnet_radius/dash_cooldown/regen, max_hp sync fix, stacking
   rules (CDR cap 50%, additive cards +100% cap, strongest-buff-wins,
   slow floor).
7. **Audio engine fixes**: `default_bus_layout.tres` bus_count 6→7 (UI bus
   silently dropped), SFX pool 12→32 with priority classes, pitch-override API
   for the Thanks cascade, `enemy_died`→`enemy_restored` rename chain,
   `boss_roar` removal.
8. **project.godot**: `use_custom_user_dir` + dir name (Steam Auto-Cloud
   roots), stretch mode `canvas_items`/`expand` (Deck), speed canon applied
   (ratios; absolute lives in player.gd only).
9. **Thanks orb pooling** + wave-end auto-vacuum.

**Gate**: `make validate` green. Headless smoke run. T6-scale paint stamp
profiled ≤3 ms with numbers documented (engine-code rule). All 13 skills cast
on both input devices.

## M1 — Core loop: the roguelite exists

Content-light but complete: menu → loadout → 9 waves → Megablob → summary →
spend → again.

1. WaveManager rework: 9 waves, canon durations/counts, scaling formulas.
2. Thanks level-up system + card UI: filtered pool, ~15 general cards,
   reroll + banish, queued multi-level-ups.
3. Restoration lifecycle: awakening → gratitude → departure, non-interactive
   NPCs, ceremony for everyone (audio collapse per audio-design.md).
4. Save system per save-and-settings.md: profile.json + settings.cfg, atomic
   writer + backup, wave-boundary suspend.
5. Screens: main menu, loadout picker (4 starters), pause menu, death/victory
   run summary (the retention screen — build empty/error states first),
   Color spend screen (sequential unlock tree + stat ranks).
6. Color economy wired: earn formula, first-clear bonus, abandon pays out.
7. Megablob retuned: HP 2,800, ratios, channel rule.
8. First-run contextual prompts (dismiss-forever).

**Gate**: a stranger can play a full loop unassisted. Acceptance criteria in
save-and-settings.md, thanks-system.md, color-economy.md pass.

## M2 — Content: 36 spells

Six batches, one color at a time: **Red → Blue → Green → Yellow → Purple →
Orange** (red first — most implemented; orange last — Amplify touches all
paint). Each batch: 6 spells at tier-ladder values + range classes, per-tier
juice (spell-system-design.md escalation table), timbre-family SFX hooks,
dual-input targeting rows from controller-input.md, T5 grid op.

**Gate per batch**: all 6 castable on both devices, validate green, batch
acceptance spot-check. **Demo checkpoint**: after Blue lands, the demo build
(Red + Blue, Megablob) is technically cuttable — decision point for Next Fest
timing (one Fest ever; demo live before it).

## M3 — Content: enemies + bosses

1. Enemy roster: Tank, Swarm, Corruptor (paint inversion), Elite + variants;
   spawn tables per wave block.
2. Bosses: Sketch, Palette (Mirror Stroke tables, Dark Smear), Dr. Grayscale
   (4 phases, this-run ally crowd, first-clear cinematic + short-beat replay).
3. Boss picker (post-first-Grayscale), Danger levels 1–5, per-boss arena
   dressing.

**Gate**: full ladder beatable; boss-doc acceptance criteria; danger scaling
verified.

## M4 — Polish + platform systems

1. Accessibility: colorblind palettes + pattern toggle, shake/flash controls,
   text scale, photosensitivity notice.
2. Controller completeness: glyphs, rebind UI, assist slider, disconnect
   auto-pause; suspend/resume round-trip.
3. Audio content: purchase SFX per appendix spec, license music (stems
   REQUIRED — test availability before spending), layered playback,
   ambient-warms-with-coverage.
4. Art: unified shader/palette treatment across all packs, restored-NPC
   models/emotes, credits screen (CC-BY requirement), provenance log current.
5. Localization discipline: tr() sweep, POT export in CI.

**Gate**: Deck-resolution playthrough; accessibility + audio acceptance
criteria.

## M5 — Steam release

1. GodotSteam integration (verify 4.6 compat first), 20 achievements,
   Auto-Cloud, Steam Input template + glyph fallback.
2. Store page + capsules + trailer; demo app (separate app ID, 2 colors +
   Megablob behind flag); Next Fest entry.
3. QA sweep: every doc's acceptance criteria, perf profile vs budgets,
   refund-window-critical first hour polish.

**Gate**: steam-release.md release checklist complete. Ship.

---

## Standing rules during execution

- Verification-driven: every task states its proof before implementation
  starts (test, screenshot, profiler number, or acceptance criterion).
- `make validate` after every merge; a red validate blocks the next task.
- Doc drift is a bug: a change that invalidates a doc updates the doc in the
  same changeset.
- Commit per completed task, message citing the doc/task (project standard).
