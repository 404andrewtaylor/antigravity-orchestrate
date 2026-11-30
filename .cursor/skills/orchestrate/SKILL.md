---
name: orchestrate
description: Use when the user types /orchestrate, or names an orchestrator (planner) model and an executor model plus a coding task. Runs a planner/executor loop like Google Antigravity's Orchestrator and does not call the task done without evidence from real acceptance commands.
---

# Orchestrate

Follow the Orchestrate protocol in the project's `AGENTS.md`. If `AGENTS.md` is missing or has no Orchestrate section, follow this short version:

1. Record the orchestrator, executor, and optional verifier **exactly as the user named them**. Do not substitute.
2. If you cannot switch to the named model or start a subagent on it, say so once and continue on the current model. Never pretend another model ran.
3. Planner (read-only) writes `.orchestrate/plan.md`: concrete steps, a `## Acceptance commands` list of exact commands as `` - `command` ``, and what triggers a re-plan. Commands must be able to fail (`true`, `echo`, `|| true` are not checks).
4. Executor implements, preferably on the named executor model.
5. Verify by running every acceptance command. Show the output.
6. After two failed verifications, an unexpected interface, an unsettled design question, or a repeated edit/command/failure: hand back to the planner, fix the plan, continue. Do not quit.
7. Keep `.orchestrate/progress.md` current (Status, models, task, Acceptance commands, Last evidence, Open items, Next command). `Status: done` only after every acceptance command ran and passed in this session.
8. If about to hit a limit: set `Status: not_done`, fill in Open items and Next command, and say the task is **not done**.

Prompt shape:

```
/orchestrate
Orchestrator: <model>
Executor: <model>
Verifier: <optional model>
Task: <task>
```
