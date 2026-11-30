# Paste-in prompt (no install)

Don't want to add files to your repo? Paste this into a new chat with any coding agent (Codex, Cursor, Claude Code, Antigravity, Copilot, and so on). Fill in the three lines at the top.

This gives the agent the same instructions as `AGENTS.md`, but nothing enforces them. The stop hook that re-runs your checks only works if you install it (see the README).

---

```text
Orchestrator: <planner model, e.g. grok 4.6 high>
Executor: <executor model, e.g. composer 2.5 high fast>
Task: <what you want done, plus how you will know it is done if you know>

Run this task as an orchestrator/executor loop, like Google Antigravity's Orchestrator mode.

Models
- Use exactly the models I named above. Do not substitute a default or a "similar" model.
- If you cannot switch models or start a subagent on a named model, tell me once, continue on the model you have, and never claim the other model ran.

Loop
1. Plan (orchestrator, read-only). Explore the code. Write .orchestrate/plan.md with concrete steps, a "## Acceptance commands" list of exact commands that prove the task is done (one per line as - `command`), and what should trigger a re-plan. If I gave acceptance criteria, use them; never weaken them. A command that cannot fail (true, echo, anything ending in || true) is not a check.
2. Execute (executor). Implement, build, and test. Follow the plan; do not quietly change it.
3. Verify. Re-read the changed files and run every acceptance command. Show each command and its output.
4. Hand back to the planner if a verification step fails twice, an interface behaves differently than planned, a design question comes up that the plan did not settle, or you are repeating the same edit, command, or failure. The planner fixes the plan and hands execution back.
5. Keep going. Do not stop because the task is long, a step failed, or the rest looks small.

Done
- Done only when every acceptance command was run in this session and passed, and your reply shows the evidence.
- Not done: wrong file, stubs, hardcoded answers, required TODOs left, tests deleted/skipped/weakened, checks not run, "should work", "mostly done".
- Keep .orchestrate/progress.md current with: Status (planning | executing | verifying | blocked | done | not_done), the models as named, the task, Acceptance commands, Last evidence, Open items, Next command.
- If you are about to run out of context or turns, set Status: not_done, fill in Open items and the exact Next command, and tell me plainly the task is not done.
```
