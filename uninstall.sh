#!/usr/bin/env bash
# hindcode uninstaller (Claude Code target).
#
# Removes the skill, slash command, hooks, and flags that install.sh added.
# Does NOT touch:
#   - your memory banks (they live in the Hindsight server / its database)
#   - the Hindsight MCP server or its registration (use hindsight-server.sh)
#   - your ~/.claude/.hindsight-memory.yaml (your config; remove by hand if wanted)
#   - any .bank files inside your repos
#
# Usage:
#   ./uninstall.sh [--dry-run] [--claude-dir DIR]

set -euo pipefail

DRY_RUN=0
CLAUDE_DIR="${CLAUDE_DIR:-$HOME/.claude}"

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1; shift ;;
    --claude-dir) CLAUDE_DIR="$2"; shift 2 ;;
    -h|--help) grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$REPO_DIR/scripts/lib-merge.sh"

say()  { printf '  %s\n' "$*"; }
step() { printf '\n==> %s\n' "$*"; }
run()  { if [ "$DRY_RUN" = "1" ]; then say "[dry-run] $*"; else eval "$@"; fi; }

step "hindcode uninstall <- $CLAUDE_DIR"
[ "$DRY_RUN" = "1" ] && say "(dry run: no changes will be written)"

step "1. skill + slash command + statusline fragment"
run "rm -rf '$CLAUDE_DIR/skills/hindsight-memory'"
run "rm -f '$CLAUDE_DIR/commands/hindsight-memory-operations.md'"
run "rm -f '$CLAUDE_DIR/hindcode/statusline-hindsight.sh'"
run "rmdir '$CLAUDE_DIR/hindcode' 2>/dev/null || true"

step "2. enable flag"
run "rm -f '$CLAUDE_DIR/hindsight-memory.enabled'"

step "3. settings.json hooks"
if [ "$DRY_RUN" = "1" ]; then
  say "[dry-run] strip hindsight hook entries from settings.json"
else
  hc_settings_remove_hooks "$CLAUDE_DIR/settings.json" && say "hooks removed (backup: settings.json.hindcode.bak)"
fi

step "4. inject-local-context block"
if [ "$DRY_RUN" = "1" ]; then
  say "[dry-run] remove hindcode block from inject-local-context.sh"
else
  hc_remove_marked "$CLAUDE_DIR/hooks/inject-local-context.sh" "# hindcode:start" "# hindcode:end"
  say "context-inject block removed"
fi

step "kept (remove by hand if you want them gone)"
say "config:   $CLAUDE_DIR/.hindsight-memory.yaml"
say "banks:    stored in the Hindsight server, not here"
say "MCP reg:  use '$REPO_DIR/scripts/hindsight-server.sh' to stop/unregister the server"
say ".bank:    per-repo files inside your projects"

printf '\n==> done. Restart Claude Code.\n'
