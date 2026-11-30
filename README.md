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
    R{"Route the message"} -- "question / review" --> A["Answer only"]
    R -- "small, settled follow-up" --> Q["1-2 sentence plan"] --> E
    R -- "new or unsettled work" --> P["Plan<br/>(orchestrator, read-only)<br/>writes .orchestrate/plan.md"]
    P --> E["Execute<br/>(executor)<br/>edit, build, test"]
    E --> V["Verify<br/>run every acceptance command,<br/>compare with expected output"]
    V -- "fails once" --> E
    V -- "fails twice, Re-plan if trigger,<br/>surprise, new user message,<br/>milestone, or looks finished" --> RV["Review<br/>(orchestrator, read-only)"]
    RV -- "remaining steps<br/>or corrected plan" --> E
    RV -- "complete and verified" --> D["Status: done<br/>reply shows the evidence"]
    D --> G{"Stop hook re-runs<br/>the commands"}
    G -- "any fail" --> E
```

1. **Route.** A question or review gets an answer and nothing else. A small follow-up that's already settled (rerun a command, apply an agreed fix) gets a one- or two-sentence plan and goes straight to execution. New or unsettled work gets the full loop. Anything that edits files or acts outside the workspace (posting a comment, sending a message, pushing) always goes through the executor, however small. The agent only stops to show you the plan if you asked to approve it first. It then sets `Status: awaiting_approval` and waits.
2. **Plan.** The orchestrator explores the code without changing it. The only files it writes are `.orchestrate/plan.md` and `.orchestrate/progress.md`. The plan is written for "a competent but less capable engineer who can't ask questions": the decisions already made, ordered steps with the exact files, symbols, and changes, pitfalls it noticed, **acceptance commands with the output they must show** (each must exit non-zero if that output isn't there), and a task-specific `Re-plan if:` list.
3. **Execute.** The executor implements and tests, following the plan.
4. **Verify.** The agent runs every acceptance command and checks the output against the plan.
5. **Review.** Control goes back to the orchestrator when a check fails twice, a `Re-plan if:` condition comes true, something behaves differently than planned, a design question comes up, the agent repeats itself, you send a new message mid-task, a long run reaches a milestone, or the executor thinks it's finished. The orchestrator reviews and does not edit. It either hands back the remaining steps, corrects the plan and hands it back, or confirms the task is complete and verified.
6. **Done means done.** `Status: done` in `.orchestrate/progress.md` only after every command passed. The final reply separates what was verified (commands and output) from what was inferred. If the agent runs out of room, it writes `Status: not_done` with what's left and the exact next command, so you can pick up where it stopped. `progress.md` can also hold a `Steps` checklist (`pending`, `in_progress`, `done`, `skipped`, `failed`).

See [examples/plan.md](examples/plan.md) and [examples/progress.md](examples/progress.md).

### The stop hook

`scripts/orchestrate-stop-gate.sh` runs when the agent tries to stop. If there's no `.orchestrate/` folder, it does nothing. Otherwise it:

- reads the commands under `Acceptance commands` in `.orchestrate/progress.md` (or `## Acceptance commands` in `plan.md`) and **runs them itself**, rather than trusting the agent's say-so. It only checks exit codes, not the `expect:` text, so each command must exit non-zero when its expectation isn't met (test assertions, `grep -q`, `test`, `diff`)
- keeps the agent working if any command fails, if the commands pass but `Status` isn't `done`, or if `Status` is `done` while a `Steps` item is still `pending`, `in_progress`, or `failed`
- rejects checks that can't fail, like `true`, `echo ok`, or `npm test || true` (piped or chained commands such as `echo '{}' | ./validate` are allowed)
- lets the agent stop with `Status: not_done` or `blocked` if `Open items` and `Next command` have real content (empty fields and placeholders like `<...>` or `none` don't count), so a limit becomes a resume point instead of a fake finish. `Status: awaiting_approval` can also stop once `plan.md` exists, for when you asked to approve the plan first
- gives each command 10 minutes (`ORCHESTRATE_CMD_TIMEOUT`, needs `timeout`, which macOS doesn't ship by default)
- **won't loop forever:** after 8 blocks in a row for the same reason (`ORCHESTRATE_MAX_BLOCKS`), it lets the agent stop, sets `Status: blocked`, fills in `Open items` and `Next command` if they're empty (so the next turn isn't blocked again), and writes a note with the last failure into `progress.md` for you to look at
- skips re-running once it has verified a `done` state, until `plan.md` or `progress.md` changes. The tradeoff: if an agent makes later edits without touching either file, the gate lets it stop without re-checking. The instructions tell agents to update `progress.md` whenever they start new work, and you can delete `.orchestrate/.stop-gate-passed` to force a re-run

It needs only `sh`, `awk`, and standard Unix tools. No Python. Set `ORCHESTRATE_GATE=off` to turn it off.

## How this compares to Antigravity

The workflow follows [Antigravity's Orchestrator mode](https://antigravity.google/docs/models/). Most of the details below came from a review of this repo by Antigravity's Orchestrator itself, describing its own harness. Treat them as its account, not official documentation. Where it said it was unsure, that's marked *inferred*.

| | Antigravity Orchestrator | This pack |
|---|---|---|
| Models | The harness pairs two models automatically. You don't name them per prompt, and there's no third verifier model | You name the orchestrator and executor (and optionally a verifier) in the prompt, because Codex, Cursor, and Claude Code don't pair models on their own |
| Turns | Each phase is a separate turn in the same conversation. Planning ends when the planner hands off with its plan; the executor sees the conversation plus the plan | One chat. The agent switches roles, or uses subagents if the tool has them |
| Read-only planning | Enforced by the harness, which refuses edit tools in plan mode | An instruction only |
| Where the plan lives | In harness state, passed along at hand-off | `.orchestrate/plan.md`. Cursor and Claude Code have plan modes, but none of these tools hand a plan from one model to another automatically, so the file carries it |
| Progress | A UI checklist (`pending` / `in_progress` / `done` / `skipped` / `failed`) and a status line | `.orchestrate/progress.md`, with an optional `Steps` checklist in the same states |
| Back to the planner | On every user message, when the executor needs a decision, and on scheduled reviews. How often reviews fire is *inferred / unknown* | The same triggers written as rules, plus two failed checks and repetition. "About every 5 steps" for milestone reviews is this pack's guess |
| Checking "done" | Plan review and prompt rules. For browser tasks, it says the host injects a `BROWSER_HOST_FACTS` message listing the origins and screenshots it actually verified, so browser checks can't be made up. Whether there's a mechanical stop check for code/CLI tasks is *unknown* | Prompt rules plus the stop hook, which re-runs the acceptance commands itself and checks their exit codes. There's no equivalent for browser checks |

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
- **No true two-model pairing.** In Antigravity the harness pairs a planner model and an executor model and switches between them automatically. Codex, Cursor, and Claude Code mostly run one model per chat. The agent is told to use subagents on the named models when the tool allows it, and otherwise to say so and run the same loop on one model.
- **Read-only planning is a request, not a rule.** Antigravity's harness refuses edits during planning. Here it's an instruction in `AGENTS.md`. The stop gate is the only part that's enforced mechanically.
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
