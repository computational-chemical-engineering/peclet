---
name: vof
description: Resume or orchestrate the VoF work in peclet.flow — volume-of-fluid two-phase flow (sharp/full viscous interface stress, block multiple-marker VoF, phase change, wetting, VoF momentum), its code-health/organization campaign (O0–O6), folding the bubble-column working data into repositories (bubble-column and rising-bubble gallery pages, study repo M6), the solids and collocated VoF tracks, and the open VoF robustness/accuracy/performance items. Use whenever the user says vof, VoF, bubble column, rising bubble, sharp viscous, or mentions VOF_INDEX.md, bubble_column_perf or organize/PLAN.md. Not for the Voronoi multiphase (M7) work.
---

# VoF: how to orchestrate it

This skill is the procedure. The position lives in files; read them, do not rely on recollection.

1. Read `~/Codes/bubble_column_perf/VOF_INDEX.md` — the map of every VoF thread (done / open / where).
2. Read the state file of the thread at hand. The live ones:
   - organization + fold-in campaign: `~/Codes/bubble_column_perf/organize/STATE.md` (rules `RULES.md`, plan `PLAN.md`);
   - sharp stress → solids: `~/Codes/bubble_column_perf/validation/highratio/STATE.md`;
   - collocated air–water: `~/Codes/bubble_column_perf/colloc_vof/STATE.md`.
3. Grep (never read whole) the thread's append-only log for the item at hand: `organize/DECISIONS.log`,
   `organize/LOG.md`, `validation/highratio/DECISIONS.log`.

## Routing
| Work | Role |
|---|---|
| Locating code, inventories, sizes | `recon` |
| Mechanical, fully specified edits; triage lists by stated rules | `spec-implementer` |
| Tests, refactors under bitwise gates, runs and their diagnosis, docs that need the code understood | `engineer` |
| A new discretization near solids, collocated consistent momentum, Q23, curvature accuracy | `architect` (one pass per package, brief file first) |
| A completed numerics-changing or architectural package | `reviewer` (not for inert refactors: the bitwise gate is the proof) |

## Work orders
- A brief is a file in `organize/briefs/` naming `RULES.md`, the work item, its gates (from STATE.md) and the
  deliverable. Never paste a brief; pass its path.
- One agent per worktree at a time. Workers report <= 30 lines; numbers go to `organize/LOG.md`.
- Judge every gate yourself against the numbers fixed in STATE.md before the run; a miss is recorded as a miss.

## Closing a milestone
1. Rewrite `STATE.md` (position, next action, running jobs with PID/log/what-to-do), append the log, update `VOF_INDEX.md`
   when a thread changes state.
2. Landing on flow main = Desk card through session `hub` (exact action text), act only on a VERIFIED card, push flow,
   then the umbrella pointer LAST; send `peclet-health` the flow sha (code-health baseline).
3. Context > ~150k or a milestone done in tmux: self-reset with
   `python3 ~/.claude/tools/self_reset.py "Resume vof: invoke the vof skill."`

## What waits for the user
Deleting data (the F1 delete list), billed Snellius runs (Desk card per command), public names/numerics changes beyond
PLAN.md D3, a flow release/tag, publishing gallery pages that change headline numbers, anything that contradicts the
register (`~/Codes/suite/docs/decisions/flow.md`).
