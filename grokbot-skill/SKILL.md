---
name: orchestrate
description: Use when Andrew wants a coding task run like Google Antigravity Orchestrator, or names an orchestrator model and an executor model for Cursor, Codex, or another coding agent. Write the prompt he should paste. Do not build a Python app. Do not use his Codex or Cursor CLIs.
---

# Write an Orchestrate prompt

Andrew wants coding agents to keep going until the task is actually complete, and not to hand back work that is obviously wrong. Prefer a prompt. A Python controller is not the product.

1. Take the orchestrator model, executor model, optional verifier model, and the task **exactly as he named them**. Never substitute a default or a “similar” model.
2. If he did not name models, ask for orchestrator and executor. Those are required. Examples he uses: `grok 4.6 high` and `composer 2.5 high fast` (Cursor); `6.1 astra high` and `luna 6.2 extra high` (Codex).
3. Paste a prompt he can drop into a new chat on the target repo. It must include:
   - the named models, used exactly
   - the Antigravity Orchestrator loop: planner explores and writes a plan (read-only) with acceptance commands and re-plan triggers; executor implements, builds, and tests; planner reviews; hand back to planner if verification fails twice, something unexpected happens, a design choice was not settled, or the agent is repeating itself
   - do not stop because the task is long, a step failed, or remaining work looks small
   - done only when acceptance commands were actually run and their output is shown
   - if about to hit a limit, write `.orchestrate/progress.md` and say not done
   - obviously-wrong work (stubs, skipped tests, wrong file, leftover required TODOs) is a verification failure, not done
4. If the repo already has this pack’s `AGENTS.md`, tell him to say `/orchestrate` plus the models and the task, rather than pasting the long prompt.
5. For Codex CLI, mention the optional Stop hook in this pack (`scripts/stop-gate.sh`) if he wants the stop itself blocked. Do not install it or run `codex` for him unless he asked.
6. Do not launch live Codex/Cursor jobs, do not burn his usage, and do not pretend two models ran if the host cannot switch.
