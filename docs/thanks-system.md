# Thanks System — Experience & Progression

## Overview

**"Thanks" are the core progression currency.** When a corrupted townsperson is restored, they leave behind a glowing collectible — a Thanks orb. This is their gratitude made tangible.

Thanks function exactly like XP orbs in Vampire Survivors: they drop on the ground, magnetically pull toward the player when in range, and are auto-collected on contact. Accumulating enough Thanks triggers a level-up prompt mid-combat (Vampire Survivors-style level-up curve), where the player picks from a mixed pool of stat and spell upgrades.

---

## Drop Behavior

### On Enemy Restoration

When an enemy completes their restoration sequence (see [enemy-design.md](enemy-design.md)), they spawn one or more Thanks orbs at their position before running off-screen.

| Enemy Type | Thanks Dropped | Rationale |
|---|---|---|
| Blob (melee) | 1 | Common enemy, low effort to restore |
| Ranged (kiter) | 2 | Harder to pin down, rewards the effort |
| Tank | 4 | High HP sponge, significant investment |
| Swarm | 1 each (but many) | Volume over value |
| Corruptor | 3 | Priority target, corrupts player paint |
| Elite | 8 | Mini-boss, big payoff |

Values are canon in [combat-math.md](combat-math.md) (supply tuned for 10
level-ups per run).

### Drop Timing

Thanks orbs spawn at the moment of full restoration, *not* during the NPC's gratitude animation. This way the player is rewarded immediately even if the NPC is still doing their thanks emote and hasn't run off yet.

---

## Pickup Mechanics

### Magnetic Pull (Auto-Collect)

Thanks orbs sit on the ground until the player enters a pickup radius. Once in range, they accelerate toward the player and are collected on contact.

| Parameter | Value | Notes |
|---|---|---|
| Magnet radius | ~3-4 units | How close the player needs to be for orbs to start moving |
| Pull speed | Accelerating | Starts slow, snaps to player quickly (feels satisfying) |
| Collect radius | ~0.5 units | Actual contact pickup — tight so the pull animation is visible |
| Linger time | Until wave end | Orbs don't despawn during a wave. At wave end, all remaining orbs auto-vacuum to the player (Brotato-style) — no sweeping chores, bounded node count (orbs are pooled) |

### Feel

The pickup should feel *good*. Reference: Vampire Survivors, Brotato, HoloCure.

- Orbs move with slight initial hesitation then snap to player (ease-in curve)
- A soft chime or "pop" sound on collection
- Multiple rapid pickups should create a satisfying cascade of sounds (pitch up slightly with each successive pickup)
- Visual: brief flash or particle burst on collection
- Counter/total visible on HUD, ticks up with each pickup

---

## Visual Design

### Orb Appearance

Thanks orbs should be visually distinct from paint, enemies, and environment:

- **Shape**: Small glowing sphere or star-shaped particle
- **Color**: Warm gold / amber — distinct from the paint color palette (paint is RGB primaries/secondaries; Thanks are metallic/warm)
- **Animation**: Gentle float/bob while on the ground (subtle sine wave on Y axis)
- **Glow**: Soft emissive glow, visible even against painted terrain
- **Size**: Small enough to not clutter the battlefield, large enough to spot at a glance

### Visual Feedback on Pickup

- Orb shrinks and fades as it reaches the player
- Small "+1" or similar float text (optional — might be too noisy in dense fights)
- HUD counter pulses briefly on increment

---

## Spending Thanks — Spell Upgrades

Thanks are the currency for upgrading the player's paint spells. This is the progression loop:

**Restore enemies → Collect Thanks → Upgrade spells → Restore harder enemies faster**

### Upgrade Prompt

When the upgrade prompt triggers (see Trigger Conditions below), the player is presented with a selection of upgrade options — standard Vampire Survivors style:

- Game pauses or slows significantly
- 3 random upgrade cards are presented (color cards filtered to the equipped
  loadout — see [player-stats.md](player-stats.md) pool rules)
- Player picks one, game resumes
- Unchosen upgrades go back into the pool
- 1 reroll charge + 1 banish charge per run

### Trigger Conditions

**Level-up curve**: 10, 18, 28, 40, 54, 70, 88, 108, 130, 154 (cumulative 700)
— tuned for 10 level-ups per 15–17 min run. Canon in
[combat-math.md](combat-math.md). If two level-ups trigger from one pickup
burst, queue them and present cards back-to-back.

### Upgrade Categories

On level-up, the player picks from a mixed pool of **general stat upgrades** (Max HP, Move Speed, Base Damage, Attack Speed, Magnet Radius, etc.) and **color-specific upgrades** (Potency, Area, Speed, Count, Range, Special effects that apply to all spells of a given color). This is a Vampire Survivors-style mixed card pool. Players who stack spells of one color get more value from color-specific upgrades.

For full details on all upgrade types, base stats, and stat interactions, see [player-stats.md](player-stats.md).

### Spells Available for Upgrades

The player equips 4 spells from the 36-spell pool (6 colors x 6 tiers — see [spell-system-design.md](spell-system-design.md)). Thanks upgrades for spells apply **per-color** — choosing "+15% Red damage" buffs all equipped red spells. Players who stack one color get more value from color-specific upgrades. See [player-stats.md](player-stats.md) for full upgrade details.

---

## HUD Integration

Minimal additions to current UI:

- **Thanks counter**: Persistent display showing current Thanks total (e.g., bottom-right, near skill bar)
- **Progress indicator**: If using threshold/level-up triggers, show progress toward next upgrade (progress bar or "12/25" text)
- **Pickup feedback**: Counter briefly animates when Thanks are collected

---

## Narrative Tie-In

Thanks aren't abstract currency — they're the literal gratitude of rescued people. This reinforces the core fantasy:

- The player gets stronger *because* they helped people
- Upgrades aren't bought from a shop — they're powered by accumulated goodwill
- Possible flavor: upgrade cards could be framed as "the townspeople taught you this" or "their gratitude empowers your brush"
- The progression system tells the same story as the combat: **helping others makes you stronger**

---

## Design Decisions

- **Thanks persistence**: Thanks are in-run XP only. They reset on death or run completion. A second currency called **Color** (design TBD) will serve as the roguelite meta-progression currency for permanent unlocks (buffs, spells, cosmetics).
- **Thanks loss on death**: When the player dies, they lose all Thanks and all current-run progress/unlocks. The player restarts with only their permanent Color-based meta-progression.
- **Visual tiers**: Yes — high-value Thanks orbs have distinct visual tiers (e.g., bronze/silver/gold). Exact tier values TBD.
- **Paint color on killing blow**: No effect. Thanks drops are based on enemy type, not the paint color used to finish them.
- **Pickup audio**: Satisfying sound effect on pickup only. No voice lines or "Thank you" text on orb collection. Restored NPCs may get a subtle departure audio cue in the future, but not a priority.
