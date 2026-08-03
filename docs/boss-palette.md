# Boss: The Palette

## Overview

The Palette is the third rung of the boss ladder and a fundamentally different kind of threat. It becomes a run's finale once the player has beaten The Sketch. The Megablob removes paint by vacuuming it up. The Sketch removes paint by skating over it. The Palette doesn't remove paint at all — it **corrupts** it. Your paint is still on the ground, but it's working against you now. Your buff zones become debuff zones. Your safe ground becomes hostile territory.

This boss is a corrupted painter — a dark mirror of the player. It holds a twisted brush and fights with paint of its own: inverted, sickly colors that poison the world instead of restoring it. Where the player paints life, The Palette paints corruption.

The fight isn't a test of reflexes (Megablob) or precision (Sketch). It's a **territory war**. The player must balance dealing damage to the boss with reclaiming corrupted ground before the debuffs stack up and overwhelm them. It's a chess match fought with paintbrushes.

**Design contrast across all three bosses:**

| | Megablob | The Sketch | The Palette |
|---|---|---|---|
| Archetype | Brute | Assassin | Controller |
| Speed | Slow | Fast | Medium |
| Damage style | Few heavy hits | Many light hits | Indirect / environmental |
| Core challenge | Survive | Land your hits | Manage the arena |
| Paint threat | Erases (vacuum) | Erases (slide) | Corrupts (inverts) |
| Player response | Repaint empty ground | Repaint narrow paths | Repaint over corrupted zones |

---

## Visual Identity

- **Form**: Human-sized, humanoid. Wears the tattered remains of a painter's smock. One hand grips a long, gnarled brush that drips with dark iridescent paint. The silhouette should read as a twisted version of the player — a warning of what corruption does to someone who wields color.
- **Color**: Oil-slick iridescence. Shifting dark purples, greens, and blues that look *wrong* — like color that's gone rancid. Not grayscale like other corrupted enemies. This boss has color, but it's been inverted and poisoned.
- **Movement**: Deliberate and considered. Not fast, not slow. Moves with the careful intention of someone placing brushstrokes. Steps are precise.
- **Restoration visual**: As the boss takes damage, the sickly iridescence is gradually replaced by true, warm color. The twisted smock becomes a clean artist's outfit. The gnarled brush straightens. By the end, it looks like a proper painter — the person Dr. Grayscale corrupted first to weaponize art itself.

---

## Stats

Source: [combat-math.md](combat-math.md). Speeds are ratios of player base speed
(1.00×); the absolute value lives in `player.gd` and is tuned there only.

| Stat | Value | Notes |
|---|---|---|
| HP | **4,800** | 90 raw player DPS × 0.55 uptime × ~97s target fight |
| Contact damage | 10 | Not a melee-focused boss |
| Move speed | **0.86×** | Medium. Doesn't chase aggressively or flee — it repositions |
| Damage interval | 0.5 | Standard |

---

## Core Mechanic: Corrupted Paint

Before detailing the attacks, it's important to understand what corrupted paint *is*, because three of the four attacks create or spread it.

**Corrupted paint is player paint that's been inverted.** It stays on the ground, keeps its color (darkened/shifted), and keeps its magnitude. What flips is **who the effect targets**. Corruption does not change the effect; it changes the victim.

Magnitudes are the canon ground-paint values from [combat-math.md](combat-math.md):

| Paint | Normal effect | Corrupted effect |
|---|---|---|
| Red | Enemies in it take 5 restoration/s | **Player** in it takes 5 damage/s |
| Blue | Enemies in it move at ×0.5 | **Player** in it moves at ×0.5 |
| Purple | Enemies in it take 3 restoration/s | **Player** in it takes 3 damage/s |
| Green | Player heals 1 HP/s | **Enemies** in it regain 1 corruption/s |
| Yellow | Player moves at ×1.5 | **Enemies** in it move at ×1.5 |
| Orange | Player attacks at ×1.5 speed | **Enemies** in it attack at ×1.5 speed |

Two consequences worth stating plainly:

- Corrupted red, blue and purple turn the player's own restoration zones into a
  hazard field. This is the pressure half of the fight.
- Corrupted green, yellow and orange hand the player's buffs to the enemy side —
  including the Palette itself and its brush minions. A corrupted green carpet
  under the boss is actively undoing your damage at 1 HP/s.

Corruption never grants the player an offensive bonus. There is no "take more
damage, deal more damage" trade here — inversion only ever moves an existing
effect to the other side of the fight.

Corrupted paint is visually distinct: darker, with a slight shimmer or oil-slick sheen. The player should be able to tell at a glance that a zone has been corrupted.

**Reclaiming corrupted paint**: The player can paint over corrupted zones with fresh paint to restore them. This costs spell casts and time — the core tension of the fight. Every moment spent repainting is a moment not spent damaging the boss.

---

## Attack Pattern 1: Dark Splatter

**Ranged paint attack that creates corrupted zones.**

The Palette flicks its brush and hurls globs of corrupted paint at the player. On impact with the ground, each glob creates a small corrupted paint zone. These zones persist until the player repaints over them.

### Behavior

1. **Wind-up**: The Palette draws its brush back (~0.4s). The brush tip glows with dark iridescence.
2. **Throw**: Hurls a slow-moving arc of corrupted paint toward the player's position. The glob has a visible travel arc — not instant, not hard to dodge individually.
3. **Splat**: On ground contact, corrupts player paint within a ~2.5 unit radius. If it lands on existing player paint, that paint is corrupted. If it lands on bare ground, nothing happens — corrupted paint can only exist as an inversion of player paint, not created from nothing.
4. **Volley**: Throws 2-3 globs in quick succession, each aimed slightly offset from the player's position to create a spread pattern. The boss isn't trying to hit you directly — it's trying to poison the ground around you.
5. **Recovery**: ~0.8s pause after the volley. Damage window.

### Timing

| Phase | Duration |
|---|---|
| Wind-up | 0.4s |
| Throw interval | 0.5s between globs |
| Total volley (3 globs) | ~1.4s |
| Recovery | 0.8s |

### Damage

- Direct hit from a glob: 12 damage (dodgeable — the main threat is the ground corruption, not the projectile)
- Corrupted zone effects: ongoing, based on which color was corrupted (see table above)

### Player Counterplay

- Dodge the globs — they're slow, arcing projectiles. Sidestep them.
- Note where they land. The ground corruption is the real threat, not the impact.
- Repaint corrupted zones when you have breathing room — don't let them accumulate.
- Punish during the 0.8s recovery.

---

## Attack Pattern 2: Mirror Stroke

**Copies the player's last spell and fires a corrupted version back.**

After the player casts a spell, The Palette mimics it — but twisted. A dark version of whatever the player just used fires back at them. This creates a risk/reward tension: using your strongest spells means facing corrupted versions of them.

### Behavior

1. **Trigger**: Activates ~1.0s after the player casts any spell. The Palette raises its brush and traces the shape of the player's spell in the air.
2. **Mirror**: A corrupted response fires from the boss's position. Spells are mapped to five responses by **delivery mechanism**, never mirrored 1:1. The five responses are fixed boss abilities — the Palette needs no implementation of the player's spell.
3. **Cooldown**: Can only Mirror Stroke once every 5.0s. Won't copy every spell — just one per cycle.

### The Five Responses

| Response | Behavior | Damage |
|---|---|---|
| **Dark Bolt** | Single corrupted projectile at the player, slightly faster than the player's version | Tier-based (table below) |
| **Dark Nova** | Burst centered on the boss, expanding to ~5 units. Corrupts all player paint it touches | Tier-based, halved (area effect) |
| **Dark Shield** | Boss gains a shield absorbing the next player spell. Lasts 2s | None |
| **Dark Trail** | Boss dashes a short line, leaving corrupted paint in its path | Tier-based, on contact during the dash |
| **Dark Smear** | The default. Brush sweeps a flat arc, throwing a crescent of corrupted paint ~8 units at the player. Splashes on landing, corrupting player paint in a ~2 unit radius | Fixed 10 |

**Dark Smear** is the catch-all. Any mechanic that cannot be sensibly mirrored —
and every T5 and T6 spell — produces a Dark Smear instead. It is a boss-owned
attack with fixed values, so no player spell can ever be turned into something
that wasn't costed. **The Palette never mirrors an ultimate.**

### Mechanism Mapping (all 36)

Classes named per the Delivery Mechanism Audit in
[spell-system-design.md](spell-system-design.md).

| Delivery mechanism | Example | Response |
|---|---|---|
| Linear projectile | Splat Shot (R1) | Dark Bolt |
| Bounce / pierce | Ricochet Bolt (R2) | Dark Bolt |
| Arcing projectile | Toxic Lob (P1) | Dark Bolt (arcing) |
| Single-target mark | Blaze Mark (O2) | Dark Bolt |
| Auto-targeting | Static Jolt (Y1) | Dark Bolt — the boss's version also cannot miss |
| Cursor skillshot (delayed) | Crimson Meteor (R3) | Dark Nova, delayed, centered on the player's position at cast |
| Cone / spray | Frost Spray (B1) | Dark Nova |
| AoE burst + conditional | Shatter Snap (B4) | Dark Nova |
| AoE + spread mechanic | Contagion (P3) | Dark Nova |
| Displacement / knockback | Gale Push (Y4) | Dark Nova, with a shove away from the boss |
| Multi-projectile scatter | Ember Volley (O4) | Dark Nova |
| Instant self-heal | Mending Drop (G1) | Dark Shield |
| Absorb barrier | Verdant Shield (G3) | Dark Shield |
| Reactive / thorns | Thorn Mantle (G5) | Dark Shield |
| Instant self-buff | Quick Coat (O1) | Dark Shield |
| Movement trail | Slick Trail (Y2) | Dark Trail |
| Blink / teleport | Flash Step (Y3) | Dark Trail — boss blinks and the line between both points is corrupted |
| Expanding autonomous zone | Plague Creep (P2) | Dark Trail |
| Autonomous moving entity | Miasma Cloud (P4) | Dark Trail |
| Deployable trap | Splatter Mine (R4) | **Dark Smear** — traps are not mirrored |
| Construct / barrier | Ice Wall (B2) | **Dark Smear** — the boss builds nothing |
| Summon / construct | War Banner (O3) | **Dark Smear** — Brush Spawn is the boss's only summon |
| Tether (multi-target) | Glacial Chain (B3) | **Dark Smear** — tethers are Dr. Grayscale's mechanic, not the Palette's |
| Life-drain tether | Vine Tether (G2) | **Dark Smear** |
| Paint expansion | Overgrowth (G4) | **Dark Smear** |
| Paint detonation | Eruption (R5) | **Dark Smear** (T5) |
| Paint transformation | Permafrost (B5) | **Dark Smear** (T5) |
| Paint consumption | Overcharge (Y5) | **Dark Smear** (T5) |
| Paint activation | Blight Bloom (P5) | **Dark Smear** (T5) |
| Paint amplification (channel) | Amplify (O5) | **Dark Smear** (T5) |
| Nova / expanding ring | Inferno Wave (R6) | **Dark Smear** (T6) |
| Screen freeze | Absolute Zero (B6) | **Dark Smear** (T6) |
| Ultimate heal + conversion | Life Canvas (G6) | **Dark Smear** (T6) |
| Vortex | Velocity Storm (Y6) | **Dark Smear** (T6) |
| Conditional chain reaction | Blight Cascade (P6) | **Dark Smear** (T6) |
| Transformation | Berserker's Canvas (O6) | **Dark Smear** (T6) |

Green T4 (Overgrowth) is the one T4 with no sensible mirror — corrupted paint
cannot be "expanded" without inventing a spread rule — so it falls to the
default with the T5/T6 group.

### Damage

Mirror damage is set by the **tier of the mirrored spell**, not by the spell
itself and **not by the player's version of it**:

| Tier mirrored | Dark Bolt / Dark Trail | Dark Nova |
|---|---|---|
| T1 | 8 | 4 |
| T2 | 10 | 5 |
| T3 | 12 | 6 |
| T4 | 15 | 8 |
| T5, T6 | Dark Smear — fixed 10 | — |

Dark Shield deals no damage. Dark Nova's real payload is the corruption, not the
hit. Every response also corrupts player paint it touches.

**Mirrors always use base tier values.** Level-up cards, meta stat upgrades,
paint buffs and marks do not transfer. A maxed-out T4 mirrors at exactly the same
15 damage as a fresh one. This is deliberate: a mirrored spell scaled by player
upgrades was never costed against the player's 100 HP — an upgraded T6 fired back
would simply kill them — and scaling punished the player for progressing, which
is the opposite of what a meta-progression game should reward. Player power
should never be the input to boss damage.

### Player Counterplay

- **Bait with a cheap spell, then use your real one.** Fire a single-target projectile to trigger Mirror Stroke, wait out the 5s cooldown, then cast freely.
- **Your ultimates are safe.** T5 and T6 only ever produce a Dark Smear. There is no reason to hold back your biggest spell out of fear of the mirror.
- **Dodge your own spell.** You know what your spells look like — you know how to avoid them.
- **Time your casts.** If you just triggered Mirror Stroke, you have a 5s window to cast freely.
- **Use movement spells strategically.** If the boss mirrors a trail/movement spell, it creates a corrupted line — but it also locks the boss into a predictable dash path you can punish.

---

## Attack Pattern 3: Taint Wave

**The color drain — an expanding ring that corrupts all paint it touches.**

This is The Palette's signature arena-control move. The boss slams its brush into the ground and sends out a visible wave that radiates outward. Any player-painted ground the wave passes over is corrupted. It doesn't erase paint — it flips it.

### Behavior

1. **Telegraph**: The Palette raises its brush high overhead with both hands (~0.8s). The brush crackles with dark energy. Clear, readable wind-up.
2. **Slam**: Drives the brush into the ground. Impact point creates a dark ripple.
3. **Wave**: A visible ring of dark energy expands outward from the impact point at moderate speed.
   - Expansion speed: ~6 units/second
   - Max radius: ~15 units
   - Wave duration: ~2.5s to reach full radius
   - The wave is a visual ring on the ground — not a wall. It doesn't block movement or deal damage.
4. **Corruption**: Every player-painted surface the wave passes over is instantly corrupted. The color darkens and inverts.
5. **Recovery**: ~1.2s after the wave completes. Boss is stationary during and after the wave. Damage window.

### What It Corrupts

- All player paint within the wave radius
- Unpainted ground is unaffected (nothing to corrupt)
- Already-corrupted paint is unaffected (can't double-corrupt)
- Paint on the boss is unaffected (no HP reversal)

### Damage During the Channel

Canon channel rule, from [combat-math.md](combat-math.md):

- **Not interruptible.** Taint Wave always runs its full duration, wind-up
  through recovery.
- **Direct spell damage stays at full value.** This is the fight's biggest free
  damage window and stays that way.
- **Ground-paint tick damage against the boss is reduced 90%** for the whole
  channel. Pre-painting red under the slam point is still worth doing, it just
  cannot substitute for actually attacking.
- Bosses **resist slows 50%**: blue paint gives the Palette ×0.75 speed, not
  ×0.5. It does not slow the wave itself, which is an effect and not movement.

### Player Counterplay

- **The wave deals no damage.** Don't panic. Let it pass and then repaint.
- **Punish the channel.** The boss is stationary for ~4s total (0.8s wind-up + 2.5s wave + 1.2s recovery). This is the longest damage window in the fight. Land direct hits — your paint ticks are 90% reduced here.
- **Don't repaint during the wave.** Wait until it finishes — repainting mid-wave just gives it more paint to corrupt.
- **Strategic sacrifice.** If most of your paint is near the boss, let it get corrupted and repaint later. If you have important buff zones far from the boss, position the fight to keep the wave radius away from them.

---

## Attack Pattern 4: Brush Spawn

**Summons small minion brush strokes that paint corrupted ground autonomously.**

The Palette summons 2-3 small, fast-moving minions — animated brush strokes that dart around the arena corrupting player paint wherever they find it. Like every corruption effect, they cannot create corrupted paint on bare ground. They expand the boss's territorial control while the player is focused on the main fight.

### Behavior

1. **Summon**: The Palette sweeps its brush through the air, leaving 2-3 glowing streaks. Each streak detaches and becomes an independent minion (~0.6s summon animation).
2. **Minion behavior**: Each brush stroke minion dashes across player-painted ground, corrupting it as they pass.
   - Move speed: 1.7× player (fast, erratic)
   - Corruption width: ~1 unit (thin lines of corruption along their path)
   - Movement pattern: seeks out player-painted areas, ignores bare ground
   - Duration: persist until killed or 15s timer expires
   - If no player paint exists, minions wander aimlessly (no effect on bare ground)
3. **On death**: Restored with a single hit. Pops in a small burst of clean color — satisfying to swat. Drops 1 Thanks orb.

### Minion Stats

| Stat | Value |
|---|---|
| HP | 10 (1-2 hits from any spell — a base T1 does 8) |
| Contact damage | 5 |
| Move speed | 1.7× player |
| Count | 2-3 per summon |

### Summon Cooldown

- Boss summons a new batch every ~15s
- Max 3 minions alive at once (won't summon more until existing ones die or expire)

### Player Counterplay

- **Kill them fast.** They're fragile — one single-target spell or one AoE burst clears them. Don't let them run around painting corruption everywhere.
- **Prioritize or ignore strategically.** If they're painting far from your buff zones, you can focus on the boss. If they're corrupting your green heal zone, drop what you're doing and swat them.
- **AoE is king.** An AoE spell can pop all 2-3 minions if they're clustered. They tend to spawn near the boss, so a well-timed Nova right after the summon animation can clear the whole batch.
- **Free Thanks.** Each one drops a Thanks orb. They're mini-rewards for staying on top of the adds.

---

## Phase Progression

### Phase 1: 100%-65% HP — Establishing Control

- Opens with **Dark Splatter** to lay down initial corrupted zones
- **Brush Spawn** used once to introduce the minion mechanic
- **Mirror Stroke** active but easy to bait (long cooldown)
- **Taint Wave** used once, small radius (~10 units)
- Pace is measured. The boss is a strategist — it's setting up the board.
- Player learns: I need to manage the ground, not just hit the boss.

### Phase 2: 65%-30% HP — Tightening the Noose

- **Dark Splatter** volleys increase to 4-5 globs, faster throws
- **Brush Spawn** every ~12s. Minions move faster and paint wider trails.
- **Mirror Stroke** cooldown drops to 4s
- **Taint Wave** radius increases to ~18 units. Used every ~18s.
- The arena gets harder to keep clean. Corrupted zones overlap. The player is forced to make triage decisions about which zones to reclaim.
- The boss starts combining attacks: Taint Wave followed immediately by Brush Spawn (corrupts your paint, then sends minions to paint more corruption before you can recover).

### Phase 3: 30%-0% HP — The Canvas Turns

- The arena is a warzone of corrupted and clean paint. The visual contrast is dramatic.
- **Dark Splatter** fires continuously while moving — no more standing still to throw
- **Brush Spawn** summons 3 minions every ~10s
- **Mirror Stroke** cooldown drops to 3s and now copies with a slight damage/size increase
- **Taint Wave** radius covers nearly the entire arena (~22 units). Used every ~15s.
- The boss's iridescence is cracking. True colors bleed through the oil-slick surface. Its brush strokes are becoming less controlled — the painter inside is fighting back.
- **Desperation mechanic**: At 10% HP, the boss channels one final massive Taint Wave that corrupts *everything*. The entire arena goes dark. The player has to finish the fight on fully corrupted ground with every debuff active. It's the final push — can you end it before the corruption ends you?

---

## Restoration / Defeat

When The Palette reaches 0 HP:

1. **Cleanse**: The boss drops its brush. The twisted brush clatters to the ground and dissolves into clean color. The oil-slick iridescence across the boss's body cracks and peels away like a shell.
2. **Purge**: A wave of clean, vibrant color explodes outward from the boss — the reverse of a Taint Wave. Every corrupted zone on the arena is purified. Every bare patch gets painted in vivid, warm color. The entire arena transforms from a battlefield into something beautiful.
3. **Restoration**: The corrupted painter is restored. A person in a clean artist's smock stands where the boss was, looking down at their hands — hands that were just used to destroy. The emotional beat is heavier here: this was someone like the player, someone who painted, and Dr. Grayscale turned their gift into a weapon.
4. **Thanks**: Extended moment. The restored painter might say something like: "My brush... he made me paint *over* everything. I could feel the colors screaming." First clear grants a large one-time Color bonus, the largest of the three non-final bosses — exact value lives in the Color economy doc. Color buys spells and permanent stat upgrades, so the payout reads as the painter handing their craft back to the player. There is no separate brush-upgrade or extra-color system.
5. **Reward**: Large Thanks orb burst. The arena purification itself is a reward — every zone is now a buff zone.

---

## Narrative Significance

The Palette is the most thematically loaded boss. The Megablob is a brute made of stolen color. The Sketch is a person drained to nothing. But The Palette is a person whose *talent* was corrupted — an artist forced to unmake instead of create. The fight is a conversation between two painters, one free and one enslaved.

This is the boss where the player should understand what Dr. Grayscale actually does: he doesn't just steal color. He *weaponizes* people against the things they love.

---

## Design Decisions

- **Boss spawn trigger**: A run is 9 escalating waves followed by exactly one boss finale. The Palette is that finale once The Sketch has been beaten. Ladder order: Megablob → Sketch → Palette → Dr. Grayscale. After the first Dr. Grayscale clear, the pre-run boss picker makes the Palette selectable at will; harder bosses pay more Color.
- **Cleaning corrupted paint**: Any color can overwrite corrupted paint. The player does not need to repaint with the original color — any spell that paints the ground will reclaim a corrupted zone.
- **Corrupted paint vs. enemies**: Corruption inverts *who the effect targets*, so both sides are in play. Corrupted red, blue and purple turn on the player. Corrupted green, yellow and orange transfer the player's buffs to the Palette and its brush minions. It is a genuinely double-edged hazard, and reclaiming a corrupted green zone under the boss matters as much as clearing a corrupted red one under yourself.
- **Mirror Stroke scaling**: No. Mirrors use base tier values only — see the damage table above. Player upgrades never feed boss damage.
- **Movement behavior**: Confirmed — The Palette holds its ground and repositions strategically. It does not flee from the player or charge aggressively.
- **10% HP desperation wave**: Not interruptible. The desperation Taint Wave always fires and corrupts the entire arena. However, the channel time is a damage window — a strong player could kill the boss before the corrupted ground matters.
