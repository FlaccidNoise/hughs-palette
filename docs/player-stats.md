# Player Stats & Progression

## Overview

The player is a painter-healer who restores corrupted townspeople using paint-based spells. This document defines their base stats, how stats are upgraded within a run (Thanks), and how they're permanently improved between runs (Color).

---

## Base Stats

Starting stats for every new run (before Color meta-progression bonuses).

| Stat | Base Value | Description |
|------|-----------|-------------|
| **Max HP** | 100 | Total health. Zero = death, run ends. |
| **Move Speed** | 3.5 | Base movement speed. For reference, Megablob walks at 1.5, Sketch moves at 5.0. |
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

On level-up, the player is offered 3 random cards from a mixed pool of **general stat upgrades** and **color-specific upgrades**. Pick one, the rest go back into the pool.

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

### Corrupted Paint Debuffs (from boss-palette.md)

| Corrupted Color | Debuff | Interaction |
|----------------|--------|-------------|
| Red | 1.5x damage taken | Applied after all other calculations |
| Orange | 0.6x attack speed | Reduces effective Attack Speed |
| Green | 1 HP/sec poison | Counters Regeneration upgrades |
| Yellow | 0.6x move speed | Reduces effective Move Speed |
| Blue | Slows player | Stacks with Yellow corruption |
| Purple | DoT to player | Flat damage, not stat-dependent |

---

## Design Decisions

- **Healing sources**: Green spells, green ground paint, and the Regeneration Thanks upgrade. No health potions, no life steal, no other healing mechanics.

## Open Questions

- What are the exact level-up curve thresholds? (e.g., 10, 25, 50, 100, 175, 275...)
- How much Color is earned per run, and what are the costs for permanent unlocks?
- Should there be a cap on how many times a stat can be upgraded in a single run?
- Should the player have any base armor / damage reduction stat?
