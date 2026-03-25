# Architecture Decisions

### [APPROVED] Game Studios framework integration — full copy + deep customization
**Date:** 2026-03-25
**Context:** Evaluating how to integrate Claude Code Game Studios (48 agents, 37 skills, hooks, rules) into existing PainterGame Godot 4.6 project
**Decision:** Option A (full copy) + Option 3 (deep customization): copy entire .claude/ directory, rewrite CLAUDE.md with project-specific context, fill in technical-preferences.md, remap all rule paths to match PainterGame's scripts/ layout, edit 6 structurally incompatible rules for GDScript/Godot, and fix 6 file-writing skills. Auditor review identified 21 findings, all addressed.
**Alternatives considered:** (A) Full copy + configure only — less upfront work but agents would reference wrong paths. (B) Copy + prune irrelevant rules — cleaner but loses future reusability. Both rejected in favor of deeper customization that makes agents immediately effective.
---

### [APPROVED] Keep all 48 agents including unused Unity/UE specialists
**Date:** 2026-03-25
**Context:** 11 of 48 agents are Unity/Unreal-specific and will never fire for this Godot project
**Decision:** Keep all agents. They sit inert as files and can be reused for future projects built from this template.
**Alternatives considered:** Pruning to ~25-30 Godot + cross-cutting agents. Rejected — no runtime cost, future reuse value.
---

### [APPROVED] Disable hooks initially, preserve scripts for future enablement
**Date:** 2026-03-25
**Context:** Game Studios wires 8 hook scripts (session-start, validate-commit, etc.) that would interact with existing superpowers hooks and global settings
**Decision:** Remove all hook entries from settings.json. Keep hook scripts in .claude/hooks/ for reference. Document path rewrites and permission dependencies required before re-enabling (see spec Section 11).
**Alternatives considered:** (A) Bring hooks as-is — risk of conflicts with existing hook setup. (C) Skip hooks entirely — loses the reference material. Option B chosen as middle ground.
---
