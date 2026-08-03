# Save, Settings & Menus

## Overview

Everything the player keeps and everything they configure. Four systems share
one storage layer: the **profile** (meta-progression), **settings**, **keybinds**,
and the **suspend slot** (one interrupted run). On top of that storage sit three
screens: the settings menu, the pause menu, and the run summary screen that ends
every run. The run summary is the screen players see most, so it gets the most
design here.

Storage rules: one profile, plain-text files under `user://`, atomic writes with
one backup generation, Steam Auto-Cloud for sync. No encryption and no
obfuscation.

Source decisions: locked vision ledger 2026-08-02
(`production/session-state/active.md`). Numbers owned elsewhere are cited, not
restated — see [combat-math.md](combat-math.md) and the Color economy doc.

## Player Fantasy

Saving is invisible. The player never sees a save prompt, never picks a slot,
and never loses a run to a closed lid. Hugh's progress is a growing palette that
is simply there when they come back, on any machine.

The run summary carries a different feeling. Death is not a fail screen. The
headline is how many townspeople Hugh restored, the world fades to gray to show
what was lost, and the Color counter ticks up to show what was kept. The player
should reach for **One More Run** before they finish reading.

## Detailed Rules

### 1. Save system

#### 1.1 Files

Four files under `user://`. Two formats, chosen by data shape.

| File | Format | Owner | Contents |
|---|---|---|---|
| `profile.json` | JSON | `SaveManager` | Meta-progression and lifetime statistics |
| `settings.cfg` | ConfigFile | `SettingsManager` | Video, audio, accessibility, game options |
| `keybindings.cfg` | ConfigFile | `KeybindManager` (exists) | Keyboard, mouse, and controller bindings |
| `suspend.json` + `suspend_paint.png` | JSON + PNG | `SuspendManager` | The one interrupted run |

JSON for the profile because it is nested and versioned. ConfigFile for settings
and keybinds because they are flat key-value data, and because
`scripts/systems/keybind_manager.gd` already uses it. Settings stay out of
`profile.json` so a progress reset never touches them.

Each file gets a `.bak` sibling. The suspend PNG is the paint image, not a
screenshot.

Set `application/config/use_custom_user_dir = true` and
`custom_user_dir_name = "HughsPalette"` in `project.godot`. This puts every file
in one predictable folder per platform, which is what Steam Auto-Cloud needs:

| Platform | Path |
|---|---|
| Windows | `%APPDATA%\HughsPalette\` |
| Linux and SteamOS | `~/.local/share/HughsPalette/` |
| macOS | `~/Library/Application Support/HughsPalette/` |

#### 1.2 What the profile holds

```jsonc
{
  "save_version": 1,
  "build_version": "0.4.2",
  "last_played_utc": "2026-08-02T14:31:07Z",
  "checksum": "<sha256 of the payload block>",
  "payload": {
    "color_balance": 1046,
    "unlocked_spells": ["red_t1_splat_shot", "blue_t1_frost_spray", "..."],
    "stat_ranks": { "max_hp": 3, "move_speed": 1, "base_damage": 2 },
    "boss_ladder": {
      "highest_unlocked": "sketch",
      "first_clears": { "megablob": true, "sketch": false },
      "best_kill_seconds": { "megablob": 84.2 }
    },
    "danger_max_unlocked": 0,
    "danger_selected": 0,
    "last_loadout": ["...", "...", "...", "..."],
    "onboarding_prompts_seen": ["dash_hint", "paint_buff_hint"],
    "statistics": { }
  }
}
```

`statistics` holds every number the run summary and the stats screen read:

- Lifetime: `restorations`, `thanks_collected`, `color_earned`, `runs_started`,
  `runs_won`, `runs_abandoned`, `deaths`, `playtime_seconds`
- Personal bests: `best_restorations`, `best_thanks`, `best_wave`,
  `best_single_hit`, plus `boss_ladder.best_kill_seconds`
- Tallies: `deaths_by_source` (killer id to count), `casts_by_spell` (spell id
  to count, drives the "favorite spell" line)

Lifetime restorations is the marquee number. It is the one stat the game shows
on the main menu under Hugh's name.

#### 1.3 Atomic write and backup rotation

One writer serves all four files. It takes a path and a `PackedByteArray`, so
JSON, ConfigFile text, and PNG bytes all take the same route.

Write sequence, in order:

1. Write the bytes to `<path>.tmp`. Check the return value of every store call
   and the value of `get_error()` after closing. Godot 4.4 changed
   `FileAccess.store_*` to return `bool` — read it (see
   `docs/engine-reference/godot/breaking-changes.md`).
2. If any step failed, delete `<path>.tmp` and report the error up. Never touch
   the live file.
3. Delete `<path>.bak` if it exists.
4. Rename `<path>` to `<path>.bak` if `<path>` exists.
5. Rename `<path>.tmp` to `<path>`.

Steps 3 to 5 never rename onto an existing path, so the sequence behaves the
same on Windows as on Linux and macOS. At every instant, at least one complete
file exists on disk.

Load sequence: try `<path>`, then `<path>.bak`, then built-in defaults. A load
that falls through to `.bak` sets a flag that shows a one-line toast on the main
menu. A load that falls through to defaults renames both bad files to
`<path>.corrupt.<unix_time>` and keeps them. Corrupt player data is never
deleted.

#### 1.4 When the game writes

| Trigger | Files written |
|---|---|
| Run ends (death, victory, abandon), after Color is awarded | `profile.json` |
| Meta purchase in the hub (spell unlock, stat rank) | `profile.json` |
| Settings menu closed, or 0.5s after the last change | `settings.cfg` |
| Rebind confirmed | `keybindings.cfg` |
| Wave boundary during a run (see 2.2) | suspend pair |
| Window close request | whatever is dirty |

The game never writes to disk during combat except at a wave boundary, and that
write runs off the main thread.

#### 1.5 Steam Cloud

Steam **Auto-Cloud**, configured on the partner site. No Steamworks SDK
integration and no GodotSteam dependency at launch.

- Root path `WinAppDataRoaming`, subdirectory `HughsPalette`
- Root overrides: `LinuxXdgDataHome` and `MacAppSupport`, same subdirectory
- Patterns: `profile.json`, `settings.cfg`, `keybindings.cfg`
- Quota: 64 files, 64 MB — far above need, so quota failures never happen
- Ship a native Linux build so Steam Deck writes to the SteamOS path directly

**The suspend slot is excluded from Cloud.** It is local to one machine. A 1 MB
paint snapshot is the file most likely to trigger a conflict dialog, and either
answer to that dialog loses a run. Meta progress syncs, the interrupted run does
not.

Conflict rule: with Auto-Cloud, Steam owns the conflict dialog and the game
cannot intercept it. The mitigation is write frequency — the profile is written
at every run end and every purchase, so the cloud copy is almost always current.
`last_played_utc` and lifetime playtime sit near the top of the file so a player
who opens it can tell which copy is newer.

#### 1.6 Profiles, versioning, and save editing

**One profile.** No slots, no character select. The roguelite meta *is* the save.
Slots would double the Cloud surface for a feature nobody has asked for. A
**Reset Progress** action lives at the bottom of the Game settings tab behind a
type-to-confirm dialog. It rewrites `profile.json` to defaults and deletes the
suspend pair. Settings and keybinds survive it.

`save_version` is an integer. On load:

- Version equals current — load it.
- Version below current — run the migration chain in order, then write the
  upgraded file back before the player does anything.
- Version above current — do not load and do not overwrite. Boot to the main
  menu with New Run disabled and the message
  `SAVE_FROM_NEWER_VERSION`. This protects a player who rolls back a build.

**Save editing is allowed.** No encryption, no obfuscation, no anti-tamper. The
`checksum` field detects truncated writes, not cheating. A checksum mismatch
loads the file anyway and logs a warning, because a hand-edited save must never
brick the game. Single-player game, edited saves can unlock Steam achievements,
and that is fine.

### 2. Mid-run suspend

#### 2.1 The problem

Runs are 15 to 20 minutes ([combat-math.md](combat-math.md)). Handhelds close
mid-run. Losing a run to a closed lid is the fastest way to lose a Deck player.

Steam Deck sleep does not kill the process, so sleep alone needs no save. What
needs a save is a real quit, a battery death, and a crash.

#### 2.2 Wave-boundary snapshots

**The suspend slot is written at wave boundaries only — never on quit.**

The snapshot is taken when a wave completes, during the clear lull before the
next wave starts. Quitting does not write anything, because the snapshot already
exists.

This is one mechanism covering four cases: clean quit, alt-F4, battery death,
and crash all resume the same way. It also removes the main-thread hitch from
the quit path, and it removes most of the save-scum window. A player who quits
90 seconds into wave 7 resumes at the start of wave 7 and replays it. Losing up
to one wave is the price, and the resume button states which wave it will start.

The game does not defend further against alt-F4 before death. Replaying a full
wave already costs more than the death does, and a single-player roguelite with
no leaderboards does not need anti-scum machinery.

Quitting during a boss fight resumes at the start of the boss fight with the
boss at full HP. Boss internal state is never serialized.

#### 2.3 Payload

```jsonc
{
  "save_version": 1,
  "build_version": "0.4.2",
  "run_id": "<uuid>",
  "created_utc": "...",
  "resume_wave": 7,
  "danger_level": 0,
  "boss_target": "megablob",
  "rng_state": 8814402993,
  "player": { "hp": 64, "max_hp": 120, "level": 6,
              "thanks_current": 12, "thanks_to_next": 70 },
  "loadout": ["red_t1_splat_shot", "...", "...", "..."],
  "cards_picked": ["power_up_2", "max_hp_1", "..."],
  "reroll_charges": 0, "banish_charges": 1,
  "banished_cards": ["magnetism_1"],
  "run_stats": { "restorations": 214, "thanks_collected": 288,
                 "elapsed_seconds": 512.4, "damage_taken": 96,
                 "best_single_hit": 340 },
  "paint_file": "suspend_paint.png"
}
```

Card picks are stored as a list and **re-applied through the normal card-apply
path on resume**. Derived stats are never serialized, so there is one source of
truth for what a card does.

#### 2.4 Paint snapshot

`PaintManager.paint_image` is a 1024x1024 RGBA8 image
(`scripts/systems/paint_manager.gd:8`, `:53`) — 4 MB raw, and typically 200 to
600 KB as PNG at real coverage.

Encoding it on the main thread would cost roughly 50 to 150 ms. Instead:

1. On the main thread, duplicate the image (a 4 MB copy, about 1 to 2 ms).
2. Hand the copy to `WorkerThreadPool`.
3. On the worker, encode to PNG bytes and write them through the atomic writer.

Nothing blocks a frame, and the copy means later stamps cannot corrupt the
snapshot mid-encode. This respects the zero-allocation-in-hot-paths rule in
`.claude/rules/engine-code.md` — the wave boundary is not a hot path, and the
copy happens once per wave.

#### 2.5 Resume

When a valid suspend exists, the main menu's primary button reads
**Resume Run — Wave 7** and New Run drops to secondary. Resume rebuilds the
arena, restores the paint image, replays the card list, restores HP, Thanks and
level, then starts the stored wave.

The slot is **consumed at run end, not at resume.** On resume the file is
rewritten with `resumed_count` incremented and it stays on disk, so a crash
during resume does not cost the run. It is deleted when the run ends by death,
victory, or abandon. It is still one slot — later snapshots overwrite it.

A suspend is discarded, with a one-time notice, when any of these are true:

- `build_version` differs from the running build (a patch may have removed a
  card or spell id)
- `save_version` is newer than the running build supports
- the profile was reset or replaced since the run started
- the JSON fails to parse

A missing or corrupt `suspend_paint.png` does **not** discard the run. The run
resumes with a bare arena and the message `SUSPEND_PAINT_LOST`. Losing the paint
hurts, but losing the run hurts more.

### 3. Settings menu

One scene, reached from both the main menu and the pause menu, in the same state
from either. Five tabs on shoulder buttons: Video, Audio, Input,
Accessibility, Game.

#### 3.1 Video

| Setting | Values | Default |
|---|---|---|
| Display mode | Windowed, Borderless Fullscreen, Exclusive Fullscreen | Borderless Fullscreen |
| Resolution | Modes reported by the display, windowed only | Native |
| Render scale | 50% to 100% in 5% steps | 100% |
| VSync | On, Off, Adaptive | On |
| Frame limit | Off, 30, 60, 90, 120, 144 | 60 |
| Show FPS | On, Off | Off |

Render scale is the real performance knob and the battery knob on Deck, so it
sits above VSync in the list. Under fullscreen the resolution row is disabled
and shows the display's native mode, which is honest rather than hidden.

Display mode and resolution changes open a **15-second revert dialog**
("Keep these settings?" defaulting to Revert). A wrong mode on a TV can lock a
player out of the menu that would fix it. Every other video setting applies
instantly with no confirmation.

#### 3.2 Audio

Three sliders, 0 to 100 in steps of 5, each showing its number.

| Bus | Default |
|---|---|
| Master | 80 |
| Music | 70 |
| SFX | 85 |

Plus **Mute when unfocused**, default On.

Buses are Master with Music and SFX as children, owned by the `AudioManager`
autoload. The audio doc owns bus contents and mixing.

#### 3.3 Input

Two columns per action: keyboard/mouse and controller. Rows come from
`KeybindManager.rebindable_actions`
(`scripts/systems/keybind_manager.gd:10-14`), extended with `pause`, `confirm`,
`cancel`, `reroll`, and `banish`.

Rules:

- Click or press a row, then press the input to bind. Escape or B cancels.
- A binding already used by another action is **rejected**, with a message
  naming the conflicting action. No silent swapping.
- `pause`, `confirm`, and `cancel` cannot be unbound. Escape and Start always
  reach the pause menu.
- Reset to Defaults per column.
- The screen shows the controller's own glyphs, not generic labels.

Aim assist strength lives here as a 0 to 100 slider, default 60, but the
controller design doc owns its meaning and tuning.

**Blocker:** `KeybindManager` stores only `events[0]` per action
(`scripts/systems/keybind_manager.gd:41-47`) and its `_event_to_dict` handles
keys and mouse buttons only. Controller support needs a keyboard binding *and* a
gamepad binding per action, plus `InputEventJoypadButton` and
`InputEventJoypadMotion` cases. This is a required change, not an optional one.

#### 3.4 Accessibility

| Setting | Values | Default |
|---|---|---|
| Colorblind palette | Default, Deuteranopia, Protanopia, Tritanopia, High Contrast | Default |
| Ground patterns per color | On, Off | **Off** |
| Screen shake | 0% to 100% in 10% steps | 100% |
| Flash reduction | On, Off | Off |
| Menu scale | 100%, 125%, 150% | 100% |
| HUD scale | 90%, 100%, 115% | 100% |

Ground patterns default Off. Canon: patterns are an accessibility option, not
the default art.

Flash reduction caps full-screen luminance changes, slows T6 spell flashes, and
softens the death desaturation. It pairs with a **one-time photosensitivity
notice shown before the title screen on first boot** — a launch requirement, not
a nice-to-have, because T6 juice is a real risk.

Menu scale and HUD scale are separate because they solve different problems.
Menu scale multiplies the window's content scale factor, so menus and the run
summary grow together. HUD scale is applied to the HUD's own CanvasLayer so a
player on a 7-inch Deck screen can grow the menus without the HUD eating the
arena.

**Subtitles:** the game has no dialogue system, no voiced lines, and no spoken
narration outside the ending cinematic (canon: minimal narrative framing). The
ending cinematic ships with always-on burned-in captions. There is no subtitle
toggle because there is nothing to toggle, and a dead toggle is worse than none.

#### 3.5 Game

| Setting | Values | Default |
|---|---|---|
| Language | English | English |
| Contextual hints | On, Off | On |
| Reset all hints | Action | — |
| Pause on focus loss | On, Off | On |
| Damage numbers | On, Off | On |
| Credits and attribution | Screen | — |
| Reset progress | Action, type-to-confirm | — |

The language dropdown ships with one entry. It is present at launch so the
control, the layout, and the reload path are all tested before a translation
exists. Every string in the game goes through `tr()` with a
`SCREAMING_SNAKE_CASE` key. Labels use word-smart autowrap, since translated
strings run longer. POT generation stays on in the export settings.

Credits and attribution is a launch requirement, not flavor — the art license
allowlist is CC0 and CC-BY, and CC-BY needs attribution.

#### 3.6 Navigation rules

These apply to every menu in the game.

- Every control is reachable and operable with a gamepad alone, and with a
  keyboard alone. Nothing is mouse-only.
- Shoulder buttons change tabs. D-pad or left stick moves focus. A or Enter
  activates. B or Escape goes back one level, and from the top level closes the
  menu.
- Sliders step with D-pad left and right and always show a number. A bare
  slider with no readout is not acceptable.
- On open, focus grabs the first control of the tab. Godot 4.6 separates
  mouse focus from keyboard and gamepad focus, so hovering with a mouse must not
  move the focus ring — test both paths on every screen (see
  `docs/engine-reference/godot/modules/ui.md`).
- Focus state is shown by an outline plus a fill change, never by color alone.
- Settings write 0.5 seconds after the last change, and again on close.

### 4. Pause menu

Escape or Start opens it. `get_tree().paused` goes true, and the pause
controller node runs with `PROCESS_MODE_ALWAYS` so it can close itself.

The game world dims to 60% behind the panel. Audio keeps playing and music ducks
to 40%. Pausing is allowed at any time, including mid-boss.

Four items, plus a small read-only run panel above them showing wave, elapsed
time, restorations, and Thanks.

| Item | Behavior |
|---|---|
| Resume | Closes the menu |
| Settings | Opens the settings scene, returns here on back |
| Abandon Run | Confirm dialog, then run summary in the abandon variant |
| Quit to Desktop | Confirm dialog when a run is active, then quit |

**Abandon Run** states exactly what the player keeps: "You will keep the Color
earned so far." Abandoning awards Color for everything done in the run, routes
through the same run summary screen, and clears the suspend slot. The confirm
dialog defaults focus to Cancel.

**Quit to Desktop** tells the player where they will resume: "Your run will
resume at the start of Wave 7." It writes nothing (2.2). The window close
request path takes the same route, with
`get_tree().auto_accept_quit = false` and a `NOTIFICATION_WM_CLOSE_REQUEST`
handler that flushes dirty settings before quitting.

There is no Quit to Menu item. Quit to Desktop and Abandon Run cover both
intents without making the player reason about which one keeps the run.

### 5. Run summary screen

Every run ends here. A player who does forty runs sees this screen forty times,
so it has to read fast, skip fast, and hook.

#### 5.1 Choreography (death variant)

| Beat | Duration | What happens |
|---|---|---|
| Killing blow | 0.6s | Time scale drops to 0.15, world desaturates to full gray, Hugh collapses |
| Hold | 1.0s | No UI. Camera pushes in slightly. Music drops to a single held note |
| Panel in | 0.4s | Summary wipes in as a paint stroke across the screen |
| Counters | up to 2.0s | Stat rows count up in order, one tick sound each, 0.15s apart |
| Color | 0.6s | Color total counts up, and the balance in the corner rises to the new total |
| Buttons | — | Buttons fade in and the primary takes focus |

Two rules make this survivable at run forty:

- **Any input during the counters completes all of them instantly.** No
  exceptions, no per-row skipping.
- **The panel ignores input for its first 0.5 seconds.** A player who dies with
  a movement key held or a spell button mashed must not blow through the screen
  before it renders. Buttons take focus only after the counters finish or are
  skipped.

The world desaturating to gray is the thematic beat. The player watches the
color they spent the run restoring drain away, then watches the Color they kept
tick up. Flash reduction slows the desaturation instead of cutting it.

#### 5.2 Content, in reading order

1. **Headline** — `The color faded.` with `Wave 7 of 9` under it. Never
   "You Died", never "Game Over". The framing is restoration, not failure.
2. **Run row** — townspeople restored, Thanks collected, waves cleared, run
   time. Restorations is the largest number on the row.
3. **Cause of death** — killer portrait, killer name, ability name, and the
   damage of the killing hit. One line: `Felled by Megablob — Seismic Slam (30)`.
   Damage values come from [player-stats.md](player-stats.md).
4. **Color breakdown** — itemized, one row per source, counting up in order:
   restorations, waves cleared, boss defeated, first-clear bonus, danger
   multiplier, then a bold total and the new balance. The **Color economy doc
   owns every value in these rows.** This screen owns the row set and the order:
   sum all flat sources, apply the danger multiplier, floor to an integer.
5. **Highlight** — exactly one earned callout, large, with a laurel. Picked by
   priority: new personal best, then first boss clear, then biggest single hit,
   then most-cast spell of the run. A personal best shows the previous value
   under it (`PB — previous 42`).
6. **Unlock teaser** — one line, the cheapest thing the player cannot yet
   afford: `Frost Spray II unlocks at 1,200 Color — 154 to go.` This single line
   does more retention work than the rest of the screen. It converts "I died"
   into "I am 154 away". Show at most one, and omit it when everything is
   unlocked.
7. **Buttons** — `One More Run` (primary, focused, same loadout and same danger
   level), `Change Loadout` (secondary), `Main Menu` (tertiary).

One More Run must be a single button press from the moment the screen settles,
with no menu in between. That is the whole retention loop.

#### 5.3 Victory variant

Same skeleton, same button set, different tone.

- Headline `<Boss> restored.` The world **re-saturates** instead of graying out,
  and the paint stroke is gold.
- Restored townspeople from this run stand behind the panel as a crowd. On a
  Dr. Grayscale clear this is the Phase 4 ally crowd, already on screen.
- Extra rows: boss defeated with fight duration, and a boss-time personal best
  when one was set.
- Ladder row when the ladder advanced: `The Sketch is now available.` This is
  the hook that replaces the unlock teaser when a new boss unlocks.
- First-clear bonus gets its own row with a flourish, since it is a large
  one-time Color award.
- The full ending cinematic plays **before** this screen on the first
  Dr. Grayscale clear only. Replays get the short beat, then this screen.
- Secondary button becomes `Choose Next Boss` when the ladder advanced or the
  boss picker is unlocked.

#### 5.4 Abandon variant

Headline `Run abandoned.` No cause of death row. Color breakdown and the
highlight both stay — a personal best set before abandoning is still a personal
best. Primary button is `One More Run`.

#### 5.5 Write order

Strictly:

1. Compute and award Color.
2. Update lifetime statistics and personal bests.
3. Write `profile.json` atomically.
4. Delete the suspend pair.
5. Enable the buttons.

The player can never quit between earning Color and banking it. If the write
fails, show a non-blocking banner naming the reason and **still enable the
buttons**. A failed save must not trap a player on a screen they cannot leave.

## Formulas

**Audio slider to bus volume.** For slider value `v` in 0 to 100:

```
if v == 0:  mute the bus
else:       volume_db = linear_to_db(v / 100.0)
```

**Screen shake.** `applied = base_amplitude × (shake_setting / 100)`.
A setting of 0 removes shake entirely, including boss slams.

**Menu scale.** `window.content_scale_factor = menu_scale / 100`.
**HUD scale.** `hud_layer.scale = Vector2.ONE × (hud_scale / 100)`.

**Counter animation.** `total_seconds = min(0.15 × visible_rows, 2.0)`.
Rows are revealed in order, so a screen with fewer rows finishes sooner.

**Save size budget.**

| File | Target | Ceiling |
|---|---|---|
| `profile.json` | under 16 KB | 64 KB |
| `settings.cfg` | under 2 KB | 8 KB |
| `suspend.json` | under 8 KB | 32 KB |
| `suspend_paint.png` | 200 to 600 KB | 1.5 MB |

Raw paint image size is fixed: `1024 × 1024 × 4 = 4,194,304 bytes`. PNG of
sparse coverage lands at 5 to 15% of that.

**Integrity check.** `checksum = sha256_text(payload_as_compact_json)`.
Compared on load, warned on mismatch, never blocking.

**Color breakdown.** Owned by the Color economy doc. This screen applies the
order of operations only:
`total = floor((restoration_color + wave_color + boss_color + first_clear_bonus) × danger_multiplier)`.

## Edge Cases

- **First boot.** All four files are absent. That is the normal path, not an
  error. Load defaults silently and show nothing.
- **Disk full or read-only user directory.** Every write reports the failure as
  a non-blocking banner and the game keeps running. The next trigger retries. No
  swallowed errors and no crash.
- **`profile.json` corrupt, `.bak` good.** Load the backup, toast once
  ("Progress restored from backup").
- **Both corrupt.** Rename both to `.corrupt.<unix_time>`, start a new profile,
  and tell the player where the old files went.
- **Save from a newer build.** Refuse to load and refuse to overwrite. New Run
  is disabled until the player updates.
- **Steam Cloud conflict dialog.** Steam owns it and Auto-Cloud gives the game
  no hook. Mitigated by write frequency, not by UI.
- **Suspend paint missing, suspend JSON valid.** Resume with a bare arena and
  say so. Never discard a run over its paint.
- **Suspend from an older build.** Discard with a notice on the main menu. Card
  and spell ids are not stable across patches.
- **Profile reset while a suspend exists.** Delete the suspend. The run
  references unlocks that no longer exist.
- **Deck wakes from a long sleep.** The first frame after focus returns can
  carry a huge delta. Clamp it so paint tick damage, cooldowns, and the wave
  timer do not jump. Losing one frame of simulation is correct here.
- **Controller unplugged mid-run.** Auto-pause and show "Controller
  disconnected". Resume needs an explicit input from any device.
- **Focus lost mid-run with Pause on focus loss On.** Pause. On Deck this covers
  the Steam button, which does not pause the process.
- **Mutual kill (player and boss die in the same frame).** Victory wins. The
  boss counts as defeated and the victory variant plays.
- **Level-up pending when the player dies.** Discard the queued cards. Death
  resolves first, and the summary screen does not wait behind a card prompt.
- **Two level-ups queued at once.** Handled in
  [combat-math.md](combat-math.md) — present them back to back. Unchanged here.
- **Player quits during the summary screen.** Color was banked before the
  buttons became usable (5.5), so nothing is lost.
- **Rebinding the pause key.** Blocked. `pause`, `confirm`, and `cancel` are
  reserved and cannot be cleared.
- **Every video setting at once on a machine that cannot do it.** The 15-second
  revert dialog is the backstop, and it runs on a real-time timer that is
  unaffected by `get_tree().paused`.

## Dependencies

- `scripts/systems/keybind_manager.gd` — exists, needs the two-binding rework in
  3.3 before controller support ships
- `scripts/systems/paint_manager.gd` — paint image is the suspend snapshot
  source (`:8`, `:42`, `:53`)
- `scripts/systems/wave_manager.gd` — wave boundary events drive snapshots.
  `wave_completed` (`:14`) is the hook, and `WaveState` (`:17`) is the state the
  resume path restores
- `AudioManager` autoload — bus names and indices for the audio tab
- [combat-math.md](combat-math.md) — run length, wave count, HP, Thanks curve
- [player-stats.md](player-stats.md) — stat ranks, damage values for the cause
  of death line
- [thanks-system.md](thanks-system.md) — level-up cards and card ids for the
  suspend payload
- Color economy doc (pending, task #2) — **every value in the Color breakdown**
- Controller input doc (pending, task #4) — glyph set, aim assist meaning
- Audio doc (task #5) — bus layout, ducking, menu sounds
- Steam release doc (task #6) — Auto-Cloud partner settings, Deck cert,
  achievements
- `docs/engine-reference/godot/` — verify all engine calls before implementing

**API verification note.** The engine reference warns that model knowledge
predates Godot 4.4 to 4.6. Before implementing, confirm these against the 4.6
class reference: `ConfigFile.encode_to_text` and `parse`,
`Image.save_png_to_buffer` and `load_png_from_buffer`,
`FileAccess.get_file_as_bytes`, `DirAccess.rename_absolute` and
`remove_absolute`, `String.sha256_text`, `AudioServer.set_bus_volume_db`,
`DisplayServer.window_set_vsync_mode`, `Engine.max_fps`,
`Viewport.scaling_3d_scale`, `Window.content_scale_factor`,
`WorkerThreadPool.add_task`, `SceneTree.auto_accept_quit`.

## Tuning Knobs

| Knob | Value | Notes |
|---|---|---|
| Snapshot cadence | Wave boundary | Raise to per-wave-half if replay loss feels bad |
| Backup generations | 1 | Two would double Cloud traffic for little gain |
| Suspend paint resolution | 1024 | Halving to 512 quarters the file and blurs resume |
| Settings write debounce | 0.5s | |
| Summary counter step | 0.15s per row, 2.0s cap | The single biggest feel knob on the screen |
| Summary input lockout | 0.5s | Raise if playtesters skip the screen accidentally |
| Death slow-mo | 0.15 time scale, 0.6s | |
| Death hold before panel | 1.0s | |
| Video revert countdown | 15s | |
| Default volumes | 80 / 70 / 85 | Master / Music / SFX |
| Default frame limit | 60 | |
| Default aim assist | 60% | Controller doc may override |
| Cloud quota | 64 files, 64 MB | |
| Unlock teaser count | 1 | More than one dilutes the hook |

## Acceptance Criteria

**Save integrity**

- Killing the process during a profile write leaves either the previous file or
  the new file intact, and the game loads without a visible error. Verified by
  scripted kill during the write, 20 iterations.
- A truncated `profile.json` loads from `.bak` and shows one toast.
- Two corrupt files produce a new profile plus two `.corrupt.<time>` files, and
  no data is deleted.
- A full disk produces a banner, never a crash and never a silent skip.
- No profile write happens during a wave. Verified by file-modified timestamps
  against wave start and end times.

**Suspend**

- Quit at any point in wave 7 and resume: the run starts at wave 7 with the
  HP, level, Thanks, cards, and paint that existed at the wave-6 boundary.
- Force-killing the process mid-wave gives the same result as a clean quit.
- Quitting mid-boss resumes at the boss opener with the boss at full HP.
- Snapshot cost is under 3 ms on the main thread. Verified in the profiler at a
  wave boundary.
- A suspend written by a different `build_version` is discarded with one notice
  and never loads.
- Deleting `suspend_paint.png` by hand still resumes the run, with a bare arena
  and a message.

**Settings**

- Every setting survives a restart.
- Every setting is reachable and changeable with a gamepad alone, and with a
  keyboard alone. No control needs a mouse.
- Changing to an unsupported display mode reverts by itself within 15 seconds
  with no input.
- Screen shake at 0 removes all shake, including a Megablob seismic slam.
- Menu scale at 150% leaves no clipped or overlapping text on 1280x800
  (Deck), 1920x1080, and 2560x1440.
- Ground patterns default Off in a fresh install.
- A rebind conflict is rejected and names the conflicting action.
- `pause` cannot be unbound by any route.
- Every visible string resolves through `tr()`. Verified by running with a
  pseudolocale where no key falls back to raw text.

**Pause menu**

- Opens within one frame of Escape or Start, from any game state including a
  boss channel.
- Abandon Run awards the same Color a death at that moment would award.
- Quit to Desktop names the wave the run will resume at.

**Run summary**

- Appears within 2.1 seconds of the killing blow, every time.
- Any input during the counters completes all of them in the same frame.
- Input in the first 0.5 seconds after the panel appears does nothing.
- Color is written to `profile.json` before the buttons become usable. Verified
  by killing the process the instant the buttons appear — the Color is banked.
- One More Run reaches gameplay in one button press with the previous loadout.
- The unlock teaser shows the cheapest unaffordable item, or nothing when all
  items are unlocked.
- The screen is fully readable and navigable with the colorblind palettes, with
  flash reduction on, and at 150% menu scale.
- No information on the screen is carried by color alone.
