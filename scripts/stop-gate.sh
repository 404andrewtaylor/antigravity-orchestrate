#!/bin/sh
# Codex Stop hook for /orchestrate.
# If this does not look like an orchestrate run, do nothing.
# Otherwise run the acceptance commands listed in .orchestrate/progress.md
# (or .orchestrate/plan.md). Block the stop unless they all exit 0,
# or the file explicitly says not_done/blocked and how to resume.
#
# A Stop hook that prints {"decision":"block","reason":"..."} makes Codex
# continue with that reason as the next prompt. Trust the hook (/hooks)
# or it will not run. This cannot force a second model to run.

set -eu

PROGRESS=".orchestrate/progress.md"
PLAN=".orchestrate/plan.md"

if [ ! -f "$PROGRESS" ] && [ ! -f "$PLAN" ]; then
  exit 0
fi

json_block() {
  reason=$1
  python3 -c 'import json,sys; print(json.dumps({"decision":"block","reason":sys.argv[1]}))' "$reason"
}

if [ ! -f "$PROGRESS" ]; then
  json_block "STOP BLOCKED. Orchestrate plan exists but .orchestrate/progress.md does not. The task is not done. Create progress.md, keep going, and do not report done without running the acceptance commands."
  exit 0
fi

status=$(grep -E '^- Status:' "$PROGRESS" | tail -n 1 | sed -E 's/^- Status:[[:space:]]*//; s/[[:space:]]*$//' | tr 'A-Z' 'a-z' || true)

extract_cmds() {
  # Lines like:   - `pytest -q`
  python3 -c '
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
for m in re.finditer(r"^[ \t]*-[ \t]+`([^`]+)`", text, re.M):
    print(m.group(1))
' "$1" 2>/dev/null || true
}

cmds=$(extract_cmds "$PROGRESS")
if [ -z "$cmds" ] && [ -f "$PLAN" ]; then
  cmds=$(extract_cmds "$PLAN")
fi

case "$status" in
  not_done|blocked)
    if grep -qE '^- Next command:' "$PROGRESS" && grep -qE '^- Open items:' "$PROGRESS"; then
      exit 0
    fi
    json_block "STOP BLOCKED. Status is $status, but .orchestrate/progress.md is missing Open items and Next command. Write those, or keep working. Do not describe leftover work as finished."
    exit 0
    ;;
esac

if [ -z "$cmds" ]; then
  json_block "STOP BLOCKED BY ORCHESTRATE. No acceptance commands are listed as '- \`command\`' under Acceptance commands in .orchestrate/progress.md or .orchestrate/plan.md. Add the exact commands, run them, and do not report the task complete. If you are about to hit a limit, set Status: not_done and fill Open items and Next command."
  exit 0
fi

fail=0
report=""
tmpdir=$(mktemp -d)
printf '%s\n' "$cmds" > "$tmpdir/cmds"
while IFS= read -r cmd; do
  [ -n "$cmd" ] || continue
  set +e
  out=$(sh -c "$cmd" 2>&1)
  code=$?
  set -e
  tailout=$(printf '%s\n' "$out" | tail -n 30)
  report="$report
\$ $cmd
exit $code
$tailout
"
  if [ "$code" -ne 0 ]; then
    fail=1
  fi
done < "$tmpdir/cmds"
rm -rf "$tmpdir"

if [ "$fail" -ne 0 ]; then
  json_block "STOP BLOCKED BY ORCHESTRATE. An acceptance command failed when the stop gate ran it. The task is not done. Fix it, verify again, update .orchestrate/progress.md. Do not report done.

$report"
  exit 0
fi

if [ "$status" != "done" ]; then
  json_block "STOP BLOCKED BY ORCHESTRATE. Acceptance commands currently pass, but Status is not done. Confirm the task is actually complete against the plan, set Status: done, and include the evidence. If work remains, keep going. If you are about to hit a limit, set Status: not_done and fill Open items and Next command.

$report"
  exit 0
fi

exit 0
