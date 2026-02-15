# Spell System Design Document

## Overview

36 total spells (6 colors x 6 tiers). 4 active slots. Any spell in any slot. Paint the world, feel powerful.

---

## Slot System

| Slot | Default Binding | Notes |
|------|----------------|-------|
| Primary | Left Click | Low cooldown, spammable |
| Secondary | Right Click | Medium cooldown |
| Ability 1 | Q | Medium-high cooldown |
| Ability 2 | E | High cooldown |
| Dash | Space | Universal, not a spell slot (see Dash details below) |

Any spell from any color can go in any slot. No duplicate spells — each slot must be a unique spell. Cooldown is per-spell, not per-slot. Players build around synergies between their 4 chosen spells.

### Dash

Universal movement ability, not a spell slot. Functions as a dodge roll.

| Parameter | Value | Notes |
|-----------|-------|-------|
| Binding | Space | Always available |
| Cooldown | ~1.5s | Tunable (1-2s range) |
| I-frames | Yes | Brief invulnerability during the dash |
| Paint | None | Dash does not leave paint on the ground |
| Distance | Short | Repositioning tool, not a traversal ability |

The dash is core counterplay for boss mechanics: dodging Null Beam sweeps, snapping Color Siphon tethers, evading Scribble Dash passes, etc.

---

## Color Palette

Bright, saturated, friendly. Designed for maximum contrast when splattered together.

| Color | Hex | Role | Ground Paint Effect |
|-------|-----|------|-------------------|
| Red | `#FF4757` | Direct Damage | Enemies take tick damage |
| Orange | `#FF9F43` | Attack Speed / Offense Buffs | Player gains attack speed |
| Green | `#2ED573` | Healing / Sustain | Player heals over time |
| Yellow | `#FECA57` | Move Speed / Mobility | Player moves faster |
| Blue | `#45AAF2` | Slow / Crowd Control | Enemies are slowed |
| Purple | `#A55EEA` | Poison / DoT | Enemies take poison damage |

Key split: **Orange/Green/Yellow** buff the player standing in them. **Red/Blue/Purple** punish enemies standing in them. This creates a strategic painting loop — paint under yourself for buffs, paint around enemies for debuffs.

---

## Spell Progressions

### Red — Damage

| Tier | Name | Description |
|------|------|-------------|
| 1 | **Splat Shot** | Shoot a red paintball in a straight line. Small explosion on impact, paints a small circle, single-target damage. Your bread and butter. |
| 2 | **Burst Ball** | Larger, slightly slower projectile. Explodes on impact with real AoE — damages all enemies in the blast radius. Noticeably bigger paint splatter. |
| 3 | **Crimson Meteor** | Aim with cursor, a meteor of red paint drops from the sky. Big impact crater. Heavy AoE damage. Satisfying ground-pound feel. |
| 4 | **Scarlet Barrage** | Rapid-fire burst of 5-7 paintballs in a spread pattern. Each one explodes independently. Covers a wide area in overlapping splatters. Shreds groups. |
| 5 | **Magma Geyser** | Plant a geyser at target location. It erupts 4-5 times over a few seconds, launching paint bombs in random directions around it. Massive paint coverage, area denial. |
| 6 | **Inferno Wave** | Expanding ring of red paint explodes outward from the player in all directions. Enormous radius. Everything gets painted and damaged. Screen shake, chromatic aberration, the works. The "clear the room" button. |

### Orange — Attack Speed / Offense Buffs

| Tier | Name | Description |
|------|------|-------------|
| 1 | **Quick Coat** | Self-buff. Orange splash at your feet. Increased attack speed for a few seconds. Simple, effective. |
| 2 | **Blaze Mark** | Fire an orange bolt at an enemy. Marks them — marked enemies take bonus damage from all your spells. Orange splatter on hit. |
| 3 | **War Paint** | Slam the ground, creating a zone of orange paint. While standing in it, significant attack speed boost. Persists for a moderate duration. |
| 4 | **Ember Volley** | Throw a cluster of orange paint grenades in an arc. They explode on landing, creating multiple overlapping buff zones AND reducing the defense of any enemy hit. |
| 5 | **Infusion Surge** | Brief channel, then release a wave of orange energy. All your spells gain bonus damage and reduced cooldowns for a duration. Orange paint radiates outward from player in a ring. |
| 6 | **Berserker's Canvas** | Transformation. Player is coated head-to-toe in glowing orange paint. Massively increased attack speed, damage, and cast speed. Every spell you cast during the duration splatters bonus orange paint everywhere. Short duration, long cooldown. Pure power fantasy. |

### Green — Healing / Sustain

| Tier | Name | Description |
|------|------|-------------|
| 1 | **Mending Drop** | Instant small heal. Green splash at your feet. Quick, no-frills sustain. |
| 2 | **Restoration Pool** | Place a puddle of green paint at target location. Standing in it heals over time. Good for holding a position. |
| 3 | **Verdant Shield** | Coat yourself in a green paint barrier. Absorbs a chunk of damage. When it breaks (or expires), it bursts outward, painting a large green healing zone. |
| 4 | **Nature's Bloom** | Large green paint explosion centered on player. Instant heal plus creates an expanding green zone that continues healing you while you stand in it. |
| 5 | **Regeneration Rain** | Green paint rains from the sky over a large area for several seconds. Continuous healing while inside. Paints a massive area green — huge sustained heal zone. |
| 6 | **Life Canvas** | Massive green explosion. Full heal. Creates an enormous green healing zone AND converts all corrupted paint zones within the radius to green. The hard reset. |

### Yellow — Move Speed / Mobility

| Tier | Name | Description |
|------|------|-------------|
| 1 | **Swift Streak** | Small speed boost. Yellow trail behind player for the duration. Simple and clean. |
| 2 | **Slick Trail** | Leave a persistent yellow paint trail as you move. You and future movement on the trail gets a speed boost. Lets you create "highways" on the map. |
| 3 | **Flash Step** | Short-range blink/teleport to cursor position. Yellow paint explosion at both the origin and destination. Repositioning tool. |
| 4 | **Tailwind Burst** | AoE yellow paint explosion at target location. Creates a large speed zone. Great for painting a section of the arena you want to fight in. |
| 5 | **Lightning Dash** | Chain of 3 rapid dashes in the direction you're aiming. Each dash leaves a yellow paint explosion. Damages enemies you pass through. Movement IS the attack. |
| 6 | **Velocity Storm** | Create a massive yellow vortex centered on you. You move at extreme speed within it. Enemies caught inside are flung to the edges. Everything inside gets painted yellow. You become a pinball of destruction. |

### Blue — Slow / Crowd Control

| Tier | Name | Description |
|------|------|-------------|
| 1 | **Frost Bolt** | Projectile that slows a single enemy on hit. Blue paint splash on impact. Reliable peel. |
| 2 | **Ice Slick** | Create a patch of blue paint at target location. Enemies walking on it are slowed. Zone control. |
| 3 | **Freeze Snap** | AoE burst around the player. Briefly freezes all nearby enemies in place. Blue paint explosion radiates outward. Panic button. |
| 4 | **Glacial Wave** | Send a wide wave of blue paint in a cone in front of you. Slows and damages everything hit. Big paint coverage in one direction. |
| 5 | **Blizzard Zone** | Create a large blizzard area at target location. Enemies inside are progressively slowed the longer they stay — starts mild, becomes near-frozen. Heavy blue paint coverage. |
| 6 | **Absolute Zero** | Everything in a massive radius freezes solid for several seconds. Enormous blue paint explosion. Full screen shake. Chromatic aberration. The "I said stop" spell. |

### Purple — Poison / DoT

| Tier | Name | Description |
|------|------|-------------|
| 1 | **Toxic Shot** | Projectile that applies a poison DoT on hit. Purple paint splash. Damage ticks over a few seconds. |
| 2 | **Venom Pool** | Create a puddle of purple paint at target location. Enemies standing in it take continuous poison damage. Area denial. |
| 3 | **Plague Burst** | AoE explosion of purple paint. Poisons all enemies hit. Poisoned enemies who stand near non-poisoned enemies spread the poison to them. |
| 4 | **Miasma Cloud** | Launch a slow-moving cloud of purple gas in a direction. Poisons everything it passes through and leaves a trail of purple paint behind it. Like a rolling wall of DoT. |
| 5 | **Pandemic Swarm** | Release a swarm of homing purple projectiles that seek out enemies. Each one poisons on hit and splatters purple paint. The more enemies there are, the better this gets. |
| 6 | **Blight Cascade** | All currently poisoned enemies take massive instant damage and explode in purple paint, which poisons nearby enemies, who then also explode. Chain reaction. In a dense group, this wipes everything. |

---

## Game Feel Escalation

Juice should scale with tier so the player *feels* progression through feedback alone:

| Tier | Camera Shake | Paint Coverage | Extra Feedback |
|------|-------------|----------------|----------------|
| 1 | None | Small splat | Quick cast animation |
| 2 | Light | Medium splat | Impact sound punch |
| 3 | Medium | Large splat | Brief screen flash on impact |
| 4 | Heavy | Very large, multi-splat | Particle trails, lingering particles |
| 5 | Major | Huge coverage | Brief slow-mo on cast, bass hit |
| 6 | Extreme, sustained | Screen-filling | Time slow + chromatic aberration + particle explosion + bass drop. The player should feel like a god. |

---

## Build Archetypes

The 4-slot system naturally creates builds:

| Build | Spell Colors | Playstyle |
|-------|-------------|-----------|
| **Glass Cannon** | Red + Red + Orange + Orange | Maximum damage output. No sustain. Kill before getting killed. |
| **Kite & Survive** | Green + Yellow + Blue + Red | Speed and healing to stay alive, slow enemies to create distance, one damage spell to finish. |
| **DoT Control** | Purple + Purple + Blue + Blue | Slow enemies and stack poison. Let the DoTs do the work. |
| **Berserker** | Red + Red + Orange + Green | High damage, attack speed buffs, just enough healing to stay in the fight. |
| **Painter** | Red + Blue + Purple + Green | One of each role. Maximum ground paint diversity. Every zone on the map does something. |
| **Speedster** | Yellow + Yellow + Red + Red | Move fast, dash through enemies, Lightning Dash for damage, hit-and-run. |

---

## Ground Paint Strategy

This is the deeper layer players discover:

- **Buff paints (Orange/Green/Yellow):** Paint under yourself. You want to fight on your own turf. Creates "home bases" on the map.
- **Debuff paints (Red/Blue/Purple):** Paint where enemies are or will be. Creates kill zones and chokepoints.
- **Coverage vs. Stacking:** Painting the same spot with the same color does nothing additional. Spreading paint across more ground is better than stacking one spot.
- **Overwriting:** The player can paint over any existing paint (their own or corrupted) with a new color. Regular enemies do not paint or interact with ground paint — only the player and bosses affect ground paint. Bosses erase paint (Megablob vacuum, Sketch slide) or corrupt it (Palette), while the player adds it.
- **No paint decay:** Paint persists indefinitely. The player can always repaint over an existing paint zone with a different color to change its effect. Boss paint-erasure and corruption mechanics (see boss docs) are the only ways paint is removed or altered.
- **Ground paint vs. self-buffs:** These are two separate systems. **Ground paint** is permanent — once painted, a zone stays until overwritten or erased by a boss. **Self-buff effects** from casting a spell (e.g., Quick Coat's attack speed boost, Berserker's Canvas transformation, Verdant Shield's barrier) are timed and expire after their stated duration. A spell can do both: Quick Coat splashes permanent orange paint on the ground AND gives the player a temporary attack speed buff.

---

## Unlock Progression

### Unlock Rules

- **Starting spell**: Only Red T1 (Splat Shot) is unlocked for a brand new player. First run starts with Splat Shot in one slot, three empty slots.
- **Unlocking spells**: All other 35 spells are unlocked permanently using Color (meta-progression currency). See [player-stats.md](player-stats.md) for Color details.
- **Loadout selection**: Before each run, the player picks up to 4 spells from their unlocked pool. Loadout is locked for the duration of the run.
- **Unlock order**: Players choose what to unlock. No forced order, but T1 spells should be cheap (encouraging early color diversity) and T6 spells should be expensive (endgame rewards that feel earned).
- **Tier prerequisites**: TBD — should unlocking T3 in a color require owning T2 first, or can players skip tiers if they save enough Color?
