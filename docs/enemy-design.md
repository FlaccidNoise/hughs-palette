# Enemy Design Document

## Core Fantasy

**You are not fighting enemies. You are rescuing corrupted townspeople.**

Dr. Grayscale has drained the color — the life force — from the people of the world. They wander as hollow, hostile shells: aggressive not out of malice, but because they've been stripped of everything that made them *them*. They are effectively zombies, but their condition is reversible.

The player's paint-based spells don't deal "damage" in the traditional sense. They restore color. Each hit pushes a corrupted townsperson closer to who they once were. When fully restored, the enemy doesn't die — they *wake up*. They become a normal NPC, express gratitude, and flee to safety.

**The battlefield is a rescue operation, not a slaughter.**

---

## Enemy Lifecycle

Every enemy follows a five-phase lifecycle:

### 1. Corrupted (Active Threat)
- The enemy is fully desaturated / grayscale
- Hostile AI is active — they attack the player
- This is the current "alive" state in existing gameplay

### 2. Partially Restored (Mid-Fight)
- As the enemy takes paint "damage," color bleeds back into their model
- Visual progression: grayscale → muted tones → increasingly vivid
- Behavior may shift subtly (attacks become less aggressive, movements more erratic/confused as the person "inside" starts to surface)
- This phase is a visual feedback loop — the player can see their progress on each enemy

### 3. Restored (Defeat Trigger)
- HP reaches zero → the enemy is fully re-colored
- The hostile AI state ends immediately
- A brief "awakening" moment plays: the enemy staggers, looks around, recognizes where they are

### 4. Grateful NPC (Post-Restoration)
- The enemy's model/sprite swaps to (or transitions into) a normal townsperson appearance
- They face the player, display a thanks reaction:
  - Speech bubble ("Thank you!", "I can see color again!", "What happened to me?")
  - Emote animation (wave, bow, relieved collapse, etc.)
- This moment should feel *rewarding* — it's the payoff for the encounter

### 5. Departure (Cleanup)
- After their thanks moment, the NPC runs toward the nearest screen edge / exit point
- They move faster than enemies (they're motivated — they're free)
- Once off-screen, they despawn

---

## Visual Language

### Color as Health Bar

The enemy's saturation level *is* their health bar. No floating HP numbers needed if the visual read is strong enough.

| Restoration % | Appearance | Behavioral Cue |
|---|---|---|
| 0% | Fully grayscale, dark, dripping shadow | Full aggression, fast attacks |
| 25% | Faint color hints at edges | Unchanged aggression |
| 50% | Muted but recognizable hues | Occasional hesitation mid-attack, brief pauses |
| 75% | Mostly colored, some gray patches | Slower attacks, confused movement patterns |
| 100% | Full vibrant color | Awakening — hostility ends |

### Corrupted vs. Restored Contrast

The before/after should be dramatic:
- **Corrupted**: Hunched posture, jerky movement, shadowy particle effects, distorted features
- **Restored**: Upright posture, smooth movement, warm particle burst on restoration, recognizable human features

---

## Enemy Stats

### Current Types

| Stat | Blob (melee) | Ranged (kiter) |
|------|-------------|----------------|
| **HP** | 20 | 30 |
| **Contact damage** | 10 | 5 |
| **Projectile damage** | — | 6 |
| **Move speed** | 2.5 | 2.5 |
| **Lunge speed** | 14.0 | — |
| **Lunge range trigger** | 5 units | — |
| **Lunge windup** | 0.3s | — |
| **Post-lunge cooldown** | 1.0s | — |
| **Attack range** | Melee (lunge) | ~10 units |
| **Damage interval** | 0.5s | 1.5s (between shots) |
| **Shot wind-up** | — | 0.35s rear-up + violet glow, inside the 1.5s interval; aim resolves at release |
| **Thanks dropped** | 1 | 2 |

**Damage reference vs. 100 HP player**: Blob hit = 10% HP. Ranged projectile = 6% HP. Individually manageable, dangerous in groups.

**Restoration reference**: Splat Shot = 8 restoration (canon anchor in [combat-math.md](combat-math.md)): Blob in 2-3 hits, Ranged in 3-4 hits.

### Future Types (Estimates — Tuning TBD)

| Stat | Tank | Swarm | Corruptor | Elite |
|------|------|-------|-----------|-------|
| **HP** | 80-100 | 8-10 | 25-35 | 150-200 |
| **Contact damage** | 15 | 5 | 8 | 20 |
| **Move speed (ratio)** | 0.43× | 1.14× | 0.86× | 0.71× |
| **Thanks dropped** | 4 | 1 each | 3 | 8 |
| **Key trait** | Slow, high HP, body-blocks | Weak, fast, appears in groups of 5-8 | Corrupts player paint on the ground (same rules as Palette corruption) | Mini-boss patterns, rare spawn |

Speeds are ratios of player base speed; Thanks values are canon in
[combat-math.md](combat-math.md). Corruptors appear from mid-run onward — they
are the standing counter-pressure to permanent paint (locked 2026-08-02).
Wave scaling for all types: `HP = base × 1.12^(wave-1)`,
`damage = base × 1.05^(wave-1)` (see combat-math.md).

---

## Enemy Archetypes as Townspeople

Each enemy type maps to a townsperson role. This gives the restoration moment personality.

| Enemy Type | Combat Behavior | Townsperson Identity | Restoration Flavor |
|---|---|---|---|
| Blob (melee rusher) | Charges and lunges | Laborer / Farmer | Stands up tall, stretches, thanks you with a firm nod |
| Ranged (kiter) | Keeps distance, fires projectiles | Scholar / Merchant | Adjusts glasses/hat, looks confused, stammers thanks |
| *Future: Tank* | Slow, high HP, body-blocks | Blacksmith / Guard | Flexes restored arms, salutes the player |
| *Future: Swarm* | Weak, appears in groups | Children / Animals | Cluster together after restoration, run off as a group |
| *Future: Corruptor* | Corrupts player paint on the ground | Corrupted Artist / Apprentice | Looks at restored paint in wonder, thanks the player tearfully |
| *Future: Elite* | Mini-boss patterns | Town Elder / Leader | Longer gratitude moment, drops a large Thanks payout (there is no item system) |

---

## Mechanical Implications

### What Changes from Current Implementation

1. **`enemy_died` signal → `enemy_restored` signal**: Rename to reflect the narrative. The enemy didn't die — they were saved.

2. **Death animation → Restoration sequence**: Instead of a death/despawn, trigger a multi-step sequence:
   - Color flood effect (rapid saturation from gray to full color)
   - Brief stagger / awakening animation
   - Swap to NPC behavior tree (face player, emote, flee)

3. **Corpse cleanup → NPC departure**: No bodies on the ground. Restored NPCs run off-screen and despawn after exiting the visible area.

4. **XP / Rewards**: Restoration drops Thanks orbs (see [thanks-system.md](thanks-system.md)). Thanks are the in-run XP currency used for stat and spell upgrades via a Vampire Survivors-style level-up system.

### Paint Integration

All 6 paint colors (see [spell-system-design.md](spell-system-design.md)) restore enemies equally — there are no type matchups. However, ground paint effects still apply during combat:
- Blue paint on the ground slows corrupted enemies walking through it
- Purple paint on the ground deals DoT to corrupted enemies standing in it
- Red paint on the ground deals tick damage to corrupted enemies
- Orange/Green/Yellow paint on the ground buffs the player, not enemies

### Spawning Narrative

The current spawner places enemies in a ring around the player. Narratively:
- Corrupted townspeople are drawn *toward* color (toward the player) like moths to flame
- They attack because the corruption compels them to snuff out what they've lost
- This explains why they keep coming — Dr. Grayscale's corruption drives them to destroy the very thing that could save them

---

## Emotional Design Goals

1. **Every encounter should feel like a rescue, not a kill**
   - The thanks moment is the reward, not the "defeat"
   - Players should feel heroic, not violent

2. **The world gets brighter as you play**
   - The player's paint accumulates on the ground over the course of a wave, making the arena increasingly vibrant
   - Contrast: the start of a wave is bleak and gray; the end is colorful from the player's paint coverage

3. **Enemy aggression should feel tragic, not threatening**
   - These aren't monsters choosing to attack — they're people who can't help it
   - Sound design: corrupted enemies could have distorted human voices (muffled cries, garbled speech) that clarify into real words as they're restored

4. **The player is a healer with a paintbrush, not a warrior with a weapon**
   - Spell names, UI language, and feedback should reinforce restoration over destruction
   - "Damage dealt" → "Color restored"
   - "Enemies killed" → "Townspeople saved"

---

## Design Decisions

- **Enemy spawning**: Enemies spawn from off-screen. No visible corruption source in the arena. The narrative context (why enemies are corrupted, who Dr. Grayscale is, etc.) is conveyed through a cutscene or comic strip before gameplay — TBD format.
- **Restored NPCs**: No post-restoration gameplay role. They drop Thanks, run off-screen, and despawn. No returning as allies or quest-givers. Exception: Dr. Grayscale's Phase 4 summons the townspeople restored during the current run (see boss-dr-grayscale.md).
- **Restored NPCs are fully non-interactive** (locked 2026-08-02): no collision, immune to everything, walk through enemies, player, and projectiles. Diegetically normal for this world — they just want to thank the player and get off-screen. Departure speed 1.2× player base.
- **Ceremony density**: Every restoration plays the full lifecycle regardless of how many trigger at once. No cap, no downgraded ceremony for trash mobs. Non-interactivity above is what makes this safe.
- **Re-corruption**: Not possible. Once an enemy is fully restored, they are invincible during their departure. No mechanic for corrupted enemies to undo restoration.
- **Paint color vs. enemy type**: No type matchups. All paint colors restore all enemy types. Different spells restore different amounts based on the spell's design and tier, not color-vs-enemy-type rock-paper-scissors.
- **Experience / reward system**: Handled by the Thanks system (see [thanks-system.md](thanks-system.md)). Thanks orbs are in-run XP dropped on enemy restoration.
