# Boss: The Sketch

## Overview

The Sketch is the second rung of the boss ladder and the thematic opposite of the Megablob. It becomes a run's finale once the player has beaten the Megablob, and stays the finale until the player beats it. Where the Megablob is massive, slow, and hits like a truck, The Sketch is fast, elusive, and wears the player down with rapid harassment.

This boss has been so thoroughly drained of color that it's barely there — a jittery, incomplete outline of a person. It moves in quick, jerky bursts like a charcoal drawing flickering to life. It's hard to hit, hard to pin down, and always pressuring — but any single attack it lands won't hurt much. The danger is cumulative: death by a thousand paper cuts.

**Design contrast with Megablob:**

| | Megablob | The Sketch |
|---|---|---|
| Size | Massive | Human-sized, thin |
| Speed | Slow, deliberate | Fast, erratic |
| Damage per hit | High | Low |
| Attack frequency | Slow, telegraphed | Rapid, chained |
| Hittability | Easy to land spells on | Actively dodges spells |
| Damage windows | Long cooldowns after attacks | Brief pauses between attack chains |
| Color drain | Stationary vacuum, large radius | Mobile, slides across ground erasing paint |
| Player feeling | "I need to survive this" | "I need to catch this" |

---

## Visual Identity

- **Form**: A humanoid outline — like a rough charcoal sketch on paper brought to life. Visible line strokes where limbs and features should be. No solid fill, just edges and scribbled shading.
- **Movement**: Jerky, stop-motion quality. Doesn't move smoothly — snaps between positions with scratchy, hand-drawn energy. Vibrates/flickers at rest.
- **Sound**: Pencil-on-paper scratching. Rapid scribbling when attacking. Paper tearing on dashes.
- **Restoration visual**: As the boss takes paint damage, the sketch lines fill in with color. The outline becomes a painting. The jittery animation smooths out. By the final phase, it's almost a complete, recognizable person — a corrupted acrobat or performer becoming whole again.

---

## Stats

Source: [combat-math.md](combat-math.md). Speeds are ratios of player base speed
(1.00×); the absolute value lives in `player.gd` and is tuned there only.

| Stat | Value | Notes |
|---|---|---|
| HP | **3,200** | 70 raw player DPS × 0.45 dodge-heavy uptime × ~100s target fight |
| Contact damage | 8 | 8% of player HP, per player-stats.md |
| Move speed (base) | **1.43×** | Outruns the player. The chase is the fight |
| Dodge chance | See Attack 3 | Not RNG — it's a specific mechanic |
| Damage interval | 0.3 | Hits more frequently than Megablob's 0.5 |

Higher HP than the Megablob despite the shorter-feeling fight: the budget assumes
0.45 uptime here versus 0.55, so more of the fight is spent chasing than hitting.

---

## Attack Pattern 1: Scribble Dash

**Rapid zig-zag dashes through the player.**

The Sketch transforms into a streaking line and slashes across the arena in quick succession — three fast passes that criss-cross through the player's position. Each pass deals light damage. The attack is about volume and disorientation, not single-hit punishment.

### Behavior

1. **Wind-up**: Brief pause (~0.2s). The Sketch's lines tighten and compress — it's coiling.
2. **Dash 1**: Dashes in a straight line through the player's current position. Leaves a faint black trail in the air that fades after ~0.5s.
3. **Reposition**: Appears at a new angle relative to the player (~0.15s pause).
4. **Dash 2**: Second pass through the player from a different angle.
5. **Reposition + Dash 3**: Third and final pass.
6. **Recovery**: Appears at dash endpoint, brief ~0.5s pause. Small damage window.

### Timing

| Phase | Duration |
|---|---|
| Wind-up | 0.2s |
| Each dash | 0.2s |
| Reposition between dashes | 0.15s |
| Total attack | ~1.3s |
| Recovery pause | 0.5s |

### Damage

- 8 damage per dash
- Max 24 if all three connect (unlikely with good movement)
- No knockback — the hits are light slashes, not heavy blows

### Player Counterplay

- Move unpredictably. The dashes target where you *were*, not where you'll be.
- The 0.5s recovery after the third dash is the punish window — have a spell ready.
- The wind-up is very short (0.2s), so learn to recognize the visual cue (lines tightening) and start moving immediately.

---

## Attack Pattern 2: Needle Spray

**Rapid burst of many small projectiles.**

The Sketch stops briefly and flicks its limbs, firing a fan-shaped barrage of 10-15 thin, fast projectiles. Each one does minimal damage, but standing still guarantees eating several. This is a zoning/pressure tool that forces the player to keep moving.

### Behavior

1. **Telegraph**: The Sketch raises both arms (~0.3s). Lines along its arms visibly sharpen.
2. **Fire**: Rapid burst of 10-15 needle-thin projectiles in a ~60-degree cone aimed at the player.
   - Projectiles are fast but not instant — player can sidestep the cone
   - Slight spread randomization so the pattern isn't perfectly predictable
   - Each projectile is small and visually thin — like flicked pen strokes
3. **Recovery**: Arms drop. ~0.4s pause before next action.

### Damage

- 3 damage per needle
- Typically 3-5 will connect if the player is moving (~9-15 damage)
- Full cone hit (standing still): ~30-45 damage. Punishing but requires the player to literally not move.

### Player Counterplay

- Strafe laterally. The cone is aimed where you are when it fires — moving sideways dodges most of it.
- Don't close distance head-on while the arms are raised. Approach at an angle.
- A defensive spell like Verdant Shield (Green T3) can block the barrage entirely — good spell to have equipped.
- The 0.4s recovery after the burst is a narrow punish window.

---

## Attack Pattern 3: Paper Turn

**The Sketch turns sideways, becoming paper-thin and untargetable, then counterattacks.**

This is the mechanic that makes The Sketch hard to hit. It's not a random dodge chance — it's a readable, specific behavior. When the boss detects an incoming spell, it rotates 90 degrees, becoming a razor-thin edge that projectiles pass right through. Then it snaps back and retaliates from a new position.

### Behavior

1. **Trigger**: Activates when a player projectile is within ~5 units and heading toward the boss. Not every projectile — the boss has a cooldown on this ability.
2. **Turn**: The Sketch rotates to become edge-on. For ~0.4s it's visually paper-thin and invulnerable. Player projectiles pass through harmlessly. Visually distinctive — the boss becomes a single vertical line.
3. **Reposition**: During or immediately after the turn, the boss blinks ~3-4 units to a new position (usually flanking the player).
4. **Counter-slash**: From the new position, performs a single quick melee slash (8 damage). This is the punishment for firing predictably.

### Cooldown

| Parameter | Value | Notes |
|---|---|---|
| Dodge cooldown | 3.0s | Can only Paper Turn once every 3 seconds |
| Turn duration | 0.4s | Invulnerability window |
| Counter-slash | 0.2s | Quick swipe after repositioning |

### What It Dodges

**The governing rule:** Paper Turn beats anything that has to *travel to the boss
along a line*. It does nothing against areas, ground state, or effects already
attached to the boss. Only projectile-class mechanics even trigger it — a spell
that can't be dodged also doesn't burn the 3s cooldown, which is why baiting
matters.

Coverage for all 36 delivery mechanisms (classes named per the Delivery Mechanism
Audit in [spell-system-design.md](spell-system-design.md)):

| Delivery mechanism | Example | Paper Turn result |
|---|---|---|
| Linear projectile | Splat Shot (R1) | **Dodged.** The archetype this ability exists to punish |
| Bounce / pierce | Ricochet Bolt (R2) | **Dodged** on the triggering pass. Later bounces land during cooldown |
| Cursor skillshot (delayed) | Crimson Meteor (R3) | Not dodged — no trigger. The meteor falls; the boss can still walk out of the crater, so lead it |
| Deployable trap | Splatter Mine (R4) | Not dodged. Detonation is an area |
| Paint detonation | Eruption (R5) | Not dodged |
| Nova / expanding ring | Inferno Wave (R6) | Not dodged |
| Cone / spray | Frost Spray (B1) | Not dodged. Turning edge-on does not leave the cone |
| Construct / barrier | Ice Wall (B2) | Not dodged — it's terrain. But the reposition blink can put the boss on the far side |
| Tether (multi-target) | Glacial Chain (B3) | **Snaps the tether.** The chain must be re-established. Re-tethering after the 0.4s works |
| AoE burst + conditional | Shatter Snap (B4) | Not dodged. The freeze lands — this is the answer to the boss |
| Paint transformation | Permafrost (B5) | Not dodged. Ground state, and the root catches it mid-slide |
| Screen freeze | Absolute Zero (B6) | Not dodged |
| Instant self-heal | Mending Drop (G1) | No interaction |
| Life-drain tether | Vine Tether (G2) | **Snaps the tether**, same as Glacial Chain |
| Absorb barrier | Verdant Shield (G3) | No interaction |
| Paint expansion | Overgrowth (G4) | Not dodged |
| Reactive / thorns | Thorn Mantle (G5) | Not dodged. The counter-slash puts the boss in contact — Paper Turn feeds the thorns |
| Ultimate heal + conversion | Life Canvas (G6) | Not dodged |
| Auto-targeting | Static Jolt (Y1) | **Dodged.** See below — the guaranteed hit is not guaranteed here |
| Movement trail | Slick Trail (Y2) | Not dodged. Ground |
| Blink / teleport | Flash Step (Y3) | No interaction. The paint at both ends is ground |
| Displacement / knockback | Gale Push (Y4) | Not dodged. The Sketch is the lightest boss and gets pushed furthest |
| Paint consumption | Overcharge (Y5) | No interaction |
| Vortex | Velocity Storm (Y6) | Not dodged |
| Arcing projectile | Toxic Lob (P1) | **Direct hit dodged, splash is not.** The vial passes through and still lands |
| Expanding autonomous zone | Plague Creep (P2) | Not dodged |
| AoE + spread mechanic | Contagion (P3) | Not dodged |
| Autonomous moving entity | Miasma Cloud (P4) | Not dodged — it drifts, it doesn't arrive. The boss can outrun it instead |
| Paint activation | Blight Bloom (P5) | Not dodged |
| Conditional chain reaction | Blight Cascade (P6) | Not dodged, but the affliction has to already be on the boss |
| Instant self-buff | Quick Coat (O1) | No interaction |
| Single-target mark | Blaze Mark (O2) | **Dodged.** Losing the mark is a real cost — bait first |
| Summon / construct | War Banner (O3) | No interaction. The banner is terrain and the boss can attack it |
| Multi-projectile scatter | Ember Volley (O4) | **First grenade dodged, the other four land** |
| Paint amplification (channel) | Amplify (O5) | No interaction |
| Transformation | Berserker's Canvas (O6) | No interaction. Faster casting burns through the 3s cooldown sooner |

### Static Jolt Loses to Paper Turn

Static Jolt (Yellow T1) is the game's only auto-targeting spell and is described
everywhere else as a guaranteed hit. **Paper Turn is the exception, and it is
deliberate.** The bolt auto-acquires the boss and still passes through an edge-on
target — auto-aim solves *aiming*, and the Sketch's defense is not an aiming
problem. This is the one encounter that punishes a pure Static Jolt primary, and
it is the clearest possible teacher for the fight's actual lesson: bring area
damage or ground paint.

### Player Counterplay

- **Use AoE spells**. AoE spells can't be Paper Turned. This boss teaches the player to diversify their spell loadout.
- **Bait the dodge, then fire**. Throw a cheap single-target spell to trigger Paper Turn, then hit with your real damage spell during the 3s cooldown.
- **Paint the ground**. Trail and zone spells can't be dodged. Standing-on-paint effects (blue slow, red and purple ticks) still work because The Sketch has to touch the ground. Boss slow resistance still applies — blue gives ×0.75, not ×0.5.
- **Rapid fire**. Multi-projectile spells like Ember Volley (Orange T4) trigger Paper Turn with the first grenade; the remaining four connect during the cooldown.
- The counter-slash after the dodge is actually a brief moment where the boss is committed to an animation — advanced players can dodge the counter and punish.

---

## Attack Pattern 4: Eraser Slide

**The color drain attack — mobile, fast, paints the world gray.**

Unlike the Megablob's stationary vacuum, The Sketch drains color by *running over it*. It drops low to the ground and skates rapidly across the arena, and every painted surface it passes over is wiped clean — erased back to gray. It's an eraser on a page.

### Behavior

1. **Telegraph**: The Sketch drops into a low crouch, limbs splayed out. Lines along its body thicken. ~0.5s tell.
2. **Slide**: The boss launches into a fast, sweeping slide across the arena floor.
   - Moves at ~2.3× player speed (faster than its normal 1.43×)
   - Follows a path that prioritizes painted ground — it seeks out your paint
   - Leaves a white/gray clean streak behind it wherever it goes
   - Duration: 3-4 seconds of continuous sliding
   - Slight homing toward painted areas, but follows smooth curves — not sharp turns
3. **Drain effect**: Any paint the boss slides through is instantly erased. Ground returns to unpainted state. Player buffs from that paint are immediately lost.
4. **Speed ramp**: The more paint the boss erases during the slide, the faster it moves. Heavy painting = longer, faster eraser slide. Light painting = shorter, slower slide.
5. **End**: The boss skids to a stop. ~0.8s recovery as it stands back up. Damage window.

### What Gets Erased

- All paint colors in the slide path (width of ~2-3 units around the boss's path)
- Narrows strip erasure, not a wide radius like Megablob's vacuum
- Strategic: erases a *line* through your paint rather than a *circle*

### What Does NOT Happen

- Does not deal direct damage to the player (if it passes through you, no hit)
- Does not erase paint damage / restoration progress on the boss itself
- Does not affect Thanks orbs on the ground
- Does not pull or displace the player

### Damage During the Slide

Eraser Slide is a committed channel and takes the canon channel rule from
[combat-math.md](combat-math.md):

- **Not interruptible.** The slide always runs its full duration.
- **Direct spell damage stays at full value** throughout. The slide is a free
  damage window for anything you can actually land on a moving target.
- **Ground-paint tick damage against the boss is reduced 90%** while it slides.
  The boss is driving through your paint and eating it, not standing in it —
  laying a red carpet on its likely path is worth doing, but it will not shred
  the boss on its own.
- Bosses **resist slows 50%** at all times: blue paint gives ×0.75 speed, not
  ×0.5. Blue on the slide path shortens the slide; it does not stop it.

### Contrast with Megablob's Color Drain

| | Megablob Vacuum | Sketch Eraser Slide |
|---|---|---|
| Boss movement | Stationary | Racing across arena |
| Area shape | Large circle (~10-20 unit radius) | Narrow path (~2-3 unit width) |
| Duration | 5s channel | 3-4s slide |
| Drain volume | Massive — wipes a whole area | Surgical — cuts lines through paint |
| Damage window | Long (boss is stationary) | Short (0.8s at end only) |
| Player response | Stand and fight during channel | Chase the boss / repaint the lines |
| Speed | Fixed | Accelerates with more paint eaten |

### Player Counterplay

- **Don't over-paint in one area**. Spread your paint out so one slide can't erase all your buffs.
- **Chase and punish at the end**. The 0.8s skid-stop is the window.
- **Repaint quickly**. The erased path is narrow — a single trail spell (like Slick Trail) can restore most of it.
- **Let it go sometimes**. If the boss is erasing paint far from where you're fighting, it's also far from *you* — use that time to heal or reposition.

---

## Phase Progression

The Sketch fights in a flowing, unpredictable pattern rather than rigid phases. But as HP drops, the tempo increases.

### Phase 1: 100%-65% HP — Testing

- Alternates between **Scribble Dash** and **Needle Spray** with generous pauses between attacks (~1.5s)
- **Paper Turn** is active but on a long cooldown (4s)
- **Eraser Slide** used once, early, as an introduction to the mechanic
- The boss is "feeling the player out" — circling, strafing, attacking from range
- Teaches the player: you need AoE to hit this thing reliably

### Phase 2: 65%-30% HP — Pressure

- Attack chains begin: **Scribble Dash** immediately into **Needle Spray** with no gap
- **Paper Turn** cooldown drops to 2.5s — dodges more frequently
- **Eraser Slide** every ~20s, and the boss now actively targets the largest painted areas
- Pauses between attack chains shorten to ~0.8s
- The boss starts mixing in feints — wind-up animations that cancel into a different attack

### Phase 3: 30%-0% HP — Frenzy

- Near-constant aggression. Attacks chain with almost no pauses.
- **Scribble Dash** becomes 4-5 passes instead of 3
- **Needle Spray** fires two bursts in quick succession (double tap)
- **Paper Turn** cooldown drops to 2.0s
- **Eraser Slide** used aggressively — every ~12s, faster, longer paths
- The Sketch's lines are fraying — it's visibly destabilizing, scribble marks flying off its body. The outline is breaking apart as color forces its way back in.
- The player is close to restoring it. It's fighting harder because the person inside is almost free.

---

## Restoration / Defeat

When The Sketch reaches 0 HP:

1. **Freeze**: The boss stops mid-motion. Its jittery animation halts completely — first time it's been still.
2. **Fill**: Color floods inward from the edges of its outline, like a coloring book being filled in. The sketch lines soften into smooth forms. Features resolve — a face, clothing, expression.
3. **Solidify**: The 2D sketch quality falls away. A fully realized, three-dimensional person stands where the outline was. A performer — maybe a juggler or acrobat — blinking, looking at their own hands.
4. **Thanks**: Extended gratitude moment. Unique dialogue reflecting their experience ("I was... trapped in the lines. I could see everything but couldn't stop moving."). Possibly demonstrates a brief acrobatic move — a flip or bow — as their restored self.
5. **Reward**: Thanks orbs burst outward. Fewer than Megablob (it's a smaller entity) but higher-value orbs. First clear grants a large one-time Color bonus, larger than the Megablob's — exact value lives in the Color economy doc.

---

## Arena Considerations

The Sketch fight plays best in a more open arena than the Megablob:
- Needs room to dash and slide
- Pillars or obstacles could create interesting play (boss slides around them, player uses them as cover from Needle Spray)
- The open space makes the Eraser Slide more dramatic — long sweeping paths across painted ground

---

## Design Decisions

- **Paper Turn tell**: No visual tell before activation. The dodge itself is the feedback. Players learn through experience not to spam single projectiles and to use AoE or bait-then-fire strategies.
- **Eraser Slide interruptibility**: Not interruptible. Always runs its full duration. The counterplay is punishing during the 0.8s recovery window at the end.
- **Scribble Dash ground effect**: Yes — Scribble Dash leaves fading charcoal marks on the ground where the boss dashed. Cosmetic only, no gameplay effect. Adds visual flair.
- **Needle Spray paint erasure**: Yes — Needle Spray projectiles leave tiny paint-erasing dots where they land. Minor paint pressure, thematically consistent with the grayscale theme.
- **Boss spawn trigger**: A run is 9 escalating waves followed by exactly one boss finale. The Sketch is that finale once the Megablob has been beaten, and stays it until the Sketch is beaten. Ladder order: Megablob → Sketch → Palette → Dr. Grayscale. After the first Dr. Grayscale clear, the pre-run boss picker makes the Sketch selectable at will; harder bosses pay more Color.
