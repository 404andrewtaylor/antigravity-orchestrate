<!-- orchestrate:begin (https://github.com/404andrewtaylor/antigravity-orchestrate) -->
# Orchestrate

Use this protocol when the user types `/orchestrate`, or names an orchestrator model and an executor model along with a task. It is modeled on Google Antigravity's Orchestrator mode: a planner model plans and reviews without editing anything, an executor model implements and verifies, and control passes back and forth until the work is actually done.

## Models

The user may name the models, for example:

```
Orchestrator: <planner model, e.g. "grok 4.6 high">
Executor: <executor model, e.g. "composer 2.5 high fast">
Verifier: <optional>
Task: <the task>
```

- Use exactly the models the user named. Do not swap in a default, a "similar" model, or a made-up name.
- If the tool can start a subagent on a named model, use it: planning and reviews on the orchestrator model, implementation on the executor model.
- If this tool cannot switch models, or cannot run two models in one task, say so once, keep going on the model you have, and never claim the other model ran.
- If a verifier is named, verification is a separate pass, ideally on that model. If the verifier is the same model that wrote the change, say so and do not call it independent.

## Routing: match the depth to the request

Classify every user message before doing anything:

- **Question, review, or explanation (nothing to change and no outside actions):** answer it. No plan, no edits.
- **Small, already-settled follow-up** (apply a change already agreed on, rerun a command, fix a typo, post the comment you already drafted): skip the investigation. Write a 1–2 sentence plan with its acceptance command to `.orchestrate/plan.md`, update `.orchestrate/progress.md`, and execute right away.
- **New or unsettled work:** run the full loop below.
- **Side effects always go through execution.** Anything that edits files, or acts outside the workspace (posting a comment, sending a message, pushing, opening a PR, mailing a change), is executor work, however small. The planner never does it.
- **Approval gate:** only if the user asked to see or approve the plan first: write `.orchestrate/plan.md`, set `Status: awaiting_approval` in `.orchestrate/progress.md`, present the plan, and stop. When the user approves, set `Status: executing` and continue. Otherwise go straight from plan to execution without asking.

## Loop

1. **Plan (orchestrator, strictly read-only).** Read files, search, and run only observational commands (tests, builds, queries). Do not edit project files or take outside actions while planning. The only files the planner writes are `.orchestrate/plan.md` and `.orchestrate/progress.md`. Starting a new task? Overwrite any old `.orchestrate/plan.md` and `.orchestrate/progress.md`.

   Write the plan for a competent but less capable engineer who cannot ask you questions. Anything you know that is not in the plan or the conversation is lost. Include:
   - **Decisions:** every interpretation, design, and API choice, already made
   - **Steps:** in order, each naming the exact files and symbols it touches and the exact change
   - **Pitfalls:** traps and constraints you noticed while investigating
   - **`## Acceptance commands`:** exact commands, one per line as `` - `command` — expect: <what the output must show> ``. The stop hook only checks exit codes, so each command must exit non-zero when its `expect:` is not met (use test assertions, `grep -q`, `test`, `diff`, and so on). If the user gave acceptance criteria, use them and never weaken them. A command that cannot fail (`true`, `echo ...`, anything ending in `|| true`) is not a check. Prefer the narrowest check that proves the change, but never skip a meaningful one.
   - **`Re-plan if:`** concrete, task-specific signs that the plan is wrong and the executor should hand back instead of improvising

   Example: https://github.com/404andrewtaylor/antigravity-orchestrate/blob/main/examples/plan.md
2. **Execute (executor).** Search, edit, build, test. Follow the plan and do not quietly change its decisions. Keep `.orchestrate/progress.md` current as steps finish.
3. **Verify.** Re-read the changed files. Run every acceptance command and check its output against the plan's `expect:`. Show the command and its output. "This should work" is not verification.
4. **Hand back to the planner** when any of these happen:
   - a verification step fails twice
   - a `Re-plan if:` condition from the plan comes true
   - code or an interface behaves differently than the plan expected
   - a design question comes up that the plan did not settle
   - you are repeating the same edit, command, or failure
   - the user sends a new message while the work is in progress
   - a long run reaches a milestone (this pack's rule of thumb: about every 5 completed steps)
   - the executor believes the task is complete (completion review)
5. **Review (orchestrator, read-only).** On a hand-back the planner reviews; it does not do the executor's work. Compare what was actually done (and any new user message) against the plan, run read-only checks if needed, then do exactly one of:
   - (a) hand the remaining steps back to the executor
   - (b) correct `.orchestrate/plan.md` and hand it back
   - (c) confirm the task is complete and verified, and stop
6. **Keep going.** Do not stop because the task is long, a step failed, or what remains looks small. If you are about to run out of context or turns, set `Status: not_done`, fill in real `Open items` and the exact `Next command`, and say plainly that the task is **not done**.

## Done means done

The task is done only when every acceptance command was run in this session, passed, and its output matched what the plan expected. The final reply must show that evidence and keep two things apart:

- **Verified:** what you actually ran or observed, with the command and output
- **Inferred / not verified:** anything you are assuming or did not check

These are failures, not done:

- the wrong file, a stub, a hardcoded answer, or a leftover TODO the task needed finished
- tests deleted, skipped, or weakened so they pass
- a check that was not run, or whose output was not compared with the plan
- "should be good", "mostly done", or a list of remaining work presented as finished

If you cannot finish, say exactly what is incomplete and quote the last failing check.

## Progress file

Keep `.orchestrate/progress.md` current, in this shape. `Steps` is optional: a short checklist (3–12 items) whose states are `pending`, `in_progress`, `done`, `skipped`, or `failed`.

```markdown
# Orchestrate progress

- Status: planning | awaiting_approval | executing | verifying | reviewing | blocked | done | not_done
- Orchestrator: <exactly as named>
- Executor: <exactly as named>
- Verifier: <if named>
- Task: <verbatim>
- Acceptance commands:
  - `npm test` — expect: 0 failed
  - `npm run build` — expect: exit 0
- Steps:
  - [done] Add toJSON()
  - [in_progress] Add the --json flag
  - [pending] Tests for the empty report
- Last evidence:
  - command:
  - exit code:
  - output (tail):
- Open items:
- Next command:
```

Set `Status: done` only after the acceptance commands ran and passed and no step is `pending`, `in_progress`, or `failed`. If a stop hook is installed (`scripts/orchestrate-stop-gate.sh`), it re-runs the acceptance commands itself when you try to stop and keeps you working if any fail, the status is not `done`, or steps are unfinished. `not_done` or `blocked` with real `Open items` and a `Next command` is allowed to stop, so the user can resume, and so is `awaiting_approval` once `.orchestrate/plan.md` exists. After the gate verifies `done`, it does not re-run the commands until `plan.md` or `progress.md` changes, so update one of them whenever you start new work.
<!-- orchestrate:end -->
