#!/usr/bin/env bash
# hindcode: helper to run and register the Hindsight MCP server.
#
# Hindsight (https://github.com/vectorize-io/hindsight) is a separate, MIT
# licensed project. hindcode does not bundle it; this script only orchestrates
# the upstream image / package so the skill has a server to talk to.
#
# Two backends:
#   docker  (default)  ghcr.io/vectorize-io/hindsight:latest, needs an LLM API key
#   uvx                embedded local server via `uvx --from hindsight-api`,
#                      works with ollama/lmstudio so no cloud key is needed
#
# Subcommands:
#   start [--backend docker|uvx]   start the server
#   stop                           stop the docker container (uvx: Ctrl-C the process)
#   status                         probe the MCP endpoint
#   register                       add the MCP server to Claude Code
#   install [--backend ...]        start + wait-healthy + register
#
# Env:
#   HINDSIGHT_URL          default http://localhost:8888/mcp/
#   OPENAI_API_KEY         used by the docker backend (or set *_LLM_* below)
#   HINDSIGHT_LLM_PROVIDER openai|anthropic|gemini|groq|ollama|lmstudio|minimax
#   HINDSIGHT_LLM_MODEL    model name for the chosen provider

set -euo pipefail

URL="${HINDSIGHT_URL:-http://localhost:8888/mcp/}"
IMAGE="ghcr.io/vectorize-io/hindsight:latest"
CONTAINER="hindsight"
BACKEND="docker"

say()  { printf '  %s\n' "$*"; }
step() { printf '\n==> %s\n' "$*"; }
die()  { echo "hindcode: $*" >&2; exit 1; }

probe() {
  local code
  code=$(curl --max-time 2 -s -o /dev/null -w '%{http_code}' "$URL" 2>/dev/null || echo 000)
  [ "$code" != "000" ]
}

parse_backend() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --backend) BACKEND="$2"; shift 2 ;;
      *) shift ;;
    esac
  done
}

cmd_start() {
  parse_backend "$@"
  if probe; then say "already reachable at $URL"; return 0; fi

  if [ "$BACKEND" = "docker" ]; then
    command -v docker >/dev/null 2>&1 || die "docker not found. Install Docker or use --backend uvx."
    local key="${OPENAI_API_KEY:-}"
    local provider="${HINDSIGHT_LLM_PROVIDER:-openai}"
    local model="${HINDSIGHT_LLM_MODEL:-}"
    if [ "$provider" = "openai" ] && [ -z "$key" ]; then
      die "OPENAI_API_KEY not set. Export it, or pick another provider via HINDSIGHT_LLM_PROVIDER (e.g. ollama) and use --backend uvx."
    fi
    step "starting Hindsight (docker, image $IMAGE)"
    # Reuse an existing container if present, else create one.
    if docker ps -a --format '{{.Names}}' | grep -qx "$CONTAINER"; then
      docker start "$CONTAINER" >/dev/null
      say "started existing container '$CONTAINER'"
    else
      local env_args=(-e "HINDSIGHT_API_LLM_PROVIDER=$provider")
      [ -n "$key" ]   && env_args+=(-e "HINDSIGHT_API_LLM_API_KEY=$key")
      [ -n "$model" ] && env_args+=(-e "HINDSIGHT_API_LLM_MODEL=$model")
      docker run -d --pull always --name "$CONTAINER" --restart unless-stopped \
        -p 8888:8888 -p 9999:9999 \
        "${env_args[@]}" \
        -v hindsight-data:/home/hindsight/.pg0 \
        "$IMAGE" >/dev/null
      say "created container '$CONTAINER' (API :8888, UI :9999)"
    fi
  elif [ "$BACKEND" = "uvx" ]; then
    command -v uvx >/dev/null 2>&1 || die "uvx not found. Install uv (https://docs.astral.sh/uv/) or use --backend docker."
    local provider="${HINDSIGHT_LLM_PROVIDER:-ollama}"
    local model="${HINDSIGHT_LLM_MODEL:-llama3.2}"
    step "starting Hindsight (uvx embedded, provider=$provider model=$model)"
    say "this runs in the foreground; leave it running in its own terminal."
    say "data persists in ~/.pg0/hindsight-mcp/"
    HINDSIGHT_API_LLM_PROVIDER="$provider" HINDSIGHT_API_LLM_MODEL="$model" \
      uvx --from hindsight-api hindsight-local-mcp
    return 0
  else
    die "unknown backend: $BACKEND (use docker or uvx)"
  fi

  # Wait for health (docker path).
  step "waiting for $URL"
  local i
  for i in $(seq 1 60); do
    if probe; then say "up after ${i}s"; return 0; fi
    sleep 1
  done
  die "server did not become reachable within 60s. Check: docker logs $CONTAINER"
}

cmd_stop() {
  command -v docker >/dev/null 2>&1 || die "docker not found (uvx backend: just stop its process)."
  if docker ps --format '{{.Names}}' | grep -qx "$CONTAINER"; then
    docker stop "$CONTAINER" >/dev/null && say "stopped '$CONTAINER'"
  else
    say "no running '$CONTAINER' container."
  fi
}

cmd_status() {
  if probe; then say "reachable at $URL"; else say "NOT reachable at $URL"; fi
  if command -v docker >/dev/null 2>&1; then
    docker ps -a --filter "name=^${CONTAINER}$" --format '  container: {{.Names}} ({{.Status}})' 2>/dev/null || true
  fi
}

cmd_register() {
  if command -v claude >/dev/null 2>&1; then
    step "registering MCP with Claude Code CLI"
    if claude mcp add --transport http hindsight "$URL" 2>/dev/null; then
      say "registered via 'claude mcp add'"
      return 0
    fi
    say "'claude mcp add' did not succeed (maybe already registered); falling back to ~/.claude.json edit"
  fi
  # Fallback: edit ~/.claude.json directly with jq.
  command -v jq >/dev/null 2>&1 || die "jq required to edit ~/.claude.json"
  local cfg="$HOME/.claude.json"
  [ -f "$cfg" ] || echo '{}' > "$cfg"
  jq empty "$cfg" >/dev/null 2>&1 || die "$cfg is not valid JSON"
  cp "$cfg" "${cfg}.hindcode.bak"
  jq --arg url "$URL" '
    .mcpServers = (.mcpServers // {})
    | .mcpServers.hindsight = { "type": "http", "url": $url }
  ' "$cfg" > "${cfg}.tmp" && mv "${cfg}.tmp" "$cfg"
  say "registered hindsight -> $URL in $cfg (backup: ${cfg}.hindcode.bak)"
}

cmd_install() {
  cmd_start "$@"
  cmd_register
  printf '\n==> Hindsight ready. Restart Claude Code so the MCP tools load.\n'
}

SUB="${1:-status}"; shift || true
case "$SUB" in
  start)    cmd_start "$@" ;;
  stop)     cmd_stop ;;
  status)   cmd_status ;;
  register) cmd_register ;;
  install)  cmd_install "$@" ;;
  -h|--help) grep '^#' "$0" | sed 's/^# \{0,1\}//' ;;
  *) die "unknown subcommand: $SUB (start|stop|status|register|install)" ;;
esac
