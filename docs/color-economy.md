# Color Economy — Meta-Progression Design

## Overview

Color is the permanent meta-currency. It is earned every run (win, lose, or
abandon), and spent between runs on spell unlocks and permanent stat ranks.
The unlock wall across 36 spells is the long-term chase; stat ranks are a
deliberately small secondary sink. All numbers anchor to
[combat-math.md](combat-math.md) run math (440 restorations, 9 waves,
15–17 min).

## Player Fantasy

The town's gratitude outlives each run. Even a failed rescue attempt leaves
the player permanently richer in Color — losing still progresses. Buying a
spell feels like the townspeople teaching Hugh a new technique, not shopping.

## Detailed Rules

### Earning

`Color = (floor(restorations × 0.25) + 5 × waves_cleared + boss_bonus + first_clear_bonus) × danger_mult`

- **boss_bonus** (repeatable, on kill): Megablob 25, Sketch 50, Palette 75,
  Dr. Grayscale 100.
- **first_clear_bonus** (once per boss, ever): 150 / 300 / 450 / 600.
- **danger_mult**: 1 + 0.2 × danger level (Danger 5 = ×2.0).
- Death and abandon award everything banked so far. Suspend/resume awards
  nothing until the run actually ends.
- Typical full clear: 110 (restorations) + 45 (waves) + 25–100 (boss)
  ≈ **180–255 Color** at Danger 0.

### Spell unlock costs (sequential within color)

| Tier | Cost |
|---|---|
| T1 | 40 |
| T2 | 80 |
| T3 | 150 |
| T4 | 280 |
| T5 | 450 |
| T6 | 700 |

- One full color line: 1,700. Full collection (36 spells, 4 starters free):
  **10,040**.
- Starters owned from the first launch: Splat Shot, Frost Spray, Mending
  Drop, Static Jolt.
- Prerequisite: owning the tier below in that color
  ([spell-system-design.md](spell-system-design.md)).

### Permanent stat ranks

Small by design — the audit's difficulty-inversion risk is guarded by a hard
ceiling: full stat investment totals roughly +15% effective power. Base
difficulty stays honest; Danger levels assume full stats.

| Track | Per rank | Ranks | Rank costs |
|---|---|---|---|
| Vitality (+5 max HP) | +5 | 6 | 50, 75, 100, 150, 200, 250 |
| Brush Power (+2% damage) | +2% | 5 | 60, 90, 140, 200, 300 |
| Fleet Foot (+2% move speed) | +2% | 5 | 60, 90, 140, 200, 300 |
| Second Coat (+0.2 HP/s regen) | +0.2 | 3 | 100, 150, 250 |
| Magnetism (+15% magnet radius) | +15% | 3 | 80, 120, 180 |
| Fresh Start (+1 reroll/run) | +1 | 2 | 150, 300 |
| Clean Slate (+1 banish/run) | +1 | 2 | 120, 240 |
| Quick Dash (−0.1s dash cooldown) | −0.1s | 2 | 120, 240 |

Total stat sink ≈ 4,300 Color. Dash floor 1.3s respected.

### Purchase rules

- No respec, no refunds. Prices always visible before purchase.
- Owned items cannot be repurchased.
- Cosmetics: post-launch, not in the launch economy.

## Formulas

Pace targets (at ~200 Color per mid-game run):

- **Run 1** (~180 Color): buy a T1 + T2, or two T1s — the pool visibly grows
  immediately.
- **First T6** in a focused color: 1,700 ≈ **8–9 focused runs** (~2.5 hours).
- **Full spell collection**: 10,040 ≈ **45–55 runs** — the completionist
  long tail, accelerated by Danger multipliers.
- **Everything** (spells + stats): ~14,300.

## Edge Cases

- Abandoning at the pause menu = death for economy purposes: banked Color
  is awarded.
- First-clear bonuses do not scale with danger_mult (they're fixed
  milestones).
- Two level-ups of the same track in one shop session: allowed, costs are
  per-rank.
- A player who saves 700 Color at run 2 still cannot buy a T6 — sequential
  prerequisites gate it.

## Dependencies

- [combat-math.md](combat-math.md) — restoration counts, run length
- [player-stats.md](player-stats.md) — what the stat ranks modify
- [spell-system-design.md](spell-system-design.md) — the 36-spell pool,
  starters, prerequisites
- Save system doc — Color, unlocks, and ranks all persist
- Boss docs — first-clear bonus hooks

## Tuning Knobs

Every number above. First-line knobs: restoration coefficient (0.25),
tier costs, danger_mult step (0.2). Watch the first-T6 pace (8–9 runs) —
it is the primary chase and the first thing playtesting will move.

## Acceptance Criteria

- A run-1 player (loss at Megablob) can afford at least one new spell.
- First T6 attainable in ≤10 focused runs, unreachable in ≤4.
- Full-stat player is ≤15% more effective than a fresh profile at Danger 0.
- A Danger 5 full clear earns ≈2× a Danger 0 full clear.
- No purchase path dead-ends: any owned spell's next tier is always
  purchasable eventually.
