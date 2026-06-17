#!/usr/bin/env bash
# hindcode installer (Claude Code target).
#
# Installs the hindsight-memory skill into ~/.claude and wires up the hooks.
# Idempotent and additive: re-running is safe, existing config is preserved,
# user files (config yaml, statusline) are never overwritten or auto-edited.
#
# Usage:
#   ./install.sh [--dry-run] [--claude-dir DIR]
#
# Env:
#   CLAUDE_DIR   override the target ~/.claude directory.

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

step "hindcode install -> $CLAUDE_DIR"
[ "$DRY_RUN" = "1" ] && say "(dry run: no changes will be written)"

# --- Dependency check ---------------------------------------------------
MISSING=""
command -v jq  >/dev/null 2>&1 || MISSING="$MISSING jq"
command -v git >/dev/null 2>&1 || MISSING="$MISSING git"
if [ -n "$MISSING" ]; then
  echo "hindcode: missing required tools:$MISSING" >&2
  echo "Install them and re-run. On macOS: brew install$MISSING" >&2
  exit 1
fi
command -v yq >/dev/null 2>&1 || say "note: yq not found. Config files will be ignored (hardcoded defaults used). Install with: brew install yq"

SKILL_DST="$CLAUDE_DIR/skills/hindsight-memory"
CMD_DST="$CLAUDE_DIR/commands"
HOOK_DST="$CLAUDE_DIR/hooks"

# --- Step 1: skill payload ---------------------------------------------
step "1. skill payload -> $SKILL_DST"
run "mkdir -p '$SKILL_DST'"
for f in SKILL.md bootstrap.sh user-prompt-check.sh lib-config.sh README.md hindsight-memory.yaml.example; do
  run "cp '$REPO_DIR/skill/$f' '$SKILL_DST/$f'"
done
run "chmod +x '$SKILL_DST/bootstrap.sh' '$SKILL_DST/user-prompt-check.sh' '$SKILL_DST/lib-config.sh'"
say "installed skill files"

# --- Step 2: slash command ---------------------------------------------
step "2. slash command -> $CMD_DST/hindsight-memory-operations.md"
run "mkdir -p '$CMD_DST'"
run "cp '$REPO_DIR/skill/hindsight-memory-operations.md' '$CMD_DST/hindsight-memory-operations.md'"

# --- Step 3: global config (skip if present) ---------------------------
step "3. global config -> $CLAUDE_DIR/.hindsight-memory.yaml"
if [ -f "$CLAUDE_DIR/.hindsight-memory.yaml" ]; then
  say "exists, leaving your config untouched"
else
  run "cp '$REPO_DIR/config/hindsight-memory.yaml' '$CLAUDE_DIR/.hindsight-memory.yaml'"
  say "installed default config"
fi

# --- Step 4: enable flag -----------------------------------------------
step "4. enable flag -> $CLAUDE_DIR/hindsight-memory.enabled"
run "touch '$CLAUDE_DIR/hindsight-memory.enabled'"

# --- Step 5: settings.json hooks ---------------------------------------
step "5. hooks -> $CLAUDE_DIR/settings.json"
if [ "$DRY_RUN" = "1" ]; then
  say "[dry-run] merge SessionStart + UserPromptSubmit hooks (additive, marker-guarded)"
else
  hc_settings_merge_hooks "$CLAUDE_DIR/settings.json" "$REPO_DIR/adapters/claude-code/settings-hooks.json" \
    && say "hooks merged (backup: settings.json.hindcode.bak)" \
    || { echo "hindcode: hook merge failed" >&2; exit 1; }
fi

# --- Step 6: inject-local-context hook ---------------------------------
step "6. context-inject hook -> $HOOK_DST/inject-local-context.sh"
run "mkdir -p '$HOOK_DST'"
if [ "$DRY_RUN" = "1" ]; then
  say "[dry-run] append hindcode block (marker-guarded) to inject-local-context.sh"
else
  hc_append_marked "$HOOK_DST/inject-local-context.sh" "$REPO_DIR/adapters/claude-code/inject-snippet.sh" "# hindcode:start"
  chmod +x "$HOOK_DST/inject-local-context.sh"
  say "context-inject hook ready"
fi

# --- Step 7: Hindsight MCP server check --------------------------------
step "7. Hindsight MCP server"
MCP_URL=$(jq -r '.mcpServers.hindsight.url // (.projects // {} | to_entries[].value.mcpServers.hindsight.url) // empty' "$HOME/.claude.json" 2>/dev/null | head -1)
[ -z "$MCP_URL" ] && MCP_URL="http://localhost:8888/mcp/"
CODE=$(curl --max-time 1 -s -o /dev/null -w '%{http_code}' "$MCP_URL" 2>/dev/null || echo 000)
if [ "$CODE" != "000" ]; then
  say "reachable at $MCP_URL (HTTP $CODE). Good."
else
  say "NOT reachable at $MCP_URL."
  say "The skill needs the Hindsight MCP server (vectorize-io/hindsight) running."
  say "Run the helper to start it and register it with Claude Code:"
  say "    $REPO_DIR/scripts/hindsight-server.sh install"
  say "(requires Docker. See docs/INSTALL.md for manual setup.)"
fi

# --- Step 8: optional statusline ---------------------------------------
step "8. statusline (optional)"
HC_HOME="$CLAUDE_DIR/hindcode"
run "mkdir -p '$HC_HOME'"
run "cp '$REPO_DIR/adapters/claude-code/statusline-hindsight.sh' '$HC_HOME/statusline-hindsight.sh'"
say "A statusline indicator is available but NOT wired into your statusline automatically."
say "Fragment copied to: $HC_HOME/statusline-hindsight.sh"
say "To use it, add these two lines to your statusline script:"
say "    source \"\$HOME/.claude/hindcode/statusline-hindsight.sh\""
say "    hm=\"\$(hindcode_statusline \"\$cwd\")\"   # then print \$hm wherever you like"

printf '\n==> done. Restart Claude Code so the hooks and MCP tools load.\n'
[ "$DRY_RUN" = "1" ] && printf '    (this was a dry run, nothing changed)\n'
