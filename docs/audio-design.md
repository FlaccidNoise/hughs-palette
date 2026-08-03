# Audio Design — Hugh's Palette

## 1. Overview

Hugh's Palette is a paint-themed restoration roguelite where color is the core mechanic.
The player does not kill enemies — they restore corrupted townspeople. Audio has to carry
that reframe, because the mechanics alone read as combat. Every spell cast, every hit, and
above all every restoration should sound like something being *healed*, not destroyed.

The architecture uses a pooled `AudioManager` autoload with procedural placeholder tones
that prove the pipeline works. Real assets drop in by replacing `AudioStream` references in
`audio_manager.gd` with no other code changes required.

`AudioManager` is registered in Project Settings > Autoload as `"AudioManager"` pointing to
`res://scripts/systems/audio_manager.gd`. This is live as of 2026-08-02 — `make validate`
runs clean. The bus layout (`resources/audio/default_bus_layout.tres`) must be assigned in
Project Settings > Audio > Bus Layout.

**Production model** (locked 2026-08-02): purchased SFX packs plus licensed music. No
commissioned score, no recorded voice-over. Every specification in this document is written
to be satisfiable by buying and editing existing assets. Where a spec would force bespoke
recording, the fallback is stated.

Music direction is section 9. Asset formats, loudness targets, and file budgets are
section 10.

---

## 2. Player Fantasy

The player should feel like a painter wielding color as a rescue tool. Audio reinforces this:

- **Casting a spell** feels like flinging a loaded brush — a sharp, color-specific attack
  that is distinct per paint family so the player can identify their loadout by ear alone.
- **Paint hitting the ground** sounds wet and satisfying — a splat with physical weight.
- **Hitting a corrupted enemy** gives immediate, unambiguous feedback — a quick confirmation
  that never gets lost in the mix.
- **Restoring someone** is the emotional payload of the whole game. The corruption cracks,
  a person surfaces, they thank you and go. That three-beat sequence happens roughly 440
  times per run, so it must be warm, short, and impossible to get tired of.
- **The bosses** should each own a distinct sonic identity — weight (Megablob), scratch
  (The Sketch), rot (The Palette), absence (Dr. Grayscale). Their defeats are releases of
  held color, not death rattles.
- **Player getting hit** should sting — a heavy, low-frequency impact that signals danger
  without being annoying to hear repeatedly.
- **The world getting brighter** should be audible, not just visible. As paint coverage
  rises across a run, the ambient bed warms from cold and empty toward alive.

Tone rule for the whole soundtrack and SFX library: **kind, not brutal.** No gore, no
screams of pain, no death sounds. Corrupted enemies sound distressed and muffled; restored
people sound relieved. If a candidate asset would fit a shooter, it does not fit this game.

---

## 3. Detailed Rules

### 3.1 When Each Sound Plays

Status column: **Live** = wired in code today. **Rename** = wired, but the identifier
changes with the restoration reframe. **New** = specified here, not yet implemented.

| Trigger | Sound Name | Code Location | Status |
|---------|-----------|---------------|--------|
| Skill activated (base class) | `cast_sound` (per-skill) | `skill.gd` → `_play_cast_sound()` | Live |
| Projectile hits enemy body | `spell_impact` | `paint_projectile.gd` → `_handle_hit()` | Live |
| Projectile hits ground or expires | `paint_splat` | `paint_projectile.gd` → `_handle_hit()` + lifetime expiry | Live |
| Enemy takes damage (non-fatal) | `enemy_hit` | `base_enemy.gd` → `take_damage()` | Live |
| Enemy fully restored | `enemy_restored` | `base_enemy.gd` → `_die()` (rename pending) | Rename |
| Restored NPC gratitude emote | `npc_gratitude` | restoration sequence, after awakening | New |
| Restored NPC departs | `npc_depart` | restoration sequence, on flee start | New |
| Megablob takes damage | `enemy_hit` | `megablob.gd` → `take_damage()` | Live |
| Megablob restored (boss defeat) | `boss_restore_megablob` | `megablob.gd` → `_die()` | Rename |
| Boss phase threshold crossed | `boss_phase_<boss>_<n>` | per-boss phase controller | New |
| Boss channel start / loop / end | `boss_channel_*` | per-boss attack scripts | New |
| Paint erased (vacuum / slide) | `paint_erase_*` | `megablob.gd`, `sketch.gd` | New |
| Paint corrupted | `paint_corrupt` | `palette.gd`, `corruptor.gd` | New |
| Thanks orb collected | `pickup_thanks` | `thanks_orb.gd` → on collect | New |
| Wave start | `wave_start_<block>` | `wave_manager.gd:104` `wave_started` | New |
| Wave cleared | `wave_clear` | `wave_manager.gd` `wave_completed` | New |
| Boss spawned | `boss_spawn` | `wave_manager.gd:202` `boss_spawned` | New |
| Level-up card prompt opens | `ui_levelup_sting` | level-up controller | New |
| Player takes damage | `player_hit` | `player.gd` → `take_damage()` | Live |

**Rename status (verified 2026-08-02).** The code still uses the pre-reframe vocabulary:
`base_enemy.gd:29` declares `signal enemy_died`, `base_enemy.gd:126` plays the sound key
`"enemy_death"`, and `audio_manager.gd:129` registers `"boss_roar"`. The consumers are
`enemy_spawner.gd:167`, `enemy_spawner.gd:188`, and `wave_manager.gd:201`. This document
specifies the target names. The rename is a code task owned by the gameplay programmer, not
an audio change — the sound keys and the signal should move together in one commit so the
vocabulary never splits.

**`boss_roar` is retired.** A roar is a monster dying. The Megablob is a construct of stolen
color bursting open, and the other three bosses are people waking up. Every boss defeat uses
a per-boss restoration cue, specified in 3.6.

### 3.2 Per-Spell Cast Sound Assignment

Each skill sets `cast_sound` in its `_init()`. Skills that have not set this property
default to `""` (silent). Currently wired:

| Spell (design name) | Script | cast_sound |
|-------|--------|-----------|
| Splat Shot (Red T1) | `paint_bolt_skill.gd` | `"spell_cast_red"` |
| Mending Drop (Green T1) | `green_heal_skill.gd` | `"spell_cast_green"` |
| Toxic Lob (Purple T1) | `purple_bolt_skill.gd` | `"spell_cast_purple"` |

The script filenames predate the spell names in
[spell-system-design.md](spell-system-design.md). `PaintBoltSkill` implements **Splat
Shot**; there is no spell called PaintBolt. Script renames are queued as a code task — this
document uses design names only.

Pending wiring (other agents own these files): Frost Spray (Blue T1), Quick Coat (Orange
T1), Static Jolt (Yellow T1).

Once the tier system lands, the flat `spell_cast_<color>` keys are replaced by the
family × tier keys in 3.3. `spell_cast_red` becomes `spell_red_t1`, and so on.

### 3.3 Spell Audio: Six Families × Six Intensities

36 spells cannot each get a bespoke sound on a purchased-pack budget, and they should not.
Every spell belongs to a **color family** (its timbre) and a **tier** (its intensity). The
player learns 6 timbres and 6 weights, and reads any of the 36 from the pair.

#### Color timbre families

| Color | Family | Source material to buy | Cast character | Impact character |
|---|---|---|---|---|
| Red | Impact / fire | combustion whoosh, dry wood snap, gas ignition | dry percussive crack, no tail at low tiers | thump plus short flame tail |
| Blue | Crystalline | glass, ice cracks, tuned metal, bowed cymbal | bright ping with air above it | shatter and crackle |
| Green | Organic | wet plant matter, wood mallet, cloth, seed pods | soft rounded pop, low transient | wet bloom, short |
| Yellow | Electric | tesla arc, static, servo, spark gap | fast zap, near-zero tail | crackle burst |
| Purple | Liquid / hiss | bubbles, aerosol, acid fizz, gas release | pressurized hiss with a soft onset | wet fizz that lingers |
| Orange | Forge / metal | anvil, bellows, ember crackle, metal ring | metallic strike | ring-out plus ember sizzle |

These are the six sonic identities of the game. They are chosen to be maximally separable in
a dense mix: two are transient-dominant (red, yellow), two are tonal (blue, orange), two are
noise-dominant (green, purple). A player hearing three spells at once can still name them.

**Purchasing plan.** Buy six packs, one per family. From each, select 6 escalating one-shots
plus 2 impacts — 8 picks per pack, 48 source sounds total. Variants come from pitch,
reversal, and layering in a DAW, not from more purchases. This is the whole reason the
family system exists.

#### Tier intensity ladder

Maps directly to the Game Feel Escalation table in
[spell-system-design.md](spell-system-design.md). Damage and cooldown per tier are canon in
[combat-math.md](combat-math.md) — audio weight tracks the tier, never the specific spell.

| Tier | Length | Layers | Layer content | Frequency emphasis | `volume_db` | Music duck |
|---|---|---|---|---|---|---|
| T1 | 0.10–0.20s | 1 | transient only | 1–4 kHz | -6 | none |
| T2 | 0.20–0.35s | 2 | transient + short body | adds 250–600 Hz | -4 | none |
| T3 | 0.35–0.60s | 3 | transient + body + sub thump | adds 60–120 Hz | -2 | -3 dB, 0.3s |
| T4 | 0.60–1.20s | 4 | + tail (family debris: sizzle, crackle, fizz) | full range | -1 | -3 dB, 0.6s |
| T5 | 1.20–2.00s | 5 | + rising element under the cast | full, rising | 0 | -5 dB, 0.8s |
| T6 | 2.00–4.00s | 6 | + sub drop + triumphant swell + arena reverb | full, sub-heavy | +2 | -9 dB, 1.5s |

Reading of the ladder, in the terms the spell doc uses: T1 is a light pop, T2 is a satisfying
pop with a body, T3 lands a bass punch, T4 adds layered sizzle, T5 is a bass hit under a
rising tone, and T6 is a bass drop with a triumphant swell over it. The player should feel
the progression through feedback alone, without reading a tooltip.

**T6 is the celebration, not the explosion.** A T6 cast restores a screen full of people.
The swell resolving *upward* into major is what separates this game from a nuke. Every T6
ends on release, never on impact.

**The T6 swell must be in key with the current music.** Two ways to guarantee this:

1. *Recommended.* Each music track carries a `root_note` value; `MusicManager` exposes it;
   the T6 cast pitch-shifts one shared swell asset by the semitone delta. One asset, always
   in key, costs a single float of metadata per track.
2. *Fallback.* Keep the swell inharmonic — reversed cymbal plus filtered noise plus a
   perfect-fifth drone, which sits acceptably over most keys. Cheaper, less impressive.

If option 1 is taken, it constrains music sourcing (section 9) to tracks whose key is known
or measurable. That is a cheap constraint and worth taking.

#### Naming

`sfx_spell_<color>_t<tier>_cast_<variant>.wav`, for example
`sfx_spell_red_t1_cast_01.wav`. Impacts share across tier bands to control asset count:
`sfx_spell_<color>_impact_low_01` covers T1–T3, `sfx_spell_<color>_impact_high_01` covers
T4–T6. Twelve impact sounds, not 36.

### 3.4 Restoration Lifecycle Audio

The lifecycle in [enemy-design.md](enemy-design.md) is awakening → gratitude → departure.
Each beat gets its own sound. This sequence is the single most-heard thing in the game at
roughly 440 plays per run, so the constraints below are hard limits, not preferences.

#### Beat 1 — Awakening (`enemy_restored`)

The corruption breaking. Two-part asset:

- **Crack** (0–0.15s): a dry shell-break transient. Ceramic or thin ice, not glass — glass
  reads as violence. No reverb tail.
- **Bloom** (0.15–0.70s): a filtered noise swell rising into a soft harmonic. This is the
  color flooding in. Rises in pitch, never falls.

Hard constraints:

- **Mid-forward, 800 Hz – 3 kHz.** High-passed at 200 Hz. At 440 plays per run with bursts
  of 8 or more, any low-end content turns the mix to mud within one wave.
- **Total length under 0.8s.** Longer tails overlap themselves during bursts.
- **Minimum 6 variants.** Four is not enough — restorations cluster, and 4 variants at 8
  concurrent plays audibly combs. Six variants plus the ±5% pitch randomization is the floor.
- **Ends on release, not impact.** The last thing the ear hears is the bloom, not the crack.

#### Beat 2 — Gratitude (`npc_gratitude`)

A non-verbal human vocalization: a relieved exhale, a small gasp, a short laugh. 0.4–0.9s.

**Non-verbal is a deliberate choice, not a budget compromise.** The vision ledger commits to
English at launch with full localization readiness (`tr()` everywhere, POT export). Spoken
gratitude would create a VO localization burden for every future language and a recording
budget the project does not have. Non-verbal vocalizations are universal, cheap to license,
and read as warmer than a line reading. The speech bubbles carry the words; the audio carries
the feeling.

Minimum 8 variants across apparent age and register (the townspeople include children,
laborers, scholars, elders per the archetype table). Variants are selected by enemy
archetype so a Tank sounds like a blacksmith and a Swarm sounds like children.

#### The corrupted-voice trick

[enemy-design.md](enemy-design.md) calls for distorted human voices that clarify into real
sound as an enemy is restored. Implement this as **prebaked pairs, not runtime effects**:
each vocalization ships twice, once clean and once processed (low-pass at 700 Hz, light
bitcrush, -30 cent detune). Corrupted enemies use the processed file for idle and attack
vocalizations; the awakening uses the clean file of the same source.

Same performance, two states, and the narrative sells itself for the cost of a second
render. Runtime per-voice effect buses are the alternative and they do not fit a pooled
player architecture — every voice would need its own bus.

#### Beat 3 — Departure (`npc_depart`)

Receding footsteps with a soft cloth whoosh. Very quiet: `volume_db = -12`. 0.5–1.0s.
Departure is the lowest-priority sound in the game and the first to be dropped under load
(3.9). Restored NPCs are non-interactive and leave at 1.2× player speed — the player has
already been paid; this is texture.

#### Burst collapse

[enemy-design.md](enemy-design.md) locks "every restoration plays the full lifecycle
regardless of how many trigger at once. No cap, no downgraded ceremony." That decision is
about the visual and behavioral lifecycle, and it holds. Audio cannot follow it literally: 25
concurrent enemies is the design cap, and 25 simultaneous awakening sounds is not a
celebration, it is white noise.

Rule: within a 0.15s window, the first **2** restorations play the full awakening asset. The
rest play `sfx_enemy_restore_thin` — the bloom layer only, no crack — at -9 dB with a wider
±12% pitch spread. The burst reads as one big swelling event instead of a machine gun, and
every enemy still gets its full visual ceremony.

This is the one place where audio deliberately does something the enemy doc says not to.
Flagged for owner review.

### 3.5 Thanks Pickup Cascade

[thanks-system.md](thanks-system.md) specifies that rapid pickups pitch up into a cascade.
Full event spec:

**Asset**: `sfx_pickup_thanks_01`. 80–150ms. Bright bell or struck-metal chime with a warm,
gold character — matching the visual identity of the orbs, which are deliberately metallic
and warm rather than paint-colored. Fundamental placed at 2–6 kHz.

**This band is reserved.** Nothing else in the game sustains energy in 4–8 kHz (see the
frequency plan in 5.2). The pickup cascade owns it, which is why it stays audible through a
T6 cast without needing volume.

**Cascade**:

```
CASCADE_WINDOW = 0.6      # seconds since last pickup before the chain resets
CASCADE_STEPS  = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24]   # semitones, major pentatonic

if (now - last_pickup_time) > CASCADE_WINDOW:
    chain = 0
else:
    chain = min(chain + 1, CASCADE_STEPS.size() - 1)

pitch_scale = 2.0 ** (CASCADE_STEPS[chain] / 12.0)
```

A **major pentatonic** run, not a chromatic one. Chromatic ascent sounds like an error tone;
pentatonic sounds like a reward. The chain holds at the top step rather than wrapping, so a
long collection run ends on a sustained high note instead of restarting.

**The cascade must bypass pitch randomization.** `play_sfx()` unconditionally applies
`pitch_scale = 1.0 + randf_range(-PITCH_VARIANCE, PITCH_VARIANCE)` at
`audio_manager.gd:51`, and `play_sfx_2d()` does the same at `audio_manager.gd:65`. Random
detune destroys a musical run. The cascade cannot be built on the current API — it needs
`play_sfx_pitched(name, position, pitch_scale, volume_db)`, or a `pitch_override` parameter
that skips randomization when set. Code requirement for the lead programmer.

**Wave-end auto-vacuum.** Orbs auto-vacuum to the player at wave end, Brotato-style. Dozens
of orbs arriving at once would blast through the cascade in a quarter second and machine-gun
the top note. Special-case it by orb count:

| Orbs vacuumed | Behavior |
|---|---|
| 1–5 | Normal per-orb cascade |
| 6–15 | Suppress per-orb sounds. Play `sfx_pickup_thanks_sweep_short` (one composed ascending arpeggio, ~1.2s) |
| 16+ | Suppress per-orb sounds. Play `sfx_pickup_thanks_sweep_long` (~2.5s, resolves upward into the wave-clear chord) |

The long sweep resolving into `wave_clear` is the end-of-wave payoff moment. Compose them
as one gesture.

### 3.6 Boss Audio

Each boss owns a sonic identity that the player can name. Shared boss assets are minimal —
weight, scratch, rot, and absence share almost nothing.

#### Phase transitions (previously deferred — now specified)

**Structural constraint: phase stingers cannot use a riser.** A phase transition fires on an
HP threshold crossing, which is unpredictable, so there is no time to pre-roll a lead-in. Every
phase stinger is **transient-first**: the impact lands on frame one, and the drama lives in the
tail. This is the opposite of how a trailer stinger is built and getting it wrong is the most
likely way this feature ships feeling weak.

Shared skeleton, 1.5–2.5s: hard transient → sub drop (40–60 Hz, 1.2s) → per-boss tail.

| Boss | Transition | Per-boss tail |
|---|---|---|
| Megablob | P2 at 60% | Wet pressurized swell — something inflating past its limit |
| Megablob | P3 enrage at 30% | Shell cracking plus a rising internal whine, the stolen color trying to escape |
| The Sketch | P2 at 65% | Paper tearing, single hard rip |
| The Sketch | P3 frenzy at 30% | Multiple rips layered, scribbling accelerating into the tail |
| The Palette | P2 at 65% | The boss's own theme detuning downward ~50 cents and resolving wrong |
| The Palette | P3 at 30% | Oil-slick wash, pitch bending in two directions at once |
| The Palette | 10% desperation | The largest non-T6 audio moment in the game. Full-spectrum wash, music drops to the base layer alone for 3s |
| Dr. Grayscale | P2 at 80% | **Removes** a music layer. Adds room tone. The stinger is the absence |
| Dr. Grayscale | P3 at 55% | Removes another layer. Only a low drone remains |
| Dr. Grayscale | P4 at 30% | Reverses everything — see below |

**Dr. Grayscale's phase transitions subtract instead of adding.** His weapon is absence, so
his escalation is the mix emptying out. Phases 1 through 3 strip music layers and widen the
room until the arena sounds like a held breath. Phase 4 — the townspeople arriving — floods
every layer back at once. That contrast only works if phases 1–3 genuinely went quiet, so
his boss theme is deliberately the *quietest* of the four (section 9.3).

The footsteps that precede Phase 4 are a scripted audio beat, not ambience:
`sfx_boss_grayscale_footsteps_approach`, starting distant and mono, growing to fill the
stereo field over ~3s before the crowd arrives. This is the turn of the entire game. It
happens in the audio before it happens on screen.

#### Channels

All boss channels are non-interruptible, and the counterplay is a free damage window
([combat-math.md](combat-math.md)). Audio must make "this is your turn to attack" legible
without a tutorial. Every channel uses a **three-part structure**: telegraph (a clear,
distinct onset), loop (a sustained bed for the channel duration), and release (a resolving
tail). The sustained loop is the tell — when the player hears a bed rather than a transient,
they attack.

| Boss | Channel | Telegraph | Loop | Release |
|---|---|---|---|---|
| Megablob | Color Drain (1.0s + 3.0s + 1.0s) | Deep inhale, pitch rising | `sfx_paint_erase_vacuum_loop` pitched down, plus a swelling body tone | Gray exhale pulse |
| The Sketch | Eraser Slide (0.5s + 3–4s) | Sharp crouch scuff | `sfx_paint_erase_slide_loop` — rubber-on-paper scrub, doppler-swept with boss velocity | Skid stop |
| The Palette | Taint Wave (0.8s + 2.5s + 1.2s) | Brush raised, dark crackle | Descending detuned wash expanding outward | Wet settle |
| Dr. Grayscale | Total Eclipse (8s expand + 5s hold) | Instrument driven into ground | Sub drone plus a progressive low-pass sweep on Master (see 5.3) | 40-damage collapse hit |

#### Paint erasure versus paint corruption

These are different threats demanding different player responses — erased ground needs
repainting from scratch, corrupted ground is an active hazard to overwrite. **The player
must be able to tell them apart by ear**, including off-screen.

- **Erasure** (Megablob vacuum, Sketch slide) is *suction*: reverse airflow, air being
  pulled away, energy leaving. Same source asset for both bosses, differentiated by pitch
  and filter — Megablob pitched down and stationary, Sketch pitched up and doppler-swept.
- **Corruption** (Palette Taint Wave and Dark Splatter, Corruptor enemies) is *souring*: a
  clean sustained tone bending flat by roughly 50 cents, plus a wet slap on landing. Nothing
  is removed, something goes wrong.

Suction versus souring. Air moving versus pitch bending. They share no frequency content and
no gesture.

**Corruptor enemies need protected audibility.** Corruptors appear from mid-run onward and
are the standing counter-pressure to permanent paint. A Corruptor working off-screen while
the player is busy is exactly the situation the audio has to solve. Their corrupt-cast is
positional (the player needs to locate it) but gets a much larger `max_distance` than the
standard 50 and a shallower attenuation curve, so it is never masked by distance. This needs
a dedicated player configuration outside the standard pool — code requirement.

#### Boss defeat

Each boss restoration cue matches its defeat sequence, replacing the retired `boss_roar`:

| Boss | Cue | Character |
|---|---|---|
| Megablob | `boss_restore_megablob` | Fracture, then a huge color eruption. It was a construct, not a person — no vocalization. Biggest paint splatter sound in the game |
| The Sketch | `boss_restore_sketch` | The jitter stops. Sudden silence, then a soft fill-in swell as color floods the outline. Silence is the hook |
| The Palette | `boss_restore_palette` | Brush clatters and dissolves. Shell cracking off. Extended gratitude vocalization — the longest in the game |
| Dr. Grayscale | `boss_restore_grayscale` | Instrument shatters into motes. The eruption is a bloom, not an explosion — a long rising wash with no transient. See 9.5 |

### 3.7 Wave and Progression Audio

| Event | Sound | Hook | Notes |
|---|---|---|---|
| Wave 1–3 start | `wave_start_early` | `wave_manager.gd:104` | Light: a single low drum plus a short rising tone, ~1.0s |
| Wave 4–6 start | `wave_start_mid` | same | Adds a second drum and a low brass note, ~1.2s |
| Wave 7–9 start | `wave_start_late` | same | Full: drums, brass swell, ~1.5s |
| Wave cleared | `wave_clear` | `wave_completed` | Resolving major chord, roughly half the weight of the start. Receives the tail of the Thanks vacuum sweep |
| Boss spawned | `boss_spawn` | `wave_manager.gd:202` | Covers the music cut into the boss theme (9.4) |
| Level-up prompt opens | `ui_levelup_sting` | level-up controller | 1.2–1.8s, non-positional, UI bus |

The three wave-start variants share their block boundaries with the music intensity blocks
(9.2) so the stinger and the music layer change land as one gesture.

**Level-up sting.** Fires ten times per run when the game slows for card selection. Warm
major bloom — harp or bell gliss upward into a soft pad. Ducks music by 12 dB and holds
until the card is chosen, because the game is paused and this moment is entirely the sting.
Thematically it should sound like the gratitude vocalizations, one octave up and harmonized:
the townspeople's goodwill is literally what powers the upgrade.

Card interaction sounds, all non-positional on the UI bus: `ui_card_hover` (soft paper
brush), `ui_card_select` (confirming stamp), `ui_card_reroll` (shuffle), `ui_card_banish`
(dry negation, distinctly *not* a rewarding sound).

### 3.8 Ambient Audio

The Ambient bus currently carries nothing. It gets one job, and it is a good one.

Two ambient layers run during waves, crossfaded by **paint coverage**, not by wave number:

- `amb_env_arena_gray_loop` — cold room tone, distant wind, faint structural creaks. Empty.
- `amb_env_arena_alive_loop` — the same space with warmth: birdsong, distant activity, air
  that sounds inhabited.

```
coverage  = PaintManager.painted_fraction()      # 0.0 – 1.0
alive_db  = lerp(-60.0, -6.0, smoothstep(0.05, 0.60, coverage))
gray_db   = lerp(-6.0, -24.0, smoothstep(0.05, 0.60, coverage))
```

Paint persists all run and never decays, so coverage rises monotonically within a run. The
arena audibly comes back to life as the player paints it. This directly serves the emotional
goal that the world gets brighter as you play, it costs two loops and one query, and it is
the cheapest emotional payoff in this entire document.

Boss fights mute both ambient layers — the boss theme owns that space.

### 3.9 Overlap and Priority Rules

| Priority | Events | Behavior |
|---|---|---|
| Critical | `player_hit`, boss telegraphs, boss phase stingers, T5/T6 casts, `ui_levelup_sting` | Reserved slots. Never voice-stolen, never ducked |
| High | Spell casts T1–T4, `spell_impact`, Corruptor corrupt-cast | Stolen only by Critical |
| Medium | `enemy_hit`, `enemy_restored`, `pickup_thanks` | Round-robin. Burst-collapsed per 3.4 |
| Low | `paint_splat`, `npc_depart`, incidental texture | First dropped under load. Hard concurrency cap |

Specific rules:

- **Rapid hits on a single enemy**: `enemy_hit` plays on every `take_damage()` call. No
  deduplication — hit feedback is always desired.
- **Simultaneous restorations**: burst collapse applies (3.4). Beyond that, each emits
  independently.
- **Spell rapid-fire** (Splat Shot at 0.5s cooldown): each cast gets its own pool slot. The
  ±5% pitch randomization prevents stacking identical sounds.
- **T6 cast versus everything**: the T6 holds a Critical reserved slot for its full duration
  and ducks music by 9 dB. Nothing steals it.

**The current pool cannot honor this table.** `play_sfx()` at `audio_manager.gd:44-52` is
pure round-robin with no priority concept — the twelfth enemy hit in a burst will interrupt
a T6 cast mid-swell. Two code requirements for the lead programmer:

1. **Priority-aware allocation.** Reserve slots for Critical, and steal from the Low tier
   first when the pool is exhausted.
2. **Pool size.** `SFX_POOL_SIZE = 12` is too small. The design cap is 25 concurrent enemies
   plus a boss, player, and 4 spells. **32** is the recommended value, profiled against the
   60 FPS budget before it is fixed.

---

## 4. Formulas

### 4.1 Volume Falloff (3D Spatial)

Uses Godot's `ATTENUATION_INVERSE_DISTANCE` model:

```
attenuation = unit_size / max(distance, unit_size)
effective_volume = base_volume * attenuation
```

Configured values: `unit_size = 10.0`, `max_distance = 50.0`. At 10 m the sound is at
full volume; at 50 m it is inaudible.

Exception: the Corruptor corrupt-cast uses `max_distance = 120.0` and `unit_size = 30.0` so
it stays audible arena-wide while keeping its direction (3.6).

### 4.2 Pitch Randomization

Applied per play call:

```
pitch_scale = 1.0 + uniform(-PITCH_VARIANCE, PITCH_VARIANCE)
PITCH_VARIANCE = 0.05  # ±5%
```

A ±5% pitch shift covers approximately ±85 cents — just enough to break repetition
without sounding detuned.

Bypassed by the Thanks cascade (3.5) and by any event with an explicit pitch. The thin
restoration variant used during burst collapse widens this to ±12%.

### 4.3 Thanks Cascade Pitch

See 3.5 for the full rule.

```
pitch_scale = 2.0 ** (CASCADE_STEPS[chain] / 12.0)
```

### 4.4 Music Layer Crossfade (equal power)

```
t        = elapsed / CROSSFADE_TIME        # 0 → 1
gain_in  = sin(t * PI / 2)
gain_out = cos(t * PI / 2)
```

Equal power, not linear. A linear crossfade between two correlated stems dips ~3 dB in the
middle, which is audible as a hole every time intensity changes.

`CROSSFADE_TIME = 2.0` for wave-block changes, `0.5` for intra-wave intensity, `1.5` for
boss phase changes.

### 4.5 Run Music Intensity

```
base_layers(wave):  waves 1-3 → 2,  waves 4-6 → 3,  waves 7-9 → 4

threat            = clamp(live_enemy_count / CONCURRENT_CAP, 0.0, 1.0)   # CONCURRENT_CAP = 25
threat_smoothed  += (threat - threat_smoothed) * clamp(delta / SMOOTH_TIME, 0.0, 1.0)
top_layer_db      = lerp(TOP_LAYER_MIN_DB, 0.0, threat_smoothed)

SMOOTH_TIME       = 2.5   # seconds
TOP_LAYER_MIN_DB  = -12.0
```

`CONCURRENT_CAP = 25` is the concurrent enemy cap from
[combat-math.md](combat-math.md). The 2.5s smoothing is what stops the top layer pumping
every time a group is restored.

### 4.6 Ducking

```
duck_db  = min(depth for every active duck)     # depths are negative; deepest wins
music_db = base_music_db + duck_db
```

**Ducks do not stack.** The deepest active duck applies, matching the house rule that
same-category buffs do not stack ([combat-math.md](combat-math.md)). Two T6 casts and a
phase stinger inside one second must not sum to -26 dB and mute the score.

Attack, hold, and release per event are in 5.4. Implement as a tween on the Music bus
volume, released when the hold expires.

### 4.7 Ambient Coverage Blend

See 3.8.

### 4.8 Procedural Tone Generation (Placeholders Only)

Fixed tone (most sounds):
```
sample[i] = sin(i/sample_rate * frequency * 2π) * volume * envelope(i)
envelope(i) = clamp(1.0 - (i/num_samples), 0, 1)   # linear fade out
```

Sweep tone:
```
freq(t) = lerp(start_freq, end_freq, t/duration)
phase accumulates: phase += freq(t) / sample_rate
sample[i] = sin(phase * 2π) * volume * envelope(i)
```

The placeholder for `enemy_restored` inverts the existing sweep direction — it rises rather
than falls. A descending sweep is a death sound and it is exactly the wrong instinct for this
game. `audio_manager.gd:123` currently sweeps 200 Hz → 100 Hz and must be flipped when the
key is renamed.

---

## 5. Mix Strategy

### 5.1 Bus Layout

Current layout in `resources/audio/default_bus_layout.tres`:
Master, SFX, SpellSFX, EnemySFX, Music, Ambient, UI.

**Bug: the UI bus does not exist at runtime.** The resource sets `bus_count = 6` on line 4
but defines seven buses at indices 0 through 6. Godot sizes the bus array from `bus_count`,
so `bus/6/name = &"UI"` is dropped on load. `AudioServer.get_bus_index("UI")` returns -1,
and `set_bus_volume("UI", ...)` then does nothing — `audio_manager.gd:71-73` guards with
`if idx >= 0` and returns silently. A UI volume slider in the settings menu would appear to
work and change nothing. Fix `bus_count` when the layout is next edited.

Target layout:

```
Master                        limiter as the final insert
├── SFX
│   ├── SpellSFX              casts, impacts, splats
│   ├── EnemySFX              hits, restoration lifecycle, enemy vocalizations
│   ├── BossSFX      (NEW)    telegraphs, channels, phase stingers — never voice-stolen
│   └── PickupSFX    (NEW)    Thanks cascade, carved into 4–8 kHz
├── Music                     four layer players share this bus
├── Ambient                   two coverage-blended layers
└── UI                        menus, cards, level-up sting
```

`bus_count = 9`. Two new buses, plus the count fix.

**The Master limiter is a requirement, not a polish item.** A T6 cast plus a boss phase
stinger plus 25 restorations is a real combination that this game will produce, and it clips
without one. Ceiling -1.0 dBTP.

`BossSFX` and `PickupSFX` exist so their content can be protected independently: boss audio
must survive a crowded mix, and the pickup band must never be ducked.

Settings exposes four sliders — Master, Music, SFX, UI — mapped onto Master, Music, SFX, and
UI. Ambient rides under SFX for the player's purposes. This belongs in the settings doc.

### 5.2 Frequency Plan

Everything gameplay-critical lives in 1–4 kHz, and the music permanently yields that band.

| Band | Owner | Rule |
|---|---|---|
| 20–60 Hz | T5/T6 casts, boss phase stingers, Megablob footfalls | Everything else high-passed at 80 Hz |
| 60–250 Hz | Music low end, `player_hit` | Music dips here under a T6 duck |
| 250 Hz – 1 kHz | Music body, enemy vocalizations | Most crowded band. Spell bodies are EQ-carved here |
| 1–4 kHz | Spell casts, `enemy_hit`, restoration awakening | **Gameplay-critical.** Music is permanently EQ'd -3 dB across this band |
| 4–8 kHz | Thanks cascade, UI | Reserved. Nothing else sustains energy here |
| 8 kHz+ | Air on the restoration bloom, crystalline family shimmer | Free |

Three sounds are never voice-stolen and never ducked, because losing any of them costs the
player HP: `player_hit`, boss telegraphs, and the Corruptor corrupt-cast.

### 5.3 Special Mix States

- **Total Eclipse** (Dr. Grayscale): a low-pass filter sweeps down on Master as the gray
  sphere expands, cutoff tracking sphere coverage from 20 kHz to roughly 800 Hz, with UI
  exempt. The world audibly loses its color. Restores over 1.5s when the sphere collapses.
  This is the single best use of the bus layout in the game.
- **Palette 10% desperation wave**: music drops to the base layer alone for 3s.
- **Level-up prompt**: music -12 dB, ambient -18 dB, held until dismissed.
- **First-clear ending**: music is the only thing playing. All SFX except the scripted
  ending beats are muted (9.5).

### 5.4 Ducking Table

| Trigger | Music | Ambient | Attack | Hold | Release |
|---|---|---|---|---|---|
| T3 / T4 cast | -3 dB | 0 | 0.05s | 0.3s / 0.6s | 0.4s |
| T5 cast | -5 dB | -3 dB | 0.05s | 0.8s | 0.6s |
| T6 cast | -9 dB | -12 dB | 0.02s | 1.5s | 1.5s |
| Boss phase stinger | -8 dB | -12 dB | 0.02s | 1.2s | 1.0s |
| Boss channel telegraph | -4 dB | -6 dB | 0.05s | channel duration | 0.8s |
| Level-up sting | -12 dB | -18 dB | 0.10s | until dismissed | 0.8s |
| Thanks vacuum sweep | -4 dB | -6 dB | 0.05s | sweep duration | 0.5s |

Deepest active duck wins (4.6).

---

## 6. Edge Cases

| Situation | Behavior |
|-----------|---------|
| `AudioManager` not registered as autoload | `play_sfx()` calls fail silently (Godot `null` node check). Scripts guard with `if AudioManager:`. Registered as of 2026-08-02, so this is a regression guard only |
| Unknown sound name passed to `play_sfx()` | `push_warning()` is emitted; no crash |
| All pool slots busy | Round-robin index wraps; oldest actively-playing slot is interrupted and reused. **Must become priority-aware** — see 3.9 |
| 25 simultaneous restorations | Burst collapse: first 2 full, remainder thin at -9 dB (3.4) |
| Wave-end vacuum of 40 orbs | Per-orb sounds suppressed; one composed sweep plays (3.5) |
| Level-up triggered twice by one pickup burst | Cards queue back-to-back. The sting plays once, on the first prompt only |
| Time slow during a T5/T6 cast | Cast audio must play at nominal rate — the swell has to land in real time, not stretch. Godot audio is not driven by `Engine.time_scale`; `AudioServer.playback_speed_scale` is a separate global. Verify in 4.6 that nothing sets it, and never tie it to the slow-mo effect |
| T6 swell key versus current music track | Pitch-shifted by the track's `root_note` delta (3.3). If no track is playing, plays at reference pitch |
| Music track changes mid-T6-cast | The swell finishes at its original pitch. Boss spawn and defeat are the only music changes that can collide with a T6, and both are already covered by a stinger |
| Boss defeated while a channel loop is playing | Channel loop fades over 0.2s. The defeat cue takes a Critical slot |
| Player dies during a boss channel | Channel loop stops immediately. Defeat music replaces the boss theme with no crossfade |
| Player dies (hp == 0) | `take_damage()` fires `player_hit` on the killing blow, then the player is marked dead. Subsequent calls guard against `is_dead` so no double-trigger |
| Paint splatter outside world bounds | `PaintManager` discards out-of-bounds positions, but `paint_splat` still plays — the sound is tied to projectile impact, not to PaintManager success |
| Bus layout not assigned in project settings | Godot falls back to Master only. SFX still plays. No crash, but sub-bus routing, ducking, and the limiter are all lost |
| `bus_count` mismatch in the layout resource | Buses past the count are silently dropped and their volume setters no-op. Currently affects UI — see 5.1 |
| Restored NPC despawns mid-gratitude | Gratitude vocalization is non-positional at that point; it completes. Departure is cancelled |
| Corruptor corrupts paint off-screen | Corrupt-cast is audible arena-wide by design (3.6). This is the point, not a bug |
| No music stems available for a context | Falls back to a single full mix with hard cuts under stingers. Documented fallback, worse feel, still shippable (9.6) |

---

## 7. Dependencies

| System | Dependency Type | Notes |
|--------|----------------|-------|
| `PaintManager` | Sibling autoload | Paint splatter audio in `paint_projectile.gd`. Also supplies coverage for the ambient blend (3.8) |
| `BuffSystem` | Future | Buff activation and expiry sounds, not yet specified |
| `SkillManager` | Indirect | Skills call `_play_cast_sound()` via `skill.gd` |
| `WaveManager` | Direct (new) | `wave_started`, `wave_completed`, `boss_spawned`, `boss_defeated` drive wave stingers and music blocks |
| `MusicManager` | New autoload | Owns music layer players, crossfades, ducking. Section 9 |
| Thanks / level-up system | Direct (new) | Pickup cascade and level-up sting |
| Boss controllers | Direct (new) | Phase thresholds, channel start/stop, defeat cues |
| Settings / save system | Direct (new) | Bus volume persistence. Four sliders per 5.1 |
| `AudioServer` (engine) | Direct | Bus volume and mute via `set_bus_volume()` / `set_bus_mute()` |
| [combat-math.md](combat-math.md) | Doc | Tier ladder, wave structure, concurrent cap, channel rule |
| [spell-system-design.md](spell-system-design.md) | Doc | Game Feel Escalation table drives the tier ladder in 3.3 |
| [enemy-design.md](enemy-design.md) | Doc | Restoration lifecycle, archetype-to-townsperson mapping |
| [thanks-system.md](thanks-system.md) | Doc | Pickup cascade requirement |
| Boss docs ×4 | Doc | Phase thresholds, channel timings, defeat sequences |

---

## 8. Tuning Knobs

| Knob | Location | Default | Effect |
|------|---------|---------|--------|
| `SFX_POOL_SIZE` | `audio_manager.gd` | `12` → **32 recommended** | Max concurrent 3D sounds |
| `PITCH_VARIANCE` | `audio_manager.gd` | `0.05` | Pitch randomization range (±5%) |
| `max_distance` | `audio_manager.gd` `_create_sfx_pool()` | `50.0` | Spatial falloff cutoff in metres |
| `unit_size` | `audio_manager.gd` `_create_sfx_pool()` | `10.0` | Distance at which sound is full volume |
| `CASCADE_WINDOW` | Thanks pickup handler | `0.6` | Seconds before the pitch chain resets |
| `CASCADE_STEPS` | Thanks pickup handler | major pentatonic | The musical shape of a collection run |
| `RESTORE_BURST_WINDOW` | restoration handler | `0.15` | Window for burst collapse |
| `RESTORE_FULL_VOICES` | restoration handler | `2` | Full awakening sounds before thinning |
| `CROSSFADE_TIME` | `MusicManager` | `2.0` / `0.5` / `1.5` | Wave block / intra-wave / boss phase |
| `SMOOTH_TIME` | `MusicManager` | `2.5` | Intensity smoothing — raise if music pumps |
| `TOP_LAYER_MIN_DB` | `MusicManager` | `-12.0` | Depth of intra-wave intensity movement |
| Duck depths and holds | 5.4 table | see table | Per-event music ducking |
| Master limiter ceiling | bus layout | `-1.0 dBTP` | Clip protection |
| Bus volumes | Project Settings > Audio > Buses | `0 dB` each | Per-category volume |
| Per-call `volume_db` | `play_sfx()` argument | `0.0` | Per-event volume offset |
| Tier `volume_db` ladder | 3.3 table | -6 → +2 | How much louder each tier reads |
| Placeholder tone frequencies | `audio_manager.gd` `_register_sounds()` | see SFX table | Placeholder character |

---

## 9. Music Design

Licensed music, no commissioned score. Every requirement below is written so that a licensing
library with multitrack stems can satisfy it. The one thing this design cannot survive is
stereo-master-only licensing — see 9.6.

### 9.1 Track List

Nine compositions, roughly twenty stems.

| Key | Context | Length | Stems | Character |
|---|---|---|---|---|
| `mus_menu_title_loop` | Main menu | ~2 min loop | 1 | Calm, curious, faintly melancholy. The world is gray and waiting |
| `mus_menu_loadout_loop` | Loadout / boss picker | ~2 min loop | 1 | Anticipatory, lighter. Reduced-instrumentation mix of the title track — same composition, second stem set |
| `mus_run_*_loop` | Waves 1–9 | ~3 min loop | **4** | The spine of the game. See 9.2 |
| `mus_boss_megablob_loop` | Megablob | ~2 min loop | 2 | Heavy, slow. Low brass and taiko. Weight |
| `mus_boss_sketch_loop` | The Sketch | ~2 min loop | 2 | Fast, scratchy. Staccato strings, unstable pulse |
| `mus_boss_palette_loop` | The Palette | ~2 min loop | 2 | Detuned and oily. A waltz gone wrong — 3/4, a painter's rhythm corrupted |
| `mus_boss_grayscale_loop` | Dr. Grayscale P1–P3 | ~2 min loop | **4** | Sparse, cold, minimal. Mostly negative space. Deliberately the quietest boss theme |
| `mus_boss_grayscale_p4_loop` | Grayscale Phase 4 | ~2 min loop | 1 | Full ensemble. The run theme returning in major. See 9.3 |
| `mus_ending_firstclear` | First-clear ending | ~3 min one-shot | 1 | The emotional peak of the game. See 9.5 |
| `mus_victory_short` | Later clears | ~15s one-shot | 1 | Bright resolve into the run summary |
| `mus_defeat` | Death / failed run | ~30s one-shot | 1 | Melancholy but warm. Never punishing |

### 9.2 Run Music — Layered Intensity

One composition, four stems, all at the same tempo and key:

| Layer | Content | Active from |
|---|---|---|
| 1 | Rhythm bed and bass | Wave 1 — always on |
| 2 | Harmony, pads | Wave 1 |
| 3 | Lead melody | Wave 4 |
| 4 | High-energy percussion and counter-melody | Wave 7 |

**All four stems play from wave 1, synchronized, with inactive layers at -80 dB.** Nothing
ever seeks or restarts, so the layers cannot drift out of phase, and every transition is a
volume tween. This is the whole reason licensed stems work here: the system needs no composed
transitions, no stingers between states, and no musical authorship at runtime. It only needs
four files that were mixed from one session.

On top of the wave-block layer count, the topmost active layer is trimmed by live enemy count
(4.5), so a heavy pack in wave 2 pushes the music up without adding a layer. Smoothed over
2.5s so it breathes rather than pumps.

Transitions:

- **Wave block change** (3→4, 6→7): 2.0s equal-power crossfade, landing with the wave-start
  stinger.
- **Intra-wave intensity**: 0.5s.
- **Wave clear**: no music change. The wave-clear stinger and the Thanks sweep carry it.

### 9.3 Boss Themes

A boss theme replaces the run music entirely. Ambient layers mute.

Each boss theme needs at least two stems (base plus intensity) so phases can escalate by
crossfade rather than by track change. Phase 2 adds the intensity stem; phase 3 pushes both
up 2 dB and, where the composition allows, adds a tempo-matched percussion overlay from the
same session.

**Dr. Grayscale is the exception, and he needs four stems**, because his phases *remove*
layers (3.6). Phase 1 plays all four. Phase 2 drops the top. Phase 3 drops another, leaving a
low drone under room tone. The fight gets quieter as it gets harder, which is the correct
sonic expression of an enemy whose weapon is absence.

**Phase 4 is the reprise.** `mus_boss_grayscale_p4_loop` is the *run-ambient melody*
returning in full ensemble and in major. The player has heard that melody for fifteen minutes
as background. When the townspeople arrive, it comes back transformed, and the recognition is
the payload — the same tune the player was half-ignoring while grinding waves is revealed as
the theme of the people they were saving.

This is the strongest structural idea in the music design and it imposes a hard sourcing
constraint: **the Phase 4 track and the run-ambient track must be the same composition**, or
be close enough in melody and instrumentation family that a listener hears the connection. In
practice this means sourcing both from one composer or one library series (9.6). If that
proves impossible, the fallback is a full-ensemble triumphant track that shares the run
theme's key and tempo — weaker, but not broken.

### 9.4 Transitions Into and Out of Boss Fights

Run ambient and a boss theme will not be in the same key, and crossfading unrelated music is
worse than cutting it. Use the standard trick — **mask the cut with a stinger**:

1. `boss_spawn` stinger fires.
2. Run music fades out over 0.3s under it.
3. **0.4s of silence.** Deliberate. Silence before a boss theme is dramatic and free.
4. Boss theme starts from the top.

Reverse on defeat: boss theme stops immediately on the defeat cue, the restoration sequence
plays over near-silence, and the victory or ending music enters after it.

### 9.5 The Ending Cue

`mus_ending_firstclear` runs under the entire first-clear sequence: collapse, eruption, the
man beneath, the apology, the world restored. Roughly three minutes, one-shot, not looped.
It is the emotional peak of the game and the only piece of music that gets the mix entirely
to itself.

Required shape, mapped to the five beats in
[boss-dr-grayscale.md](boss-dr-grayscale.md):

| Beat | Music |
|---|---|
| 1. Collapse | Enters quiet. Single sustained tone. The gray theme dissolving |
| 2. Eruption | The bloom. A long rising wash with no percussion — color returning, not an explosion |
| 3. The Man Beneath | **Near-silence.** This beat must breathe. Solo instrument, or nothing at all |
| 4. Words ("I was wrong. I'm sorry.") | Silence under the lines. Music re-enters only on the last line, underneath, barely |
| 5. The World Restored | Full ensemble. The run theme and the Phase 4 reprise resolving together |

**The apology plays over silence.** The instinct is to swell under it; that would make it
sentimental instead of true. Restraint at beat 4 is what earns the swell at beat 5.

The mix mutes all SFX except the scripted ending beats (instrument shattering, the crowd,
the final Thanks burst) for the duration.

Later clears get `mus_victory_short` instead, entering on the collapse and resolving into the
run summary. Fifteen seconds. The apology has already been said.

### 9.6 Sourcing Plan

Category requirements for evaluating licensing libraries. No vendor is named here — this is
the filter to apply, and the choice is the owner's.

**Hard requirements:**

1. **Stems, not just stereo masters.** This is the single biggest filter and most cheap
   libraries fail it. Without stems there is no layered system, and the music design collapses
   to hard cuts between full tracks. Evaluate this first — it eliminates most candidates before
   anyone listens to a note.
2. **Commercial game license, perpetual, worldwide, royalty-free.** Must cover unlimited
   distribution — a Steam release cannot operate under a per-unit or per-install cap.
3. **No Content ID enforcement.** Players will stream this game, and streaming is the
   marketing. Any library that issues automated copyright claims against player videos is
   disqualified regardless of how good it sounds. Verify explicitly; some libraries permit
   game use while still claiming video.
4. **Loop-ready delivery** — seamless loop points or clean loopable regions.
5. **Single-source coverage.** Prefer one composer or one library series with a catalogue
   deep enough to supply all nine tracks. The Phase 4 reprise (9.3) requires the run theme
   and the Phase 4 theme to be musically related, which is only reliably achievable within
   one composer's work.
6. **48 kHz WAV masters** preferred; we handle Ogg conversion. 320 kbps minimum if WAV is
   unavailable.

**Nice to have:** known key and tempo per track (enables the T6 swell pitch-matching in 3.3);
alternate mixes or edits; a stated policy on modifying and re-editing stems.

**Compliance:** keep a license receipt or certificate per track in `docs/licenses/`, and list
every track in the credits and attribution screen the vision ledger already requires for art.
Do this at purchase time, not at ship time.

**Fallback if stems prove unaffordable:** two full mixes per context — calm and intense — with
hard crossfades at wave block boundaries. Loses the intra-wave intensity response and the
Phase 4 reprise. Worse, and shippable. Do not discover this at the end; test stem availability
and price before the music budget is committed.

### 9.7 MusicManager

Music needs its own autoload rather than living inside `AudioManager` — different lifetime,
different playback model (persistent streaming players versus a one-shot pool), and different
consumers. `AudioManager` fires and forgets; `MusicManager` holds state.

Responsibilities: own one `AudioStreamPlayer` per layer, keep them synchronized, run
crossfades, apply the intensity formula, execute ducking on the Music bus, and expose the
current track's `root_note` for T6 swell pitch-matching. It listens to `WaveManager` signals
and boss phase signals rather than being called imperatively — consistent with the project's
preference for signal-based decoupling.

Implementation is owned by the lead programmer. This section is the specification, not the
design of the class.

---

## 10. Audio Asset Specifications

### 10.1 Format

| Category | Format | Channels | Sample rate | Notes |
|---|---|---|---|---|
| SFX one-shots under 0.5s | WAV 16-bit | **Mono** | 44.1 kHz | No decode latency, sample-accurate |
| SFX over 0.5s or looping | Ogg Vorbis | **Mono** | 44.1 kHz | Channel loops, long tails |
| UI / non-positional SFX | WAV 16-bit | Stereo | 44.1 kHz | Never spatialized |
| Ambient loops | Ogg Vorbis ~160 kbps | Stereo | 44.1 kHz | Streamed |
| Music | Ogg Vorbis ~176 kbps | Stereo | 44.1 kHz | Streamed. Master at 48 kHz, convert on import |

**All positional SFX must be mono.** A stereo file in an `AudioStreamPlayer3D` loses its
positioning. This is the most common way a purchased pack breaks a 3D game — packs ship
stereo by default, and every positional asset needs a mono downmix on import. Build it into
the import checklist rather than discovering it in playtest.

### 10.2 Loudness

- **SFX**: peak-normalize to **-3 dBFS**. Balance in-engine through the `volume_db` table,
  never by re-editing files. Short one-shots make LUFS-I unreliable, so peak normalization
  plus the per-event offset is the workable approach.
- **Music stems**: master so that the **full four-layer sum measures -17 LUFS integrated**.
  Four uncorrelated stems sum roughly +6 dB, so each stem sits near **-23 LUFS**.
- **Full game mix**: **-16 LUFS integrated** measured over a representative full wave, true
  peak **-1.0 dBTP** at the Master limiter.
- **Ending cue**: may run 2 dB hotter than the other music. It plays alone.

### 10.3 Naming

`[category]_[context]_[name]_[variant].[ext]`

Categories: `sfx`, `mus`, `amb`. Contexts: `spell`, `impact`, `enemy`, `npc`, `boss`,
`paint`, `pickup`, `wave`, `ui`, `env`.

```
sfx_spell_red_t1_cast_01.wav
sfx_spell_blue_impact_high_02.wav
sfx_enemy_restore_awaken_03.wav
sfx_npc_gratitude_child_02.wav
sfx_boss_megablob_phase_02.ogg
sfx_paint_erase_vacuum_loop.ogg
sfx_pickup_thanks_01.wav
sfx_ui_card_select_01.wav
mus_boss_grayscale_layer3_loop.ogg
amb_env_arena_alive_loop.ogg
```

Directories: `assets/audio/sfx/`, `assets/audio/music/`, `assets/audio/ambient/`. None of
these exist yet — the first asset drop creates them.

### 10.4 Budget

| Category | Files | Size |
|---|---|---|
| Spell audio (36 casts × 2 variants + 12 impacts × 2) | ~96 | ~8 MB |
| Restoration lifecycle (6 awaken + 8 gratitude × 2 states + depart) | ~30 | ~3 MB |
| Enemy, player, paint, pickup, UI, wave | ~80 | ~6 MB |
| Boss (4 bosses × phases, channels, defeats) | ~50 | ~5 MB |
| Ambient (2 loops) | 2 | ~4 MB |
| Music (~20 stems) | ~20 | ~60 MB |
| **Total** | **~280** | **~86 MB** |

Ceiling: **120 MB** of shipped audio. Music is the whole budget in practice — SFX is
rounding error, so buy good packs and do not economize there.

---

## 11. Acceptance Criteria

**Pipeline**

- [ ] `AudioManager` autoload registers without error on scene load.
- [ ] Bus layout loads with all 9 buses present. `AudioServer.get_bus_index("UI")` returns a
      valid index, not -1.
- [ ] Master limiter is active. A T6 cast plus a boss phase stinger plus 20 restorations does
      not clip.
- [ ] Every positional SFX asset is mono. Verified on import, not by ear.

**Core events**

- [ ] Every skill `activate()` produces an audible sound.
- [ ] Every projectile impact on an enemy produces the color-family impact for its tier band.
- [ ] Every projectile ground hit or lifetime expiry produces `paint_splat`.
- [ ] Every enemy `take_damage()` produces `enemy_hit`.
- [ ] Every full restoration produces the three-beat sequence: awakening, gratitude, departure.
- [ ] Player `take_damage()` produces `player_hit`, and it is audible through a T6 cast.
- [ ] No sound key named `enemy_death` or `boss_roar` remains anywhere in the codebase.

**Spell tiers**

- [ ] A listener who cannot see the screen can name the color of any cast spell.
- [ ] A listener who cannot see the screen can rank two casts by tier.
- [ ] A T6 cast is unmistakably the biggest audio event in the game.
- [ ] The T6 swell is in key with whatever music is playing.

**Restoration under load**

- [ ] 20 simultaneous restorations produce one swelling event, not a machine gun.
- [ ] A full wave of ~70 restorations does not become fatiguing or muddy.
- [ ] Corrupted enemy vocalizations audibly clarify at the moment of restoration.

**Thanks cascade**

- [ ] Rapid pickups produce a rising musical run, not a chromatic error tone.
- [ ] The chain resets after 0.6s of no pickups.
- [ ] Wave-end vacuum of 40 orbs plays one sweep, not 40 pickups.
- [ ] Cascade pitch is exact — no random detune applied.

**Bosses**

- [ ] Each of the four bosses is identifiable from its theme within 3 seconds.
- [ ] Every boss phase transition has an audible stinger, transient-first.
- [ ] Dr. Grayscale's fight gets quieter through phases 1–3 and floods back at phase 4.
- [ ] Paint erasure and paint corruption are distinguishable by ear with the screen off.
- [ ] A Corruptor working off-screen is audible and locatable.
- [ ] Every boss channel has a sustained loop that reads as "attack now."

**Music**

- [ ] Run music adds a layer at wave 4 and wave 7 without a seek, gap, or phase drift.
- [ ] Intensity responds to enemy count without pumping.
- [ ] Boss transitions are covered by a stinger with no audible key clash.
- [ ] The Phase 4 reprise is recognizable as the run theme.
- [ ] The apology in the ending sequence plays over silence.

**Mix**

- [ ] Music never masks a spell cast, an enemy hit, or the restoration awakening.
- [ ] Ducks do not stack — two T6 casts plus a phase stinger does not mute the music.
- [ ] Ambient warms audibly as paint coverage rises across a run.
- [ ] Full mix measures -16 LUFS integrated over a representative wave, -1.0 dBTP peak.
- [ ] All four settings sliders change what their label says they change.

---

## Appendix A: SFX Specification Table

Priority per 3.9. Pitch range is ±5% unless stated.

### Spell casts (family × tier — see 3.3)

| Event | Sound Name | Description | Priority |
|-------|-----------|-------------|----------|
| Red cast (T1–T6) | `spell_red_t<n>` | Impact/fire family. Dry percussive crack, combustion body at higher tiers | High / Critical at T5–T6 |
| Blue cast (T1–T6) | `spell_blue_t<n>` | Crystalline family. Bright ping, glass and ice, air above | High / Critical at T5–T6 |
| Green cast (T1–T6) | `spell_green_t<n>` | Organic family. Soft rounded pop, wet bloom | High / Critical at T5–T6 |
| Yellow cast (T1–T6) | `spell_yellow_t<n>` | Electric family. Fast zap, near-zero tail, crackle | High / Critical at T5–T6 |
| Purple cast (T1–T6) | `spell_purple_t<n>` | Liquid/hiss family. Pressurized hiss, wet fizz | High / Critical at T5–T6 |
| Orange cast (T1–T6) | `spell_orange_t<n>` | Forge/metal family. Metallic strike, ember sizzle | High / Critical at T5–T6 |
| Impact, T1–T3 | `spell_<color>_impact_low` | Per-family impact, light | High |
| Impact, T4–T6 | `spell_<color>_impact_high` | Per-family impact, heavy, with tail | High |
| Ground hit / expiry | `paint_splat` | Wet paint splat, lower and wetter than impact | Low |

### Restoration lifecycle

| Event | Sound Name | Description | Priority |
|-------|-----------|-------------|----------|
| Enemy takes damage | `enemy_hit` | Quick confirmation, mid-frequency, 1–4 kHz | High |
| Enemy fully restored | `enemy_restored` | Shell crack then rising bloom. Under 0.8s, high-passed 200 Hz, **6 variants** | Medium |
| Restored, burst-thinned | `enemy_restore_thin` | Bloom layer only, -9 dB, ±12% pitch | Medium |
| Gratitude emote | `npc_gratitude_<archetype>` | Non-verbal relieved vocalization. 8+ variants by archetype | Medium |
| Departure | `npc_depart` | Receding footsteps, cloth. -12 dB | Low |
| Corrupted vocalization | `enemy_voice_corrupt_<n>` | Same performance as gratitude, prebaked low-pass + bitcrush + detune | Low |

### Player and pickups

| Event | Sound Name | Description | Priority |
|-------|-----------|-------------|----------|
| Player takes damage | `player_hit` | Heavy low-frequency impact. Never ducked, never stolen | Critical |
| Player dash | `player_dash` | Short cloth-and-air whoosh | High |
| Thanks orb collected | `pickup_thanks` | Warm gold chime, 2–6 kHz, 80–150ms. Pitched by cascade | Medium |
| Wave-end vacuum, 6–15 | `pickup_thanks_sweep_short` | Composed ascending arpeggio, ~1.2s | Medium |
| Wave-end vacuum, 16+ | `pickup_thanks_sweep_long` | ~2.5s, resolves into `wave_clear` | Medium |

### Paint threats

| Event | Sound Name | Description | Priority |
|-------|-----------|-------------|----------|
| Paint erased, vacuum | `paint_erase_vacuum_loop` | Suction. Reverse airflow, pitched down, stationary | Critical |
| Paint erased, slide | `paint_erase_slide_loop` | Same source, pitched up, doppler-swept with boss velocity | Critical |
| Paint corrupted | `paint_corrupt` | Souring. Clean tone bending ~50 cents flat, wet slap on landing | Critical |
| Corruptor casting | `enemy_corruptor_cast` | Corrupt gesture. Extended `max_distance` — audible arena-wide | High |

### Bosses

| Event | Sound Name | Description | Priority |
|-------|-----------|-------------|----------|
| Boss spawned | `boss_spawn` | Covers the music cut into the boss theme | Critical |
| Phase transition | `boss_phase_<boss>_<n>` | Transient-first. Hard hit, sub drop, per-boss tail. 1.5–2.5s | Critical |
| Channel telegraph | `boss_channel_<boss>_tell` | Distinct onset, per boss | Critical |
| Channel loop | `boss_channel_<boss>_loop` | Sustained bed for the channel duration. The "attack now" tell | Critical |
| Channel release | `boss_channel_<boss>_end` | Resolving tail | High |
| Megablob footfall | `boss_megablob_step` | Sub-heavy. Weight is the identity | High |
| Sketch movement | `boss_sketch_scratch` | Pencil on paper. Continuous while moving | High |
| Grayscale approach (P4) | `boss_grayscale_footsteps_approach` | Distant mono to full stereo over ~3s. The turn of the game | Critical |
| Boss restored | `boss_restore_<boss>` | Per-boss defeat cue. See 3.6 | Critical |

### Waves and UI

| Event | Sound Name | Description | Priority |
|-------|-----------|-------------|----------|
| Wave start, 1–3 | `wave_start_early` | Single low drum plus rising tone, ~1.0s | Critical |
| Wave start, 4–6 | `wave_start_mid` | Adds second drum and low brass, ~1.2s | Critical |
| Wave start, 7–9 | `wave_start_late` | Full drums and brass swell, ~1.5s | Critical |
| Wave cleared | `wave_clear` | Resolving major chord | Critical |
| Level-up prompt | `ui_levelup_sting` | Warm major bloom. Gratitude vocalizations an octave up, harmonized | Critical |
| Card hover | `ui_card_hover` | Soft paper brush | High |
| Card select | `ui_card_select` | Confirming stamp | High |
| Card reroll | `ui_card_reroll` | Shuffle | High |
| Card banish | `ui_card_banish` | Dry negation. Deliberately not rewarding | High |
| Button click | `ui_button_click` | Menu confirm | High |
