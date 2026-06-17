# Uninstall

```bash
./uninstall.sh            # remove
./uninstall.sh --dry-run  # preview
```

Override the target with `--claude-dir DIR` or `CLAUDE_DIR`, same as the
installer.

## What it removes

- `~/.claude/skills/hindsight-memory/`
- `~/.claude/commands/hindsight-memory-operations.md`
- `~/.claude/hindcode/statusline-hindsight.sh` (and the `hindcode` dir if empty)
- `~/.claude/hindsight-memory.enabled`
- The hindsight hook entries in `~/.claude/settings.json` (other hooks are kept;
  a backup is written to `settings.json.hindcode.bak`)
- The marker-guarded block in `~/.claude/hooks/inject-local-context.sh`

## What it deliberately keeps

- Your memory banks. They live in the Hindsight server and its database, not in
  hindcode. Uninstalling hindcode does not delete a single memory.
- `~/.claude/.hindsight-memory.yaml`. Your config. Remove by hand if you want it
  gone.
- Per-repo `.bank` files inside your projects.
- The Hindsight MCP server and its registration in `~/.claude.json`.

## Removing the server too

If you also want to stop and forget the Hindsight server:

```bash
./scripts/hindsight-server.sh stop
docker rm hindsight           # remove the container
docker volume rm hindsight-data   # WARNING: deletes all stored memories
```

To unregister the MCP entry, either use `claude mcp remove hindsight`, or edit
`~/.claude.json` and delete the `mcpServers.hindsight` entry (a backup at
`~/.claude.json.hindcode.bak` exists if the helper registered it).

## Removing statusline wiring

If you sourced the statusline fragment from your own statusline script, remove
those two lines by hand. The uninstaller cannot edit a file it never wrote to.
