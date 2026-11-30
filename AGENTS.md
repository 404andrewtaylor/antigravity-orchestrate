<!-- orchestrate:begin (https://github.com/404andrewtaylor/antigravity-orchestrate) -->
# Orchestrate

Use this protocol when the user types `/orchestrate`, or names an orchestrator model and an executor model along with a task. It is modeled on Google Antigravity's Orchestrator mode: a planner model plans and reviews, an executor model implements and tests, and control passes back and forth until the work is actually done.

If the user is only asking a question, answer it. Do not start this loop.

## Models

The user names the models, for example:

```
Orchestrator: <planner model, e.g. "grok 4.6 high">
Executor: <executor model, e.g. "composer 2.5 high fast">
Verifier: <optional>
Task: <the task>
```

- Use exactly the models the user named. Do not swap in a default, a "similar" model, or a made-up name.
- If this tool cannot switch models, or cannot run two models in one task, say so once, keep going on the model you have, and never claim the other model ran.
- If the tool can start a subagent on a named model, use it: planner work on the orchestrator model, implementation on the executor model.
- If a verifier is named, verification is a separate pass, ideally on that model. If the verifier is the same model that wrote the change, say so and do not call it independent.

## Loop

1. **Plan (orchestrator, read-only).** Explore the code and settle what you can. Write `.orchestrate/plan.md` with:
   - the change, in concrete steps
   - `## Acceptance commands`: the exact commands that prove the task is done, one per line as `` - `command` ``
   - what should trigger a re-plan
   If the user gave acceptance criteria, use them. Never replace them with weaker ones. Acceptance commands must be able to fail: `true`, `echo ...`, or anything ending in `|| true` is not a check.
   Starting a new task? Overwrite any old `.orchestrate/plan.md` and `.orchestrate/progress.md` first.
2. **Execute (executor).** Search, edit, build, test. Follow the plan. Do not quietly change it.
3. **Verify.** Re-read the changed files. Run every acceptance command. Show the command and its output. "This should work" is not verification.
4. **Hand back to the planner** when any of these happen:
   - a verification step fails twice
   - code or an interface behaves differently than the plan expected
   - a design question comes up that the plan did not settle
   - you are repeating the same edit, command, or failure
   The planner looks at what actually happened, fixes the plan, and hands execution back.
5. **Keep going.** Do not stop because the task is long, a step failed, or what remains looks small. If you are about to run out of context or turns, update `.orchestrate/progress.md` with what is left and the exact next command, set `Status: not_done`, and say plainly that the task is **not done**.

## Done means done

The task is done only when every acceptance command was run in this session and passed, and your reply includes that evidence.

These are failures, not done:

- the wrong file, a stub, a hardcoded answer, or a leftover TODO the task needed finished
- tests deleted, skipped, or weakened so they pass
- a check that was not run
- "should be good", "mostly done", or a list of remaining work presented as finished

If you cannot finish, say exactly what is incomplete and quote the last failing check.

## Progress file

Keep `.orchestrate/progress.md` current, in this shape:

```markdown
# Orchestrate progress

- Status: planning | executing | verifying | blocked | done | not_done
- Orchestrator: <exactly as named>
- Executor: <exactly as named>
- Verifier: <if named>
- Task: <verbatim>
- Acceptance commands:
  - `npm test`
  - `npm run build`
- Last evidence:
  - command:
  - exit code:
  - output (tail):
- Open items:
- Next command:
```

Set `Status: done` only after the acceptance commands ran and passed. If a stop hook is installed (`scripts/orchestrate-stop-gate.sh`), it re-runs these commands itself when you try to stop, and keeps you working if any fail or the status is not `done`. `not_done` or `blocked` with Open items and a Next command filled in is allowed to stop, so the user can resume.
<!-- orchestrate:end -->
