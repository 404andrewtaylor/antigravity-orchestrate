# Paste-in prompt (no install)

Don't want to add files to your repo? Paste this into a new chat with any coding agent (Codex, Cursor, Claude Code, Copilot, and so on). Fill in the lines at the top; `Verifier` is optional.

This gives the agent the same instructions as `AGENTS.md`, but nothing enforces them. The stop hook that re-runs your checks only works if you install it (see the README).

---

```text
Orchestrator: <planner model, e.g. grok 4.6 high>
Executor: <executor model, e.g. composer 2.5 high fast>
Verifier: <optional; delete this line if you don't want one>
Task: <what you want done, plus how you will know it is done if you know>

Run this as an orchestrator/executor loop, like Google Antigravity's Orchestrator mode.

Models
- Use exactly the models I named. Do not substitute a default or a "similar" model.
- If you can start a subagent on a named model, do: planning and reviews on the orchestrator, implementation on the executor. If you cannot switch models, tell me once, continue on the model you have, and never claim the other model ran.
- If I named a Verifier, run verification as a separate pass on that model if you can. If it runs on the same model that wrote the change, say so and do not call it independent.

Routing
- If my message is a question or a review request (nothing to change and no outside actions), just answer. No plan, no edits.
- If it is a small, already-settled follow-up (apply an agreed change, rerun a command, fix a typo, post a comment I already approved), write a 1-2 sentence plan with its check to .orchestrate/plan.md and do it right away.
- Otherwise run the full loop.
- Anything that edits files or acts outside the workspace (posting a comment, sending a message, pushing, opening a PR) is executor work, however small. Never do it while planning.
- Only stop to show me the plan if I asked to approve it first: write .orchestrate/plan.md, set Status: awaiting_approval in .orchestrate/progress.md, show me the plan, and stop. When I approve, set Status: executing and continue.

Loop
1. Plan (orchestrator, strictly read-only: read, search, and run observational commands only; the only files you write are .orchestrate/plan.md and .orchestrate/progress.md; overwrite old ones when starting a new task). Write the plan for a competent but less capable engineer who cannot ask you questions:
   - Decisions: every interpretation, design, and API choice, already made
   - Steps: in order, each with the exact files and symbols it touches and the exact change
   - Pitfalls you noticed while investigating
   - "## Acceptance commands": exact commands, one per line as - `command` — expect: <what the output must show>. Each command must exit non-zero when its expect: is not met (test assertions, grep -q, test, diff), because a stop hook may only check exit codes. Use my acceptance criteria if I gave any; never weaken them. A command that cannot fail (true, echo, anything ending in || true) is not a check.
   - "Re-plan if:": task-specific signs that the plan is wrong and the executor should hand back instead of improvising
2. Execute (executor). Implement, build, test. Follow the plan; do not quietly change its decisions.
3. Verify. Re-read the changed files, run every acceptance command, and check the output against the plan's "expect:". Show each command and its output.
4. Hand back to the planner when: a check fails twice; a "Re-plan if:" condition comes true; something behaves differently than planned; an unsettled design question comes up; you are repeating yourself; I send a new message mid-task; a long run hits a milestone (about every 5 steps); or you think you are finished (completion review).
5. Review (orchestrator, read-only). Do not do the executor's work. Compare what was done with the plan and any new message from me, then either (a) hand back the remaining steps, (b) correct the plan and hand it back, or (c) confirm the task is complete and verified, and stop.
6. Keep going. Do not stop because the task is long, a step failed, or the rest looks small.

Done
- Done only when every acceptance command ran in this session, passed, and matched its "expect:". In your final reply, separate what you verified (with commands and output) from what you inferred or did not check.
- Not done: wrong file, stubs, hardcoded answers, required TODOs left, tests deleted/skipped/weakened, checks not run, "should work", "mostly done".
- Keep .orchestrate/progress.md current: Status (planning | awaiting_approval | executing | verifying | reviewing | blocked | done | not_done), the models as named, the task, Acceptance commands, optional Steps checklist ([pending] [in_progress] [done] [skipped] [failed]), Last evidence, Open items, Next command.
- If you are about to run out of context or turns, set Status: not_done, fill in real Open items and the exact Next command, and tell me plainly the task is not done.
```
