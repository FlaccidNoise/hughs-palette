# Art Sourcing — License Policy & Provenance Log

Production doc, not a GDD. This file IS the provenance log — every asset
pack added to `addons/` or elsewhere in the repo gets a row in §3 as part of
the commit that adds it. Licenses below verified 2026-08-02.

## 1. License Policy

**Allowlist: CC0 and CC-BY only.** Commercial Steam release — anything with
downstream restrictions is a liability, not a convenience.

**Forbidden, no exceptions:**
- **CC-BY-SA** — share-alike forces the same license onto derivative works;
  incompatible with a commercial, closed-content release.
- **CC-NC / CC-BY-NC** (any Non-Commercial variant) — flatly disallows this
  use case.
- **GPL-licensed art** — copyleft terms attach to the work, not just code;
  treat as incompatible for the same reason as CC-BY-SA.

**CC0** requires nothing — public-domain equivalent, no attribution needed.
**CC-BY** requires attribution — see §2. When a source offers a choice (Poly
Pizza, see §4), always prefer the CC0-licensed version of an asset over a
CC-BY one from the same source if both exist, to keep the attribution list
short and the risk surface small.

**Non-CC proprietary terms (Mixamo)**: not on the CC0/CC-BY allowlist by
label, but usable — see §4 for the specific terms and why it's treated as
compatible without being "added to the allowlist."

## 2. Attribution Requirement

Every CC-BY-sourced asset requires an in-game credits screen entry. **This
screen is a build requirement**, not a nice-to-have — a CC-BY asset shipping
without its credit is a license violation, not a style choice.

- [ ] Credits screen lists: pack/asset name, author, source URL — pulled
      directly from this doc's provenance table (§3), not hand-maintained
      separately. One source of truth.
- [ ] CC0 assets do not require a credits entry (no attribution term exists
      to satisfy) but may be listed anyway for goodwill — optional, not
      gating.
- [ ] Credits screen is loc-ready (`tr()` wrapping applies to labels, not to
      proper names/URLs) per the English-only-but-loc-ready launch
      constraint in the vision ledger.

## 3. Provenance Log

Every pack added to the repo gets a row here in the same change that adds
the files. No exceptions — an asset without a row here has not been cleared
for use.

| Pack | Author | License | URL | Date Added |
|---|---|---|---|---|
| KayKit Character Pack: Adventurers | Kay Lousberg | CC0 | kaylousberg.com | 2026-07-01 |
| KayKit Character Pack: Skeletons | Kay Lousberg | CC0 | kaylousberg.com | 2026-07-01 |
| KayKit Dungeon Remastered | Kay Lousberg | CC0 | kaylousberg.com | 2026-07-01 |
| KayKit Medieval Hexagon Pack | Kay Lousberg | CC0 | kaylousberg.com | 2026-07-01 |
| Kenney Splat Pack | Kenney | CC0 | https://kenney.nl/assets/splat-pack | 2026-08-12 |
| Kenney Particle Pack | Kenney | CC0 | https://kenney.nl/assets/particle-pack | 2026-08-12 |
| Kenney Smoke Particles | Kenney | CC0 | https://kenney.nl/assets/smoke-particles | 2026-08-12 |
| Kenney UI Pack: Adventure | Kenney | CC0 | https://kenney.nl/assets/ui-pack-adventure | 2026-08-12 |
| Kenney Fantasy UI Borders | Kenney | CC0 | https://kenney.nl/assets/fantasy-ui-borders | 2026-08-12 |
| Kenney Impact Sounds | Kenney | CC0 | https://kenney.nl/assets/impact-sounds | 2026-08-12 |
| Kenney Interface Sounds | Kenney | CC0 | https://kenney.nl/assets/interface-sounds | 2026-08-12 |

All four KayKit packs verified directly against their bundled `LICENSE.txt`
files in `addons/*/LICENSE.txt` (or `addons/*/Assets/LICENSE.txt`) during
that pass — each states CC0 explicitly, attribution requested but "not
mandatory." No credits-screen entry is required for these, but crediting
Kay Lousberg costs nothing and is good practice.

The seven Kenney packs above were verified against each pack's bundled
`License.txt`, which states CC0 (public domain) explicitly. Extracted to:
`assets/textures/kenney_splat_pack/`, `assets/textures/kenney_particle_pack/`,
`assets/textures/kenney_smoke_particles/`, `assets/ui/kenney_ui_pack_adventure/`,
`assets/ui/kenney_fantasy_ui_borders/`, `assets/audio/kenney_impact_sounds/`,
`assets/audio/kenney_interface_sounds/`. No credits-screen entry required
(CC0), but crediting Kenney costs nothing and is good practice.

## 4. Candidate Pack Shortlist

Beyond the 4 KayKit packs already in `addons/`. Each license claim below was
checked against the source's own statement (not a third-party mirror) during
this pass.

| Source | License | Fit | Notes |
|---|---|---|---|
| **Kenney.nl** | CC0 | Allowlisted, direct add | Publisher's own FAQ and social statements confirm CC0 across the catalog: no attribution, no commercial restriction, remixing allowed. Large low-poly catalog, stylistically close to KayKit already. |
| **Quaternius** | CC0 | Allowlisted, direct add | Same terms as Kenney — CC0, explicitly commercial-use-cleared by the creator. Character/prop/environment packs in a compatible low-poly style. |
| **Poly Pizza** | **Mixed — CC0 or CC-BY, per model** | Allowlisted only per-asset | This is an **aggregator**, not a single license. Every individual model download states CC0 or CC-BY on its own page — check each model before pulling it in, do not assume the whole site is CC0. Filter to CC0 where possible (site supports a CC0-only search filter) to avoid attribution overhead; CC-BY pulls are fine but each one needs a §3 row and a credits-screen entry naming that specific model's author. |
| **Mixamo (Adobe)** | **Adobe's own EULA — not a Creative Commons license** | Usable, but not "allowlisted" in the CC0/CC-BY sense | Characters and animations are free to use in a shipped commercial game, royalty-free, no attribution required. The restriction that matters: raw character/animation files cannot be redistributed as a standalone asset pack, blueprint, or engine template — they must ship baked into the game, not as extractable source files. Fine for our use (import, retarget, ship compiled into the game); would NOT be fine if we ever redistributed the .fbx files as a separate downloadable asset pack. Track any Mixamo import in §3 with License = "Adobe EULA (Mixamo)", not "CC0"/"CC-BY" — it's a different obligation, don't conflate it with the CC bucket. |

Action: none of these are pulled into `addons/` yet. When one is, add its
row to §3 at the same time, and if it's CC-BY, add its credit before the
containing commit is considered done — not as a follow-up task.

## 5. Unified-Look Rule

Every external asset — CC0, CC-BY, or Mixamo — passes through the game's
shader/palette treatment before it ships:

- Flat shading (matches the KayKit low-poly base already in the project).
- Constrained to the game's **6-color paint palette** (Red/Blue/Green/
  Yellow/Purple/Orange per `spell-system-design.md` §Color Palette) wherever
  the asset carries color that would clash.
- Compatible with the **grayscale corruption shader** — the asset's base
  material must desaturate cleanly, since every enemy/prop in the world
  needs to render as "corrupted grey" before restoration and in-palette
  color after. An asset with baked-in lighting, painted-on shadows, or a PBR
  material stack that doesn't desaturate predictably doesn't ship, full
  stop — no exceptions carved out for "it's free and it looks good as-is."
- This is a gate, not a guideline: if a candidate pack can't take the flat-
  shaded/desaturate/recolor treatment without looking broken, it gets
  rejected at the sourcing stage, before any work is spent integrating it.

## 6. Scale & Rig Conventions

**KayKit's rig is the skeleton standard** for all character animation reuse.
Any new humanoid character asset (from Kenney, Quaternius, Mixamo, or
elsewhere) gets retargeted onto the KayKit skeleton rather than shipping its
own rig — this keeps every animation set (attack, hit-react, restoration/
departure per `enemy-design.md`'s lifecycle) reusable across every character
model in the game instead of authoring per-pack animation sets.

- [ ] New character imports: retarget to KayKit's bone hierarchy before
      first use, not after — retrofitting a shipped character onto a new
      rig later touches every animation reference.
- [ ] Scale: match new props/characters to KayKit's existing unit scale
      (KayKit packs are already mutually scale-consistent; anything new
      gets scaled to match on import, verified against a KayKit reference
      mesh in the same scene, not by eyeballing).

## Open / Could Not Fully Verify

- Poly Pizza's per-model license is enforced at download time by the site,
  not globally documented — there is no single "Poly Pizza license" to cite
  beyond "CC0 or CC-BY, check the model page." Anyone pulling a Poly Pizza
  asset must re-verify that specific model's license at pull time; this doc
  cannot pre-clear the aggregator as a whole.
- Kenney's FAQ/social statements are the creator's own claims (verified
  directly, not third-party paraphrase), but Kenney does not appear to
  bundle a `LICENSE.txt` per-pack the way KayKit does — confirm the license
  statement on the specific asset's own page at kenney.nl before each pull,
  same discipline as KayKit's bundled files.
