# PainterGame Design Handoff

## What Happened This Session

Two full passes through all 8 design docs (7 original + 1 new), resolving open questions and fixing inconsistencies.

### Documents Modified
- `docs/enemy-design.md` — Resolved all 5 open questions, fixed stale XP/paint sections, added enemy stats table, added Corruptor enemy type
- `docs/spell-system-design.md` — Updated unlock progression to roguelite model, added dash spec, clarified no paint decay, clarified ground paint vs self-buff durations, fixed Life Canvas wording, no duplicate spells rule
- `docs/thanks-system.md` — Resolved all 5 open questions, updated to level-up curve trigger, fixed per-color upgrade terminology, added Corruptor to drop table
- `docs/boss-megablob.md` — Resolved 5 of 6 open questions, locked wave 1 boss
- `docs/boss-sketch.md` — Resolved all 5 open questions, locked wave 2 boss, cleaned stale spell references
- `docs/boss-palette.md` — Resolved all 5 open questions, locked wave 3 boss, fixed corruption rules (only corrupts existing player paint), updated Mirror Stroke to spell categories, cleaned stale spell references
- `docs/boss-dr-grayscale.md` — Resolved 3 of 6 open questions, removed passive aura, made Total Eclipse non-interruptible, fixed Phase 4 echo-countering, cleaned stale spell references

### Documents Created
- `docs/player-stats.md` — Player base stats (100 HP, 3.5 speed, etc.), Thanks upgrade cards (general + per-color), Color meta-progression, damage reference table, stat interactions with paint

### Key Design Decisions Made
- **Roguelite structure**: Thanks = in-run XP (resets on death), Color = meta-progression currency (persists)
- **Spell unlocks**: Only Splat Shot (Red T1) starts unlocked. 35 spells unlocked via Color. Pick 4 before each run, locked for the run. No duplicates.
- **Thanks upgrades**: Per-color, not per-spell. Mixed pool with general stat upgrades. Level-up curve trigger (Vampire Survivors style).
- **Paint rules**: No decay. Persists across wave → boss → next wave. Same-color stacking does nothing. Any color overwrites corrupted paint. Only player and bosses affect ground paint.
- **Boss order**: Megablob (W1) → Sketch (W2) → Palette (W3) → Dr. Grayscale (W4)
- **Boss channels**: All non-interruptible across every boss. Counterplay is always free damage during channel.
- **Corruption rules**: Only inverts existing player paint. Cannot create corruption on bare ground. Applies to Dark Splatter, Taint Wave, Brush Spawn minions, and Corruptor enemies.
- **Dash**: Universal, ~1.5s cooldown, i-frames, no paint, functions as dodge roll
- **No NPC restoration for Megablob** (it's a construct, not a person)
- **Mirror Stroke**: Maps to 4 spell categories (not all 36), scales with tier AND Thanks upgrades, only triggers off equipped spells (not dash)
- **Healing**: Green spells, green ground paint, and Regeneration Thanks upgrade only. No potions/life steal.
- **Death**: Lose all Thanks + run progress → end-of-run stats screen → earn Color → menu
- **Difficulty ramp**: Density + spawn rate + stat scaling within each wave

---

## Remaining TBD — Pick Up Here

### High Priority (Affects Core Gameplay)
- [ ] **Level-up curve thresholds** — What are the exact Thanks-per-level values? (e.g., 10, 25, 50, 100...)
- [ ] **Color earning rates and costs** — How much Color per run? What do spells/upgrades cost?
- [ ] **Tier prerequisites** — Must you own T2 to unlock T3, or can you skip tiers?
- [ ] **Corruptor enemy detailed design** — How does it corrupt? On contact? Ranged attack? Aura? What wave does it appear?
- [ ] **Stat upgrade caps** — Can a stat be upgraded unlimited times per run, or is there a ceiling?

### Medium Priority (Needed Before Implementation)
- [ ] **Arena/level design doc** — Handcrafted + procedural hybrid decided, but no doc exists. Arena sizes, shapes, obstacles, biomes?
- [ ] **Normal enemy detailed behaviors** — Tank, Swarm, Elite need full design docs like the bosses have
- [ ] **Armor / damage reduction stat** — Does the player have one? If so, base value and upgrade path?
- [ ] **Megablob unique boss reward** — TBD, needs playtesting
- [ ] **End-of-run stats screen** — What stats are shown? How is Color calculated?
- [ ] **Color meta-progression shop/UI** — How does the player spend Color between runs?
- [ ] **Wave transition details** — How long is the "brief pause"? Any UI during it? Can the player move/collect orbs?

### Low Priority (Post-Game / Future)
- [ ] **Post-game loop / NG+** — Does the game end after Dr. Grayscale? NG+ with harder bosses?
- [ ] **Dr. Grayscale as post-restoration NPC** — Can you find him in the world after beating him?
- [ ] **Narrative delivery** — Cutscene vs comic strip vs in-game for story context
- [ ] **Sound design** — Corrupted enemy voices, restoration sounds, boss themes
- [ ] **Cosmetics system** — What cosmetics exist? How are they unlocked via Color?
