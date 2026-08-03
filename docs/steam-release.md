# Steam Release Checklist — Hugh's Palette

Production doc, not a GDD. Checklist-style. Every fact below is tagged
**VERIFIED** (checked against an official Steamworks doc or Valve source
during this pass, 2026-08-02) or **RE-CHECK** (secondary source or figure
that drifts — confirm again at submission time).

## 1. Steamworks Setup

- [ ] Register a Steamworks partner account, create the app.
- [ ] Pay the **Steam Direct fee: $100 USD per app.** Non-refundable, but
      credited back against the app's first $1,000 in gross Steam revenue.
      **VERIFIED** — [partner.steamgames.com/doc/gettingstarted/appfee](https://partner.steamgames.com/doc/gettingstarted/appfee)
- [ ] Build pipeline: export from Godot 4.6, upload via **SteamPipe**
      (Steamworks SDK `ContentBuilder/content` + `ContentBuilder/scripts`,
      configured under Steamworks partner site → Technical Tools → Edit
      Steamworks Settings → SteamPipe → Depots). **VERIFIED** —
      [GodotSteam exporting/shipping guide](https://godotsteam.com/tutorials/exporting_shipping/)
- [ ] Steam achievements/stats/cloud need the **GodotSteam** GDExtension
      (or equivalent Steamworks binding) — not in `addons/` yet. Godot 4.6
      compatibility needs GodotSteam ≥ 4.17. **RE-CHECK** version number at
      integration time — GodotSteam ships fast.
- [ ] Forward+ renderer note: the Steam overlay may not attach when running
      from the Godot editor under Forward+ unless overlay auto-init is set
      in Project Settings; the **exported** build is unaffected. **VERIFIED**
      (GodotSteam docs) — test in-editor overlay separately from the real
      concern (exported build).

## 2. Store Page Assets

| Asset | Spec | Status |
|---|---|---|
| Header capsule | 920×430 | RE-CHECK at submission (secondary sources agree, but Valve has changed capsule sizes before — confirm against Steamworks → Store Page Admin at upload time) |
| Small capsule | 462×174 | RE-CHECK |
| Main capsule | 1232×706 | RE-CHECK |
| Vertical/library capsule | 748×896 | RE-CHECK |
| Library capsule (loose) | 600×900 | RE-CHECK |
| Screenshots | **Minimum 5, minimum 1920×1080.** Upload 4K source if available — Steam downscales. | **VERIFIED** — [partner.steamgames.com/doc/store/assets/standard](https://partner.steamgames.com/doc/store/assets/standard) |
| Trailer | H.264 video / AAC audio, up to 1920×1080, 30 or 60 fps, mov/wmv/mp4. No hard length cap; **60–90s is the practical sweet spot**, lead with gameplay, keep any logo card under 5s. | **VERIFIED** codec/format — [partner.steamgames.com/doc/features/streaming_video](https://partner.steamgames.com/doc/features/streaming_video); length guidance is community best-practice, not a Valve rule |
| Trailer poster/thumbnail | Poster 600×380, thumbnail 232×130; custom thumbnail must be an actual video frame at 1920×1080 | RE-CHECK |

All capsule/screenshot art must go through the game's unified shader
treatment (flat shading, 6-color paint palette) — see
[art-sourcing.md](art-sourcing.md) for the rule. A capsule that looks like a
different game's asset flat-pasted in is a rejection risk on brand grounds
alone, independent of Steam's own checks.

## 3. Achievements (~20, proposed)

Grounded in locked systems: 6 paint colors, 36 spells (6×6 tiers), 4-boss
ladder (Megablob → Sketch → Palette → Dr. Grayscale), Danger Levels 1–5,
6 enemy types, Thanks/Color economy. Implemented via `ISteamUserStats`
(`RequestCurrentStats` → `SetAchievement` → `StoreStats`). **VERIFIED** API
shape — [partner.steamgames.com/doc/features/achievements](https://partner.steamgames.com/doc/features/achievements)

| # | Achievement | Trigger |
|---|---|---|
| 1 | First Restoration | Restore your first corrupted enemy |
| 2 | Full Palette, Day One | Finish a run with all 4 starter spells equipped (Splat Shot, Frost Spray, Mending Drop, Static Jolt) |
| 3 | Megablob, Undone | First-clear Megablob |
| 4 | Out of the Lines | First-clear The Sketch |
| 5 | True Colors | First-clear The Palette |
| 6 | Full Color Restored | First-clear Dr. Grayscale (ending) |
| 7 | Into Danger | Clear a Danger Level 1 run |
| 8 | Maximum Danger | Clear a Danger Level 5 run |
| 9 | Master Painter | Unlock all 36 spells |
| 10 | Monochrome | Win a run using only spells from a single color |
| 11 | Grand Unveiling | Cast a T6 spell for the first time |
| 12 | Big Help | Restore your first Elite enemy |
| 13 | Undo the Undoing | Restore a Corruptor |
| 14 | Full Wave | Clear all 9 waves in one run without dying |
| 15 | Fast Hands | First-clear Megablob in under 60s |
| 16 | Rainy Day Fund | Spend enough Color to fully upgrade one permanent stat line |
| 17 | Second Opinion | Use a level-up reroll |
| 18 | No Thank You | Use a level-up banish |
| 19 | Boss Rush | Beat all 4 bosses via the post-Grayscale boss picker in one session |
| 20 | A Thousand Thanks | Restore 1,000 townspeople cumulative, across all runs |

No violence-framed names ("kill", "defeat") — every achievement uses
restoration language per the game's narrative reframe
(`spell-system-design.md`).

## 4. Steam Cloud

Set **byte quota per user and file count** in Steamworks (App Admin → Cloud).
Common starting point: 10 MB / 10 files — small save files (JSON meta-
progression, settings, keybinds) fit comfortably under this.
**VERIFIED** — [partner.steamgames.com/doc/features/cloud](https://partner.steamgames.com/doc/features/cloud)

Two integration paths:
- **Auto-Cloud**: define a root path under `user://`; Steam syncs files under
  it automatically after the game exits. Simpler, no API calls.
- **ISteamRemoteStorage**: direct read/write control, `SetSyncPlatforms` per
  file if cross-platform sync needs are asymmetric.

Files to sync (final list depends on the save-system doc, task #3 on the
board): meta-progression (Color, unlocked spells/tiers, danger level
unlocked), settings (keybinds, accessibility toggles, colorblind palette),
NOT per-run state (runs don't resume across sessions per current design).

## 5. Steam Input + Controller Glyphs

Full Steam Input support means the game shows the player's actual controller
glyphs in prompts, not a hardcoded Xbox layout. **VERIFIED** —
[partner.steamgames.com/doc/features/steam_controller/getting_started_for_devs](https://partner.steamgames.com/doc/api/isteaminput)

- [ ] Build an **Action Manifest** (`game_actions_<appid>.vdf`) covering all
      36-spell-relevant actions: move, aim (right-stick ground reticle per
      the locked controller scheme), cast slot 1–4, dash.
- [ ] Use `GetDigitalActionOrigins` / `GetAnalogActionOrigins` +
      `GetGlyphForActionOrigin` to draw the right icon per bound input,
      including non-Steam-Input controllers via the Xbox-origin fallback
      path.
- [ ] Steam Input dev-mode must be enabled to iterate on the manifest before
      publishing; Steamworks settings must point at the bundled config file
      (Custom Configuration, bundled with game).
- Cross-reference the controller doc in flight (task #4) — that doc owns the
  actual binding scheme; this section only owns the Steam-side glyph wiring.

## 6. Steam Deck Verified

Valve scores four categories. **VERIFIED categories** —
[partner.steamgames.com/doc/steamdeck/compat](https://partner.steamgames.com/doc/steamdeck/compat);
**RE-CHECK the specific pixel/legibility numbers below** — sourced from
secondary aggregation, confirm against the live Steamworks compat page before
cert submission.

| Category | Requirement |
|---|---|
| Input | Full controller support, correct controller glyphs (see §5), on-screen keyboard auto-triggers for any text entry |
| Display | Native Deck resolution 1280×800 supported with sane defaults; interface text legible at ~12 inches viewing distance (commonly cited floor: smallest glyph ≥9px tall at 1280×800 — RE-CHECK exact figure) |
| Seamlessness | No compatibility warnings on launch; **no separate launcher window** — the game must go straight to gameplay or a controller-navigable in-game menu |
| System support | If shipping via Proton (Linux target), all middleware (including any anti-cheat, none currently planned) must be Proton-compatible |

Practical checklist:
- [ ] UI layout tested at 1280×800 specifically — this is a full doc-level
      task, not a spot-check (HUD, skill bar, level-up card modal, pause
      menu, settings menu — task #3/#4 territory).
- [ ] No launcher screen — export target must boot directly into the game.
- [ ] Controller-only playthrough of a full run, no keyboard/mouse touched.
- [ ] Deck hardware or Deck-equivalent Proton test pass before Verified
      review submission.

## 7. Rich Presence (Optional)

`ISteamFriends::SetRichPresence(key, value)` — up to 20 custom key/value
pairs, `"status"` shown in the friends list, `"connect"` for join strings
(not relevant, no multiplayer). **VERIFIED** —
[partner.steamgames.com/doc/features/enhancedrichpresence](https://partner.steamgames.com/doc/features/enhancedrichpresence)

**Cut if noisy per the brief.** If kept, scope it to one low-churn field:
`status` = current boss name during a boss fight, wave number otherwise. No
per-spell-cast updates — that's API spam for a game already running a paint
pipeline, not a differentiator.

## 8. Age Rating Questionnaire

Steam is **not** on the IARC system used by console/mobile storefronts — it
runs its own Steamworks content survey during the publishing flow.
**VERIFIED** — search results consistently confirm Steam uses a separate
Steamworks content survey, not IARC; **RE-CHECK** the exact current survey
question wording at submission, Valve revises it periodically.

How to answer honestly for this game: the survey asks about violence,
not narrative framing. Hugh's Palette has combat mechanics (projectiles,
AoE, HP bars, enemies "defeated") even though the fiction reframes defeat as
restoration. Answer the violence questions based on the **mechanical**
content (ranged/melee combat against humanoid-adjacent enemies, no gore, no
blood — corrupted enemies are grey silhouettes, restoration is a color
effect not a death animation) rather than the fictional gloss. Under-
disclosing because "it's not really violence, they're being healed" is the
wrong read of the questionnaire and risks a rating correction later.
Expect a mild rating (roughly ESRB E10+/PEGI 7-12 territory) given stylized,
bloodless combat — but this doc is not a rating determination, the survey
answers are.

## 9. Demo Build Gating

**Locked decision**: capped demo — 2 colors, first boss (Megablob) only,
same codebase gated behind a feature flag. Not a separate build/branch to
maintain in parallel.

- [ ] Flag gates: color unlock (2 of 6), spell tiers available, boss ladder
      cap (Megablob only, no post-Grayscale content reachable), Danger Level
      picker hidden.
- [ ] Demo gets its **own Steamworks app** (Valve requirement — demos are
      separate app IDs linked to the full game), separate store page,
      separate depot in the same SteamPipe config.

### Next Fest Timing Rule

**Enter Next Fest BEFORE launch, never after.** Two hard constraints,
**VERIFIED** — [partner.steamgames.com/doc/marketing/upcoming_events/nextfest](https://partner.steamgames.com/doc/marketing/upcoming_events/nextfest):
- The demo must be live **before the Fest starts** (games without a
  released demo aren't eligible; releasing the demo earlier than the Fest
  start is fine).
- The full game's **release date must be set after the Fest ends** — launch
  during or before the Fest window makes the game ineligible and pulls it.
- A title gets **one Next Fest**, ever. Pick the slot deliberately relative
  to the actual finish line, not the first available Fest.

## 10. Refund Window Implication

Steam refunds are automatic under **14 days AND under 2 hours playtime**.
**VERIFIED** — [store.steampowered.com/steam_refunds](https://store.steampowered.com/steam_refunds/)

Run length is locked at **15–17 minutes** (`combat-math.md`, canon). That
means the 2-hour refund window covers roughly the **first 6–8 runs**. Those
runs are not a warm-up period — for a meaningful slice of buyers, they ARE
the whole trial. Implication for scope, not just marketing copy:
- Onboarding and the first 3 waves need to sell the core loop fast — this is
  already a locked priority (contextual first-run prompts, dismiss-forever).
- Any first-session bug, crash, or confusing UI inside those 6–8 runs is a
  direct refund driver, not just a bad review. QA priority should weight
  early-run stability over late-game content polish pre-launch.

## 11. Release Checklist

- [ ] Build succeeds and boots on every shipped target (Windows minimum;
      confirm Linux/Mac targets against the actual store page platform
      commitments before promising them).
- [ ] SteamPipe upload verified on a real depot, not just local export.
- [ ] Cloud save **round-trip test**: save on machine A, force-sync, load on
      machine B (or a second Steam library folder), confirm no corruption
      and no silent overwrite of newer local state.
- [ ] Steam Deck (or Deck-equivalent Proton environment) full-run test,
      controller-only, 1280×800, no launcher screen.
- [ ] Achievements fire correctly and show unlock toasts in-game and in the
      Steam overlay — test at minimum one per category in §3.
- [ ] Age rating survey submitted and rating received before store page goes
      public.
- [ ] Demo app: separate depot verified, flag gating confirmed (2 colors,
      Megablob-only, no Danger Level access) by actually playing past the
      intended cap and confirming it holds.
- [ ] Next Fest entry submitted with demo already live, full-game release
      date set after Fest end (see §9).
- [ ] Store page assets pass Steamworks' own size validators at upload time
      (RE-CHECK items in §2 resolve here, not from this doc).

## Open / Needs Re-Verification at Submission Time

- Exact current capsule pixel dimensions (§2) — Valve has changed these
  before; confirm against the live Steamworks upload page, not this doc.
- GodotSteam version required for Godot 4.6 compatibility (§1) — moves fast,
  pin the version actually integrated.
- Steam Deck text-legibility pixel threshold (§6) — secondary-sourced,
  confirm against the current Steamworks Deck compat doc.
- Current IARC-adjacent Steamworks content survey question wording (§8).
