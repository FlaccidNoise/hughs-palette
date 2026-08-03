# Handoff — Hugh's Palette: post-M1, paint-on-everything next

**Date:** 2026-08-03
**Project:** PainterGame (<repos>/PainterGame · github.com/FlaccidNoise/hughs-palette)

## Current Task
M0+M1 of the master plan are complete and playtested: full loop (menu →
spend → loadout → 9 waves → Megablob → summary → Color economy). Next: make
paint splat onto ALL geometry (owner ruling — core selling point), then a
punchiness pass, then M2 (the remaining 23 of 36 spells, color by color).

## Completed
- M0: arena cut, paint grid + GPU stamping, CastContext + pad reticle,
  canon skill renames, stat engine, engine fixes (audio buses, keybinds)
- M1: restoration lifecycle + saturation-as-health, level-up cards,
  7 UI screens, SaveManager + suspend, 9-wave data-driven runs, app flow,
  Color earn/spend, Megablob 2800
- Gate fixes: run-scoped spawning (current_scene must be ROOT child —
  7fdd9bf), impact/rescue/player-hit bursts, floor clamp, orb vacuum
- All test suites green: 129+27+52+87 + two projectile regressions

## Pending (priority order)
1. Punchiness: hit-stop, tier-scaled camera shake (respect shake toggle)
2. M2 spell batches per docs/plans/2026-08-02-master-implementation-plan.md

## Done this session (2026-08-03)
- Pooled Decal splat system (scripts/systems/splat_decal_pool.gd): paint
  lands on walls/pillars/enemies via PaintManager.splatter/stamp — all 13
  skills covered; grid stays sole gameplay authority; 12-check headless
  suite in tests/test_splat_decals.tscn
- Owner playtest round 2 fixes: splash continuity (energy falloff,
  up-surface stretch, impact-plane anchor, droplets), pool 1024 +
  same-colour dedup (splats no longer vanish mid-run), KayKit props in
  arena prove decals on arbitrary meshes, ESC pause fixed (hidden
  MenuScreens no longer eat input — menu_screen.gd gate)

## Open Questions
- Enemy speed ratios: docs say 0.71× player, code runs 0.31× — owner ruling
  at next gate, do not change silently
- Megablob fight length / level-up pacing — gate feel questions still open

## Key Decisions
- combat-math.md owns every number; docs are canon, code follows
- Speeds are ratios of player base (engine absolute 8.0, player.gd)
- Godot 4.6 Decal rejects ViewportTexture → ground uses viewport+shader;
  the new decal pool must use STATIC splat textures (those work)
- Orchestration: ≤4 file-scoped subagents, orchestrator greps their claims
  before committing, commit per task with doc citations

## Relevant Files
| File | Notes |
|------|-------|
| `production/session-state/active.md` | Living checkpoint — read FIRST |
| `docs/paint-tech.md` | Paint architecture + decal-pool plan sketch |
| `docs/combat-math.md` | Canon numbers (tier ladder, ranges, waves) |
| `docs/plans/2026-08-02-master-implementation-plan.md` | M0-M5 roadmap |
| `docs/plans/2026-08-02-orchestration-plan.md` | Agent protocol |
| `scripts/app.gd` | Flow controller; run parents under root |
| `scripts/systems/paint_manager.gd` | Grid + SubViewport stamping |
| `scripts/systems/skill_registry.gd` | 13 implemented spell IDs |
| `scripts/enemies/base_enemy.gd` | Lifecycle state machine |
| `Makefile` | validate / run / screenshot targets |

## Context & Warnings
- Working tree clean, everything pushed to main
- Godot at ~/Downloads/Godot.app/Contents/MacOS/Godot; `make validate`
  must be green before any report
- GDScript gotchas already hit: `gravity` shadows Area3D property;
  set_current_scene requires root child; JSON reparse floats ints
- Owner playtests every milestone gate; feel notes arrive informally —
  translate to mechanisms before fixing

## Suggested Next Steps
1. Read active.md + paint-tech.md, then design the decal pool (one Decal
   per impact, static textures, hit-normal orientation, ~256 pooled,
   enemy-attached variants) and wire into PaintManager.splatter/stamp
2. Headless test + `make validate`, then ask the owner to `make run`
3. Punchiness pass, then open M2 with the Red batch
