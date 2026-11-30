#!/bin/sh
# orchestrate-stop-gate.sh - Stop hook for the orchestrate pack.
#
# When a coding agent tries to end its turn, this script:
#   1. Does nothing unless .orchestrate/plan.md or .orchestrate/progress.md exists.
#   2. Reads the acceptance commands listed in .orchestrate/progress.md
#      (falls back to .orchestrate/plan.md) and RUNS them itself.
#   3. Lets the agent stop only if every command exits 0 and Status is done,
#      or Status is not_done/blocked with Open items and a Next command,
#      or Status is awaiting_approval and a plan exists for the user to read.
#   Otherwise it tells the host to keep the agent working, with the reason.
#
# Usage (wired up by the hook config files):
#   sh scripts/orchestrate-stop-gate.sh --format codex|claude|cursor
#
# Output: codex and claude get {"decision":"block","reason":"..."};
# cursor gets {"followup_message":"..."}. Allowing the stop prints nothing
# (cursor: {}). Always exits 0.
#
# Requires only POSIX sh, awk, cksum, and the usual coreutils. Uses `timeout`
# when available.
#
# Environment:
#   ORCHESTRATE_GATE=off            disable the gate entirely
#   ORCHESTRATE_ROOT=dir            project root (default: parent of scripts/)
#   ORCHESTRATE_CMD_TIMEOUT=600     seconds per acceptance command
#   ORCHESTRATE_MAX_BLOCKS=8        identical consecutive blocks before the
#                                   gate gives up, lets the agent stop, and
#                                   marks the task blocked
#
# MIT License. https://github.com/404andrewtaylor/antigravity-orchestrate

set -u

FORMAT=codex
while [ $# -gt 0 ]; do
  case "$1" in
    --format) FORMAT=${2:-codex}; shift 2 ;;
    --format=*) FORMAT=${1#--format=}; shift ;;
    -h|--help) sed -n '2,30p' "$0"; exit 0 ;;
    *) shift ;;
  esac
done
case "$FORMAT" in codex|claude|cursor) ;; *) FORMAT=codex ;; esac

# Read the hook's JSON input (if any) so the host never sees a broken pipe.
INPUT=""
if [ ! -t 0 ]; then
  INPUT=$(cat 2>/dev/null || true)
fi

allow() {
  # $1: optional message for the user (not a block)
  if [ "$FORMAT" = cursor ]; then
    printf '{}\n'
  elif [ -n "${1:-}" ]; then
    printf '{"systemMessage":"%s"}\n' "$(json_escape "$1")"
  fi
  exit 0
}

json_escape() {
  # sed for the escapes (portable across awks), awk only to join lines.
  tab=$(printf '\t')
  printf '%s' "$1" \
    | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e "s/$tab/\\\\t/g" \
    | tr -d '\000-\010\013\014\015\016-\037' \
    | awk 'BEGIN { ORS = "" } { if (NR > 1) print "\\n"; print }'
}

[ "${ORCHESTRATE_GATE:-on}" = off ] && allow

# In Cursor, the Claude-format hook (.claude/settings.json) is also loaded.
# If the native Cursor hook is installed, let that one do the work.
if [ "$FORMAT" = claude ] && [ -n "${CURSOR_VERSION:-}" ]; then
  if grep -q 'orchestrate-stop-gate' "${CURSOR_PROJECT_DIR:-.}/.cursor/hooks.json" 2>/dev/null; then
    exit 0
  fi
fi

# Cursor: only follow up on a normal completion, not when the user aborted.
if [ "$FORMAT" = cursor ]; then
  case "$INPUT" in
    *'"status"'*'"aborted"'*|*'"status"'*'"error"'*) allow ;;
  esac
fi

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || SCRIPT_DIR=.
ROOT=${ORCHESTRATE_ROOT:-$(dirname -- "$SCRIPT_DIR")}
cd -- "$ROOT" 2>/dev/null || allow

DIR=.orchestrate
PROGRESS="$DIR/progress.md"
PLAN="$DIR/plan.md"
STATE="$DIR/.stop-gate-state"
PASSED="$DIR/.stop-gate-passed"
MAX_BLOCKS=${ORCHESTRATE_MAX_BLOCKS:-8}
CMD_TIMEOUT=${ORCHESTRATE_CMD_TIMEOUT:-600}

[ -f "$PROGRESS" ] || [ -f "$PLAN" ] || allow

files_sum() {
  cat "$PROGRESS" "$PLAN" 2>/dev/null | cksum | awk '{print $1 "-" $2}'
}

# block KIND MESSAGE: keep the agent working, unless we have blocked with the
# same signature MAX_BLOCKS times in a row (then give up and mark blocked).
block() {
  kind=$1
  msg=$2
  sig=$(printf '%s|%s|%s' "$kind" "$status" "$SIG_EXTRA" | cksum | awk '{print $1}')
  count=0
  if [ -f "$STATE" ]; then
    read -r old_sig old_count < "$STATE" || true
    if [ "${old_sig:-}" = "$sig" ]; then
      count=${old_count:-0}
    fi
  fi
  count=$((count + 1))
  mkdir -p "$DIR"
  printf '%s %s\n' "$sig" "$count" > "$STATE"
  if [ "$count" -ge "$MAX_BLOCKS" ]; then
    rm -f "$STATE"
    mark_blocked "$kind"
    allow "Orchestrate stop gate: blocked $count times in a row for the same reason ($kind). Letting the agent stop and marking the task blocked in $PROGRESS. The task is NOT done."
  fi
  full="STOP BLOCKED BY ORCHESTRATE (attempt $count of $MAX_BLOCKS). $msg"
  if [ "$FORMAT" = cursor ]; then
    printf '{"followup_message":"%s"}\n' "$(json_escape "$full")"
  else
    printf '{"decision":"block","reason":"%s"}\n' "$(json_escape "$full")"
  fi
  exit 0
}

# replace_field NAME VALUE: drop any "- NAME:" line (and its indented items)
# from progress.md and append "- NAME: VALUE".
replace_field() {
  tmp="$PROGRESS.tmp.$$"
  awk -v f="- $1:" '
    skip && /^[ \t]/ { next }
    { skip = 0 }
    index($0, f) == 1 { skip = 1; next }
    { print }' "$PROGRESS" > "$tmp" && mv "$tmp" "$PROGRESS"
  printf -- '- %s: %s\n' "$1" "$2" >> "$PROGRESS"
}

mark_blocked() {
  now=$(date '+%Y-%m-%d %H:%M %Z' 2>/dev/null || echo unknown)
  if [ -f "$PROGRESS" ]; then
    tmp="$PROGRESS.tmp.$$"
    awk '/^- Status:/ { print "- Status: blocked"; next } { print }' "$PROGRESS" > "$tmp" && mv "$tmp" "$PROGRESS"
    grep -q '^- Status:' "$PROGRESS" || printf -- '- Status: blocked\n' >> "$PROGRESS"
  else
    printf '# Orchestrate progress\n\n- Status: blocked\n' > "$PROGRESS"
  fi
  # Fill in Open items / Next command (replacing empty or placeholder ones) so
  # the next turn is not blocked again for missing resume info.
  if ! field_has_value "Open items"; then
    replace_field "Open items" "a person needs to review why the stop gate blocked $MAX_BLOCKS times in a row ($1); see the stop gate note below"
  fi
  if ! field_has_value "Next command"; then
    replace_field "Next command" "read the stop gate note at the end of $PROGRESS and fix the failing check"
  fi
  printf '\n- Stop gate note (%s): the gate blocked %s times in a row for the same reason (%s) and then let the agent stop. Status was set to blocked. The task is not done. A person should look at the last failure below.\n' \
    "$now" "$MAX_BLOCKS" "$1" >> "$PROGRESS"
  if [ -n "${REPORT:-}" ]; then
    fence='```'
    printf '\n%stext\n%s\n%s\n' "$fence" "$REPORT" "$fence" >> "$PROGRESS"
  fi
}

# Print the acceptance commands from a file: bullets whose text starts with a
# backtick span, inside a section headed "Acceptance ..." (a "- Acceptance
# commands:" line or a "## Acceptance ..." heading).
extract_cmds() {
  awk '
    function is_header(s) { return s ~ /^#+[ \t]/ }
    function is_field(s)  { return s ~ /^[-*][ \t]+[A-Za-z][A-Za-z0-9 _\/()-]*:/ }
    {
      if ($0 ~ /^(#+[ \t]+|[-*] +)[Aa]cceptance/) { insec = 1; found = 0; next }
      if (insec) {
        # The section ends at a heading, at the next "- Field:" bullet, or at
        # an unindented "Re-plan if" line. A prose line such as
        # "Run from the repo root:" before or between commands does not end it.
        if (is_header($0) || is_field($0)) { insec = 0; next }
        if ($0 ~ /^[Rr]e-?plan/) { insec = 0; next }
        if (match($0, /^[ \t]*[-*][ \t]+`[^`]+`/)) {
          s = substr($0, RSTART, RLENGTH)
          sub(/^[ \t]*[-*][ \t]+`/, "", s)
          sub(/`$/, "", s)
          print s
        }
      }
    }' "$1" 2>/dev/null
}

# Commands that cannot fail or prove nothing.
is_trivial() {
  c=$(printf '%s' "$1" | sed 's/^[[:space:]]*//; s/[[:space:];]*$//')
  case "$c" in
    ""|true|:|false|"exit"|"exit 0"|"exact command"|"<"*">"|"..."|TODO*|todo*) return 0 ;;
    *"|| true"|*"||true"|*"|| :"|*"||:"|*"|| exit 0"|*"; true"|*";true"|*"; exit 0"|*"; :") return 0 ;;
  esac
  # A pipe ("echo x | ./validate") or a chain ("echo start && npm test")
  # hands off to another command that can fail, so it is not trivial.
  case "$(printf '%s' "$c" | sed 's/||//g')" in
    *"|"*|*"&&"*|*";"*) return 1 ;;
  esac
  case "$c" in
    "echo"|"echo "*|"printf"|"printf "*|"sleep"|"sleep "*|"true "*|": "*|"exit "*) return 0 ;;
  esac
  return 1
}

field_has_value() {
  # $1 = field name, e.g. "Next command". True if the field has real text on
  # the same line or in the indented lines under it. Placeholders such as
  # "<...>", "none", "n/a", "tbd", "-", "..." do not count.
  awk -v f="$1" '
    function real(v) {
      sub(/^[ \t]*([-*][ \t]*)?/, "", v)
      sub(/[ \t]+$/, "", v)
      lv = tolower(v)
      if (v == "" || v ~ /^<.*>$/ || v ~ /^`?<.*>`?$/) return 0
      if (lv == "none" || lv == "n/a" || lv == "na" || lv == "tbd" || lv == "todo" || lv == "-" || lv == "..." || lv == "``") return 0
      return 1
    }
    found == 1 {
      if ($0 ~ /^[ \t]+[^ \t]/) { if (real($0)) { ok = 1; exit } ; next }
      exit
    }
    index($0, "- " f ":") == 1 {
      if (real(substr($0, length("- " f ":") + 1))) { ok = 1; exit }
      found = 1
    }
    END { exit ok ? 0 : 1 }' "$PROGRESS"
}

# Print checklist items under "- Steps:" that are not finished, e.g.
#   - Steps:
#     - [done] Add toJSON
#     - [in_progress] Wire up --json   <- printed
unfinished_steps() {
  awk '
    /^- Steps:/ { insec = 1; next }
    insec && /^[^ \t]/ { insec = 0 }
    insec && /^[ \t]+[-*][ \t]+\[(pending|in_progress|failed)\]/ { sub(/^[ \t]+/, ""); print }
  ' "$PROGRESS" 2>/dev/null
}

SIG_EXTRA=""
REPORT=""
status=""

if [ ! -f "$PROGRESS" ]; then
  block no_progress "An orchestrate plan exists but $PROGRESS does not. The task is not done. Create $PROGRESS (see AGENTS.md), keep working, and do not report done until the acceptance commands have been run and passed."
fi

status=$(grep -E '^- Status:' "$PROGRESS" | tail -n 1 | sed -E 's/^- Status:[[:space:]]*//; s/[[:space:]]*$//' | tr '[:upper:]' '[:lower:]' | awk '{print $1}')

case "$status" in
  awaiting_approval)
    # The user asked to approve the plan first. Stopping is the point.
    if [ -f "$PLAN" ]; then
      rm -f "$STATE"
      allow
    fi
    block no_plan_to_approve "Status is awaiting_approval, but there is no $PLAN for the user to approve. Write the plan to $PLAN, present it, and then stop."
    ;;
  not_done|blocked)
    if field_has_value "Open items" && field_has_value "Next command"; then
      rm -f "$STATE"
      allow
    fi
    block missing_resume "Status is $status, but $PROGRESS is missing a filled-in 'Open items' and 'Next command'. Write what is left and the exact next command, or keep working. Do not describe leftover work as finished."
    ;;
esac

cmds=$(extract_cmds "$PROGRESS")
if [ -z "$cmds" ] && [ -f "$PLAN" ]; then
  cmds=$(extract_cmds "$PLAN")
fi

if [ -z "$cmds" ]; then
  block no_commands "No acceptance commands found. List them in $PROGRESS under '- Acceptance commands:' as lines like '  - \`npm test\`'. Run them and do not report the task complete. If you are about to hit a limit, set Status: not_done and fill in Open items and Next command."
fi

nl='
'
trivial=""
while IFS= read -r cmd; do
  [ -n "$cmd" ] || continue
  if is_trivial "$cmd"; then
    trivial="$trivial  - $cmd$nl"
  fi
done <<CMDS
$cmds
CMDS
if [ -n "$trivial" ]; then
  SIG_EXTRA=$trivial
  block trivial_commands "These acceptance commands cannot fail, so they prove nothing:
$trivial
Replace them with real checks that fail when the task is not done (tests, a build, a script that checks the output). Do not mask failures with '|| true'."
fi

if [ "$status" = "done" ]; then
  steps_left=$(unfinished_steps)
  if [ -n "$steps_left" ]; then
    SIG_EXTRA=$steps_left
    block steps_unfinished "Status is done, but the Steps checklist in $PROGRESS still has unfinished items:
$steps_left
Finish them, or mark them [skipped] with a reason if they are truly not needed, then verify again."
  fi
fi

# Already verified this exact progress/plan as done? Do not rerun everything
# on every later turn.
sum=$(files_sum)
if [ "$status" = "done" ] && [ -f "$PASSED" ] && [ "$(cat "$PASSED" 2>/dev/null)" = "$sum" ]; then
  allow
fi

run_with_timeout() {
  if command -v timeout >/dev/null 2>&1; then
    timeout "$CMD_TIMEOUT" sh -c "$1"
  else
    sh -c "$1"
  fi
}

fail=0
codes=""
while IFS= read -r cmd; do
  [ -n "$cmd" ] || continue
  out=$(run_with_timeout "$cmd" </dev/null 2>&1)
  code=$?
  note=""
  if [ "$code" -eq 124 ] && command -v timeout >/dev/null 2>&1; then
    note=" (timed out after ${CMD_TIMEOUT}s)"
  fi
  tailout=$(printf '%s\n' "$out" | tail -n 30)
  REPORT="$REPORT\$ $cmd
exit $code$note
$tailout
"
  codes="$codes $code"
  [ "$code" -eq 0 ] || fail=1
done <<CMDS
$cmds
CMDS
SIG_EXTRA="$cmds|$codes"

if [ "$fail" -ne 0 ]; then
  rm -f "$PASSED"
  block failing "An acceptance command failed when the stop gate ran it. The task is not done. Fix the cause (do not weaken or skip the check), run it again, and update $PROGRESS. If you are stuck, hand back to the orchestrator and re-plan. If you are about to hit a limit, set Status: not_done with Open items and Next command.

$REPORT"
fi

if [ "$status" != "done" ]; then
  block not_marked_done "The acceptance commands pass, but Status is '${status:-missing}', not done. Check the work against the plan. If it is complete, set Status: done in $PROGRESS and include the evidence in your reply. If work remains, keep going. If you are about to hit a limit, set Status: not_done with Open items and Next command.

$REPORT"
fi

rm -f "$STATE"
printf '%s\n' "$sum" > "$PASSED"
allow
