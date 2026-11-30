#!/bin/sh
# Copy the orchestrate pack into the current repo (run from that repo's root).
# Usage: sh /path/to/antigravity-orchestrate/scripts/install.sh
#    or: gh api repos/404andrewtaylor/antigravity-orchestrate/tarball | tar xz ... (see README)
set -eu
SRC="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$(pwd)"
if [ "$SRC" = "$DEST" ]; then echo "Run this from the target repo, not the pack itself." >&2; exit 1; fi
copy() {
  if [ -e "$DEST/$1" ]; then echo "skip (exists): $1"; else mkdir -p "$(dirname "$DEST/$1")"; cp "$SRC/$1" "$DEST/$1"; echo "added: $1"; fi
}
copy AGENTS.md
copy .cursor/skills/orchestrate/SKILL.md
copy .codex/hooks.json
copy scripts/stop-gate.sh
chmod +x "$DEST/scripts/stop-gate.sh"
grep -qx '.orchestrate/' "$DEST/.gitignore" 2>/dev/null || { echo '.orchestrate/' >> "$DEST/.gitignore"; echo "added: .orchestrate/ to .gitignore"; }
echo "Done. In Codex CLI, run /hooks and trust the Stop hook."
