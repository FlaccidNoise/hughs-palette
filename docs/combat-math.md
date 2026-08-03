# Combat Math — The Damage & Pacing Budget

## Overview

Every HP value, timer, curve, and cost in the game anchors to this document.
When another doc or the code disagrees with a number here, this doc wins, and
the other doc gets a fix. The framework (formulas, ratios) is canon. The
concrete values are tuning knobs — change them here first, then propagate.

Source decisions: locked vision ledger 2026-08-02
(`production/session-state/active.md`).

## Player Fantasy

In-run growth is deliberately modest (~×2.3), Hades-shaped, not Vampire
Survivors ×10. The loadout is locked, so a run is about mastering 4 spells and
painting well — not about snowballing into a screen-clearing god. The between-
runs meta (new spells, higher tiers) is where power leaps happen. A T6 spell
must feel earned across many runs, not farmed in one.

## Detailed Rules

### Core anchor

- **Splat Shot (Red T1): 8 restoration, 0.5s cooldown.**
- **Blob: 20 HP** → 2–3 Splat Shots (matches enemy-design.md).
- All other numbers derive from these two.

### Tier ladder (base values before upgrades)

| Tier | Damage | Cooldown | Sustained DPS | Role |
|---|---|---|---|---|
| T1 | 8 | 0.5s | 16 | Spam / bread-and-butter |
| T2 | 18 | 3s | 6 | Delivery variety |
| T3 | 30 | 6s | 5 | Skillshot payoff |
| T4 | 40 | 9s | 4.4 | Complex mechanics |
| T5 | 55 | 12s | 4.6 | Paint-interactive (payoff scales with setup) |
| T6 | 120 AoE | 45s | 2.7 | The moment, not the DPS |

AoE and utility value compensates for the falling DPS-per-tier: a T4 hits
groups, applies effects, and paints wide. Single-target DPS is intentionally
front-loaded into T1 spam.

### Range ladder (camera-bound)

The orthographic camera (main.tscn: projection=1, size=20, 45° pitch) caps
worst-case on-screen reach at ~10 units — for mouse and pad alike (the cursor
cannot leave the window either). Canon range classes:

| Class | Range | Use |
|---|---|---|
| Self | 0 | Self-casts, novas |
| Short | 5 | Cones, sprays, melee-adjacent |
| Medium | 8 | Standard projectiles and placements |
| Long | 10 | Skillshots, blinks — the hard ceiling |

No spell targets beyond 10 units. Changing camera size or follow_speed
invalidates this ladder — derivation in
[controller-input.md](controller-input.md).

### Ground paint magnitudes (canon home for these values)

| Paint | Effect | Magnitude |
|---|---|---|
| Red | Enemies in it take ticks | 5 restoration/s |
| Blue | Enemies in it slowed | ×0.5 speed |
| Purple | Enemies in it take ticks | 3 restoration/s |
| Green | Player heals | 1 HP/s |
| Yellow | Player speed | ×1.5 |
| Orange | Player attack speed | ×1.5 |

Corrupted paint inverts the target: corrupted red ticks the PLAYER 5/s,
corrupted blue slows the PLAYER, corrupted green heals ENEMIES, and so on.

### Boss channel rule

Bosses are affected by ground paint. During a channel, ground-paint tick
damage against the boss is reduced 90%; direct spell damage stays full.
Channels remain the free damage window (logged decision upheld) — pre-painting
the channel spot rewards foresight without deleting the phase.

Bosses resist slows at 50% (blue paint = ×0.75 boss speed, not ×0.5).

### Stacking rules

- **Cooldown reduction: hard cap 50%** of base cooldown, all sources combined.
  Overcharge's instant reset is exempt (that is its identity).
- **Attack Speed** does two jobs at two rates: full rate on cast animation,
  **half rate on cooldown recovery** (+30% AS = +15% CDR, capped as above).
- **Slows do not compound.** Strongest single slow applies. Floor ×0.35 speed.
- **Same-category buffs do not stack.** Strongest wins (orange paint ×1.5 AS
  and Quick Coat do not multiply — the better one applies).
- **Level-up cards are additive within a stat, capped at +100% per stat per run.**
- Distinct categories multiply: (base + additive cards) × paint buff × spell buff.

### Speed canon

Speeds are **ratios of player base speed (1.0×)**. The absolute value lives in
the engine (currently 8.0 in `player.gd`) and is tuned there only.

| Actor | Ratio |
|---|---|
| Player | 1.00 |
| Blob, Ranged | 0.71 |
| Megablob | 0.43 |
| The Sketch | 1.43 |
| Departing restored NPC | 1.2 |

Boss docs must state ratios, never absolute units.

## Formulas

### Player DPS milestones (raw single-target, before uptime)

| Point in progression | Raw DPS | Derivation |
|---|---|---|
| Run start (4×T1 starter kit) | 25 | Splat spam 16 + Static Jolt 8 + spillover |
| Run end, starter loadout | 58 | 25 × 2.3 card growth |
| Run end, T2/T3 loadout | 70 | higher-tier base + growth |
| Run end, T3/T4 loadout | 90 | |
| Run end, endgame T5/T6 loadout | 110 | + paint-interactive payoffs above this |

Card growth ×2.3 = damage cards (+12% each, additive) × attack-speed cards
(half-rate CDR) × ~10 picks/run, mixed draws assumed.

### Boss HP

`HP = raw DPS at encounter × uptime × target fight seconds`

Uptime: 0.55 standard, 0.45 dodge-heavy (Sketch), 0.5 Grayscale.
Target fight length: 90–120s; Grayscale ~130s of damage across 4 phases
(≈3 min wall time with mechanics).

| Boss | Player raw DPS | Uptime | HP budget | Fight length |
|---|---|---|---|---|
| Megablob | 58 | 0.55 | **2,800** | ~88s |
| The Sketch | 70 | 0.45 | **3,200** | ~100s |
| The Palette | 90 | 0.55 | **4,800** | ~97s |
| Dr. Grayscale | 110 | 0.50 | **7,000** (1400/1750/1750/2100 per phase) | ~127s |

These replace the HP ranges in all four boss docs.

### Run and wave math

Target run: **15–17 min.** 9 waves + 1 boss finale.

| Wave | Duration | Enemy count |
|---|---|---|
| 1–3 | 60s, 70s, 80s | 20, 28, 36 |
| 4–6 | 80s, 85s, 90s | 44, 52, 58 |
| 7–9 | 90s, 95s, 100s | 64, 68, 70 |
| Boss | ~2–3 min | — |

Total ≈ 440 restorations per run. Concurrent enemy cap 25.

Enemy wave scaling: `HP = base × 1.12^(wave-1)` (×2.48 by wave 9, tracking the
player's ×2.3 card growth), `damage = base × 1.05^(wave-1)` (threat comes from
density, not one-shots).

### Thanks curve (10 level-ups per run)

Thresholds: 10, 18, 28, 40, 54, 70, 88, 108, 130, 154. Cumulative 700.

Supply: 440 restorations × 1.6 average Thanks ≈ 704.

| Enemy | Thanks |
|---|---|
| Blob, Swarm | 1 |
| Ranged | 2 |
| Corruptor | 3 |
| Tank | 4 |
| Elite | 8 |

### Damage-taken budget

Player 100 HP base. Unmitigated expected incoming damage across a full run
≈ 140 HP — death is the default without dodging, green paint, or HP cards.
Contact damage: blob 10, per enemy-design.md. Boss hit values stay as the
%-of-HP table in player-stats.md.

## Edge Cases

- Overcharge full reset bypasses the CDR cap by design; its own 12s cooldown
  is the limiter.
- Two level-ups triggered by one pickup burst: queue them, present cards
  back-to-back.
- Channel rule applies to ground-paint ticks only; Vine Tether drain, Blaze
  Mark bonus, and direct hits are full-strength during channels.
- Slow floor (×0.35) binds before boss slow resistance is applied — resistance
  can never push a boss below the floor.
- Wave-9 blob at ×2.48 HP ≈ 50 HP = 4–5 upgraded Splat Shots — verify TTK feel
  in playtest; if trash feels spongy, flatten the HP exponent before touching
  spell damage.

## Dependencies

- `docs/spell-system-design.md` — per-spell damage values must be expressed as
  multiples of the tier ladder
- All four boss docs — HP, speeds, channel rule
- `docs/enemy-design.md` — Thanks values, wave scaling
- `docs/thanks-system.md`, `docs/player-stats.md` — curve, card caps
- Color economy doc (Phase 3, pending) — Color earn rate per run derives from
  restorations + boss beaten here

## Tuning Knobs

Every table above. First-line knobs, in order of expected use:
run length via wave durations, level-up count via Thanks thresholds,
boss fight length via HP, in-run growth via card % values,
trash TTK via the 1.12 wave exponent.

## Acceptance Criteria

- A median run (starter loadout, average play) lasts 15–17 min and yields
  9–11 level-ups.
- Megablob run-1 fight: 75–110s for a run-1 build. Each later boss first-kill:
  90–130s.
- No build reaches 0s cooldown on any spell (CDR cap holds under Overcharge +
  orange paint + War Banner + max cards).
- Wave-9 trash dies to 4–6 primary hits for an on-curve build.
- Numbers in boss docs, enemy doc, and spell doc match this doc or cite it.
