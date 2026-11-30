#!/bin/sh
# Tests for scripts/orchestrate-stop-gate.sh and scripts/install.sh.
# Run from anywhere: sh tests/run.sh
# Needs: POSIX sh, awk, git (for one test). python3 is used only to check
# that hook output is valid JSON, and skipped if missing.

# Backticks in single quotes are literal markdown here; "done" is a status word.
# shellcheck disable=SC2016,SC1010
set -u

PACK=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
GATE_SRC="$PACK/scripts/orchestrate-stop-gate.sh"
INSTALL="$PACK/scripts/install.sh"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT INT TERM

pass=0 fail=0
ok() { pass=$((pass + 1)); printf 'ok   %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/     | /'; }
check() { # check NAME COMMAND...
  name=$1; shift
  if "$@"; then ok "$name"; else bad "$name" "${OUT:-}"; fi
}
contains() { case "$1" in *"$2"*) return 0 ;; *) return 1 ;; esac; }
is_json() {
  [ -z "$1" ] && return 0
  command -v python3 >/dev/null 2>&1 || return 0
  printf '%s' "$1" | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null
}

# ---------- stop gate ----------

n=0
new_project() {
  n=$((n + 1))
  P="$WORK/gate$n"
  mkdir -p "$P/scripts" "$P/.orchestrate"
  cp "$GATE_SRC" "$P/scripts/"
}
progress() { # progress STATUS CMD [NEXT]
  {
    printf '# Orchestrate progress\n\n- Status: %s\n- Orchestrator: planner-x\n- Executor: executor-y\n- Task: test\n- Acceptance commands:\n' "$1"
    [ -n "$2" ] && printf '  - `%s`\n' "$2"
    printf -- '- Last evidence:\n  - command: `false`\n- Open items:\n  - something\n- Next command: %s\n' "${3:-}"
  } > "$P/.orchestrate/progress.md"
}
gate() { # gate [FORMAT] -- runs from a different cwd on purpose
  inp='{}'; [ -n "${GATE_INPUT:-}" ] && inp=$GATE_INPUT
  OUT=$(cd "$WORK" && printf '%s' "$inp" | sh "$P/scripts/orchestrate-stop-gate.sh" --format "${1:-codex}")
}

new_project; rm -rf "$P/.orchestrate"; gate
check "gate: no .orchestrate -> allows silently" [ -z "$OUT" ]

new_project; echo '# Plan' > "$P/.orchestrate/plan.md"; gate
check "gate: plan without progress -> blocks" contains "$OUT" '"decision":"block"'

new_project; touch "$P/ok.txt"; progress done 'test -f ok.txt'; gate
check "gate: done + passing command -> allows" [ -z "$OUT" ]
check "gate: records verified pass" [ -f "$P/.orchestrate/.stop-gate-passed" ]

new_project; progress done 'test -f missing.txt'; gate
check "gate: done + failing command -> blocks" contains "$OUT" 'acceptance command failed'
check "gate: block includes command and exit code" contains "$OUT" 'exit 1'
check "gate: block output is valid JSON" is_json "$OUT"

new_project; touch "$P/ok.txt"; progress executing 'test -f ok.txt'; gate
check "gate: passing but status executing -> blocks" contains "$OUT" 'not done'

new_project; progress not_done 'test -f missing.txt' '`make test`'; gate
check "gate: not_done with open items + next command -> allows" [ -z "$OUT" ]

new_project; progress not_done 'test -f missing.txt' ''; gate
check "gate: not_done with empty next command -> blocks" contains "$OUT" 'Next command'

resume_file() { # resume_file OPEN_ITEMS_BLOCK NEXT_BLOCK
  printf -- '- Status: not_done\n- Acceptance commands:\n  - `test -f missing.txt`\n- Open items:%b\n- Next command:%b\n' "$1" "$2" > "$P/.orchestrate/progress.md"
}
new_project; resume_file '' ' `make test`'; gate
check "gate: not_done with empty Open items -> blocks" contains "$OUT" 'Open items'
new_project; resume_file '\n  -' ' `make test`'; gate
check "gate: not_done with a bare '-' under Open items -> blocks" contains "$OUT" '"decision":"block"'
new_project; resume_file ' wire up the flag' ' <exact next command>'; gate
check "gate: not_done with placeholder Next command -> blocks" contains "$OUT" 'Next command'
new_project; resume_file ' none' ' `make test`'; gate
check "gate: not_done with Open items 'none' -> blocks" contains "$OUT" '"decision":"block"'
new_project; resume_file '\n  - finish the parser\n  - add tests' '\n  - `make test`'; gate
check "gate: not_done with indented Open items + Next command -> allows" [ -z "$OUT" ]

steps_file() { # steps_file STEP_LINES
  printf -- '- Status: done\n- Acceptance commands:\n  - `test -d scripts`\n- Steps:\n%b- Open items:\n- Next command:\n' "$1" > "$P/.orchestrate/progress.md"
}
new_project; steps_file '  - [done] Add toJSON\n  - [in_progress] Wire up --json\n'; gate
check "gate: done with an unfinished step -> blocks" contains "$OUT" 'Wire up --json'
new_project; steps_file '  - [done] Add toJSON\n  - [skipped] Docs (not needed)\n'; gate
check "gate: done with all steps done/skipped -> allows" [ -z "$OUT" ]

new_project; progress awaiting_approval 'test -f missing.txt'; echo '# Plan' > "$P/.orchestrate/plan.md"; gate
check "gate: awaiting_approval with a plan -> allows (commands not run)" [ -z "$OUT" ]
new_project; progress awaiting_approval 'test -f missing.txt'; gate
check "gate: awaiting_approval without a plan -> blocks" contains "$OUT" 'no .orchestrate/plan.md'

new_project; progress done "echo '{\"a\":1}' | grep -q '\"a\"'"; gate
check "gate: piped echo is a real check -> allows" [ -z "$OUT" ]
new_project; progress done "printf 'ok' | grep -q nope"; gate
check "gate: piped printf that fails -> blocks as failing" contains "$OUT" 'acceptance command failed'
new_project; progress done 'echo start && test -d scripts'; gate
check "gate: echo chained with && is a real check -> allows" [ -z "$OUT" ]
new_project; progress done 'echo a || echo b'; gate
check "gate: '||' alone does not count as a pipe" contains "$OUT" 'cannot fail'

new_project; progress done 'true'; gate
check "gate: trivial 'true' -> blocks" contains "$OUT" 'cannot fail'

new_project; progress done 'make test || true'; gate
check "gate: '|| true' -> blocks" contains "$OUT" 'cannot fail'

new_project; progress done 'echo all good'; gate
check "gate: 'echo' -> blocks" contains "$OUT" 'cannot fail'

new_project; progress done ''; gate
check "gate: no acceptance commands -> blocks" contains "$OUT" 'No acceptance commands'
check "gate: backticks outside the section are ignored" contains "$OUT" 'No acceptance commands'

new_project; progress done ''
printf '# Plan\n\n## Acceptance commands\n\n- `test -d scripts`\n\n## Re-plan if\n\n- `false`\n' > "$P/.orchestrate/plan.md"; gate
check "gate: falls back to plan.md '## Acceptance commands'" [ -z "$OUT" ]
new_project; progress done ''
printf '# Plan\n\n## Acceptance commands\n\n- `test -d scripts` — expect: exit 0\n\nRe-plan if:\n- `false` starts returning 0\n' > "$P/.orchestrate/plan.md"; gate
check "gate: plain 'Re-plan if:' line ends the acceptance section" [ -z "$OUT" ]
new_project; progress done ''
printf '# Plan\n\n## Acceptance commands\n\nRun these from the repo root:\n\n- `test -d scripts` — expect: exit 0\nThen check the build:\n- `test -d .orchestrate`\n\n## Pitfalls\n\n- `false` is not a command to run\n' > "$P/.orchestrate/plan.md"; gate
check "gate: prose lines inside the acceptance section do not end it" [ -z "$OUT" ]
new_project; progress done ''
printf '# Plan\n\n## Acceptance commands\n\n- `test -d scripts`\n- Note: run from the root\n- `false`\n' > "$P/.orchestrate/plan.md"; gate
check "gate: a new '- Field:' bullet ends the acceptance section" [ -z "$OUT" ]

new_project; progress done "sh -c 'echo run >> runs.txt'"; gate; gate
runs=$(wc -l < "$P/runs.txt" | tr -d ' ')
check "gate: unchanged verified progress is not re-run (ran $runs time)" [ "$runs" = 1 ]

if command -v timeout >/dev/null 2>&1; then
  new_project; progress done "sh -c 'sleep 5'"
  OUT=$(cd "$WORK" && ORCHESTRATE_CMD_TIMEOUT=1 sh "$P/scripts/orchestrate-stop-gate.sh" </dev/null)
  check "gate: per-command timeout" contains "$OUT" 'timed out after 1s'
fi

new_project; progress done 'test -f missing.txt'
for _ in 1 2; do OUT=$(cd "$WORK" && ORCHESTRATE_MAX_BLOCKS=3 sh "$P/scripts/orchestrate-stop-gate.sh" </dev/null); done
check "gate: blocks before the limit" contains "$OUT" 'attempt 2 of 3'
OUT=$(cd "$WORK" && ORCHESTRATE_MAX_BLOCKS=3 sh "$P/scripts/orchestrate-stop-gate.sh" </dev/null)
check "gate: gives up after N identical blocks" contains "$OUT" 'systemMessage'
check "gate: give-up output is valid JSON" is_json "$OUT"
check "gate: give-up marks Status: blocked" grep -q '^- Status: blocked' "$P/.orchestrate/progress.md"
check "gate: give-up writes a note" grep -q 'Stop gate note' "$P/.orchestrate/progress.md"
new_project; printf -- '- Status: executing\n- Acceptance commands:\n  - `test -f missing.txt`\n- Open items:\n- Next command: <exact command>\n' > "$P/.orchestrate/progress.md"
for _ in 1 2 3; do OUT=$(cd "$WORK" && ORCHESTRATE_MAX_BLOCKS=3 sh "$P/scripts/orchestrate-stop-gate.sh" </dev/null); done
check "gate: give-up fills in Open items" grep -q '^- Open items: a person needs to review' "$P/.orchestrate/progress.md"
check "gate: give-up replaces a placeholder Next command" sh -c "grep -q '^- Next command: read the stop gate note' '$P/.orchestrate/progress.md' && ! grep -q '<exact command>' '$P/.orchestrate/progress.md'"
OUT=$(cd "$WORK" && ORCHESTRATE_MAX_BLOCKS=3 sh "$P/scripts/orchestrate-stop-gate.sh" </dev/null)
check "gate: after giving up, the next turn can stop (no re-block)" [ -z "$OUT" ]

new_project; progress done 'test -f missing.txt'; gate cursor
check "gate: cursor format -> followup_message" contains "$OUT" '"followup_message"'
check "gate: cursor output is valid JSON" is_json "$OUT"
GATE_INPUT='{"status":"aborted","loop_count":0}' gate cursor
check "gate: cursor aborted turn -> no follow-up" [ "$OUT" = '{}' ]

new_project; progress done 'test -f missing.txt'; gate claude
check "gate: claude format -> decision block" contains "$OUT" '"decision":"block"'
mkdir -p "$P/.cursor"; echo '{"hooks":{"stop":[{"command":"sh scripts/orchestrate-stop-gate.sh --format cursor"}]}}' > "$P/.cursor/hooks.json"
OUT=$(cd "$WORK" && CURSOR_VERSION=1 CURSOR_PROJECT_DIR="$P" sh "$P/scripts/orchestrate-stop-gate.sh" --format claude </dev/null)
check "gate: claude hook defers to native cursor hook inside Cursor" [ -z "$OUT" ]

new_project; progress done 'test -f missing.txt'
OUT=$(ORCHESTRATE_GATE=off sh "$P/scripts/orchestrate-stop-gate.sh" </dev/null)
check "gate: ORCHESTRATE_GATE=off -> allows" [ -z "$OUT" ]

new_project; printf '%s\n' "printf 'a\"b\\\\c\\ttab\\n'; exit 3" > "$P/special.sh"
progress done 'sh special.sh'; gate
check "gate: quotes/backslashes/tabs stay valid JSON" is_json "$OUT"
check "gate: the command's output reaches the agent" contains "$OUT" 'exit 3'
if command -v python3 >/dev/null 2>&1; then
  r=$(printf '%s' "$OUT" | python3 -c 'import json,sys; r=json.load(sys.stdin)["reason"]; print("yes" if "a\"b\\c\ttab" in r else "no")')
  check "gate: JSON escaping round-trips exactly" [ "$r" = yes ]
fi

# ---------- install ----------

T="$WORK/proj1"; mkdir -p "$T"
OUT=$(cd "$T" && sh "$INSTALL" 2>&1)
check "install: local checkout into empty project" [ $? -eq 0 ]
for f in AGENTS.md scripts/orchestrate-stop-gate.sh .codex/hooks.json .cursor/hooks.json \
         .cursor/skills/orchestrate/SKILL.md .claude/settings.json .claude/skills/orchestrate/SKILL.md; do
  check "install: created $f" cmp -s "$PACK/$f" "$T/$f"
done
check "install: stop gate is executable" [ -x "$T/scripts/orchestrate-stop-gate.sh" ]
check "install: .orchestrate/ in .gitignore" grep -qx '.orchestrate/' "$T/.gitignore"

before=$(cd "$T" && find . -type f -exec cksum {} + | sort)
OUT=$(cd "$T" && sh "$INSTALL" 2>&1)
after=$(cd "$T" && find . -type f -exec cksum {} + | sort)
check "install: second run changes nothing" [ "$before" = "$after" ]

T="$WORK/proj2"; mkdir -p "$T/.claude"
printf '# My rules\n\nUse tabs.\n' > "$T/AGENTS.md"
printf '{ "permissions": { "allow": ["Bash(ls)"] } }\n' > "$T/.claude/settings.json"
printf '# Claude notes\n' > "$T/CLAUDE.md"
printf 'node_modules\n' > "$T/.gitignore"
OUT=$(cd "$T" && sh "$INSTALL" 2>&1)
check "install: keeps existing AGENTS.md content" grep -q '^Use tabs.' "$T/AGENTS.md"
check "install: appends orchestrate section" grep -q 'orchestrate:begin' "$T/AGENTS.md"
check "install: never overwrites user's .claude/settings.json" grep -q 'permissions' "$T/.claude/settings.json"
check "install: prints merge instructions for existing hook config" contains "$OUT" 'Merge this Stop hook into .claude/settings.json'
check "install: CLAUDE.md imports AGENTS.md" grep -qx '@AGENTS.md' "$T/CLAUDE.md"
check "install: .gitignore keeps old entries" grep -qx 'node_modules' "$T/.gitignore"
OUT=$(cd "$T" && sh "$INSTALL" 2>&1)
c1=$(grep -c 'orchestrate:begin' "$T/AGENTS.md"); c2=$(grep -c '@AGENTS.md' "$T/CLAUDE.md"); c3=$(grep -c '^.orchestrate/$' "$T/.gitignore")
check "install: rerun does not duplicate anything ($c1/$c2/$c3)" [ "$c1$c2$c3" = 111 ]

printf '\nlocal edit\n' >> "$T/scripts/orchestrate-stop-gate.sh"
sed 's/^# Orchestrate$/# Orchestrate OLD/' "$T/AGENTS.md" > "$T/a.tmp" && mv "$T/a.tmp" "$T/AGENTS.md"
OUT=$(cd "$T" && sh "$INSTALL" 2>&1)
check "install: without --update, edited pack file is kept" grep -q 'local edit' "$T/scripts/orchestrate-stop-gate.sh"
OUT=$(cd "$T" && sh "$INSTALL" --update 2>&1)
check "install: --update refreshes the stop gate" cmp -s "$PACK/scripts/orchestrate-stop-gate.sh" "$T/scripts/orchestrate-stop-gate.sh"
check "install: --update refreshes the marked section" sh -c "! grep -q 'Orchestrate OLD' '$T/AGENTS.md'"
check "install: --update keeps the user's part of AGENTS.md" grep -q '^Use tabs.' "$T/AGENTS.md"
sed -n '/<!-- orchestrate:begin/,/<!-- orchestrate:end -->/p' "$T/AGENTS.md" > "$WORK/section.md"
check "install: --update section matches the pack's AGENTS.md exactly" cmp -s "$PACK/AGENTS.md" "$WORK/section.md"
check "install: --update leaves user's settings.json alone" grep -q 'permissions' "$T/.claude/settings.json"

T="$WORK/proj3"; mkdir -p "$T"
OUT=$(cd "$T" && sh "$INSTALL" --codex 2>&1)
check "install: --codex adds the Codex hook" [ -f "$T/.codex/hooks.json" ]
check "install: --codex skips Cursor and Claude files" sh -c "[ ! -e '$T/.cursor' ] && [ ! -e '$T/.claude' ]"

T="$WORK/proj4"; mkdir -p "$T"
OUT=$(cd "$T" && sh "$INSTALL" --no-hooks 2>&1)
check "install: --no-hooks adds instructions only" sh -c "[ -f '$T/AGENTS.md' ] && [ -f '$T/.cursor/skills/orchestrate/SKILL.md' ] && [ ! -e '$T/scripts' ] && [ ! -e '$T/.codex' ] && [ ! -e '$T/.claude/settings.json' ]"

T="$WORK/proj5"; mkdir -p "$T"
OUT=$(cd "$T" && ORCHESTRATE_BASE_URL="file://$PACK" sh < "$INSTALL" 2>&1)
check "install: piped (curl | sh style) download mode works" [ $? -eq 0 ]
check "install: download mode got identical files" sh -c "cmp -s '$PACK/AGENTS.md' '$T/AGENTS.md' && cmp -s '$PACK/scripts/orchestrate-stop-gate.sh' '$T/scripts/orchestrate-stop-gate.sh' && cmp -s '$PACK/.codex/hooks.json' '$T/.codex/hooks.json'"
OUT=$(cd "$T" && ORCHESTRATE_BASE_URL="file://$PACK/nope" sh -s -- --update < "$INSTALL" 2>&1)
check "install: download failure is reported" contains "$OUT" 'Download failed'

OUT=$(cd "$PACK" && sh "$INSTALL" 2>&1)
check "install: refuses to install into the pack itself" contains "$OUT" 'not from the pack itself'

# ---------- the exact hook commands from the config files ----------

if command -v git >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
  T="$WORK/proj6"; mkdir -p "$T/src/deep"
  (cd "$T" && git init -q . && sh "$INSTALL" >/dev/null 2>&1)
  mkdir -p "$T/.orchestrate"
  printf -- '- Status: done\n- Acceptance commands:\n  - `test -f nope`\n- Open items:\n- Next command:\n' > "$T/.orchestrate/progress.md"
  hookcmd() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); h=d["hooks"]; e=h.get("Stop") or h.get("stop"); x=e[0]; print(x["hooks"][0]["command"] if "hooks" in x else x["command"])' "$1"; }
  OUT=$(cd "$T/src/deep" && echo '{}' | sh -c "$(hookcmd "$T/.codex/hooks.json")")
  check "hooks: Codex command works from a subdirectory" contains "$OUT" '"decision":"block"'
  OUT=$(cd "$T/src" && echo '{}' | CLAUDE_PROJECT_DIR="$T" sh -c "$(hookcmd "$T/.claude/settings.json")")
  check "hooks: Claude Code command works" contains "$OUT" '"decision":"block"'
  OUT=$(cd "$T" && echo '{"status":"completed","loop_count":0}' | sh -c "$(hookcmd "$T/.cursor/hooks.json")")
  check "hooks: Cursor command works" contains "$OUT" '"followup_message"'
fi

if command -v shellcheck >/dev/null 2>&1; then
  OUT=$(shellcheck -s sh "$PACK/scripts/orchestrate-stop-gate.sh" "$PACK/scripts/install.sh" "$PACK/tests/run.sh" 2>&1)
  check "shellcheck: scripts are clean" [ -z "$OUT" ]
else
  echo "skip shellcheck (not installed)"
fi

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
