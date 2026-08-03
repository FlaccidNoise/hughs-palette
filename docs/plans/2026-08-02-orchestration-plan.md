# Phase 4 Orchestration Plan — Who Builds What

Companion to [2026-08-02-master-implementation-plan.md](2026-08-02-master-implementation-plan.md).

## Structure

- **The session orchestrates.** The main loop owns sequencing, integration,
  verification, and commits. It never delegates the plan or the judgment of
  done.
- **Waves of at most 4 agents**, usually 2–3, each with a file-scoped brief
  citing the owning design doc. Agents return change manifests, not prose.
- **Every agent claim is verified in the main loop** (grep/Read against the
  worktree) before anything builds on it. Silent or empty return = failed;
  one re-dispatch, then escalate to the user.
- **Milestone gates are user check-ins.** Work inside a milestone proceeds
  autonomously; crossing a gate requires the owner's sign-off with the gate
  evidence presented.
- Task board mirrors the milestone task lists; one task = one agent brief =
  one commit.

## Agent assignments by milestone

| Milestone | Work | Agent (tier) |
|---|---|---|
| M0 | Paint grid + GPU stamping (hardest single task) | coder (opus, xhigh) |
| M0 | CastContext + 13-skill migration + renames | gameplay-programmer (opus) |
| M0 | KeybindManager, audio fixes, project.godot, orb pooling | coder-std (sonnet) |
| M0 | Arena cut + LevelBuilder deletion | main loop |
| M1 | Level-up system + restoration lifecycle | gameplay-programmer (opus) |
| M1 | Menus, cards UI, run summary, spend screen | ui-programmer (opus) |
| M1 | Save system + suspend | coder-std (sonnet) |
| M1 | WaveManager rework + Megablob retune + integration | main loop |
| M2 | Per color batch: 6 spells + T5 grid op | gameplay-programmer (opus) |
| M2 | Per color batch: VFX/juice per tier | technical-artist (sonnet) |
| M2 | Per batch verification vs acceptance criteria | qa-tester (sonnet) |
| M3 | 4 enemy types + variants + spawn tables | ai-programmer (opus) |
| M3 | Sketch, Palette, Grayscale (one at a time) | gameplay-programmer (opus) |
| M3 | Boss picker, danger levels, arena dressing | main loop + technical-artist |
| M4 | Accessibility + controller UI + suspend polish | ui-programmer (opus) |
| M4 | Shader unification + credits screen | technical-artist (sonnet) |
| M4 | Audio integration (packs, stems, layers) | coder-std (sonnet) + audio-director review |
| M5 | GodotSteam, cloud, achievements, builds | devops-engineer (opus) |
| M5 | Release checklist execution | release-manager (sonnet) + main loop |
| Continuous | Post-merge review of agent changesets | auditor-std (sonnet), batched per milestone |

Model routing per the global table: hardest → opus/xhigh, difficult → opus,
routine → sonnet. Nothing runs on the session tier.

## Verification protocol (every task)

1. Brief states the proof: named acceptance criterion, test, screenshot, or
   profiler number.
2. Agent returns manifest → main loop greps/reads the claimed changes.
3. `make validate` — red blocks everything downstream.
4. Task-specific proof executed (headless run, screenshot via `make
   screenshot`, profiler capture).
5. Commit, message citing doc/task.

## Failure rules

- One re-dispatch on failure or empty return, then halt and surface.
- Never more than 3 attempts at anything; diagnose-then-fix over retry.
- An agent that reports a design contradiction stops its task; contradiction
  goes to the owner, not resolved ad hoc by the agent.

## Requires owner approval at Phase 4 start

1. **Standing commit authorization** — the protocol above commits per task;
   the project rule is "no commits without user instruction." Phase 4 needs
   that standing instruction, or an explicit per-milestone commit cadence.
2. **Purchases** — SFX packs, music licensing, Steamworks fee are all owner
   actions; the plan flags them at M4/M5 but they can be prepared earlier.
3. **Playtesting cadence** — the tuning knobs (combat-math) assume a human
   plays each milestone gate. Agents cannot feel game-feel.
