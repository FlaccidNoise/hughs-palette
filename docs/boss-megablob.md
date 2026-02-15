# Boss: The Megablob

## Overview

The Megablob is the first boss encounter. It's a massive, imposing version of the standard blob enemy — same basic silhouette, but 3-4x the size, darker, and more menacing. Where regular blobs are corrupted townspeople, the Megablob is something Dr. Grayscale *made* — a concentrated mass of stolen color, weaponized.

It has three distinct attack patterns that cycle in phases. Each attack tests a different player skill: dodging precision, sustained movement, and paint resource management.

---

## Visual Identity

- **Scale**: 3-4x the size of a standard blob
- **Color**: Deep charcoal / void black with faint gray swirling patterns
- **Restoration visual**: As the boss takes paint damage, color cracks spread across its surface like veins of light breaking through stone — it's holding a massive amount of stolen color inside
- **Movement feel**: Heavy, weighty. Screen shake on footsteps. The ground should feel its presence.

---

## Stats (Tuning Pass Needed)

| Stat | Value | Notes |
|---|---|---|
| HP | ~300-500 | Roughly 10-15x a standard blob. Long fight, not a damage race |
| Contact damage | 25 | Punishing but not instant death |
| Move speed (walk) | 1.5 | Slower than standard blob's 2.5. Menacing, not fast |
| Lunge speed | 12.0 | Slightly slower than standard blob's 14.0, but covers more ground |
| Damage interval | 0.5 | Same as standard blob |

---

## Attack Pattern 1: Stalk & Lunge

**The blob's signature move, scaled up.**

This is the enhanced version of the standard blob's APPROACH → WINDUP → LUNGE → COOLDOWN cycle. Same concept, bigger stakes.

### Behavior

1. **Stalk**: Walks slowly toward the player (speed 1.5). Relentless, deliberate. No rush.
2. **Windup**: When in range (~7 units, wider than standard blob's 5), stops and telegraphs. The Megablob compresses downward — squishing flat and wide — for ~0.6s (longer than standard blob's 0.3s, giving the player more time to read it).
3. **Lunge**: Launches forward in a straight line at high speed. Covers more distance than a regular blob. Leaves a gray smear on the ground along the lunge path (foreshadowing Attack 3's paint-erasure theme).
4. **Cooldown**: Sits stunned for ~1.5s after the lunge. **This is the primary damage window** — the player should be punishing during cooldowns.

### Player Counterplay

- Read the windup telegraph and dodge sideways
- Punish during the post-lunge cooldown (1.5s window)
- The longer windup is generous on purpose — this is the "learn the boss" attack

### Differences from Standard Blob

| Aspect | Standard Blob | Megablob |
|---|---|---|
| Approach speed | 2.5 | 1.5 |
| Lunge range trigger | 5 units | 7 units |
| Windup duration | 0.3s | 0.6s |
| Lunge speed | 14.0 | 12.0 |
| Lunge distance | Short | Long (travels further due to larger lunge duration) |
| Post-lunge cooldown | 1.0s | 1.5s |
| Lunge trail | None | Gray smear on ground |

---

## Attack Pattern 2: Seismic Hop

**A bouncing slam attack that forces sustained movement.**

The Megablob starts hopping toward the player. Each landing sends out a shockwave that deals AoE damage around the impact point. The boss doesn't stop hopping — it chains 4-6 bounces in sequence, relentlessly following the player's position.

### Behavior

1. **Launch**: The Megablob crouches (similar to lunge windup) then launches upward. Brief hang time at peak.
2. **Track**: While airborne, the boss adjusts its trajectory slightly toward the player's current position. Not full homing — more like a guided arc. The player can outrun it, but can't stand still.
3. **Slam**: On landing, the boss impacts the ground hard.
   - Screen shake on each impact
   - AoE damage ring expands outward from impact point (~4-5 unit radius)
   - Visual: concentric gray shockwave ring on the ground
   - The shockwave should be visually readable — player needs to see the danger zone
4. **Chain**: Immediately launches into the next hop. 4-6 bounces total before the sequence ends.
5. **Exhaustion**: After the final bounce, the Megablob lands heavily and sits still for ~2.0s, breathing hard. **Second damage window.**

### Timing

| Phase | Duration | Notes |
|---|---|---|
| Crouch before first hop | 0.4s | Telegraph that this attack is coming |
| Airborne per hop | 0.5-0.7s | Enough time to see it coming and move |
| Landing impact | Instant | Damage is on-contact with shockwave |
| Shockwave expansion | 0.3s | Ring expands outward — inner area dangerous first |
| Pause between hops | 0.1-0.2s | Near-continuous bouncing |
| Total sequence | ~4-5s | 4-6 hops |
| Post-sequence exhaustion | 2.0s | Damage window |

### AoE Damage

| Distance from Impact | Damage | Notes |
|---|---|---|
| 0-2 units (direct hit) | 30 | Don't get landed on |
| 2-4 units (shockwave) | 15 | Outer ring, still hurts |
| 4+ units | 0 | Safe if you keep moving |

### Player Counterplay

- Keep moving. Constant lateral movement avoids the tracking.
- Don't run in a straight line away — the arc tracking will catch up. Circle around the boss.
- Count the bounces. After 4-6, there's a big damage window.
- Advanced play: bait the hops through unpainted areas (the boss doesn't erase paint with slams, only with Attack 3)

---

## Attack Pattern 3: Color Drain (Vacuum)

**The boss sucks paint off the ground, erasing your buffs and reclaiming color.**

This is the thematically crucial attack. The Megablob stops, opens wide, and inhales — creating a visible vacuum effect that pulls paint off the ground in a large radius. Painted areas within range are drained back to gray. This directly counters the player's buff system (standing on paint for red damage boost, yellow speed, green heal, etc.) and undoes their territorial control.

### Behavior

1. **Telegraph**: The Megablob stops moving, swells up, and begins to visibly inhale. Its body expands. A vortex visual forms at its center. ~1.0s telegraph.
2. **Drain**: Over ~3.0s, paint within a large radius (~10-12 units) is pulled toward the boss and erased.
   - Paint doesn't vanish instantly — it visually streams toward the boss in tendrils/ribbons
   - The drain starts at the edges of the radius and works inward
   - The boss *absorbs* the color — its body temporarily flickers with the colors it's consuming
   - Ground returns to unpainted (gray) state as paint is drained
3. **Swell**: As the boss absorbs color, it temporarily grows slightly larger and may gain a brief buff (faster movement for the next attack cycle, or increased lunge range). The more paint it drains, the bigger the buff.
4. **Exhale**: At the end of the drain, the boss releases a gray pulse outward (cosmetic, no damage). Returns to normal size. Brief ~1.0s pause before resuming attacks.

### What Gets Drained

- **All paint colors** within the radius are affected
- Player buff zones (red, yellow, orange, green on the ground) are erased
- Blue paint (enemy slow zones) and purple paint (enemy DoT zones) are also erased — double-edged, but the boss removing its own debuffs makes thematic sense
- Paint on the boss itself (restoration progress / HP damage) is **NOT** reversed — you don't lose combat progress

### What Does NOT Happen

- The vacuum does **not** pull the player
- The vacuum does **not** deal direct damage
- The vacuum does **not** reverse HP damage done to the boss
- The vacuum does **not** affect Thanks orbs on the ground

### Timing

| Phase | Duration | Notes |
|---|---|---|
| Telegraph (inhale swell) | 1.0s | Player sees it coming |
| Active drain | 3.0s | Paint is being erased during this window |
| Exhale / recovery | 1.0s | Brief pause, no threat |
| Total | 5.0s | Long channel — this is a damage window too |

### Player Counterplay

- **Punish the channel**: The boss is stationary for 5 full seconds. Get in there and deal damage.
- **Repaint after**: The drain is temporary setback. Repaint your buff zones after the attack ends.
- **Positioning**: Stay near the boss during drain to maximize damage output, then repaint around yourself after
- **Strategic painting**: Don't paint too far from the fight — spread-out paint is harder to lose all at once. Dense paint near the boss will get drained, but that's where you're fighting anyway

---

## Phase Progression

The boss cycles through its attacks. As its HP decreases, the pattern intensifies.

### Phase 1: 100%-60% HP

- Primarily uses **Stalk & Lunge**
- Occasionally uses **Seismic Hop** (2-3 bounces only)
- **Color Drain** used rarely (~once per 30s)
- Learning phase — player gets comfortable with the lunge pattern

### Phase 2: 60%-30% HP

- **Stalk & Lunge** gets faster (windup reduced to 0.4s, cooldown to 1.0s)
- **Seismic Hop** becomes standard (full 4-6 bounces)
- **Color Drain** used more frequently (~once per 20s), radius increases to ~15 units
- Boss starts chaining attacks: Lunge → immediate Seismic Hop with no cooldown between

### Phase 3: 30%-0% HP (Enrage)

- Boss visibly destabilizes — color cracks across its surface pulse and flicker, fragments of stolen color leak out
- All attacks are faster, hit harder
- **Color Drain** radius is massive (~20 units) and used aggressively
- **Seismic Hop** chains 6-8 bounces
- Shorter damage windows (cooldowns reduced)
- The boss is breaking apart — it can't hold all that stolen color anymore. The player is close to freeing it all.

---

## Restoration / Defeat

When the Megablob reaches 0 HP, the restoration is a spectacle:

1. **Fracture**: The boss freezes mid-action. Color cracks across its body burst open. Light pours out.
2. **Eruption**: The Megablob explodes in a massive burst of color — paint splatters outward in all directions, painting a huge area of the arena in vibrant colors. This is the stolen color being released. The Megablob was never a person — it was a construct Dr. Grayscale made from concentrated stolen color. There is no NPC restoration moment.
3. **Rain**: Dozens of Thanks orbs scatter outward from the explosion point, landing across the arena for the player to collect. Big reward moment.

The paint explosion should make the arena dramatically more colorful than it was before the fight. The world is tangibly better because of what the player did.

---

## Design Decisions

- **Boss spawn trigger**: Bosses appear at the end of each wave. Waves are timed (~2 minutes), with difficulty ramping within each wave (e.g., wave 1 ramps from very easy to medium, wave 2 starts at lower-medium and ramps to upper-medium, etc.). The Megablob is the end-of-wave-1 boss.
- **Adds during fight**: No adds. The Megablob is a pure 1v1 encounter.
- **Color Drain interruptibility**: Not interruptible. Color Drain always runs its full duration. The counterplay is dealing free damage while the boss is stationary for 5 seconds.
- **Recurring or one-time**: One-time encounter. However, build the implementation modularly so the boss can be reused, re-skinned, or extended for potential harder variants in later waves.
- **Seismic Hop paint erasure**: No. Paint erasure is exclusively Color Drain's role. Seismic Hop is the damage/movement threat; Color Drain is the paint threat. Each attack has a distinct purpose.

## Open Questions

- What's the unique reward for beating the first boss beyond Thanks? *(TBD — needs playtesting to see how progression feels before deciding)*
