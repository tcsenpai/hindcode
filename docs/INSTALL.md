# Install (detailed)

## Prerequisites

- Claude Code.
- `git` and `jq` on PATH.
- Optional `yq` (`brew install yq`) to read YAML config files. Without it the
  skill uses hardcoded defaults.
- For the memory server: either Docker, or `uv`/`uvx` for the embedded backend.

## Step by step

### 1. Get hindcode

```bash
git clone https://github.com/tcsenpai/hindcode.git
cd hindcode
```

### 2. Run the installer

```bash
./install.sh            # real install
./install.sh --dry-run  # preview only
```

Target directory defaults to `~/.claude`. Override with `--claude-dir DIR` or
the `CLAUDE_DIR` env var (useful for testing).

The installer is idempotent. Re-running it is safe and will not duplicate hooks
or overwrite your config file.

### 3. Start the Hindsight MCP server

The skill is inactive unless the Hindsight MCP server is reachable. Two backends:

#### Docker (recommended for a persistent background server)

Needs an LLM API key for fact extraction. OpenAI is the default provider:

```bash
export OPENAI_API_KEY=sk-...
./scripts/hindsight-server.sh install
```

To use a different provider:

```bash
export HINDSIGHT_LLM_PROVIDER=anthropic    # openai|anthropic|gemini|groq|ollama|lmstudio|minimax
export HINDSIGHT_LLM_MODEL=claude-sonnet-4-6
export OPENAI_API_KEY=...                   # the env var name stays OPENAI_API_KEY for the API key
./scripts/hindsight-server.sh install
```

This runs `ghcr.io/vectorize-io/hindsight:latest`, exposing the API on port
8888 and a UI on port 9999, with data in a `hindsight-data` Docker volume.

Manage it:

```bash
./scripts/hindsight-server.sh status
./scripts/hindsight-server.sh stop
./scripts/hindsight-server.sh start
```

#### Embedded (no Docker)

Runs the full server in the foreground with an embedded PostgreSQL. Works with a
local model so no cloud key is required:

```bash
HINDSIGHT_LLM_PROVIDER=ollama HINDSIGHT_LLM_MODEL=llama3.2 \
  ./scripts/hindsight-server.sh start --backend uvx
```

Leave it running in its own terminal. Data persists in `~/.pg0/hindsight-mcp/`.
Register it once it is up:

```bash
./scripts/hindsight-server.sh register
```

### 4. Register the MCP server (if not already done)

`hindsight-server.sh install` registers automatically. To do it by hand, the
helper uses the official CLI when available:

```bash
claude mcp add --transport http hindsight http://localhost:8888/mcp/
```

Otherwise it writes the entry into `~/.claude.json` under `mcpServers.hindsight`,
backing up to `~/.claude.json.hindcode.bak` first.

### 5. Restart Claude Code

Hooks load on session start and the `mcp__hindsight__*` tools appear after the
MCP server is registered and reachable.

## Verifying

- `./scripts/hindsight-server.sh status` should say reachable.
- In a git repo, a new session should create a `.bank` file on first activation.
- The slash command `/hindsight-memory-operations status` reports bank state.

## Troubleshooting

- `err:no-mcp` in the statusline or no memory tools: the server is not reachable.
  Check `./scripts/hindsight-server.sh status` and `docker logs hindsight`.
- `err:no-yq`: install `yq`, or ignore it and accept default config.
- `err:bad-bank`: a `.bank` file has a name not prefixed with `coding-`. Fix the
  file by hand; the skill refuses to auto-rewrite it.
- Memory just stored is not recalled immediately: indexing happens in the
  background and takes a few seconds.
