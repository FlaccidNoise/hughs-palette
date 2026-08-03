# Controller Input — Reticle Aiming & Device Parity

## Overview

Hugh's Palette ships with keyboard-and-mouse and controller as equal
first-class schemes. Controller aiming uses a **world-space ground reticle**
driven by the right stick, with a variable speed curve and soft snap to
enemies and paint. One scheme covers all 36 spells. No spell gets a bespoke
pad mode, no spell needs a held button, and no target reachable by mouse is
unreachable by pad.

The engineering core is a `TargetProvider` abstraction. Every skill consumes
a resolved target through one interface. The mouse implementation raycasts to
the ground plane. The pad implementation integrates the reticle. Skills never
read input devices.

Source decisions: locked vision ledger 2026-08-02
(`production/session-state/active.md`), Steam Deck Verified goal
(`docs/steam-release.md` §6).

## Player Fantasy

The pad player never feels they are playing the lesser version. The reticle is
a paintbrush tip hovering over the canvas — slow and deliberate when you nudge
it, fast when you sweep it. It clings gently to the corrupted townsfolk you
mean to restore and to the paint you already laid down. Precision comes from
the game meeting you halfway, not from thumb gymnastics.

The mouse player gets instant arena-wide retargeting. The pad player gets
assistance the mouse does not. Both can cast every spell at every legal
target.

---

## Detailed Rules

### 1. The reticle

#### 1.1 Model

The reticle is a ground point stored as a **player-relative offset** on the
XZ plane. It follows the player, so walking never strands it. The right stick
adds to the offset each frame. The offset is clamped to the **roam limit**
(§1.3) and to arena bounds.

Rendering: one `MeshInstance3D` quad at Y = 0.02, unshaded shader, drawn above
the paint layer. It is a child of `TargetingSystem` (§4.3), visible only while
the pad is the active device. In mouse mode the reticle hides and the hardware
cursor shows.

The stick vector is rotated by `ISO_ANGLE` (−45°), the same constant
`player.gd:10-12` applies to movement, so pushing the stick toward a corner of
the screen moves the reticle toward that corner.

#### 1.2 Speed curve

Slow near center for precision, accelerating outward. See §Formulas for the
exact expression. Behaviour:

| Stick tilt | Reticle speed | Purpose |
|---|---|---|
| Inside deadzone (0.15) | 0 | Rest |
| 0.15–0.4 | 2.0–3.5 units/s | Pixel-hunting a single enemy |
| 0.4–0.8 | 3.5–9 units/s | Normal retargeting |
| Full tilt | roam limit ÷ 0.75 s | Sweep to max range in 0.75 s |

Maximum speed **scales with the roam limit** so a full-tilt sweep from the
player to maximum range always takes 0.75 s, whatever spells are equipped. A
short-range loadout does not feel twitchy and a long-range loadout does not
feel sluggish. Speed is clamped to 10–18 units/s.

#### 1.3 Range and the roam limit

**The orthographic camera caps every range value in the game.** The arena
camera is `projection = 1`, `size = 20.0`, pitched 45°
(`scenes/main.tscn:49-51`). Ground displacement compresses to 0.707 on the
screen depth axis. At the Deck's 1280×800 the visible ground half-extent is
16.0 units wide and 14.1 units deep. The rig lerps at `follow_speed = 5.0`,
so a player running at 8 units/s leads the camera by 1.6 units.

Worst-case on-screen reach = 14.1 − 1.6 lag − 0.8 reticle radius − 1.0 margin
= **10.7 units**. Range classes therefore top out at 10 units:

| Class | Units | Used by |
|---|---|---|
| Self | 0 | Target is the player position |
| Short | 5 | Cones, Flash Step |
| Medium | 8 | Click-location placements |
| Long | 10 | Projectile aim, tethers, marks |

The **roam limit** is the largest `cast_range` among the four equipped spells,
recomputed on `loadout_changed`. Because it never exceeds 10, the reticle is
always on screen at every supported aspect ratio.

For aim-direction spells `cast_range` bounds the **reticle only**. Projectile
travel distance is a separate spell parameter and may exceed 10 units. Aiming
range and flight range are different things.

Any spell that wants a target beyond 10 units needs a camera change. That is a
`technical-director` escalation, not a silent per-spell exception.

#### 1.4 Soft snap magnetism

Magnetism assists, it never teleports. Two independent components:

1. **Drag** — inside a candidate's snap radius, reticle speed scales down to
   0.55×. The reticle feels sticky crossing a target. This applies at any
   stick tilt and gives tactile feedback while sweeping.
2. **Pull** — the reticle accelerates toward the candidate at up to 6 units/s,
   scaled by proximity and by how much the player is easing off the stick.
   Pull is zero at full tilt, so it never fights a deliberate sweep across a
   crowd.

Candidate selection: the nearest valid candidate to the reticle within the
snap radius. Ties break toward the candidate closer to the player. One
candidate is active at a time.

| Candidate | Snap radius | Condition |
|---|---|---|
| Enemy | 2.2 units | Any equipped spell has filter `ENEMY` |
| Paint cell | 3.0 units | Any equipped spell has filter `PAINT` |

Enemies win over paint when both are in range. Restored NPCs are never
candidates — they are non-interactive by design.

Pull goes inert 1.0 s after the last aim-stick input, so the reticle does not
crawl toward passing enemies while the player is not aiming.

**Assist strength is a settings slider.** `docs/save-and-settings.md` §3.3 owns
the control: a 0 to 100 slider defaulting to 60. This doc owns its meaning:

```
assist = slider_value / 60.0
```

So the shipped default of 60 is exactly 1.0×, the tuned reference point. The
slider scales pull and drag together. 0 disables assist. 100 gives 1.67×.
Mouse aiming ignores the slider and always runs at 0.

| Slider | Multiplier | Feel |
|---|---|---|
| 0 | 0.0 | No magnetism, raw reticle |
| 30 | 0.5 | Light stickiness |
| 60 (default) | 1.0 | Tuned reference |
| 100 | 1.67 | Strong pull for accessibility |

#### 1.5 Rest pose

After 2.0 s with no aim input the reticle eases to a rest pose at 35% of the
roam limit ahead of the player's last movement direction, at 12 units/s.

This makes the game playable one-handed on the left stick alone. A player who
never touches the right stick still fires where they are running. It is the
reason aim-direction spells can safely use reticle direction (§2.1).

#### 1.6 Visual states

| State | Presentation |
|---|---|
| Free | White ring, 60% opacity, center dot |
| Snapped to enemy | Ring contracts 15%, becomes four corner brackets, target enemy gets a rim outline |
| Snapped to paint | Ring fills at 40% alpha with that paint color, the paint blob edge pulses once |
| Range-clamped | Ring turns dashed beyond the clamp arc, a solid arc marks the limit |
| Cast feedback | Ring flashes at the resolved target point for 0.15 s |

The cast flash is the teaching mechanism for range. The player learns each
spell's reach by seeing where the cast actually landed. No persistent range
rings clutter the ground.

Legibility at 1280×800: 40 px per world unit. A 1.6-unit reticle renders 64 px
wide and 45 px tall (ground compression). Ring stroke is 0.14 units, giving
5.6 px by 4 px, plus a 1 px dark contrast edge so the ring survives on bright
paint.

Invalid targets never refuse the cast. Out-of-bounds and unwalkable
destinations clamp to the nearest legal point. Refusing an input on a pad
feels broken and wastes a cooldown check.

---

### 2. Per-mechanism mapping

#### 2.1 Aim-direction spells use reticle direction

Decision: aim direction is `normalize(reticle_position − player_position)`.
It is **not** left-stick-relative.

Reasons:

- The locked vision requires one scheme for all 36 spells. Left-stick aiming
  for some slots and reticle aiming for others means two mental models inside
  a single loadout.
- Twin-stick separation lets the player retreat while firing forward. With 25
  concurrent enemies that is not optional.
- Snap works for aim-direction spells too. A snapped reticle makes Splat Shot
  hit exactly the enemy under the brackets, which is the pad's answer to mouse
  precision.
- The rest pose (§1.5) covers the player who never touches the right stick.
  Their shots go where they run.

The mouse computes the identical vector from the cursor ground point. One
formula, two sources.

#### 2.2 The 36 spells

`Filter` drives snap candidates and cast-time resolution. `Range` is the
class from §1.3.

| Spell (color/tier) | Mechanism | Input type | Pad behaviour | Filter | Range |
|---|---|---|---|---|---|
| Splat Shot (R1) | Linear projectile | Aim direction | Fires along player→reticle | Enemy | Long |
| Ricochet Bolt (R2) | Bounce / pierce | Aim direction | Fires along player→reticle, bounce physics unchanged | Enemy | Long |
| Crimson Meteor (R3) | Cursor skillshot (delayed) | Click location | Impact point = reticle | Enemy (weak) | Medium |
| Splatter Mine (R4) | Deployable trap | Click location | Mine placed at reticle | None | Medium |
| Eruption (R5) | Paint detonation | Click location (on paint) | Reticle, then cast-time re-snap to densest red paint within 3.0 units | Paint: red | Medium |
| Inferno Wave (R6) | Nova / expanding ring | Self-cast | Button only, reticle ignored | — | Self |
| Frost Spray (B1) | Cone / spray | Aim direction | Cone axis = player→reticle | Enemy | Short |
| Ice Wall (B2) | Construct / barrier | Click location | Wall center = reticle, wall perpendicular to player→reticle | None | Medium |
| Glacial Chain (B3) | Tether (multi-target) | Aim direction | Snapped enemy is the tether target, else first enemy the beam crosses | Enemy (strong) | Long |
| Shatter Snap (B4) | AoE burst + conditional | Self-cast | Button only | — | Self |
| Permafrost (B5) | Paint transformation | Self-cast | Button only, radius centered on player | — | Self |
| Absolute Zero (B6) | Screen freeze | Self-cast | Button only | — | Self |
| Mending Drop (G1) | Instant self-heal | Self-cast | Button only | — | Self |
| Vine Tether (G2) | Life-drain tether | Aim direction | Snapped enemy is the tether target, else first enemy the beam crosses | Enemy (strong) | Medium |
| Verdant Shield (G3) | Absorb barrier | Self-cast | Button only | — | Self |
| Overgrowth (G4) | Paint expansion | Self-cast | Button only, radius centered on player | — | Self |
| Thorn Mantle (G5) | Reactive / thorns | Self-cast | Button only | — | Self |
| Life Canvas (G6) | Ultimate heal + conversion | Self-cast | Button only | — | Self |
| Static Jolt (Y1) | Auto-targeting | Auto (nearest enemy) | Unchanged on both devices, ignores the reticle | Auto | 10 acquire |
| Slick Trail (Y2) | Movement trail | Toggle (while moving) | Press once, runs for its duration, no aim, no hold | — | Self |
| Flash Step (Y3) | Blink / teleport | Click location | Destination = reticle, clamped to range then to nearest walkable point | None | Short |
| Gale Push (Y4) | Displacement / knockback | Aim direction | Cone axis = player→reticle | Enemy | Short |
| Overcharge (Y5) | Paint consumption | Self-cast | Button only, radius centered on player | — | Self |
| Velocity Storm (Y6) | Vortex | Self-cast | Button only, centered on player | — | Self |
| Toxic Lob (P1) | Arcing projectile | Click location | Landing point = reticle, arc solved to land there | Enemy (weak) | Medium |
| Plague Creep (P2) | Expanding autonomous zone | Click location | Seed placed at reticle | None | Medium |
| Contagion (P3) | AoE + spread | Self-cast | Button only | — | Self |
| Miasma Cloud (P4) | Autonomous moving entity | Aim direction | Travel direction = player→reticle | Enemy | Long |
| Blight Bloom (P5) | Paint activation | Self-cast | Button only, radius centered on player | — | Self |
| Blight Cascade (P6) | Conditional chain reaction | Self-cast (conditional) | Button only | — | Self |
| Quick Coat (O1) | Instant self-buff | Self-cast | Button only | — | Self |
| Blaze Mark (O2) | Single-target mark | Aim direction | Snapped enemy is the guaranteed mark, else first enemy the bolt hits | Enemy (strong) | Long |
| War Banner (O3) | Summon / construct | Click location | Banner planted at reticle | None | Medium |
| Ember Volley (O4) | Multi-projectile scatter | Aim direction | Scatter cone centered on player→reticle | Enemy | Medium |
| Amplify (O5) | Paint amplification (channel) | Self-cast (channel) | Press once, 1 s automatic channel, movement and dash stay free, no hold | — | Self |
| Berserker's Canvas (O6) | Transformation | Self-cast | Button only | — | Self |

36 rows, no gaps. 20 are self-cast and need no aiming at all.

#### 2.3 Consequences of the audit

Only **one** spell needs paint snapping. Eruption is the sole paint-interactive
spell with a click location. Permafrost, Overgrowth, Overcharge, Blight Bloom
and Amplify are all player-centered. The paint-query dependency (§Dependencies)
has exactly one consumer and runs once per cast, not once per frame.

**No spell requires a held button, a charge, or a two-stage confirm.** This is
now a constraint on the 29 unimplemented spells, not just an observation.
Hold-to-aim breaks pad ergonomics because the aiming thumb and the casting
finger must work at the same time.

---

### 3. Button layout

Default Xbox layout. Steam Deck uses the same layout because it presents as an
Xbox-compatible pad.

#### 3.1 Gameplay

| Control | Binding | Rationale |
|---|---|---|
| Move | Left stick | — |
| Aim reticle | Right stick | — |
| Slot 1 (primary) | Right trigger | Lowest cooldown, the "fire" affordance |
| Slot 2 (secondary) | Left trigger | Mirrors slot 1 |
| Slot 3 | Right bumper | Both thumbs stay on the sticks |
| Slot 4 | Left bumper | Both thumbs stay on the sticks |
| Dash | A | Direction comes from the left stick, so aim loss is limited to the 0.15 s dash |
| Pause | Start | Platform convention |

All four spells live on shoulders and triggers so neither thumb ever leaves a
stick to cast. Dash is the one action that costs a thumb, and it costs the
right thumb while its direction is read from the left stick, which is
unaffected. This matches the Hades convention.

Triggers are analog. They bind as `InputEventJoypadMotion` on
`JOY_AXIS_TRIGGER_LEFT` / `JOY_AXIS_TRIGGER_RIGHT` with `axis_value = 1.0`
and an action deadzone of 0.5, not as button events. The serialization spec
(§5) must handle this.

No real conflict exists in this layout, so no alternate default is specified.
L3 as an optional dash remap is offered in settings for players who want zero
thumb travel, but it is not the default. L3 is stiff on Deck hardware and dash
fires hundreds of times per run.

#### 3.2 Card selection (level-up)

| Control | Binding |
|---|---|
| Move focus between the 3 cards | D-pad left/right or left stick |
| Confirm card | A |
| Reroll | X |
| Banish | Y |

#### 3.3 Menu navigation

Rely on Godot's built-in `ui_*` actions. They already include D-pad, left
stick, `JOY_BUTTON_A` for `ui_accept` and `JOY_BUTTON_B` for `ui_cancel`.
**Do not remap or rebind the `ui_*` set.** Remapping them is how a menu
becomes unusable.

| Control | Binding |
|---|---|
| Navigate | D-pad or left stick |
| Confirm | A |
| Back / close | B |
| Switch tab or color page | LB / RB |
| Close pause menu | Start or B |

**Godot 4.6 dual-focus caveat.** Mouse focus and keyboard/gamepad focus are
separate systems in 4.6
(`docs/engine-reference/godot/modules/input.md`). Every screen must call
`grab_focus()` on a defined initial control when it opens. A screen that
opens with no focused control is dead to a pad, and that is an automatic Deck
Verified failure.

---

### 4. TargetProvider abstraction

#### 4.1 The interface

`TargetProvider` is an abstract class using the `@abstract` decorator added in
Godot 4.5. It extends `RefCounted`. It is queried, not pushed.

| Member | Returns | Meaning |
|---|---|---|
| `update(delta, player)` | void | Advance internal state. Pad integrates the reticle, mouse does nothing. |
| `get_ground_point(max_range)` | `Vector3` | Target on the Y=0 plane, clamped to `max_range` from the player |
| `get_aim_direction()` | `Vector3` | Normalized XZ direction from the player, Y = 0 |
| `get_snapped_enemy()` | `Node3D` | Currently snapped enemy, or `null` |
| `get_raw_point()` | `Vector3` | Unclamped point, for the reticle visual only |
| `get_state()` | enum | FREE, SNAPPED_ENEMY, SNAPPED_PAINT, CLAMPED |
| `set_roam_limit(units)` | void | Called on `loadout_changed` |
| `reset(player)` | void | Called on respawn and on device switch |

Two implementations:

- `MouseTargetProvider` — the body of the current
  `skill_manager.gd:_get_mouse_ground_position()` moves here unchanged, then
  clamps to `max_range`. `get_snapped_enemy()` returns the enemy whose
  collision shape the cursor ray actually hits, or `null`. The mouse gets
  exact hit-testing and **no magnetism**.
- `PadTargetProvider` — owns the reticle offset, the speed curve, magnetism
  and the rest pose.

#### 4.2 CastContext replaces the second parameter

`Skill.activate()` currently takes `(owner_node, target_pos)`. Tethers need
the snapped enemy and aim-direction spells need a direction, so the signature
must widen. Passing more parameters means editing 36 files the next time a
spell needs something new.

Decision: `Skill.activate(owner_node: CharacterBody3D, ctx: CastContext)`.

`CastContext` is a `RefCounted` holding `target_point`, `aim_direction`,
`snapped_enemy`, `caster_position` and `device`. `SkillManager` owns **one**
instance and refills it per cast, so the cast path allocates nothing
(`.claude/rules/engine-code.md`). Skills must not retain the reference past
`activate()`.

This is a breaking change to the 7 implemented skills. They must migrate in
the same changeset.

#### 4.3 Ownership

- `TargetingSystem` — a new `Node3D`, child of Player, sibling of
  `SkillManager`. Owns both providers, selects the active one, owns the
  reticle mesh, runs `update()` in `_process`. Aiming is player-scoped state
  that should die with the player, and the reticle needs a node to render.
  This avoids a fifth autoload.
- `InputDeviceManager` — a new **autoload**. Tracks the last-used device,
  emits `device_changed(device_type)`, owns nothing else. It must be global
  because the main menu shows glyphs and no Player exists there. Register it
  in `project.godot` and document it in `CLAUDE.md` alongside the other
  autoloads.

Device detection, in `_input()` on the autoload:

| Event | Result |
|---|---|
| `InputEventJoypadButton` | Pad |
| `InputEventJoypadMotion` above deadzone | Pad |
| `InputEventKey`, `InputEventMouseButton` | Keyboard and mouse |
| `InputEventMouseMotion` | Keyboard and mouse only if relative motion exceeds 2 px |

The 2 px threshold stops a bumped desk from flipping every glyph mid-fight.
The signal fires only on an actual change. Pad mode sets
`Input.mouse_mode = MOUSE_MODE_HIDDEN`, keyboard and mouse mode restores
`MOUSE_MODE_VISIBLE`.

#### 4.4 New Skill fields

| Field | Type | Purpose |
|---|---|---|
| `cast_range_class` | enum SELF / SHORT / MEDIUM / LONG | Resolves to units via `TargetingConfig` |
| `target_filter` | enum NONE / ENEMY / PAINT / AUTO | Drives snap candidates and cast-time resolution |
| `snap_paint_color` | PaintColor | Eruption only |

Range values live in `resources/targeting_config.tres`, never in script
constants. Gameplay values are data-driven
(`.claude/rules/gameplay-code.md`).

#### 4.5 Cast-time resolution is device-agnostic

The provider returns a raw point. The **spell** then resolves its own final
target from that point, using the same code on both devices. Eruption's
re-snap to the densest red paint within 3.0 units runs for a mouse player
too.

This is what makes the parity rule structural rather than aspirational.
Assistance that belongs to a spell lives in the spell. Assistance that belongs
to a device (reticle magnetism) lives in the provider and never changes what
is reachable.

---

### 5. KeybindManager fix

`scripts/systems/keybind_manager.gd` has three defects, not one.

1. **Joypad events serialize to `{}`** (`_event_to_dict()`, line 79). The
   empty dictionary is written, then `_load_and_apply()` skips it (line 32).
   The binding is lost with no error.
2. **Only `events[0]` is saved** (line 46). An action bound to both a key and
   a pad button loses the pad binding on the next save.
3. **`rebind_action()` erases all events** (line 53). Rebinding the keyboard
   key destroys the controller binding for that action.

#### 5.1 Required format

`user://keybindings.cfg` stores an **array** of event dictionaries per action,
plus a per-action deadzone, plus a format version.

| Key | Value |
|---|---|
| `[meta] version` | `1` |
| `[keybindings] <action>` | `{"events": [ ... ], "deadzone": float}` |

Event dictionary shapes:

| Type | Fields |
|---|---|
| `key` | `physical_keycode` |
| `mouse` | `button_index` |
| `joy_button` | `button_index` |
| `joy_axis` | `axis`, `axis_value` (sign carries direction, −1.0 or +1.0) |

**Never persist the device index.** Godot's device index changes when a
controller reconnects or when the Deck resumes from sleep. All events save
with `device = -1`, meaning all devices.

#### 5.2 Deadzone handling

`InputEventJoypadMotion` has no deadzone property. Deadzone is per action on
the InputMap, applied with `InputMap.action_set_deadzone(action, value)`. The
config stores it per action and reapplies it on load.

Two different deadzones exist and must not be confused:

- **Action deadzone** — 0.5 for triggers used as digital buttons, 0.05 for the
  four aim actions.
- **Reticle radial deadzone** — 0.15, passed explicitly to
  `Input.get_vector(&"aim_left", &"aim_right", &"aim_up", &"aim_down",
  AIM_DEADZONE)`.

The aim actions must use a *low* action deadzone. Action strength is zeroed
below the action deadzone before `get_vector()` ever sees it, so an action
deadzone above 0.15 would clip the fine-control band and destroy §1.2.

#### 5.3 Per-device-class rebinding

Each action holds at most one keyboard-or-mouse binding and at most one pad
binding. `rebind_action()` erases only events of the same device class as the
incoming event. Rebinding a key leaves the pad binding intact and vice versa.

#### 5.4 Action list

Add to `rebindable_actions`: `aim_left`, `aim_right`, `aim_up`, `aim_down`,
`reroll`, `banish`. Keep `ui_*` out of the list permanently (§3.3).
`docs/save-and-settings.md` displays `pause`, `confirm` and `cancel` as rows on
the rebinding screen but blocks editing them. That is consistent with this
doc — displayed is not rebindable.

New joypad events to add to `project.godot` defaults:

| Action | Joypad event |
|---|---|
| `move_left` / `move_right` | `JOY_AXIS_LEFT_X` at ∓1.0 |
| `move_up` / `move_down` | `JOY_AXIS_LEFT_Y` at ∓1.0 |
| `aim_left` / `aim_right` | `JOY_AXIS_RIGHT_X` at ∓1.0 |
| `aim_up` / `aim_down` | `JOY_AXIS_RIGHT_Y` at ∓1.0 |
| `skill_1` | `JOY_AXIS_TRIGGER_RIGHT` at 1.0 |
| `skill_2` | `JOY_AXIS_TRIGGER_LEFT` at 1.0 |
| `skill_3` | `JOY_BUTTON_RIGHT_SHOULDER` |
| `skill_4` | `JOY_BUTTON_LEFT_SHOULDER` |
| `dash` | `JOY_BUTTON_A` |
| `pause` | `JOY_BUTTON_START` |
| `reroll` | `JOY_BUTTON_X` |
| `banish` | `JOY_BUTTON_Y` |

#### 5.5 Load validation

An unknown `type` string skips that event, keeps the project default for the
action, and logs a warning naming the action and the bad type. Loading never
fails silently and never leaves an action unbound
(`.claude/rules/gameplay-code.md`, no swallowed failures).

#### 5.6 Glyph lookup replaces the name lookup

`get_action_key_name()` returns `"?"` for every joypad event today (line 71).
Replace it with `get_action_glyph(action, device) -> Dictionary` returning
`{"texture_id": String, "text_fallback": String}`. The HUD draws the texture.
The text fallback serves screen readers and any missing glyph.

---

### 6. Steam

#### 6.1 Steam Input stance

**Gameplay reads Godot InputMap actions only.** No gameplay code path calls a
Steam API. Godot 4.5 and later use the SDL3 gamepad driver, which already
handles Xbox, PlayStation, Switch and Deck controllers natively.

Steam Input is a **compatibility and presentation layer** on top:

- Ship an official Steam Input configuration built on the **Gamepad
  template**, not the Keyboard/Mouse template, with the §3 layout as the
  default. Exotic controllers then arrive at the game as a standard pad.
- Use Steam Input only for **glyph lookup** when the Steam API is available.
  A built-in glyph set is the fallback, so a non-Steam build and an offline
  launch both work.

This resolves against `docs/steam-release.md` §5, which owns the Steam-side
glyph wiring and the action manifest. That doc's `GetGlyphForActionOrigin`
path is the enhanced presentation layer. This doc owns the binding scheme it
presents.

Known failure mode to test: if a player's Steam Input config is in
Desktop/Keyboard-and-Mouse mode, the Deck sends key and mouse events and the
game shows keyboard glyphs while the player holds a pad. Shipping the official
Gamepad-template config is the mitigation.

#### 6.2 Glyph switching

Glyphs follow the **last-used device**, driven by
`InputDeviceManager.device_changed` (§4.3). Brand selection reads
`Input.get_joy_info(device)` for `vendor_id` and picks Xbox, PlayStation,
Nintendo or Deck art, falling back to Xbox.

Verify at implementation: `Input.get_joy_info()` field names, and the Steam
Deck environment-variable check. Neither is confirmed against 4.6 here. The
Xbox fallback makes a wrong guess harmless, since Deck's own UI uses Xbox
glyphs.

Glyph art must be CC0 or CC-BY per the project license allowlist, with the
attribution recorded in the credits screen (`docs/art-sourcing.md`).

Glyph icons in the skill bar render at **24 px minimum at 1280×800**. Icons
need more size than text to stay readable at Deck viewing distance. This is a
project target, not a Valve requirement.

#### 6.3 Deck certification notes

`docs/steam-release.md` §6 owns the Verified checklist and the text
legibility figure. Input-specific requirements:

- The §3 default layout must cover **100% of gameplay and menus with zero
  configuration**. A player who never opens settings must be able to finish a
  full run.
- No keyboard prompt may appear anywhere in the default flow. If the save
  system introduces text entry, it needs the Steam overlay keyboard. Flag to
  the save and settings doc as a cross-doc dependency.
- Every screen defines an initial focus control (§3.3, 4.6 dual-focus).
- `project.godot` sets `window/size/viewport_width = 1280`,
  `viewport_height = 720` and **no stretch mode**. Set
  `window/stretch/mode = "canvas_items"` and `aspect = "expand"` so the UI
  scales and the 3D view keeps its vertical extent at 16:10.
- The Deck's 16:10 aspect is **narrower** than 16:9 in world units (32.0 wide
  against 35.6). All range values are validated against 16:10, the narrowest
  supported aspect. See §1.3.
- Suspend and resume re-enumerates controllers. Because no device index is
  persisted (§5.1), bindings survive. Add this to the Deck test pass.
- The Deck trackpads emit mouse events under a custom config. That flips the
  game to mouse mode and mouse aiming works correctly. No special handling.

---

### 7. Mouse parity rule

**Nothing may be possible on mouse that is impossible on pad.** Skill
expression may differ. Capability may not.

Four structural guarantees, not conventions:

1. **Single funnel.** Every target originates from a `TargetProvider`. No
   skill reads `get_mouse_position()`, `Input`, or any device state. This is
   grep-enforceable in review (§Acceptance Criteria).
2. **Range ceiling.** Every `cast_range` is at most 10 units and the reticle
   roam limit equals the largest equipped range, so no legal target sits
   outside the reticle's reach. Flash Step's entire destination set is
   reachable on pad.
3. **Device-agnostic cast-time resolution** (§4.5). Eruption's paint re-snap
   is a spell rule, so a pad player and a mouse player detonate the same
   blobs.
4. **Snap targets.** Where the mouse has pixel precision, the pad has
   magnetism to the same discrete targets — enemies and paint blobs. Every
   spell whose precision matters resolves to a discrete target, never to a
   sub-pixel coordinate.

Permitted asymmetries: the mouse retargets across the screen instantly, the
pad takes up to 0.75 s. The pad gets magnetism, the mouse gets none. Both
reach every target.

---

## Formulas

### Reticle integration

```
raw   = Input.get_vector(aim_left, aim_right, aim_up, aim_down, AIM_DEADZONE)
m     = raw.length()                          # 0..1, radially rescaled
dir   = iso_rotate(raw)                       # same 45° constant as player.gd
v_max = clamp(roam_limit / TRAVERSE_TIME, SPEED_FLOOR, SPEED_CEIL)
v     = MIN_SPEED + (v_max - MIN_SPEED) * pow(m, CURVE_EXP)
offset += dir * v * drag * delta
```

### Magnetism

```
c       = nearest candidate within SNAP_RADIUS of the reticle
w       = 1 - distance(reticle, c) / SNAP_RADIUS        # 0..1
drag    = lerp(1.0, DRAG_MIN, w * assist)
settle  = clamp(1 - m / SETTLE_THRESHOLD, 0, 1)
pull    = PULL_MAX * w * settle * assist
offset += direction_to(c) * pull * delta
```

`assist` is `slider_value / 60.0` (§1.4), so the default is 1.0. Pull is
skipped entirely if the aim stick has been idle longer than `TRACK_WINDOW`.

Worked check at the default: an enemy 0.5 units from the reticle with the stick
released gives `w = 0.77`, `settle = 1`, `pull = 4.6` units/s, closing the gap
in 0.11 s. Sweeping past that enemy at full tilt gives `settle = 0`, so pull
is 0 and drag is 0.65 — the reticle slows 35% and does not stick.

### Rest pose

```
if idle_time > REST_DELAY:
    rest    = last_move_direction * roam_limit * REST_FRACTION
    offset  = offset.move_toward(rest, REST_SPEED * delta)
```

### Cast-time clamp

```
to_target = reticle_world - player.global_position
target    = player.global_position + to_target.limit_length(skill_range)
target    = clamp_to_arena_bounds(target)
```

### Screen geometry (derivation for §1.3)

```
ground depth compression = sin(45°)               = 0.707
visible depth half-extent = (ortho_size / 2) / 0.707 = 14.14 units
visible width half-extent (16:10) = ortho_size * 1.6 / 2 = 16.0 units
camera lag at full speed  = move_speed / follow_speed = 8.0 / 5.0 = 1.6 units
safe reach = 14.14 - 1.6 - 0.8 - 1.0 = 10.7 units
pixels per world unit at 1280x800 = 800 / 20 = 40
```

---

## Edge Cases

- **Reticle inside the player.** Aim direction falls back to the last non-zero
  aim direction, then to the last movement direction. It never returns
  `Vector3.ZERO` to a spell.
- **Snapped enemy dies or is restored mid-aim.** Snap releases on the same
  frame, the reticle holds its world position, and pull re-acquires only on
  the next aim input.
- **Device switch mid-cast.** The active provider changes at the next
  `_process`, never inside `activate()`. `reset()` places the pad reticle at
  the mouse's last ground point, so aim does not jump.
- **Loadout has mixed ranges.** Roam limit is the largest. Casting a shorter
  spell clamps and flashes the ring at the clamped point (§1.6).
- **Eruption cast with no red paint nearby.** The re-snap finds nothing, the
  raw reticle point is used, and the spell resolves as its bare-ground case.
  No cast is refused.
- **Flash Step into a wall or out of bounds.** Clamps to the nearest walkable
  point. Never refused.
- **Player dies with the reticle far out.** `TargetingSystem` hides the
  reticle on death and calls `reset()` on respawn.
- **Controller unplugged mid-run.** `InputDeviceManager` falls back to
  keyboard and mouse, restores the cursor, and hides the reticle. The game
  auto-pauses and shows the reconnect prompt owned by
  `docs/save-and-settings.md`. Deck resume re-enumerates, and because no
  device index is stored, bindings survive.
- **Both devices used at once.** Last event wins. The reticle and cursor never
  render at the same time.
- **Corrupted `keybindings.cfg`.** Any parse failure falls back to project
  defaults and logs. The player is never locked out of input.
- **Two level-ups queued at once.** Card focus regrabs for each card screen in
  turn (§3.3).
- **Amplify channel plus dash.** Both run. The channel is not interruptible
  and does not lock movement.

---

## Dependencies

| System | Dependency |
|---|---|
| `docs/paint-tech.md` | Reticle paint state reads one grid cell per frame. Eruption's cast-time re-snap needs a bounded query: **`find_densest_color_centroid(world_pos, color, radius) -> Vector3`**, returning `Vector3(NAN, NAN, NAN)` when nothing is found. At 0.2 units per cell a 3.0-unit radius scans about 700 cells, once per cast. The pixel-space `identify_color()` path is deleted by that doc, so this doc targets the grid. |
| `scripts/player/skill_manager.gd` | `_get_mouse_ground_position()` is deleted. `_try_activate()` reads the provider. |
| `scripts/skills/skill.gd` | `activate()` signature changes to `CastContext`. 7 implemented skills migrate. |
| `scripts/systems/keybind_manager.gd` | §5 rewrite. |
| `project.godot` | Joypad defaults (§5.4), `InputDeviceManager` autoload, stretch mode. |
| `CLAUDE.md` | Document the new autoload. |
| `docs/steam-release.md` | §5 owns Steam glyph wiring, §6 owns the Verified checklist and the legibility figure. |
| `docs/save-and-settings.md` | Owns the rebinding screen, the two-column keyboard/controller layout, the assist slider control, and the controller-disconnect pause. This doc owns the assist slider's *meaning* (§1.4) and the binding scheme it displays. That doc independently flagged the same `KeybindManager` blocker (§5). |
| `docs/combat-math.md` | Should absorb the range-class ladder as a canon column. |
| `docs/spell-system-design.md` | Should absorb the no-hold-button constraint and the Amplify channel clarification. |
| `scenes/main.tscn` | Camera `size = 20.0` and `follow_speed = 5.0` set the range ceiling. Changing either invalidates §1.3. |

---

## Tuning Knobs

| Knob | Default | Effect |
|---|---|---|
| `AIM_DEADZONE` | 0.15 | Rest threshold on the aim stick |
| `MIN_SPEED` | 2.0 units/s | Fine-control speed near center |
| `CURVE_EXP` | 2.0 | Higher gives a wider precision band, range 1.5–3.0 |
| `TRAVERSE_TIME` | 0.75 s | Full-tilt sweep from player to max range |
| `SPEED_FLOOR` / `SPEED_CEIL` | 10 / 18 units/s | Clamp on derived max speed |
| `SNAP_RADIUS_ENEMY` | 2.2 units | Enemy magnetism reach |
| `SNAP_RADIUS_PAINT` | 3.0 units | Paint magnetism reach |
| `DRAG_MIN` | 0.55 | Stickiness crossing a target |
| `PULL_MAX` | 6.0 units/s | Peak magnetism |
| `SETTLE_THRESHOLD` | 0.5 | Stick tilt above which pull is zero |
| `TRACK_WINDOW` | 1.0 s | Idle time before pull goes inert |
| `REST_DELAY` | 2.0 s | Idle time before the rest pose engages |
| `REST_FRACTION` | 0.35 | Rest distance as a fraction of roam limit |
| `REST_SPEED` | 12 units/s | Ease speed toward rest |
| Range classes | 0 / 5 / 8 / 10 units | Bounded by §1.3, never above 10 |
| Assist strength | 60 of 100 | Player setting, `assist = slider / 60.0` |
| Trigger action deadzone | 0.5 | Analog trigger treated as digital |
| Aim action deadzone | 0.05 | Must stay below `AIM_DEADZONE` |

All values live in `resources/targeting_config.tres`.

---

## Acceptance Criteria

1. A full run finishes on controller alone, from launch through boss kill and
   the run summary, with no keyboard or mouse touched and no settings changed.
2. `grep -rn "get_mouse_position\|Input\." scripts/skills/` returns nothing.
   Skills never read devices.
3. For all 36 spells, every target point reachable by mouse within
   `cast_range` is reachable by the pad reticle. Verified by a headless test
   that sweeps the reticle to its roam limit on 16 compass headings and
   compares against the mouse-reachable set.
4. Eruption detonates the same paint blob on both devices from the same
   reticle or cursor position, for 10 sampled positions near paint edges.
5. Rebinding a keyboard key leaves that action's pad binding intact, and the
   reverse. Verified by inspecting `keybindings.cfg` after each rebind.
6. `keybindings.cfg` round-trips a pad binding: bind, quit, relaunch, and the
   binding still works. Currently this fails, since joypad events serialize to
   `{}`.
7. Unplugging and reconnecting a controller mid-run preserves all bindings.
8. Every menu screen has a focused control within one frame of opening, on
   pad, with no mouse movement.
9. At 1280×800 the reticle measures at least 40 px on its shortest screen axis
   and stays legible over every paint color.
10. The reticle never leaves the viewport during normal play at any supported
    aspect ratio, including 16:10.
11. Glyphs switch within one frame of the first input from a different device,
    and a bumped mouse does not trigger a switch.
12. No spell requires holding a button, charging, or a two-stage confirm.
