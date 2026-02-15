# Boss: The Palette

## Overview

The Palette is the third boss and a fundamentally different kind of threat. The Megablob removes paint by vacuuming it up. The Sketch removes paint by skating over it. The Palette doesn't remove paint at all — it **corrupts** it. Your paint is still on the ground, but it's working against you now. Your buff zones become debuff zones. Your safe ground becomes hostile territory.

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

| Stat | Value | Notes |
|---|---|---|
| HP | ~350-400 | Between Megablob and Sketch |
| Contact damage | 10 | Not a melee-focused boss |
| Move speed | 3.0 | Medium. Doesn't chase aggressively or flee — it repositions |
| Damage interval | 0.5 | Standard |

---

## Core Mechanic: Corrupted Paint

Before detailing the attacks, it's important to understand what corrupted paint *is*, because three of the four attacks create or spread it.

**Corrupted paint is player paint that's been inverted.** It stays on the ground, keeps its color (darkened/shifted), but its buff effect is reversed:

| Normal Paint | Normal Buff | Corrupted Effect |
|---|---|---|
| Red | 2x damage dealt | 1.5x damage *taken* |
| Yellow | 1.5x move speed | 0.6x move speed (slowed) |
| Orange | 1.5x attack speed | 0.6x attack speed |
| Green | 1 HP/sec heal | 1 HP/sec poison (DoT) |
| Blue | Slows enemies | Slows *player* |
| Purple | DoT to enemies | DoT to *player* |

Corrupted paint is visually distinct: darker, with a slight shimmer or oil-slick sheen. The player should be able to tell at a glance that a zone has been corrupted.

**Reclaiming corrupted paint**: The player can paint over corrupted zones with fresh paint to restore them. This costs spell casts and time — the core tension of the fight. Every moment spent repainting is a moment not spent damaging the boss.

**Enemies on corrupted paint**: Corrupted paint does *not* debuff other enemies. If adds are present, they're unaffected by corrupted zones. Only the player suffers.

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
- Corrupted zone debuffs: ongoing, based on which color was corrupted (see table above)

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
2. **Mirror**: A corrupted copy of the spell fires toward the player from the boss's position. Spells are mapped to categories, not mirrored 1:1 for all 36 spells:
   - **Single projectile spells** (Splat Shot, Frost Bolt, Toxic Shot, etc.) → **Dark Bolt**: single corrupted projectile, slightly faster than the player's version
   - **AoE / burst spells** (Burst Ball, Freeze Snap, Plague Burst, etc.) → **Dark Nova**: AoE burst centered on the boss that expands outward. Corrupts all paint it touches rather than dealing damage.
   - **Defensive / buff spells** (Quick Coat, Verdant Shield, Mending Drop, etc.) → **Dark Shield**: boss gains a brief shield that absorbs the next player spell. Lasts 2s.
   - **Movement / trail spells** (Swift Streak, Slick Trail, Flash Step, etc.) → **Dark Trail**: boss dashes in a short line, leaving corrupted paint in its path.
3. **Cooldown**: Can only Mirror Stroke once every 5.0s. Won't copy every spell — just one per cycle.

### Damage

- Dark Bolt: 10 damage on direct hit
- Dark Nova: No direct damage, but corrupts all player paint in its radius (~5 units)
- Dark Shield: No damage, absorbs one spell
- Dark Trail: 8 damage on contact with the boss during the dash, plus corrupted ground

### Player Counterplay

- **Bait with a cheap spell, then use your real one.** Fire a single-target projectile to trigger Mirror Stroke, wait out the 5s cooldown, then cast freely.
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

### Player Counterplay

- **The wave deals no damage.** Don't panic. Let it pass and then repaint.
- **Punish the channel.** The boss is stationary for ~4s total (0.8s wind-up + 2.5s wave + 1.2s recovery). This is the longest damage window in the fight.
- **Don't repaint during the wave.** Wait until it finishes — repainting mid-wave just gives it more paint to corrupt.
- **Strategic sacrifice.** If most of your paint is near the boss, let it get corrupted and repaint later. If you have important buff zones far from the boss, position the fight to keep the wave radius away from them.

---

## Attack Pattern 4: Brush Spawn

**Summons small minion brush strokes that paint corrupted ground autonomously.**

The Palette summons 2-3 small, fast-moving minions — animated brush strokes that dart around the arena painting corrupted paint on bare ground. They expand the boss's territorial control while the player is focused on the main fight.

### Behavior

1. **Summon**: The Palette sweeps its brush through the air, leaving 2-3 glowing streaks. Each streak detaches and becomes an independent minion (~0.6s summon animation).
2. **Minion behavior**: Each brush stroke minion dashes across player-painted ground, corrupting it as they pass.
   - Move speed: 6.0 (fast, erratic)
   - Corruption width: ~1 unit (thin lines of corruption along their path)
   - Movement pattern: seeks out player-painted areas, ignores bare ground
   - Duration: persist until killed or 15s timer expires
   - If no player paint exists, minions wander aimlessly (no effect on bare ground)
3. **On death**: Restored with a single hit. Pops in a small burst of clean color — satisfying to swat. Drops 1 Thanks orb.

### Minion Stats

| Stat | Value |
|---|---|
| HP | 10 (1-2 hits from any spell) |
| Contact damage | 5 |
| Move speed | 6.0 |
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
4. **Thanks**: Extended moment. The restored painter might say something like: "My brush... he made me paint *over* everything. I could feel the colors screaming." They hand the player something — a unique brush upgrade, a new paint color, or a permanent buff. This reward should feel significant. You didn't just beat a boss; you saved a fellow artist.
5. **Reward**: Large Thanks orb burst. The arena purification itself is a reward — every zone is now a buff zone.

---

## Narrative Significance

The Palette is the most thematically loaded boss. The Megablob is a brute made of stolen color. The Sketch is a person drained to nothing. But The Palette is a person whose *talent* was corrupted — an artist forced to unmake instead of create. The fight is a conversation between two painters, one free and one enslaved.

This is the boss where the player should understand what Dr. Grayscale actually does: he doesn't just steal color. He *weaponizes* people against the things they love.

---

## Design Decisions

- **Cleaning corrupted paint**: Any color can overwrite corrupted paint. The player does not need to repaint with the original color — any spell that paints the ground will reclaim a corrupted zone.
- **Corrupted paint vs. enemies**: Corrupted paint only affects the player. Enemies walk through it unaffected. It is not a double-edged hazard.
- **Mirror Stroke scaling**: Yes — Mirror Stroke scales with the player's spell upgrades. If the player has a Level 3 PaintBolt, the Dark Bolt mirrors at Level 3 power. Stronger player = stronger mirrors.
- **Movement behavior**: Confirmed — The Palette holds its ground and repositions strategically. It does not flee from the player or charge aggressively.
- **10% HP desperation wave**: Not interruptible. The desperation Taint Wave always fires and corrupts the entire arena. However, the channel time is a damage window — a strong player could kill the boss before the corrupted ground matters.
