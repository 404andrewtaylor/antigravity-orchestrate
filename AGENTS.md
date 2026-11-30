# Orchestrate

When the user names an orchestrator model and an executor model, or invokes `/orchestrate`, follow this protocol. It is modeled on Google Antigravity Orchestrator: a stronger planner model plans and reviews; a faster executor model implements and tests; control hands back and forth until the work is actually done.

## Models

The user names the models. Examples of how they might say it:

- Orchestrator: `grok 4.6 high`. Executor: `composer 2.5 high fast`.
- Orchestrator: `6.1 astra high`. Executor: `luna 6.2 extra high`.

Use exactly what they named. Never substitute a default, a “similar” model, or a mock name. If this tool cannot switch to that model or cannot run two models in one task, say that once, keep going on the model you have, and do not claim the other model ran.

If they also name a verifier model, verification must run as a separate pass. Prefer that model. If the verifier would be the same model that implemented the change, say so. Do not call that independent.

## Loop

1. **Plan (orchestrator).** Read-only. Explore the codebase, resolve what you can, and write a concrete plan in `.orchestrate/plan.md`. Include:
   - the change
   - acceptance checks (exact commands)
   - what should trigger a re-plan
   If the user already gave acceptance criteria, use those. Do not invent a weaker substitute.
   If the message is only a question, answer it. Do not start implementing.
2. **Execute (executor).** Search, edit, build, test. Follow the plan. Do not silently change the plan.
3. **Verify.** Re-read the changed files. Run the real acceptance commands. Paste the command and its output. Do not trust “this should work.”
4. **Hand back to the planner** when:
   - a verification step fails twice
   - an interface behaves differently than the plan expected
   - a design choice the plan did not settle comes up
   - you are repeating the same edit, command, or failure
   The planner inspects what actually happened, repairs the plan, and hands execution back.
5. **Do not stop** because the task is long, a step failed, or the remaining work looks small. If you are about to hit a context or turn limit, write `.orchestrate/progress.md` (status, what is done, what is left, exact next command, last command output) and say the task is **not done**.

## Completion

The task is done only when every acceptance check was run in this session and passed. The reply must include that evidence.

These are failures, not done:

- wrong file, stub, hardcoded answer, or leftover TODO that the task required finishing
- tests deleted, skipped, or weakened to make them pass
- a check that was not run
- “should be good,” “mostly done,” or a list of what is left presented as finished

If you cannot finish, say exactly what is incomplete and quote the last failing check.

## Progress file

Keep `.orchestrate/progress.md` current:

```markdown
# Orchestrate progress

- Status: planning | executing | verifying | blocked | done | not_done
- Orchestrator: <exactly as named>
- Executor: <exactly as named>
- Verifier: <if named>
- Task: <verbatim>
- Acceptance commands:
  - `exact command`
- Last evidence:
  - command:
  - exit code:
  - output (tail):
- Open items:
- Next command:
```

`Status: done` is allowed only after the acceptance commands were run and passed. The Codex stop gate treats any other status as not done.
