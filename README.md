# antigravity-orchestrate

Make Codex, Cursor, Claude Code, and other coding agents work the way [Google Antigravity's Orchestrator mode](https://antigravity.google/docs/models/) does: one model plans, another builds, and the task isn't "done" until real checks pass.

## Why

Coding agents often stop too early. They say "done" when tests fail, leave stubs or TODOs, skip or weaken tests, or give you a list of what's left as if it were finished. This pack gives the agent a plan → build → verify loop with exact acceptance commands. For Codex CLI, Claude Code, and Cursor it also adds a **stop hook**: when the agent tries to end its turn, a script runs your acceptance commands itself and sends the agent back to work if any fail.

It's a few text files and two small shell scripts. No server, no API keys, no extra model calls.

## Quick start

From the root of the project you want to work on:

```sh
curl -fsSL https://raw.githubusercontent.com/404andrewtaylor/antigravity-orchestrate/main/scripts/install.sh | sh
```

Then start a new chat in your agent and say:

```
/orchestrate
Orchestrator: <planner model, e.g. grok 4.6 high>
Executor: <executor model, e.g. composer 2.5 high fast>
Task: <what you want done>
```

The model names are placeholders. Use whatever your tool actually offers, like `6.1 astra high` / `luna 6.2 extra high`. The agent is told to use exactly what you name and never quietly swap in a default.

**Codex CLI users:** run `/hooks` once and trust the orchestrate Stop hook, or the hook won't run.

Don't want to install anything? Paste [PROMPT.md](PROMPT.md) into the chat instead. You get the same instructions, but nothing checks the agent's work.

## How it works

```mermaid
flowchart LR
    P["Plan<br/>(orchestrator, read-only)<br/>writes .orchestrate/plan.md"] --> E["Execute<br/>(executor)<br/>edit, build, test"]
    E --> V["Verify<br/>run every acceptance command"]
    V -- "all pass" --> D["Status: done<br/>reply shows the evidence"]
    V -- "fails twice, surprise,<br/>open design question,<br/>or going in circles" --> P
    V -- "fails once" --> E
    D --> G{"Stop hook re-runs<br/>the commands"}
    G -- "any fail" --> E
```

1. **Plan.** The orchestrator explores the code without changing it and writes `.orchestrate/plan.md`: the steps, the exact **acceptance commands** (for example `npm test`, `cargo build`), and what should trigger a re-plan.
2. **Execute.** The executor implements and tests, following the plan.
3. **Verify.** The agent runs every acceptance command and shows the output.
4. **Hand back.** If a check fails twice, something behaves differently than planned, a design question comes up, or the agent is repeating itself, control goes back to the planner to fix the plan.
5. **Done means done.** `Status: done` in `.orchestrate/progress.md` only after every command passed. If the agent runs out of room, it writes `Status: not_done` with what's left and the exact next command, so you can pick up where it stopped.

See [examples/plan.md](examples/plan.md) and [examples/progress.md](examples/progress.md).

### The stop hook

`scripts/orchestrate-stop-gate.sh` runs when the agent tries to stop. If there's no `.orchestrate/` folder, it does nothing. Otherwise it:

- reads the commands under `Acceptance commands` in `.orchestrate/progress.md` (or `## Acceptance commands` in `plan.md`) and **runs them itself**, rather than trusting the agent's say-so
- keeps the agent working if any command fails, or if the commands pass but `Status` isn't `done`
- rejects checks that can't fail, like `true`, `echo ok`, or `npm test || true`
- lets the agent stop with `Status: not_done` or `blocked` if `Open items` and `Next command` are filled in, so a limit becomes a resume point instead of a fake finish
- gives each command 10 minutes (`ORCHESTRATE_CMD_TIMEOUT`, needs `timeout`, which macOS doesn't ship by default)
- **won't loop forever:** after 8 blocks in a row for the same reason (`ORCHESTRATE_MAX_BLOCKS`), it lets the agent stop, sets `Status: blocked`, and writes a note with the last failure into `progress.md` for you to look at
- skips re-running once it has verified a `done` state, until `plan.md` or `progress.md` changes

It needs only `sh`, `awk`, and standard Unix tools. No Python. Set `ORCHESTRATE_GATE=off` to turn it off.

## Setup by tool

`install.sh` sets up all tools by default. Pass flags to pick: `sh -s -- --codex`, `--cursor`, `--claude`, or `--no-hooks` for instructions only.

| Tool | Instructions | Stop hook | What you do |
|---|---|---|---|
| **Codex CLI** | `AGENTS.md` (loaded automatically) | `.codex/hooks.json`, a real block: Codex keeps going with the failure as its next prompt | Trust the project, then run `/hooks` and trust the Stop hook |
| **Codex app / IDE extension** | `AGENTS.md` | Codex documents hook review in the CLI (`/hooks`) and the desktop app (Settings → Hooks). It isn't confirmed that the IDE extension runs project hooks | Trust the hook in the CLI or app. If it never fires, you still get the instructions |
| **Claude Code** | `AGENTS.md`, read directly when there's no `CLAUDE.md`; if you have one, the installer adds an `@AGENTS.md` import line to it. Plus a `/orchestrate` skill | `.claude/settings.json` Stop hook with `decision: "block"`. Claude Code caps this at 8 continuations in a row | Start a new session. Check `/hooks` if it doesn't show up |
| **Cursor** | `AGENTS.md` + `/orchestrate` skill | `.cursor/hooks.json` `stop` hook. Cursor can't refuse a stop. It auto-sends the failure as a follow-up message, up to `loop_limit` (10) times | Nothing. Start a new chat |
| **Anything else** (Antigravity, Copilot, Windsurf, Aider, ...) | `AGENTS.md` if the tool reads it, otherwise paste [PROMPT.md](PROMPT.md) | None | — |

If you already have `.codex/hooks.json`, `.claude/settings.json`, or `.cursor/hooks.json`, the installer won't touch them. It prints the hook block for you to merge by hand.

Docs these hooks were checked against (Nov 2026): [Codex hooks](https://learn.chatgpt.com/docs/hooks), [Claude Code hooks](https://code.claude.com/docs/en/hooks), [Claude Code and AGENTS.md](https://code.claude.com/docs/en/memory), [Cursor hooks](https://cursor.com/docs/hooks).

### Install options

```sh
# everything (default)
curl -fsSL https://raw.githubusercontent.com/404andrewtaylor/antigravity-orchestrate/main/scripts/install.sh | sh

# only some tools, or no hooks
curl -fsSL .../scripts/install.sh | sh -s -- --codex --claude
curl -fsSL .../scripts/install.sh | sh -s -- --no-hooks

# from a clone
git clone https://github.com/404andrewtaylor/antigravity-orchestrate
cd your-project && sh ../antigravity-orchestrate/scripts/install.sh
```

What the installer guarantees:

- It never overwrites a file you wrote. If `AGENTS.md` exists, the orchestrate section is appended between `<!-- orchestrate:begin -->` and `<!-- orchestrate:end -->`.
- Running it again changes nothing. `--update` refreshes only what the pack owns: the stop gate, the skills, and the marked section of `AGENTS.md`.
- It adds `.orchestrate/` to `.gitignore`.

Prefer to read before you run? Download `scripts/install.sh`, look it over, then run `sh install.sh`.

## What this can't do

- **Instructions aren't enforcement.** Without a stop hook, the agent can still ignore `AGENTS.md`. The hook is what actually checks.
- **The hook is only as good as your acceptance commands.** If `npm test` doesn't cover the feature, a passing `npm test` proves nothing about it. Have the planner write a check that would fail if the task weren't done.
- **No true two-model pairing.** Antigravity runs a planner model and an executor model together. Codex, Cursor, and Claude Code mostly run one model per chat. The agent is told to use subagents on the named models when the tool allows it, and to say so honestly when it can't, then run the same loop on one model.
- **An agent can edit its own progress file.** It could, for example, swap in an easier check. The gate blocks checks that obviously can't fail, but you should still read the plan.
- **Hooks run commands on your machine.** That's the point, but read `.orchestrate/progress.md` before trusting a hook in a repo you don't control.

## FAQ

**Do I need Google Antigravity?** No. This copies the workflow so you can use it in other tools.

**Which models should I use?** A stronger reasoning model as orchestrator and a fast coding model as executor. Any names your tool accepts will work.

**Does this cost extra?** Nothing beyond your agent's normal usage. A loop that keeps the agent working does use more turns than one that quits early.

**Where's the state?** In `.orchestrate/plan.md` and `.orchestrate/progress.md`, which are ignored by git. Delete the folder when you're finished. Starting a new task overwrites both files.

**The hook keeps blocking and I want out.** Set `Status: not_done` and fill in `Open items` and `Next command`, run with `ORCHESTRATE_GATE=off`, or delete `.orchestrate/`. After 8 identical blocks it lets the agent stop on its own.

**Windows?** The scripts are POSIX `sh`. Use WSL or Git Bash.

**Is this the same as Cursor's "Orchestrate" plugin?** No. That one starts Cursor cloud agents. This one runs inside your normal chat.

## Development

```sh
sh tests/run.sh
```

The tests exercise the stop gate and the installer in temporary folders. CI runs them on Linux and macOS.

## License

[MIT](LICENSE). Not affiliated with or endorsed by Google, OpenAI, Anthropic, or Cursor. "Antigravity" is used only to describe the workflow this copies.
