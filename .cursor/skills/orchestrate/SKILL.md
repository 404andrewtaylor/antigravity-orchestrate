---
name: orchestrate
description: Use when the user types /orchestrate, or names an orchestrator (planner) model and an executor model plus a coding task. Runs a planner/executor loop like Google Antigravity's Orchestrator and does not call the task done without evidence from real acceptance commands.
---

# Orchestrate

Follow the Orchestrate protocol in the project's `AGENTS.md`. If `AGENTS.md` is missing or has no Orchestrate section, follow this short version:

1. **Route first.** Question or review (no changes, no outside actions): just answer. Small, settled follow-up: 1–2 sentence plan with its check, then do it. New or unsettled work: full loop. Edits and outside actions (comments, messages, pushes) are always executor work. Stop to show the plan only if the user asked to approve it first: write the plan, set `Status: awaiting_approval`, present it, stop.
2. Record the orchestrator, executor, and optional verifier **exactly as named**. If you cannot switch to a named model or start a subagent on it, say so once and continue. Never pretend another model ran.
3. **Plan (strictly read-only; only write `.orchestrate/plan.md` and `.orchestrate/progress.md`, overwriting old ones for a new task).** Write it for a capable engineer who cannot ask questions: decisions made, ordered steps with exact files, symbols, and changes, pitfalls, `## Acceptance commands` as `` - `command` — expect: <output> ``, and a task-specific `Re-plan if:` list. Each command must exit non-zero when its `expect:` is not met; the stop hook only checks exit codes.
4. **Execute** on the executor model. Follow the plan.
5. **Verify.** Run every acceptance command and compare with `expect:`. Show the output.
6. **Hand back** on: two failed checks, a `Re-plan if:` trigger, unexpected behavior, an unsettled design question, repetition, a new user message mid-task, a milestone on long runs, or completion. The planner **reviews, does not execute**, then (a) hands back remaining steps, (b) corrects the plan and hands back, or (c) confirms complete and verified and stops.
7. Keep `.orchestrate/progress.md` current (Status, models, task, Acceptance commands, optional Steps checklist, Last evidence, Open items, Next command). `Status: done` only after every check passed and no step is pending, in progress, or failed.
8. Final reply: separate **verified** (commands and output) from **inferred / not verified**. If about to hit a limit: `Status: not_done`, real Open items and Next command, and say the task is **not done**.

Prompt shape:

```
/orchestrate
Orchestrator: <model>
Executor: <model>
Verifier: <optional model>
Task: <task>
```
