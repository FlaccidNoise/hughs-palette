# DevTools — Agent + Owner Game Control

Debug-only command layer that gives tests, the agent, and the owner full
control over a running game: spawn, state, paint, time, observation.
Approved by owner 2026-08-03. Not a gameplay system — no 8-section GDD.

## Architecture

One spine: every transport calls `DevTools.run(cmd, args)`.

| Transport | Consumer | Status |
|-----------|----------|--------|
| In-process (`DevTools.run`) | Headless test suites | Gate 1 (done) |
| TCP JSON-lines, 127.0.0.1:8642 | Agent via `tools/devctl.py` from Bash | Gate 2 (done) |
| Simulated input (`input.*`) | Agent driving menus through real routing | Gate 3 (done) |

## Input injection

`input.action` and `input.key` inject via `Input.parse_input_event`, so both
event handlers and polled action state see them. `input.click` injects via
`Viewport.push_input(event, in_local_coords=true)` — mouse events through
`parse_input_event` never reach Control picking, and the screen-coordinate
default mistranslates positions. A `tap` releases two frames after the press.
`state.ui` lists visible screens, the focused control, and every clickable
button with its center, so an agent can navigate menus by focus keys
(`input.key key=enter`) or real clicks (`input.click node=<path>`).

First real bug caught by these tools: the process's first MenuScreen dropped
its boot-time `grab_focus` (silently, any display server) — the title screen
was dead to a pad until a direction press. menu_screen.gd now defers the
first focus grab by one frame.

## Bridge

`make dev-run` launches windowed with the bridge armed. From Bash:

```sh
tools/devctl.py state.app
tools/devctl.py enemy.spawn type=blob rel='[3,0]' count=2
tools/devctl.py --json '{"cmd": "paint.splat", "args": {"pos": [2, 2], "color": "green"}}'
tools/devctl.py screenshot                # prints the absolute PNG path
```

Values parse as JSON when they can, else as strings. Exit codes: 0 ok,
1 command error, 2 game unreachable. Engine errors land in godot.log —
read the file, the bridge does not capture them.

`DevTools` is the last autoload (`scripts/systems/dev_tools.gd`). It is inert
unless BOTH hold:

- `OS.is_debug_build()` — release exports never arm it
- `HUGH_DEVTOOLS=1` env, or `--devtools` after `--` on the command line

Normal `make run` playtests are untouched. Test suites call
`DevTools.enable()` directly.

## Contract

- Command: `run("name", {args})` → `{ok: true, data: {…}}` or
  `{ok: false, error: "…including the fix"}`.
- Positions: `pos: [x, z]` or `[x, y, z]` absolute, `rel: [dx, dz]`
  player-relative. Prefer `rel` in tests — actors drift off origin.
- `enemy.kill` routes through `take_damage`, so enemies enter the
  restoration lifecycle — never a raw `queue_free`.
- Cheats write the real profile. `enable()` snapshots profile, settings, and
  run-suspend first; `profile.restore` puts all three back and reloads
  SaveManager.
- Reach-ins into private state (WaveManager `_spawn_boss`, SaveManager
  `_load_profile`) live only in dev_tools.gd, never in gameplay code.

## Commands

`help` returns this list with doc lines at runtime.

| Group | Commands |
|-------|----------|
| Enemies | `enemy.spawn` (blob/ranged/megablob), `enemy.list`, `enemy.kill` |
| Flow | `wave.set`, `boss.spawn`, `run.start`, `run.end` |
| Player | `player.hp`, `player.god`, `player.teleport` |
| Grants | `grant.thanks`, `grant.levels`, `grant.color`, `loadout.equip` |
| Casting | `cast.at` — cast a slot (1-4) at a world point through the real CastContext path (range clamp, enemy snap, paint re-snap); returns the resolved target |
| Paint | `paint.splat`, `paint.erase`, `paint.corrupt`, `paint.query`, `paint.clear` |
| Time | `time.scale` (Engine.time_scale 0–20), `time.pause` |
| Observe | `state.player`, `state.enemies`, `state.wave`, `state.paint`, `state.app`, `state.feel` |
| Safety | `profile.restore` |

Known limits: `time.scale` does not scale audio uniformly. Feel systems
(hit-stop, shake) self-disable headless — `state.feel` exposes the numbers so
checks read state instead of assuming VFX.

Capture gotchas (found during jtbug #464 verification):

- `screenshot` returns a stale frame while the tree is paused — and level-up
  card screens auto-pause after enemy kills while `state.app` still reads
  high fps. Before trusting a capture: check `state.ui` for `screens: []`,
  dismiss cards with `input.key key=enter`, stage live, pause only as the
  final step, and md5-compare consecutive captures.
- `paint.clear` while paused wipes the grid but the rendered layer stays
  visibly stale until the tree runs again.
- The camera does not follow `player.teleport` over long jumps — wait a beat
  or stage against an obstacle already in frame.
- The bridge binds one port (8642, first instance wins). A second `make
  dev-run` logs "Already in use" and devctl silently drives the OTHER
  instance. Check `lsof -nP -iTCP:8642` before staging.

## End-to-end proof

`tools/e2e_run.py` launches the game and plays a full run agent-driven
(menu → 9 waves → Megablob → summary → menu), screenshotting each phase into
`production/devtools-verification/`. 29/29 steps green, see that directory's
REPORT.md.

One gotcha that run exposed lives in the driver:

- Run-summary buttons stay disabled through the reveal animation — wait on
  `state.ui` `disabled: false` before clicking.

(The run also exposed ImpactFeel hit-stop clobbering an external
`Engine.time_scale`; fixed in 295d510 — hit-stop now restores the prior
scale, no re-assert needed.)

DevTools runs with `PROCESS_MODE_ALWAYS` so the bridge keeps answering while
the tree is paused (card select, pause menu, `time.pause`).

## Tests

`tests/test_devtools.tscn` — the suite calls `DevTools.run()` in-process,
which is the same entry point the TCP bridge forwards to.

```sh
~/Downloads/Godot.app/Contents/MacOS/Godot --path . --headless res://tests/test_devtools.tscn
```
