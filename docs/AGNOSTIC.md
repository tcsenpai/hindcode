# Agent-agnostic design

hindcode is structured so the memory skill itself stays agent-neutral, and only
a thin adapter layer is specific to a given agent. Version 1 ships a Claude Code
adapter. This document explains what an adapter has to provide so the same skill
can run on pi, opencode, or any other MCP-capable coding agent.

## The agent-neutral core

Everything under `skill/` is the portable payload:

- `SKILL.md` is plain markdown: instructions the agent reads and follows.
- `bootstrap.sh`, `user-prompt-check.sh`, `lib-config.sh` are POSIX-ish shell
  with no Claude-specific assumptions beyond a couple of `/tmp` marker paths and
  the `~/.claude` location, both easy to parameterize.
- `hindsight-memory.yaml.example` and `config/hindsight-memory.yaml` are config.
- `hindsight-memory-operations.md` is the manual command body.

The core talks to memory exclusively through Hindsight MCP tool names
(`mcp__hindsight__recall`, `mcp__hindsight__retain`, etc). Any agent that can
connect to the same MCP server sees the same tools.

## What an adapter must provide

An adapter for agent X needs to map four things from the Claude Code adapter
(`adapters/claude-code/`) onto X's equivalents:

1. Skill or instruction injection.
   Claude Code reads `SKILL.md` from `~/.claude/skills/`. X needs its own way to
   surface those instructions to the model (a system prompt include, a rules
   file, a plugin manifest, whatever X supports).

2. Session-start hook.
   Claude Code runs `bootstrap.sh` on `SessionStart`. X needs a startup hook (or
   equivalent lifecycle event) that runs the same script to decide activation
   and write the pending marker.

3. Prompt-submit fallback hook.
   Claude Code runs `user-prompt-check.sh` on `UserPromptSubmit` as a safety net.
   X needs a per-turn or pre-turn hook to run the same script. If X has no such
   hook, the session-start injection alone is usually enough; the fallback just
   improves reliability.

4. MCP connection.
   X must be configured to connect to the Hindsight MCP server at
   `http://localhost:8888/mcp/` (multi-bank mode). `scripts/hindsight-server.sh`
   already starts and registers the server; X-specific registration is the only
   delta.

## What stays the same across agents

- The Hindsight server and its banks.
- The bank naming scheme (`coding-<repo>`, `coding-knowledge`).
- The `.bank` file format and per-repo opt-out.
- The config files and resolution order.
- The scope guard and kill switches.

## Porting checklist

To add `adapters/<agent>/`:

- [ ] Translate `SKILL.md` into the agent's instruction format (or reference it).
- [ ] Provide the startup hook wiring that runs `bootstrap.sh`.
- [ ] Provide the prompt hook wiring that runs `user-prompt-check.sh` (optional).
- [ ] Provide MCP registration for the agent.
- [ ] Parameterize the `~/.claude` paths in the shell scripts if the agent uses
      a different config home (introduce a `HINDCODE_AGENT_HOME` variable rather
      than hardcoding).
- [ ] Extend `install.sh` with a `--target <agent>` switch that selects the
      adapter.

## Current status

- `claude-code`: shipped.
- `pi`: not built. The `pi` CLI supports MCP and non-interactive runs; the open
  question is its session-lifecycle hook surface.
- `opencode`: not built. Has plugin and MCP support; needs an instruction-include
  mechanism mapped to `SKILL.md`.

Contributions of new adapters are welcome. Keep the core untouched and add only
under `adapters/<agent>/` plus an installer target.
