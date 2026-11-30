---
name: orchestrate
description: Use when the user types /orchestrate, or names an orchestrator model and an executor model plus a coding task. Runs the Antigravity-style planner/executor loop and does not call the task done without evidence.
---

# Orchestrate

Follow the repo `AGENTS.md` Orchestrate protocol. If `AGENTS.md` is missing, follow the same loop:

1. Record the orchestrator, executor, and optional verifier **exactly as the user named them**. Do not substitute.
2. If this chat’s model is not the named orchestrator, switch to it or spawn the planner on that model if the tool can. If it cannot, say so once and continue. Never pretend.
3. Planner writes `.orchestrate/plan.md` (read-only exploration, concrete steps, exact acceptance commands, re-plan triggers).
4. Executor implements. Prefer the named executor model (switch or subagent) when the tool can.
5. Verify by running the acceptance commands. Paste output.
6. On two verification failures, unexpected behavior, an unsettled design choice, or a repeated edit/command/failure: hand back to the planner, repair the plan, continue. Do not quit.
7. Update `.orchestrate/progress.md` throughout. Status is `done` only when every acceptance command was run and passed in this session.
8. If about to hit a limit, write progress and say **not done**. Do not summarize leftover work as finished.

User prompt shape:

```
/orchestrate
Orchestrator: <model>
Executor: <model>
Verifier: <optional model>
Task: <task>
```
