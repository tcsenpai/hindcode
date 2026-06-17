#!/usr/bin/env bash
# hindcode: opt-in statusline fragment for the hindsight-memory skill.
#
# This is NOT installed automatically. To use it, source this file from your
# own statusline script and call `hindcode_statusline`, then append the output
# wherever you like. Example:
#
#   source "$HOME/.claude/hindcode/statusline-hindsight.sh"
#   hm="$(hindcode_statusline "$cwd")"
#   printf '%s | %s\n' "$your_existing_line" "$hm"
#
# It is shell-only (one fast curl probe, 300ms timeout). No MCP SDK calls.
#
# States it can emit:
#   <bank-name>           active, bank exists (e.g. coding-myrepo)
#   new                   active, in a repo, no .bank yet
#   off | off:repo | --   disabled / not in a repo (intentional, not errors)
#   err:bad-bank          .bank has a non coding- prefixed name
#   err:no-yq             a config file exists but yq is missing
#   err:stale             pending marker >5 min old, skill never fired
#   err:no-mcp            Hindsight MCP server not reachable right now

# hindcode_statusline [cwd]
# Echoes a short status token. Pass the working directory if your statusline
# knows it; otherwise it falls back to $PWD.
hindcode_statusline() {
  local cwd="${1:-$PWD}"
  local hm_status=""

  if [ "${HINDSIGHT_MEMORY:-on}" = "off" ] || [ "${HINDSIGHT_MEMORY:-on}" = "OFF" ]; then
    echo "off"; return
  fi
  if [ ! -f "$HOME/.claude/hindsight-memory.enabled" ]; then
    echo "off"; return
  fi

  local hm_repo_root
  hm_repo_root=$(git -C "$cwd" --no-optional-locks rev-parse --show-toplevel 2>/dev/null)
  if [ -z "$hm_repo_root" ]; then
    echo "--"; return
  fi

  local hm_bank_file="$hm_repo_root/.bank"
  local hm_local_cfg="$hm_repo_root/.hindsight-memory.yaml"
  local hm_global_cfg="$HOME/.claude/.hindsight-memory.yaml"
  local hm_encoded hm_marker hm_mcp_err
  hm_encoded=$(echo "$hm_repo_root" | sed 's|/|-|g')
  hm_marker="/tmp/.claude-hm-pending${hm_encoded}"
  hm_mcp_err="/tmp/.claude-hm-mcp-unavailable${hm_encoded}"

  # Per-repo opt-out (intentional, not an error).
  if [ -f "$hm_bank_file" ] && grep -qE '^[[:space:]]*enabled:[[:space:]]*false[[:space:]]*$' "$hm_bank_file"; then
    echo "off:repo"; return
  fi

  # Resolve bank name if a .bank exists.
  local hm_bank_name=""
  if [ -f "$hm_bank_file" ]; then
    hm_bank_name=$(grep -vE '^[[:space:]]*(#|$)' "$hm_bank_file" | grep -vE '^[[:space:]]*enabled:' | head -1 | tr -d '[:space:]')
  fi

  # MCP availability: live probe, not a marker file. Discover the URL from
  # ~/.claude.json; fall back to the documented default. 300ms timeout. Any
  # HTTP response code means the layer is up; only 000 (timeout / refused)
  # is treated as down.
  local hm_mcp_url hm_mcp_code hm_mcp_down=0
  hm_mcp_url=$(jq -r '
    .mcpServers.hindsight.url
    // (.projects // {} | to_entries[].value.mcpServers.hindsight.url)
    // empty' "$HOME/.claude.json" 2>/dev/null | head -1)
  [ -z "$hm_mcp_url" ] && hm_mcp_url="http://localhost:8888/mcp/"
  hm_mcp_code=$(curl --max-time 0.3 -s -o /dev/null -w '%{http_code}' "$hm_mcp_url" 2>/dev/null)
  [ "${hm_mcp_code:-000}" = "000" ] && hm_mcp_down=1

  # If the server is up, clear any stale in-session unavailability marker.
  if [ "$hm_mcp_down" = "0" ] && [ -f "$hm_mcp_err" ]; then
    rm -f "$hm_mcp_err" 2>/dev/null
  fi

  # Hard error first: bad bank name overrides everything.
  if [ -n "$hm_bank_name" ] && ! echo "$hm_bank_name" | grep -qE '^coding-'; then
    hm_status="err:bad-bank"
  elif [ "$hm_mcp_down" = "1" ]; then
    if [ -n "$hm_bank_name" ]; then hm_status="${hm_bank_name} err:no-mcp"; else hm_status="err:no-mcp"; fi
  elif [ -f "$hm_marker" ]; then
    local hm_marker_age
    hm_marker_age=$(( $(date +%s) - $(stat -f %m "$hm_marker" 2>/dev/null || stat -c %Y "$hm_marker" 2>/dev/null || echo 0) ))
    if [ "$hm_marker_age" -gt 300 ]; then
      if [ -n "$hm_bank_name" ]; then hm_status="${hm_bank_name} err:stale"; else hm_status="new err:stale"; fi
    fi
  fi

  # Healthy state if no error detected above.
  if [ -z "$hm_status" ]; then
    if [ -n "$hm_bank_name" ]; then hm_status="$hm_bank_name"; else hm_status="new"; fi
  fi

  # Soft error: yq missing while a config file exists (config silently ignored).
  if ! echo "$hm_status" | grep -q '^err:' && ! command -v yq >/dev/null 2>&1; then
    if [ -f "$hm_local_cfg" ] || [ -f "$hm_global_cfg" ]; then
      hm_status="${hm_status} err:no-yq"
    fi
  fi

  echo "HM ${hm_status}"
}

# If executed directly (not sourced), print once for the given cwd.
if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
  hindcode_statusline "${1:-$PWD}"
fi
