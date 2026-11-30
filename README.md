# Orchestrate

Makes Cursor, Codex, and similar coding agents run a task the way [Google Antigravity Orchestrator](https://antigravity.google/docs/models/) does.

You open a new chat on the repo, name the orchestrator (planner) model and the executor model, and give the task. The agent plans, implements, and does not call the work done until the checks actually passed.

This is instruction files plus an optional Codex stop gate. It is not a Python app.

This repository is the source. You can tell an agent to look at it and follow `AGENTS.md`. You do not have to copy the files first, but copying them into the repo you are working in is how Cursor and Codex will pick them up automatically.

## Install into a repo (one line)

From the root of the repo you want to work in:

```
d=$(mktemp -d) && gh repo clone 404andrewtaylor/antigravity-orchestrate "$d" -- -q && sh "$d/scripts/install.sh" && rm -rf "$d"
```

It copies `AGENTS.md`, the Cursor skill, the Codex hook, and `scripts/stop-gate.sh`, skips any file that already exists, and adds `.orchestrate/` to `.gitignore`. Then run `/hooks` in Codex CLI and trust the Stop hook.

## How to use

Point the agent at this repo and say something like:

```
Follow AGENTS.md in 404andrewtaylor/antigravity-orchestrate.
Orchestrator: grok 4.6 high
Executor: composer 2.5 high fast
Task: <the actual task>
```

To have the editor load the rules on every chat, copy `AGENTS.md` into the repo you are working in. For Cursor, also copy `.cursor/skills/orchestrate/`. For Codex CLI, also copy `.codex/` and `scripts/stop-gate.sh`.

Then start a new chat and say something like:

```
/orchestrate
Orchestrator: grok 4.6 high
Executor: composer 2.5 high fast
Task: <the actual task>
```

or, for Codex:

```
/orchestrate
Orchestrator: 6.1 astra high
Executor: luna 6.2 extra high
Task: <the actual task>
```

Use whatever model names the tool actually offers. Do not let the agent substitute a default.

## What “done” means

Done means every acceptance check was actually run, and the command output is in the reply or in `.orchestrate/progress.md`. “Should work,” “mostly done,” or a summary of leftover work is not done.

## What this can and cannot force

`AGENTS.md` and the skill tell the agent to keep going, to verify, and to hand back to the planner when something fails twice. Agents can still ignore instructions.

Codex CLI can enforce the last part with a Stop hook (`scripts/stop-gate.sh`). When the agent tries to end the turn, the hook itself runs the acceptance commands listed in `.orchestrate/progress.md`. It does not trust the agent’s claim that they passed. If a command fails, or status is not `done`, Codex does not stop. It sends the failure back as the next prompt. A `not_done` status with Open items and Next command is allowed to stop, so a hit limit is a resume point rather than a fake finish. You must trust the hook in Codex (`/hooks`) before it runs. Cursor’s stop hook can only send a follow-up; it does not hard-block the stop.

Neither Cursor nor Codex natively pairs two models in one turn the way Antigravity Orchestrator does. If the tool can switch models or spawn a subagent on the named executor, it must do that. If it cannot, it must say so once, then still run the planner → executor → review loop on the model it has. It must not pretend a different model ran.

## Files

| File | Purpose |
|---|---|
| `AGENTS.md` | Standing rules for any editor that reads AGENTS.md |
| `.cursor/skills/orchestrate/SKILL.md` | `/orchestrate` skill for Cursor |
| `.codex/hooks.json` | Codex Stop hook wiring |
| `scripts/stop-gate.sh` | Codex stop gate: block stop until checks passed or progress is explicit |
| `grokbot-skill/SKILL.md` | How Grok Bot should write the per-task prompt from the models + task you name |

## Not this

Cursor’s marketplace plugin “Orchestrate” (`/orchestrate` that spawns Cursor cloud agents) is a different thing. It needs a Cursor API key and burns cloud-agent usage. This pack does not use it.
