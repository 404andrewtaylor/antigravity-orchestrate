#!/bin/sh
# Install the orchestrate pack into a project. Run from the project's root.
#
#   curl -fsSL https://raw.githubusercontent.com/404andrewtaylor/antigravity-orchestrate/main/scripts/install.sh | sh
#   curl -fsSL .../install.sh | sh -s -- --codex          # only Codex
#   sh /path/to/antigravity-orchestrate/scripts/install.sh # from a local checkout
#
# Options (default: everything):
#   --codex       Codex: AGENTS.md + .codex/hooks.json
#   --cursor      Cursor: AGENTS.md + skill + .cursor/hooks.json
#   --claude      Claude Code: AGENTS.md + skill + .claude/settings.json
#   --no-hooks    instructions only (AGENTS.md and skills, no stop hook)
#   --update      refresh files this pack owns (stop gate, skills, the
#                 marked section of AGENTS.md); never touches your own files
#   --dir DIR     install into DIR instead of the current directory
#   -h, --help    show this help
#
# It never overwrites a file you wrote. If AGENTS.md exists, the orchestrate
# section is appended between <!-- orchestrate:begin --> / <!-- orchestrate:end -->
# markers. Running it again is safe.
#
# Environment: ORCHESTRATE_REF (branch or tag, default main),
# ORCHESTRATE_BASE_URL (download base, overrides ORCHESTRATE_REF).
#
# MIT License. https://github.com/404andrewtaylor/antigravity-orchestrate

set -eu

REPO=404andrewtaylor/antigravity-orchestrate
BASE=${ORCHESTRATE_BASE_URL:-https://raw.githubusercontent.com/$REPO/${ORCHESTRATE_REF:-main}}
BEGIN_MARK='<!-- orchestrate:begin'
END_MARK='<!-- orchestrate:end -->'
GATE=scripts/orchestrate-stop-gate.sh

want_codex=0 want_cursor=0 want_claude=0 hooks=1 update=0 any=0
DEST=.

usage() {
  cat <<'USAGE'
Install the orchestrate pack into a project (run from the project root).

  curl -fsSL https://raw.githubusercontent.com/404andrewtaylor/antigravity-orchestrate/main/scripts/install.sh | sh -s -- [options]

Options (default: everything):
  --codex       Codex: AGENTS.md + .codex/hooks.json
  --cursor      Cursor: AGENTS.md + skill + .cursor/hooks.json
  --claude      Claude Code: AGENTS.md + skill + .claude/settings.json
  --no-hooks    instructions only (no stop hook)
  --update      refresh files this pack owns; never touches your own files
  --dir DIR     install into DIR instead of the current directory
USAGE
}

while [ $# -gt 0 ]; do
  case "$1" in
    --codex) want_codex=1; any=1 ;;
    --cursor) want_cursor=1; any=1 ;;
    --claude) want_claude=1; any=1 ;;
    --no-hooks) hooks=0 ;;
    --update) update=1 ;;
    --dir) [ $# -ge 2 ] || { echo "--dir needs a path" >&2; exit 2; }; DEST=$2; shift ;;
    --dir=*) DEST=${1#--dir=} ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1 (try --help)" >&2; exit 2 ;;
  esac
  shift
done
if [ "$any" -eq 0 ]; then want_codex=1 want_cursor=1 want_claude=1; fi

DEST=$(CDPATH='' cd -- "$DEST" && pwd) || { echo "No such directory: $DEST" >&2; exit 1; }

# Local checkout or download?
SRC=""
case "$0" in
  */install.sh|install.sh)
    cand=$(CDPATH='' cd -- "$(dirname -- "$0")/.." 2>/dev/null && pwd) || cand=""
    if [ -n "$cand" ] && [ -f "$cand/$GATE" ] && grep -q "$BEGIN_MARK" "$cand/AGENTS.md" 2>/dev/null; then
      SRC=$cand
    fi
    ;;
esac
[ -n "${ORCHESTRATE_BASE_URL:-}" ] && SRC=""

if [ -n "$SRC" ] && [ "$SRC" = "$DEST" ]; then
  echo "Run this from the project you want to set up, not from the pack itself." >&2
  exit 1
fi

if [ -z "$SRC" ] && ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
  echo "Need curl or wget to download the pack." >&2
  exit 1
fi

TMP=$(mktemp -d 2>/dev/null || mktemp -d -t orchestrate)
trap 'rm -rf "$TMP"' EXIT INT TERM

# fetch REL -> prints path of a temp copy of the pack's file REL
fetch() {
  out="$TMP/$(printf '%s' "$1" | tr '/' '_')"
  if [ -n "$SRC" ]; then
    cp "$SRC/$1" "$out"
  elif command -v curl >/dev/null 2>&1; then
    curl -fsSL "$BASE/$1" -o "$out" || { echo "Download failed: $BASE/$1" >&2; exit 1; }
  else
    wget -q -O "$out" "$BASE/$1" || { echo "Download failed: $BASE/$1" >&2; exit 1; }
  fi
  printf '%s\n' "$out"
}

say() { printf '  %-10s %s\n' "$1" "$2"; }
NOTES=""
note() { NOTES="$NOTES
$1"; }

# place REL OWNED: copy pack file REL into the project.
# OWNED=1 means the file belongs to this pack and --update may refresh it.
place() {
  rel=$1 owned=$2
  new=$(fetch "$rel")
  dst="$DEST/$rel"
  if [ ! -e "$dst" ]; then
    mkdir -p "$(dirname -- "$dst")"
    cp "$new" "$dst"
    say added "$rel"
  elif cmp -s "$new" "$dst"; then
    say unchanged "$rel"
  elif [ "$owned" -eq 1 ] && [ "$update" -eq 1 ]; then
    cp "$new" "$dst"
    say updated "$rel"
  elif [ "$owned" -eq 1 ]; then
    say kept "$rel (differs from the latest; rerun with --update to refresh)"
  else
    say kept "$rel (yours, not changed)"
  fi
}

# hook_config REL: add a hook config unless the user already has one.
hook_config() {
  rel=$1
  dst="$DEST/$rel"
  new=$(fetch "$rel")
  if [ ! -e "$dst" ]; then
    mkdir -p "$(dirname -- "$dst")"
    cp "$new" "$dst"
    say added "$rel"
  elif grep -q 'orchestrate-stop-gate' "$dst"; then
    say unchanged "$rel (stop gate already wired)"
  elif [ "$update" -eq 1 ] && grep -q 'sh scripts/stop-gate.sh' "$dst" && [ "$(wc -l < "$dst")" -lt 15 ]; then
    cp "$new" "$dst"
    say updated "$rel (replaced old orchestrate hook)"
  else
    say kept "$rel (exists; merge the stop hook by hand, see below)"
    note "Merge this Stop hook into $rel:
$(cat "$new")
"
  fi
}

agents_md() {
  new=$(fetch AGENTS.md)
  dst="$DEST/AGENTS.md"
  if [ ! -e "$dst" ]; then
    cp "$new" "$dst"
    say added AGENTS.md
  elif grep -q "$BEGIN_MARK" "$dst"; then
    if [ "$update" -eq 1 ]; then
      awk -v b="$BEGIN_MARK" -v e="$END_MARK" -v nf="$new" '
        index($0, b) == 1 { while ((getline l < nf) > 0) print l; skip = 1; next }
        skip && index($0, e) == 1 { skip = 0; next }
        !skip { print }' "$dst" > "$TMP/agents.merged"
      if cmp -s "$TMP/agents.merged" "$dst"; then
        say unchanged "AGENTS.md (orchestrate section)"
      else
        cp "$TMP/agents.merged" "$dst"
        say updated "AGENTS.md (orchestrate section only)"
      fi
    else
      say unchanged "AGENTS.md (already has the orchestrate section)"
    fi
  else
    { printf '\n'; cat "$new"; } >> "$dst"
    say appended "AGENTS.md (orchestrate section added at the end, between markers)"
  fi
}

claude_md() {
  # Claude Code reads CLAUDE.md instead of AGENTS.md when CLAUDE.md exists.
  dst="$DEST/CLAUDE.md"
  [ -e "$dst" ] || return 0
  if grep -q '@AGENTS.md' "$dst"; then
    say unchanged "CLAUDE.md (already imports AGENTS.md)"
  else
    printf '\n<!-- orchestrate:claude-import -->\n@AGENTS.md\n' >> "$dst"
    say appended "CLAUDE.md (@AGENTS.md import, so Claude Code sees the protocol)"
  fi
}

gitignore() {
  dst="$DEST/.gitignore"
  if grep -qx '\.orchestrate/\{0,1\}' "$dst" 2>/dev/null; then
    say unchanged ".gitignore (.orchestrate/ already ignored)"
  else
    if [ -s "$dst" ] && [ "$(tail -c 1 "$dst" | od -An -c | tr -d ' ')" != '\n' ]; then
      printf '\n' >> "$dst"
    fi
    printf '.orchestrate/\n' >> "$dst"
    say added ".orchestrate/ to .gitignore"
  fi
}

if [ -n "$SRC" ]; then
  echo "Installing orchestrate from $SRC into $DEST"
else
  echo "Installing orchestrate from $BASE into $DEST"
fi

agents_md
if [ "$hooks" -eq 1 ]; then
  place "$GATE" 1
  chmod +x "$DEST/$GATE" 2>/dev/null || true
fi
if [ "$want_codex" -eq 1 ] && [ "$hooks" -eq 1 ]; then
  hook_config .codex/hooks.json
fi
if [ "$want_cursor" -eq 1 ]; then
  place .cursor/skills/orchestrate/SKILL.md 1
  if [ "$hooks" -eq 1 ]; then hook_config .cursor/hooks.json; fi
fi
if [ "$want_claude" -eq 1 ]; then
  place .claude/skills/orchestrate/SKILL.md 1
  if [ "$hooks" -eq 1 ]; then hook_config .claude/settings.json; fi
  claude_md
fi
gitignore

if [ -n "$NOTES" ]; then
  printf '%s\n' "$NOTES"
fi

echo
echo "Done. Next:"
if [ "$want_codex" -eq 1 ] && [ "$hooks" -eq 1 ]; then
  echo "  Codex:       open the project in Codex CLI, run /hooks, and trust the orchestrate Stop hook."
fi
if [ "$want_cursor" -eq 1 ]; then
  echo "  Cursor:      start a new chat and type /orchestrate (the stop hook loads automatically)."
fi
if [ "$want_claude" -eq 1 ]; then
  echo "  Claude Code: start a new session; check /hooks if the Stop hook does not show up."
fi
echo "  Then say:    Orchestrator: <model>  Executor: <model>  Task: <task>"
