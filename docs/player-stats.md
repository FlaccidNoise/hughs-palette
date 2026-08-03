# Player Stats & Progression

## Overview

The player is a painter-healer who restores corrupted townspeople using paint-based spells. This document defines their base stats, how stats are upgraded within a run (Thanks), and how they're permanently improved between runs (Color).

---

## Base Stats

Starting stats for every new run (before Color meta-progression bonuses).

| Stat | Base Value | Description |
|------|-----------|-------------|
| **Max HP** | 100 | Total health. Zero = death, run ends. |
| **Move Speed** | 1.0× | Speeds are ratios of player base speed (see [combat-math.md](combat-math.md)). Absolute value lives in the engine. For reference, Megablob walks at 0.43×, Sketch moves at 1.43×. |
| **Base Damage** | 1.0x | Multiplier applied to all spell damage/restoration values. |
| **Attack Speed** | 1.0x | Multiplier on cast speed and cooldown recovery. |
| **Magnet Radius** | 3-4 units | Pickup range for Thanks orbs. |
| **Dash Cooldown** | 1.5s | Time between dashes (see [spell-system-design.md](spell-system-design.md) for dash details). |

### Damage Reference

How boss damage maps to 100 HP:

| Source | Damage | % of Max HP | Feel |
|--------|--------|-------------|------|
| Megablob contact | 25 | 25% | Punishing |
| Megablob seismic (direct) | 30 | 30% | Very punishing |
| Megablob seismic (shockwave) | 15 | 15% | Moderate |
| Sketch dash (per pass) | 8 | 8% | Light |
| Sketch dash (all 3) | 24 | 24% | Punishing if sloppy |
| Sketch needle (each) | 3 | 3% | Chip |
| Sketch needle (standing still) | 30-45 | 30-45% | Don't stand still |
| Palette glob | 12 | 12% | Moderate |
| Dr. Grayscale beam | 20 | 20% | Significant |
| Dr. Grayscale contact | 15 | 15% | Moderate |
| Dr. Grayscale siphon | 5/sec | 5%/sec | Sustained pressure |
| Dr. Grayscale eclipse (ambient) | 3/sec | 3%/sec | Ticking clock |
| Dr. Grayscale eclipse (burst) | 40 | 40% | Near-lethal |

---

## In-Run Progression (Thanks)

Thanks are the in-run XP currency. Collected from restored enemies (see [thanks-system.md](thanks-system.md)). Accumulating enough Thanks triggers a level-up prompt (Vampire Survivors style, level-up curve with increasing thresholds).

### Level-Up Cards

On level-up, the player is offered 3 random cards. Pick one, the rest go back into the pool.

**Pool rules** (locked 2026-08-02):
- Color-specific cards appear **only for colors in the equipped loadout**. A mono-red player never draws a green card.
- The general stat pool expands to ~15 distinct cards so draws stay varied for narrow loadouts.
- The player has **1 reroll charge and 1 banish charge per run** (banish removes a card from the pool for the rest of the run). Charges can be increased by upgrades later.
- Cards are additive within a stat, **capped at +100% per stat per run** (see [combat-math.md](combat-math.md) stacking rules).

#### General Stat Upgrades

| Upgrade | Example Values | Notes |
|---------|---------------|-------|
| **Max HP Up** | +10, +15, +20 HP | Flat increase. Multiple pickups stack. |
| **Speed Boost** | +10%, +15% move speed | Multiplicative with base. |
| **Power Up** | +10%, +15% base damage | Applies to all spells. |
| **Quick Cast** | +10%, +15% attack speed | Faster casts, shorter cooldowns. |
| **Magnetism** | +20%, +30% magnet radius | Bigger Thanks pickup range. |
| **Dash Mastery** | -0.2s, -0.3s dash cooldown | Dash more frequently. Minimum floor TBD. |
| **Regeneration** | +0.5, +1 HP/sec | Passive healing. Stacks with green paint. |

#### Color-Specific Upgrades

Thanks upgrades for spells apply **per-color**, not per-spell. Choosing "+15% Red damage" buffs all equipped red spells. This means players who stack one color (e.g., Red + Red) get double value from that color's upgrades, while diverse loadouts benefit more from general stat upgrades.

| Upgrade Type | Example | Effect |
|---|---|---|
| **Potency** | "Richer Red Pigment" | More damage/restoration per hit for all red spells |
| **Area** | "Wider Red Brush" | Larger paint splash / spell radius for all red spells |
| **Speed** | "Quick Red Strokes" | Faster cast speed or lower cooldown for all red spells |
| **Count** | "Extra Red Coat" | Additional projectiles or spell instances for all red spells |
| **Range** | "Long Red Reach" | Red spells travel further |
| **Special** | Color-specific unique effect | E.g., all red spells gain piercing, all blue spells chain to a second target |

All upgrades are lost on death or run completion.

---

## Meta-Progression (Color)

Color is earned at the end of each run (death or success). It is the roguelite currency for permanent unlocks that persist across runs.

### What Color Buys

| Category | Examples | Notes |
|----------|---------|-------|
| **Spell Unlocks** | Unlock Tier 2-6 spells in any color | Permanently adds spells to the pool available at run start |
| **Base Stat Boosts** | +5 starting Max HP, +5% starting Move Speed | Small permanent bonuses that stack over many runs |
| **Starting Loadout** | Unlock additional spell slots or starting spell options | TBD — may not be needed |
| **Cosmetics** | Player skins, paint effects, trail visuals | Flavor, no gameplay impact |

### Color Earning (TBD)

How much Color is awarded per run needs design and tuning. Possible factors:
- How many waves survived
- Total Thanks collected during the run
- Bosses defeated
- Bonus for completing the game (beating Dr. Grayscale)

---

## Stat Interactions

### Paint Ground Buffs (from spell-system-design.md)

Standing on painted ground provides buffs that multiply with base stats:

| Paint Color | Buff | Interaction with Stats |
|-------------|------|----------------------|
| Red | Enemies take tick damage | Scales with Base Damage |
| Orange | Player attack speed up | Stacks with Attack Speed stat |
| Green | Player heals over time | Adds to any Regeneration upgrades |
| Yellow | Player moves faster | Stacks with Move Speed stat |
| Blue | Enemies slowed | No direct stat interaction |
| Purple | Enemies take poison | Scales with Base Damage |

### Corrupted Paint (canon: corruption inverts the TARGET, not the effect)

Every paint keeps its effect; corruption flips who it applies to
(see [combat-math.md](combat-math.md)):

| Corrupted Color | Effect |
|----------------|--------|
| Red | PLAYER standing in it takes 5 damage/s |
| Blue | PLAYER standing in it is slowed ×0.5 (slow floor applies) |
| Purple | PLAYER standing in it takes 3 damage/s |
| Green | ENEMIES standing in it heal |
| Yellow | ENEMIES standing in it move ×1.5 |
| Orange | ENEMIES standing in it attack ×1.5 |

---

## Design Decisions

- **Healing sources**: Green spells, green ground paint, and the Regeneration Thanks upgrade. No health potions, no life steal, no other healing mechanics.

## Resolved Questions (2026-08-02)

- **Level-up thresholds**: 10, 18, 28, 40, 54, 70, 88, 108, 130, 154 — tuned
  for 10 level-ups per run. Canon in [combat-math.md](combat-math.md).
- **Stat cap per run**: +100% per stat, additive within the stat.
- **Armor stat**: No. HP, healing, and dodging are the only defenses (matches
  the healing-sources decision above).
- **Color earning and unlock costs**: defined in the Color economy doc
  (Phase 3). First-clear of each boss grants a large one-time Color bonus.
