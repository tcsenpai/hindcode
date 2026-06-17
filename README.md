# hindcode

Persistent, project-scoped memory for your coding agent, backed by the
[Hindsight](https://github.com/vectorize-io/hindsight) MCP memory server.

hindcode packages the `hindsight-memory` skill and an installer so any agent
can get a per-repo memory bank plus a shared cross-project knowledge bank,
with one command. Version 1 targets Claude Code. The skill payload itself is
agent-neutral, so adapters for other agents (pi, opencode) can be added later
(see [docs/AGNOSTIC.md](docs/AGNOSTIC.md)).

## What you get

- A `coding-<repo>` memory bank per git repository, named in `<repo>/.bank`.
- A global `coding-knowledge` bank, always recalled, seeded with editable
  cross-project rules.
- Explicit-only retain. The agent stores memories when you say "remember this",
  run the slash command, or migrate existing notes. No noisy automatic capture.
- A hard scope guard. The skill never touches a bank that is not prefixed with
  `coding-`.
- Kill switches at three levels: an environment variable, a global enable flag,
  and a per-repo opt-out.

Memory operations go through Hindsight's `recall` and `retain`. This replaces
the default markdown auto-memory with a real memory engine (knowledge graph,
reranking, entity resolution) running locally.

## Requirements

- Claude Code.
- `git` and `jq` on PATH. `yq` is optional (without it, config files are ignored
  and built-in defaults are used).
- The Hindsight MCP server reachable at `http://localhost:8888/mcp/`. The
  installer can set this up for you (Docker or a no-Docker embedded option).

## Quick start

Clone and install:

```bash
git clone https://github.com/tcsenpai/hindcode.git
cd hindcode
./install.sh
```

Or remote one-liner (clones to a cache dir, then installs):

```bash
curl -fsSL https://raw.githubusercontent.com/tcsenpai/hindcode/main/bootstrap.sh | bash
```

Preview without changing anything:

```bash
./install.sh --dry-run
```

If the installer reports the Hindsight server is not reachable, start and
register it:

```bash
# Docker backend (needs an LLM API key, e.g. export OPENAI_API_KEY=sk-...)
./scripts/hindsight-server.sh install

# Or no-Docker embedded backend using a local model via ollama
HINDSIGHT_LLM_PROVIDER=ollama HINDSIGHT_LLM_MODEL=llama3.2 \
  ./scripts/hindsight-server.sh start --backend uvx
./scripts/hindsight-server.sh register
```

Restart Claude Code so the hooks and MCP tools load. In any git repo, the skill
activates on session start, creates the bank if needed, and recalls relevant
memory at the start of tasks.

## Usage

Once installed, you mostly do nothing. The skill recalls automatically and
stores only when asked. Manual control is available through the slash command:

```
/hindsight-memory-operations            # bootstrap / status (default)
/hindsight-memory-operations status
/hindsight-memory-operations retain     # store from recent context, with confirmation
/hindsight-memory-operations migrate    # import existing notes into the bank
/hindsight-memory-operations forget X   # find and delete matching memories
/hindsight-memory-operations prune      # flag stale / dead-branch memories
/hindsight-memory-operations disable    # per-repo off
/hindsight-memory-operations enable
```

Or just tell the agent in chat: "remember that we use X", or "what do you
remember about Y".

### Turning it off

- Per repo: `/hindsight-memory-operations disable`, or add `enabled: false` to
  the repo's `.bank` file.
- Globally for a session: `HINDSIGHT_MEMORY=off`.
- Globally and persistently: remove `~/.claude/hindsight-memory.enabled`.

## Configuration

Global defaults live in `~/.claude/.hindsight-memory.yaml`. A repo can override
any key with its own `<repo>/.hindsight-memory.yaml`. Keys cover recall budgets,
branch tagging, pruning, and logging. See `skill/hindsight-memory.yaml.example`
for the full schema. `yq` is needed to read these files; without it the built-in
defaults apply.

## Statusline indicator (optional)

A shell-only statusline fragment is copied to
`~/.claude/hindcode/statusline-hindsight.sh` during install. It is not wired in
automatically. To show the current bank and health, source it from your
statusline script:

```bash
source "$HOME/.claude/hindcode/statusline-hindsight.sh"
hm="$(hindcode_statusline "$cwd")"   # then print "$hm" wherever you like
```

It prints the active bank name, or one of: `new`, `off`, `off:repo`, `--`,
`err:no-mcp`, `err:bad-bank`, `err:stale`, `err:no-yq`.

## What the installer touches

All steps are idempotent and additive. Existing hooks and user config are
preserved. `settings.json` is backed up to `settings.json.hindcode.bak` before
any edit.

| Path | Action |
| --- | --- |
| `~/.claude/skills/hindsight-memory/` | skill files (overwritten, they are ours) |
| `~/.claude/commands/hindsight-memory-operations.md` | slash command |
| `~/.claude/.hindsight-memory.yaml` | default config (skipped if present) |
| `~/.claude/hindsight-memory.enabled` | enable flag |
| `~/.claude/settings.json` | SessionStart and UserPromptSubmit hooks (merged) |
| `~/.claude/hooks/inject-local-context.sh` | activation block (marker-guarded) |
| `~/.claude/hindcode/statusline-hindsight.sh` | optional statusline fragment |

## Uninstall

```bash
./uninstall.sh
```

This removes the skill, slash command, hooks, statusline fragment, and enable
flag. It leaves your memory banks, your config file, your repo `.bank` files,
and the Hindsight server alone. See [docs/UNINSTALL.md](docs/UNINSTALL.md).

## How it relates to Hindsight

[Hindsight](https://github.com/vectorize-io/hindsight) is a separate MIT-licensed
project by Vectorize. hindcode does not bundle it. The `scripts/hindsight-server.sh`
helper only orchestrates the upstream image or package so the skill has a server
to talk to. All memory is stored by Hindsight, not by hindcode.

## License

MIT. See [LICENSE](LICENSE). Hindsight is licensed separately by its authors.
