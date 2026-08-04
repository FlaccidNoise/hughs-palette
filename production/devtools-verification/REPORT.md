# DevTools Verification — Agent-Driven Full Run

**Date:** 2026-08-03 · **Driver:** `tools/e2e_run.py` via the TCP bridge ·
**Result: 29/29 steps passed.** Evidence: `evidence.json`, screenshots
`01`–`08` in this directory.

An agent (no human input) launched the windowed game and played the entire
loop: menu → spend → loadout → 9 waves → Megablob → victory summary → menu.
Every interaction went through DevTools commands — real input injection for
UI, dev cheats for pacing — and every claim below was read back from game
state, not assumed.

## What the run proved

| Phase | Evidence |
|-------|----------|
| Boot | `state.app` scene App, `state.ui` MainMenu, Play button focused (the gate-3 focus fix holds live) — `01_main_menu.png` |
| Menu flow | Real clicks: Play → SpendScreen, Back → LoadoutPicker, Confirm (starter loadout preselected) → run starts — `02`, `03` |
| Wave 1 combat | `input.action skill_1` ×4 painted 0 → 3344 grid cells (logical grid, the gameplay authority) — `04`, `05` |
| Waves 2–8 | Fast-forwarded at `time.scale 8` with `enemy.kill all` sweeps. 9 level-up card overlays detected via `state.ui` and clicked through while the tree was paused | 
| Boss | Wave 9 → `state.wave` BOSS, `state.enemies` shows megablob 2786/2800 HP — `06_boss.png` |
| Victory | Boss kill → summary: 458 restored, 630 Thanks, waves 9/9, Color +334 (114 restorations + 45 waves + 25 boss + 150 first clear) — `07_summary.png` |
| Loop closes | Summary buttons enable after reveal, Main Menu click returns to menu — `08_menu_after.png` |
| Profile safety | `profile.restore` reverted every cheat write — owner profile byte-identical to boot |

## Bugs found and fixed by building this

1. **First-screen focus drop** (menu_screen.gd) — the process's first
   MenuScreen silently lost its boot `grab_focus` on every display server.
   Title screen was dead to a pad until a direction press. Fixed: first
   focus grab deferred one frame. Commit 28ae24a.
2. **Megablob identity** (megablob.gd) — the boss inherited
   `enemy_id = &"blob"`, so the enemy_lifecycle.json thanks lookup and any
   id-based tooling misidentified it. Fixed: `&"megablob"` + config entry.
3. **Hit-stop vs time.scale** (driver-level workaround) — ImpactFeel
   hit-stop restores `Engine.time_scale` to 1.0, clobbering a devtools
   fast-forward. The driver re-asserts; a proper save/restore of the prior
   scale is a small ImpactFeel change if time-scale testing becomes routine.

## Flow-command sweep (wrap-up addendum)

The full run exercised the natural path, so the jump commands were verified
separately against a live headless game (8/8): `run.start` from the menu
(canon starter loadout default), `loadout.equip` live mid-run, `wave.set 5`,
`boss.spawn` (BOSS state + megablob listed), `enemy.spawn type=megablob`
(direct path, second boss listed), `run.end abandon`, `profile.restore`.
Every command in the registry is now proven against a running game.

## Reproduce

```sh
tools/e2e_run.py        # launches the game itself, ~6 minutes
```
