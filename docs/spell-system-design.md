# Spell System Design Document

## Overview

36 total spells (6 colors × 6 tiers). 4 active slots. Any spell in any slot. Paint the world, restore the lost, feel powerful.

### Thematic Context

The townspeople have been drained of color — turned into grey, corrupted husks. They aren't evil; they're suffering. Every spell the player casts is an act of restoration. When a paintball hits a corrupted enemy, it's not violence — it's healing. The color seeps back in, the corruption fades, and the person underneath is freed. "Defeating" an enemy means restoring them. The Thanks orbs they drop are literal gratitude.

This reframes the entire power fantasy: the player isn't a destroyer, they're a healer operating at massive scale. A T6 spell that paints half the arena isn't a nuke — it's a wave of liberation. The bigger and flashier the spell, the more color floods back into the world, and the more people you save at once. That's what makes the player feel like a god — not carnage, but mass restoration.

Mechanically, "damage" = "restoration energy." Higher damage means faster restoration. Enemy HP represents corruption — reducing it to zero means the corruption is fully cleansed and the person is freed.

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

Bright, saturated, friendly. Designed for maximum contrast when splattered together. The world starts grey and corrupted — every splash of color is a visible mark of the player's progress.

| Color | Hex | Theme | Role | Ground Paint Effect |
|-------|-----|-------|------|-------------------|
| Red | `#FF4757` | Fire | Direct restoration | Corrupted enemies standing in it are restored faster (tick damage) |
| Orange | `#FF9F43` | Ember / Forge | Offense buffs | Player gains attack speed |
| Green | `#2ED573` | Nature / Growth | Player healing | Player heals over time |
| Yellow | `#FECA57` | Lightning / Wind | Mobility | Player moves faster |
| Blue | `#45AAF2` | Ice / Frost | Crowd control | Corrupted enemies are slowed |
| Purple | `#A55EEA` | Poison / Plague | Sustained restoration (DoT) | Corrupted enemies take ongoing restoration (poison ticks) |

Key split: **Orange/Green/Yellow** buff the player standing in them. **Red/Blue/Purple** affect corrupted enemies standing in them. This creates a strategic painting loop — paint under yourself for buffs, paint around enemies to restore them faster.

---

## Design Principles

### Mechanical Variety

Every spell within a color uses a **different delivery mechanism**. No two tiers share a verb. If T1 is a projectile, T2 cannot be a projectile — it must be a trap, a tether, a construct, or something else entirely. This ensures that unlocking a new tier doesn't just give you "the same thing but bigger."

### Paint Economy

At least one spell per color (typically T5) **interacts with existing ground paint** — consuming it, transforming it, expanding it, or amplifying it. This creates a deeper strategic layer: your earlier spells lay the groundwork, and your paint-interactive spell weaponizes the infrastructure you've built.

### Tier Escalation

- **T1**: Simple, instant, low skill floor. The bread and butter.
- **T2**: Introduces a second mechanic or delivery method. Still accessible.
- **T3**: Adds a twist — conditional, interactive, or skillful timing.
- **T4**: Complex multi-part spell or unique mechanic. Rewards mastery.
- **T5**: Paint-interactive. Reads the ground state. Rewards strategic setup.
- **T6**: Ultimate. Dramatically changes the fight. Peak game feel. Mass restoration.

### Input Constraint (locked 2026-08-02)

No spell may require a held button, a charge-up, or a two-stage confirm.
Every spell resolves on a single press; channels (Amplify) are press-once
with movement free. Spell ranges use the camera-bound range ladder in
[combat-math.md](combat-math.md) — hard ceiling 10 units. Dual-input
targeting per spell is specified in
[controller-input.md](controller-input.md).

### Combo Potential

Spells should create setup/payoff loops both within a color and across colors. "I freeze them with blue, then shatter them with red for double restoration" is the kind of emergent strategy that keeps loadout selection interesting across hundreds of runs.

---

## Spell Progressions

### Red — Fire / Direct Restoration

*Theme: Fire, lava, explosions, meteors. Aggressive, visceral, immediate.*
*Fantasy: Blast corruption away with overwhelming force. Every impact is a burst of color returning to the world.*

| Tier | Name | Delivery | Description |
|------|------|----------|-------------|
| 1 | **Splat Shot** | Linear projectile | Fire a red paintball in a straight line. Small explosion on impact, paints a small circle, single-target. Your bread and butter — the first spell every player learns. One shot, one splash of color returned to the world. |
| 2 | **Ricochet Bolt** | Bounce / pierce | Fire a heavy red bolt that bounces off walls (up to 3 bounces) and pierces through the first enemy. Each bounce increases restoration power by 25%. Paints at every impact point. Rewards fighting in corridors — one well-aimed shot can paint an entire hallway and restore a whole group. |
| 3 | **Crimson Meteor** | Cursor skillshot (delayed) | Aim at a location — a meteor of red paint drops from above after a 0.5s delay. Big impact crater, heavy AoE. Requires predicting enemy movement. The satisfying ground-pound. A crater of vivid red where grey corruption used to be. |
| 4 | **Splatter Mine** | Deployable trap | Place up to 3 red paint mines on the ground (visible as small glowing paint puddles). Detonate when a corrupted enemy walks over them OR when hit by any of your other spells. Shoot your own mines for on-demand detonation. Set traps, lure enemies in, restore the whole pack at once. |
| 5 | **Eruption** | Paint detonation | Target a point on the ground. If red paint exists there, the paint **detonates** — consuming the red paint for massive restoration in a huge radius. On bare ground, just a medium explosion. The setup/payoff loop: paint the ground first, then ignite it. Every red splatter you've laid becomes a potential bomb. |
| 6 | **Inferno Wave** | Nova / expanding ring | Expanding ring of red fire explodes outward from the player in all directions. Enormous radius. Every corrupted enemy in range is hit with overwhelming restoration energy. The arena floods with red. Screen shake, chromatic aberration, bass drop. The grey world turns vivid in a single cast. |

**Within-color synergies**: Splat Shot paints the ground red → Eruption detonates it. Splatter Mines placed strategically → Ricochet Bolt bounces around a corner to trigger them.

---

### Blue — Ice / Crowd Control

*Theme: Ice, frost, glaciers, crystals. Cold, sharp, crystalline.*
*Fantasy: Freeze the corruption in place. Slow the horde to a crawl, then shatter the grey away at your leisure.*

| Tier | Name | Delivery | Description |
|------|------|----------|-------------|
| 1 | **Frost Spray** | Cone / spray | Spray a cone of icy blue paint in front of you. Short range, wide coverage. Slows all enemies hit. Paints a fan-shaped area. The corruption slows, and blue seeps in. Quick, reliable peel when you're surrounded. |
| 2 | **Ice Wall** | Construct / barrier | Raise a wall of ice at target location, perpendicular to your aim. Blocks enemy pathing — corrupted enemies pile up against it. Enemies near the wall are slowed. Wall has HP and crumbles after a duration. Paints a line of blue beneath it. The only terrain-creation spell in the game. |
| 3 | **Glacial Chain** | Tether (multi-target) | Fire a beam of ice at an enemy. Tethered enemy is heavily slowed and takes light restoration. If they pass near another enemy, the chain JUMPS — up to 3 enemies chained simultaneously. Tether breaks at max range. One connection becomes a web of frost linking corrupted enemies together. |
| 4 | **Shatter Snap** | AoE burst + conditional | Burst of freezing energy around the player. All nearby enemies are hard-frozen for 1.5s. Frozen enemies that take ANY hit during the freeze **shatter** — taking 2× restoration and dealing AoE to nearby enemies. THE setup spell. Freeze the crowd, then hit them with your biggest spell for double effect. The corruption cracks and falls away like ice. |
| 5 | **Permafrost** | Paint transformation | All existing blue paint on the ground within a large radius becomes solid ice for 8s. Enemies standing on blue paint when this triggers are frozen in place. Enemies that walk onto the ice during the duration are rooted. Rewards having painted blue throughout the fight — your past work becomes a trap. |
| 6 | **Absolute Zero** | Screen freeze | Everything in a massive radius freezes solid for several seconds. Enormous blue paint explosion. Full screen shake. The corruption stops dead. Every enemy locked in place, encased in vivid blue. The "I said stop" spell. |

**Within-color synergies**: Frost Spray lays blue paint → Permafrost turns it to solid ice and roots anyone on it. Ice Wall funnels enemies into a cluster → Shatter Snap freezes the cluster → follow-up hit shatters them all.

---

### Green — Nature / Player Healing

*Theme: Plants, vines, bark, growth. Organic, protective, resilient.*
*Fantasy: You are the healer — and you heal yourself too. The arena blooms with life where you tread. Nature reclaims what corruption stole.*

| Tier | Name | Delivery | Description |
|------|------|----------|-------------|
| 1 | **Mending Drop** | Instant self-heal | Instant small heal. Green splash at your feet. Quick, no-frills sustain. A small flower of color blooms where you stand. The healing bread and butter. |
| 2 | **Vine Tether** | Life-drain tether | Latch a green vine onto a corrupted enemy. While tethered, a portion of all restoration you deal to that enemy heals you. Green paint grows beneath your feet while the tether holds. Tether breaks at max range or after duration. You restore them; they sustain you. Symbiosis. |
| 3 | **Verdant Shield** | Absorb barrier | Coat yourself in a bark-and-vine barrier that absorbs a chunk of damage. When it breaks or expires, it bursts outward, painting a large green healing zone. Your defense becomes the arena's infrastructure — the shield's collapse seeds life where you stood. |
| 4 | **Overgrowth** | Paint expansion | All existing green paint on the ground within a large radius **grows outward**, expanding ~50% in area. If green paint borders corrupted paint, the green aggressively pushes the corruption back. Nature reclaiming territory. Rewards having painted green throughout the fight. |
| 5 | **Thorn Mantle** | Reactive / thorns | Encase yourself in thorny vines for a duration. Any corrupted enemy that strikes you takes reflected restoration AND a green paint splash appears on the ground beneath them. The more they attack you, the more green infrastructure you build. Turn their aggression into your healing garden. |
| 6 | **Life Canvas** | Ultimate heal + conversion | Full HP restore. Enormous green explosion. All corrupted paint within radius converts to green. The hard reset — heals you, heals the arena. Where there was corruption, there is now a garden. The ultimate act of restoration: not just saving individuals, but purifying the land itself. |

**Within-color synergies**: Verdant Shield bursts into a green zone → Overgrowth expands that zone across half the arena. Thorn Mantle while standing in green paint = near-unkillable, constantly building more healing ground.

---

### Yellow — Lightning / Mobility

*Theme: Lightning, wind, static, storms. Fast, crackling, kinetic.*
*Fantasy: Move like lightning. Be everywhere at once. The corruption can't catch what it can't touch. Every bolt restores another soul before they even knew you were there.*

| Tier | Name | Delivery | Description |
|------|------|----------|-------------|
| 1 | **Static Jolt** | Auto-targeting | Release a small bolt of lightning that arcs to the nearest corrupted enemy. Low restoration, guaranteed hit, yellow paint splash on impact. No aiming required — pure reactivity. The fastest-feeling T1 in the game. |
| 2 | **Slick Trail** | Movement trail | Activate to leave a persistent yellow paint trail as you move for several seconds. You get bonus speed on your own trails. Create "highways" and racing lines on the map. The longer you run, the more infrastructure you build. Your movement paints the world. |
| 3 | **Flash Step** | Blink / teleport | Short-range teleport to cursor position. Yellow paint explosion at both origin AND destination. Repositioning tool, escape button, and gap-closer in one. A crack of lightning, and you're somewhere else — two splashes of yellow where grey used to be. |
| 4 | **Gale Push** | Displacement / knockback | Release a shockwave in a cone in front of you. Enemies are knocked back hard. Paints a wide yellow area. Push corrupted enemies into your hazards — through poison clouds, into mines, against ice walls. Reposition the fight on your terms. |
| 5 | **Overcharge** | Paint consumption | Consume all yellow paint within a large radius. For each unit of paint consumed, reduce the cooldowns of your other 3 equipped spells. Large yellow coverage = near-full cooldown reset. Risk/reward: sacrifice your speed zones to cast your big restoration spells again sooner. |
| 6 | **Velocity Storm** | Vortex | Create a massive crackling storm centered on you. Extreme movement speed within it. Enemies are flung to the edges by wind. Chain lightning arcs between enemies caught in the storm, restoring them rapidly. Everything inside painted yellow. You become a pinball of liberation. |

**Within-color synergies**: Slick Trail to paint huge yellow highways → Overcharge to sacrifice them for a full cooldown reset on your ultimate spells. Flash Step into a group → Gale Push to scatter them into your kill zones.

---

### Purple — Poison / Sustained Restoration

*Theme: Poison, plague, spores, acid, toxins. Insidious, spreading, patient.*
*Fantasy: The corruption is a disease — and you fight disease with disease. Your poison isn't harmful to the people underneath; it eats the corruption itself, dissolving the grey layer like acid through rust. Slow, inevitable, thorough.*

| Tier | Name | Delivery | Description |
|------|------|----------|-------------|
| 1 | **Toxic Lob** | Arcing projectile | Lob a vial of restorative poison in an arc toward cursor. Lands with a splash, applies restoration-over-time to enemies in the area, paints purple on the ground. Arc trajectory means it travels OVER obstacles and Ice Walls — reach corrupted enemies hiding behind cover. |
| 2 | **Plague Creep** | Expanding autonomous zone | Place a small purple puddle that **grows outward automatically** over several seconds. Corrupted enemies standing in it take continuous restoration ticks. Starts small, becomes massive if left alone. Set it and forget it — the cure spreads on its own. |
| 3 | **Contagion** | AoE + spread mechanic | Purple burst around the player. Applies restoration-over-time to all nearby enemies. Affected enemies that pass near unaffected enemies **spread the effect**. In a dense group, one cast reaches everyone. The cure is contagious. |
| 4 | **Miasma Cloud** | Autonomous moving entity | Launch a slow-moving cloud of purple gas in a direction. Applies restoration ticks to everything it passes through and leaves a purple paint trail behind it. A rolling wave of cure that lingers long after it passes. |
| 5 | **Blight Bloom** | Paint activation | All existing purple paint on the ground within range erupts with restorative spores. Enemies near ANY purple paint take a burst of heavy restoration. Paint remains but is "spent" — can't be bloomed again for 10s. Rewards painting the map purple over time, then triggering it all at once. |
| 6 | **Blight Cascade** | Conditional chain reaction | All currently afflicted enemies take massive instant restoration and **burst** with purple paint, which afflicts nearby enemies, who ALSO burst. In a dense group, the chain reaction cascades across the entire screen. The more corruption there is, the more satisfying the cascade. |

**Within-color synergies**: Contagion spreads the effect to every enemy in a group → Blight Cascade detonates them all simultaneously. Plague Creep slowly covers the map → Blight Bloom activates every purple zone at once.

---

### Orange — Ember / Offense Buffs

*Theme: Embers, forge heat, war paint, molten metal. Empowering, amplifying, catalyzing.*
*Fantasy: Stoke the fire. Orange doesn't restore enemies directly — it supercharges everything else you do. You are the forge: heating your tools, empowering your paint, making every other spell in your loadout hit harder and faster. More power = more restoration = more people saved.*

| Tier | Name | Delivery | Description |
|------|------|----------|-------------|
| 1 | **Quick Coat** | Instant self-buff | Slap orange war paint on yourself. Attack speed boost for a few seconds, orange splash at your feet. Faster casting = faster restoration. Simple, effective. |
| 2 | **Blaze Mark** | Single-target mark | Fire an orange bolt at an enemy. Marks them — marked enemies take bonus restoration from ALL your spells for a duration. Orange splatter on hit. Makes your whole loadout more effective against priority targets. Focus-fire the biggest, most corrupted enemy. |
| 3 | **War Banner** | Summon / construct | Plant a glowing orange banner at target location. Creates an orange buff zone around it — all spells cast within the banner's radius have reduced cooldowns. Banner has HP; corrupted enemies can destroy it. Defend it and your spells come off cooldown faster. The only summon in the game. |
| 4 | **Ember Volley** | Multi-projectile scatter | Throw a cluster of 5 orange paint grenades in a wide arc. They bounce once before exploding, creating overlapping buff zones. Enemies caught in explosions take restoration and have their corruption weakened (defense reduced). Covers a wide area fast. |
| 5 | **Amplify** | Paint amplification (channel) | Channel for 1s, then ALL friendly paint on the ground within a large radius has its effects **doubled** for 8s. Red restores faster, blue slows harder, green heals more, yellow speeds more, purple ticks harder. THE cross-color synergy spell. Every splash of paint you've laid down suddenly matters twice as much. |
| 6 | **Berserker's Canvas** | Transformation | Player is coated head-to-toe in glowing orange paint. Massively increased attack speed, restoration power, and cast speed. Every spell you cast during the duration splatters bonus orange paint everywhere. Short duration, long cooldown. The ultimate power fantasy: you become an unstoppable force of restoration, painting the world at superhuman speed. |

**Within-color synergies**: War Banner for cooldown reduction → spam everything faster. Blaze Mark a boss → Berserker's Canvas for the maximum restoration window.

---

## Paint-Interactive Spells (T5 Summary)

Each color has one spell that interacts with existing ground paint. These are the strategic capstones that reward players for painting the arena throughout a fight.

| Color | Spell | Interaction | Risk/Reward |
|-------|-------|-------------|-------------|
| Red | Eruption | **Consumes** red paint → massive explosion | Lose paint coverage, gain burst |
| Blue | Permafrost | **Transforms** blue paint → solid ice that roots | Temporary lockdown from permanent paint |
| Green | Overgrowth | **Expands** green paint → ~50% larger zones | No cost, rewards existing coverage |
| Yellow | Overcharge | **Consumes** yellow paint → cooldown resets | Lose speed zones, gain spell uptime |
| Purple | Blight Bloom | **Activates** purple paint → restoration burst (10s spent) | Temporary deactivation, gain burst |
| Orange | Amplify | **Amplifies** ALL paint → doubled effects for 8s | Channel cost, rewards paint diversity |

---

## Game Feel Escalation

Juice scales with tier so the player *feels* progression through feedback alone. Higher tiers should feel like a celebration — the world is being healed on a massive scale and the game should communicate that joy.

| Tier | Camera Shake | Paint Coverage | Visual Feedback | Audio |
|------|-------------|----------------|-----------------|-------|
| 1 | None | Small splat | Quick cast animation. Small color bloom. | Light impact sound |
| 2 | Light | Medium splat | Impact punch. Color ripples outward from hit. | Satisfying pop |
| 3 | Medium | Large splat | Brief screen flash. Color washes across the impact area. | Bass punch on impact |
| 4 | Heavy | Very large, multi-splat | Particle trails, lingering color particles, restored enemies stagger with relief. | Layered impact + sizzle |
| 5 | Major | Huge coverage | Brief slow-mo on cast. Ground paint glows or pulses. Massive color bloom. | Bass hit + rising tone |
| 6 | Extreme, sustained | Screen-filling | Time slow + chromatic aberration + particle explosion. The grey world transforms to vivid color in a single moment. Restored enemies visibly celebrate. | Bass drop + triumphant swell. The player should feel like a savior. |

---

## Cross-Color Synergies

These are emergent — they arise from spell mechanics interacting, not from hardcoded combo systems.

| Combo | Spells | What Happens |
|-------|--------|-------------|
| **Freeze & Shatter** | Blue T4 + Red T3 | Shatter Snap freezes a group → Crimson Meteor hits for 2× shatter restoration. The corruption cracks and falls away. |
| **Kill Box** | Blue T2 + Red T4 + Yellow T4 | Ice Wall blocks escape → Splatter Mines placed behind the wall → Gale Push knocks enemies back against wall → Mines detonate. |
| **Amplified Battlefield** | Orange T5 + any 3 colors | Paint the ground with diverse colors → Amplify doubles everything. Red ticks 2×, green heals 2×, blue slows 2×. |
| **Plague Bomb** | Purple T3 + Purple T6 + Blue T4 | Shatter Snap freezes the group → Contagion spreads restoration-over-time to all → Blight Cascade detonates everyone simultaneously. |
| **Cooldown Engine** | Yellow T2 + Yellow T5 + 2 high-CD spells | Slick Trail paints huge yellow area → Overcharge consumes it → big spells fully reset → repeat. |
| **Immortal Fortress** | Green T3 + Green T5 + Blue T1 + Orange T3 | Verdant Shield + Thorn Mantle active, Frost Spray slows anything approaching, War Banner keeps cooldowns low. Untouchable. |
| **Lob Over Wall** | Blue T2 + Purple T1 | Ice Wall blocks enemies → Toxic Lob arcs OVER the wall to restore them on the other side. |
| **Paint Farmer** | Green T4 + Orange T5 | Overgrowth expands green paint to cover half the arena → Amplify doubles the heal. Stand anywhere and regenerate. |
| **Bouncing Mine** | Red T2 + Red T4 | Place Splatter Mines around a corner → Ricochet Bolt bounces off walls to trigger them remotely. |

---

## Build Archetypes

| Build | Loadout | Playstyle |
|-------|---------|-----------|
| **Trap Master** | Red T4 + Blue T2 + Yellow T4 + Purple T2 | Wall off exits, push enemies into mines and growing poison. Methodical, territorial. The arena becomes a restoration maze. |
| **Burst Healer** | Blue T4 + Red T3 + Red T5 + Yellow T3 | Flash Step in → Shatter Snap freezes the group → Crimson Meteor for 2× shatter → Eruption detonates the paint → Flash Step out. Mass restoration in seconds. |
| **Plague Doctor** | Purple T3 + Purple T6 + Orange T2 + Blue T1 | Frost Spray to slow, Blaze Mark the priority target, Contagion spreads the cure to everyone, Blight Cascade finishes them all at once. Patient and devastating. |
| **Speed Demon** | Yellow T2 + Yellow T5 + Red T2 + Green T1 | Build highway networks with Slick Trail, fire bouncing bolts while running, sacrifice paint for cooldown resets. Never stop moving, never stop restoring. |
| **Fortress** | Green T3 + Green T5 + Orange T3 + Blue T1 | Hold a position. Shield absorbs hits, Thorn Mantle punishes attackers, War Banner speeds up cooldowns, Frost Spray slows anything that approaches. Everything that reaches you only fuels your healing zones. |
| **Glass Cannon** | Red T5 + Orange T5 + Red T1 + Orange T6 | Splat Shot paints red everywhere → Amplify doubles the paint effects → Berserker's Canvas for maximum cast speed → Eruption detonates everything. All offense, no defense. Restore the whole room before they can touch you. |

---

## Ground Paint Strategy

This is the deeper layer players discover:

- **Buff paints (Orange/Green/Yellow):** Paint under yourself. You want to fight on your own turf. Creates "home bases" on the map.
- **Restoration paints (Red/Blue/Purple):** Paint where enemies are or will be. Creates restoration zones and chokepoints.
- **Coverage vs. Stacking:** Painting the same spot with the same color does nothing additional. Spreading paint across more ground is always better than stacking one spot.
- **Overwriting:** The player can paint over any existing paint (their own or corrupted) with a new color. Regular enemies do not paint or interact with ground paint — only the player and bosses affect ground paint. Bosses erase paint (Megablob vacuum, Sketch slide) or corrupt it (Palette), while the player adds it.
- **No paint decay:** Paint persists indefinitely. The player can always repaint over an existing paint zone with a different color to change its effect. Boss paint-erasure and corruption mechanics (see boss docs) are the only ways paint is removed or altered.
- **Ground paint vs. self-buffs:** These are two separate systems. **Ground paint** is permanent — once painted, a zone stays until overwritten or erased by a boss. **Self-buff effects** from casting a spell (e.g., Quick Coat's attack speed boost, Berserker's Canvas transformation, Verdant Shield's barrier) are timed and expire after their stated duration. A spell can do both: Quick Coat splashes permanent orange paint on the ground AND gives the player a temporary attack speed buff.
- **Paint-interactive spells** create a resource-management layer. Red and Yellow T5 consume paint (risk/reward). Green T4 expands it (investment). Blue T5 transforms it (temporary upgrade). Purple T5 activates it (cooldown gating). Orange T5 amplifies all of it (cross-color payoff). Players who paint strategically throughout a fight are rewarded when they trigger their T5.

---

## Unlock Progression

### Unlock Rules

- **Starting spells** (locked 2026-08-02): A brand new player owns four T1
  spells in different colors — Splat Shot (red), Frost Spray (blue), Mending
  Drop (green), Static Jolt (yellow). The first run starts with a full 4-slot
  loadout that teaches both paint categories from minute one.
- **Unlocking spells**: All other 35 spells are unlocked permanently using Color (meta-progression currency). See [player-stats.md](player-stats.md) for Color details.
- **Loadout selection**: Before each run, the player picks up to 4 spells from their unlocked pool. Loadout is locked for the duration of the run.
- **Unlock order**: Players choose what to unlock. No forced order, but T1 spells should be cheap (encouraging early color diversity) and T6 spells should be expensive (endgame rewards that feel earned).
- **Tier prerequisites** (locked 2026-08-02): Sequential within color —
  unlocking a tier requires owning the tier below it. No skipping.
- **Damage and cooldown values**: every spell's numbers are expressed as the
  tier ladder in [combat-math.md](combat-math.md) (T1 8/0.5s → T6 120/45s).
  Ground paint magnitudes also live there.

---

## Delivery Mechanism Audit

36 spells, 36 distinct delivery mechanisms. No within-color mechanical redundancy.

| Mechanism | Spell | Input Type |
|-----------|-------|------------|
| Linear projectile | Red T1 | Aim direction |
| Bounce / pierce | Red T2 | Aim direction |
| Cursor skillshot (delayed) | Red T3 | Click location |
| Deployable trap | Red T4 | Click location |
| Paint detonation | Red T5 | Click location (on paint) |
| Nova / expanding ring | Red T6 | Self-cast |
| Cone / spray | Blue T1 | Aim direction |
| Construct / barrier | Blue T2 | Click location |
| Tether (multi-target) | Blue T3 | Aim direction |
| AoE burst + conditional | Blue T4 | Self-cast |
| Paint transformation | Blue T5 | Self-cast |
| Screen freeze | Blue T6 | Self-cast |
| Instant self-heal | Green T1 | Self-cast |
| Life-drain tether | Green T2 | Aim direction |
| Absorb barrier | Green T3 | Self-cast |
| Paint expansion | Green T4 | Self-cast |
| Reactive / thorns | Green T5 | Self-cast |
| Ultimate heal + conversion | Green T6 | Self-cast |
| Auto-targeting | Yellow T1 | Auto (nearest enemy) |
| Movement trail | Yellow T2 | Toggle (while moving) |
| Blink / teleport | Yellow T3 | Click location |
| Displacement / knockback | Yellow T4 | Aim direction |
| Paint consumption | Yellow T5 | Self-cast |
| Vortex | Yellow T6 | Self-cast |
| Arcing projectile | Purple T1 | Click location |
| Expanding autonomous zone | Purple T2 | Click location |
| AoE + spread mechanic | Purple T3 | Self-cast |
| Autonomous moving entity | Purple T4 | Aim direction |
| Paint activation | Purple T5 | Self-cast |
| Conditional chain reaction | Purple T6 | Self-cast (conditional) |
| Instant self-buff | Orange T1 | Self-cast |
| Single-target mark | Orange T2 | Aim direction |
| Summon / construct | Orange T3 | Click location |
| Multi-projectile scatter | Orange T4 | Aim direction |
| Paint amplification (channel) | Orange T5 | Self-cast (channel) |
| Transformation | Orange T6 | Self-cast |
