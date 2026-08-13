# Paint Tech — Data Model, Rendering, Readability

## Overview

The paint system is the game's core mechanic and its current implementation
cannot carry the design: no corruption representation, threshold-based color
classification that already misreads the design palette, CPU per-pixel
stamping that will blow the frame budget on exactly the spells built to be
spectacular, and no area queries for the six T5 paint-interactive spells.
This doc specifies the replacement architecture. It is an engineering design
note, not a mechanics GDD.

Current state (verified in code):
- `paint_manager.gd:53` — one 1024² RGBA8 `Image` is authoritative for both
  gameplay and rendering.
- `paint_manager.gd:17-34` — `identify_color()` re-derives paint identity
  from rendered pixels via thresholds. The design palette's own Orange
  `#FF9F43` (b=0.263) fails the `color.b < 0.2` test at line 22 and
  **classifies as YELLOW**. `splatter()` jitters satellite colors ±0.08
  (lines 104-106), producing classification patchwork within one splat.
- `paint_manager.gd:190-222` — `_stamp_circle` is a nested `set_pixel` loop
  with `atan2` + cosine blend per pixel. A 20-unit T6 splat ≈ 528k iterations
  in one frame, then a full 4 MB `paint_texture.update()` (line 184).
- `buff_system.gd:40` — buffs sample a single pixel under the player.
- No cell anywhere can represent "corrupted."

## Player Fantasy

None directly — this is infrastructure. Its job is invisibility: T6 spells
stay at 60 FPS, paint identity never surprises the player, and corrupted
paint reads instantly as "mine, but poisoned."

## Detailed Rules

### 1. Logical paint grid — the new source of truth

A `PackedByteArray` grid, **256×256 cells** over the arena bounds
(50-unit world → ~0.2 units/cell, 65 KB). Cell encoding:

| Bits | Meaning |
|---|---|
| 0-2 | Color: 0 NONE, 1 RED, 2 GREEN, 3 BLUE, 4 YELLOW, 5 PURPLE, 6 ORANGE |
| 6 | Spent (Blight Bloom 10s lockout) |
| 7 | Corrupted |

- **Every gameplay query reads the grid**: buff sampling, enemy paint
  effects, T5 area ops, boss corruption/erasure. Exact, O(1) per cell,
  no thresholds. `identify_color()` and all pixel-space gameplay queries
  are deleted.
- Stamps write grid cells (circle rasterization at grid resolution: a
  typical 2-unit splat ≈ 300 cells; a 20-unit T6 ≈ 31k byte writes — batch
  across 2 frames if profiling demands).
- Splatter color jitter becomes render-only. Logical color is always the
  spell's canonical color.
- Corruption = set bit 7 in radius; cleansing = clear it. The color bits
  survive corruption — corrupted red is still red (matters for Life Canvas
  conversion and Corruptor cleanup).
- Zero-alloc rule: grid and all query buffers pre-allocated and reused
  (`.claude/rules/engine-code.md`).

### 2. Rendering — GPU stamping via SubViewport

The CPU `Image` path is replaced:

- **Paint layer**: a 1024² `SubViewport` with manual clear (cleared once at
  run start), orthographic over the arena. A stamp = a short-lived
  `CanvasItem` quad using one of a small set of **pre-authored splat brush
  textures** (random rotation/scale/flip replaces the per-pixel wobble
  math — same organic look, zero per-pixel CPU).
- **Corruption layer**: a 256² ImageTexture mask derived directly from the
  grid's corruption bits (implemented 2026-08-02; a second mask viewport was
  the original spec but grid-derivation is exact by construction and cannot
  drift). The composite shader combines paint color + corruption mask
  (darkened, oil-slick sheen per boss-palette.md).
- **Erasure** (Megablob vacuum, Sketch slide): erase-brush material writing
  transparent into the paint layer (custom canvas shader, premultiplied
  blend writing alpha 0).
- The grayscale post-process shader reads the viewport texture directly.
  The texture never round-trips through the CPU.
- **Ground plane, not Decal** (implemented 2026-08-02): Godot 4.6's Decal
  rejects ViewportTexture outright, so paint renders via a flat ground-plane
  mesh + spatial shader sampling the composite by world XZ.
- **OWNER RULING 2026-08-03: paint must splat onto EVERYTHING** — walls,
  pillars, enemies, any model, any terrain. It is the game's core visual
  selling point, not a floor feature. Implemented 2026-08-03 in
  `scripts/systems/splat_decal_pool.gd`: the grid + ground plane keep floor
  coverage and gameplay; a pooled Decal system adds on-geometry splats.
  1024 pooled Decals, oldest recycled. Every `PaintManager.splatter()`/
  `stamp()` queues an impact: a direct decal when the caller passes the
  surface normal or the body struck (optional `hit_normal`/`hit_body`
  args). Decal textures are the 36 Kenney Splat Pack silhouettes
  (`assets/textures/kenney_splat_pack/`, CC0, static PNGs — only
  ViewportTexture is rejected), tinted via `modulate`. Decals orient
  local +Y to the hit normal. Floor-facing hits (normal.y > 0.85) are never decaled — the
  ground plane owns floor visuals. Enemy hits attach small decals that
  follow the body by stored local offset (no reparenting), capped 6 per
  enemy, released when the body frees. The logical grid stays the single
  gameplay authority.
  Splash model v2 (owner ruling, playtest round 3 2026-08-03: placement
  comes from real physics, splotches much smaller): every impact throws
  6-12 CPU droplets, velocity seeded from the hit direction (off the
  surface normal for wall hits, out-and-up for ground bursts), stepped
  with gravity and one raycast per physics frame (mask enemies|world,
  max 256 live, 1.5s lifetime cap). Where a droplet lands it leaves one
  SMALL mark: a decal on walls/props (0.12-0.3 units), an attached decal
  on enemies (0.2-0.4), or a tiny logical grid stamp on the floor
  (0.12-0.28, `PaintManager.droplet_land()` — the ballistic successor of
  splatter()'s old flung-droplet loop, which is deleted). Ground and wall
  marks come from the same trajectories, so splash continuity across the
  floor/wall seam is automatic. A MultiMesh billboard quad per live
  droplet renders the spray — the visible spray IS the simulation that
  places the marks (exact sync; a GPUParticles approximation was
  considered and rejected because GPU collisions cannot be read back).
  This replaces v1's 8 probe rays + distance-energy model and its
  up-surface stretch/climb heuristics. Same-colour dedup (skip a spot an
  existing decal already covers) makes repeated hits saturate coverage
  instead of churning the pool — old splats no longer visibly vanish
  mid-run. Decals verified on arbitrary meshes via the KayKit props in
  `scenes/arena/arena.tscn` (pillar, barrel, crates, column — CC0).
  Splash model v3 (owner ruling 2026-08-13, jtbug #464: floor and prop
  paint must read as ONE system, no box-shaped artifacts; overturns v2's
  "splotches much smaller"): the direct impact splat is floor-blob sized —
  `2 * paint_radius * rand(BRUSH_MIN_SCALE, BRUSH_MAX_SCALE)`, the same
  distribution the grid stamps, read live from PaintManager so the two
  layers cannot drift. Every splat stays on the face it was aimed at:
  no cross-corner bleed (`SURFACE_NORMAL_FADE 0.5`), width capped to
  92% of the face's visual AABB, top edge clamped below the prop top,
  aspect floored at 2:1 so clamps narrow rather than flatten. Corners
  get one splat per face — dedup is normal-aware (`DEDUP_NORMAL_DOT`),
  so the same spot on the same plane dedups but the other face of a
  corner never does. Ground bursts sweep 20 rays out to 2.25x radius
  (the floor blob's full satellite footprint); past the main disc a
  face gets a 0.9u base band exactly when the grid carries this cast's
  colour at its foot, so saturated floor never meets a bare face and
  props on bare ground stay bare. Droplet marks sit at 0.22-0.4u (the
  ortho-20 legibility floor) and the in-flight spray quads carry a splat
  albedo with alpha scissor. Worst case 32 decals per burst before
  dedup; live count exposed as the `paint/live_splat_decals` monitor —
  watch it against Forward+'s 512 clustered-element budget (shared with
  lights) in playtests, since paint never decays.
  Headless proof: `tests/test_splat_decals.tscn` (29 checks, including
  negative-controlled corner, face-cap, top-clamp, and base-band tests).

### 3. Buff sampling

`BuffSystem` reads the grid cell under the player center (exact, no
classification). Cell size 0.2 units is finer than any splat, so straddle
ambiguity disappears — the cell you're standing on wins. 0.1s sample
interval unchanged.

### 4. T5 area operations (grid ops)

| Spell | Grid op |
|---|---|
| Eruption (R5) | Count+clear RED in radius → burst scaled by count |
| Permafrost (B5) | Query BLUE clusters → spawn root colliders (greedy rect merge over cells) |
| Overgrowth (G4) | Morphological dilation of GREEN cells, +50% area, re-render stamps |
| Overcharge (Y5) | Count+clear YELLOW in radius → CDR per cell count |
| Blight Bloom (P5) | Query PURPLE, burst, set spent bit, 10s timer clears it |
| Amplify (O5) | Global timed multiplier — no grid state needed |

All ops iterate a bounded radius of the 256² grid — worst case the full grid
is 65k byte reads, trivial.

### 5. Readability hierarchy (telegraphs never live in the paint layer)

1. **Danger telegraphs** — separate decal/mesh overlays above ground.
   Reserved language: white-bordered dark fill, animated edge pulse. Nothing
   that hurts the player is ever communicated by the paint layer alone.
2. **Pickups** — Thanks orbs render above paint (gold, emissive).
3. **Actors** — enemies get rim-light separation from painted ground.
4. **Paint** — lowest visual priority; it is territory, not threat.
5. Colorblind pattern toggle (accessibility, OFF by default) renders per-color
   patterns into the paint layer's brush textures — one shader variant, not a
   second system.

### 6. Camera

Fixed 45° rig frames ~30×18 units of a 50-unit arena. Additions: 3-step zoom
(wheel / R3), screen-edge indicators for off-screen boss telegraphs. No
minimap at launch — revisit after playtest.

## Formulas

- Grid index: `cell = int((world.x - origin.x) / cell_size) + 256 * int((world.z - origin.z) / cell_size)`
- Cell size: `world_size / 256` (0.195 u at 50-unit arena)
- T6 stamp budget: 1 quad draw + ≤31k grid writes ≤ **3 ms** total frame cost
  (acceptance-tested below)

## Edge Cases

- Paint at arena edge: grid clamps like `world_to_pixel` does today.
- Overlapping stamps same frame: last-writer-wins per cell, matching the
  overwrite rule in spell-system-design.md.
- Corrupted cell overpainted by player: new color, corruption bit cleared —
  overwriting IS the cleanse (matches "player can paint over any existing
  paint").
- Suspend/resume: the grid serializes (65 KB PackedByteArray); the render
  viewport is rebuilt from the grid on resume (one full-grid re-stamp pass
  at load, off the gameplay clock).
- Blight Bloom spent bit must survive overwrite-by-purple (re-painting spent
  purple doesn't reset the lockout — anti-exploit).
- `painted_fraction()` is a full-grid scan (~1.1 ms) — callers poll on a
  timer (the audio ambient bed), never per frame.
- `clear_color_in_radius` clears matching cells exactly but erases the whole
  circle visually (exact re-stamping would cost ~31k quads at r=20). Gameplay
  reads the grid; the divergence is cosmetic.

## Dependencies

- `shaders/post_process_grayscale.gdshader` — reads viewport texture +
  corruption mask
- `scripts/systems/buff_system.gd`, `base_enemy.gd` — queries move to grid
- Boss docs — erasure and corruption ops
- docs/controller-input.md — reticle soft-snap queries the grid for "valid
  paint" targets
- Save doc — grid snapshot in suspend state

## Tuning Knobs

Grid resolution (256), paint texture resolution (1024), brush texture set
size, corruption mask resolution, zoom steps.

## Acceptance Criteria

- Casting Inferno Wave / Absolute Zero (arena-scale stamp) costs ≤3 ms on the
  dev machine, measured with the profiler before and after
  (engine-code rule: document the numbers).
- Orange paint grants the attack-speed buff 100% of the time (the current
  YELLOW misclassification is impossible by construction).
- A corrupted cell reports (color, corrupted=true); cleansing preserves color.
- Eruption on a half-red circle returns exactly the red cell count — no
  threshold noise.
- Zero per-frame heap allocations in stamp or query paths (profiler-verified).
