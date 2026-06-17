# hindcode — plan

Public, agnostic packaging of the `hindsight-memory` skill so anyone can install
persistent agent memory (backed by the Hindsight MCP server) into their coding
agent. **v1 = Claude Code only.** Architecture leaves room for `pi` / `opencode`
adapters later.

## What it is

The skill turns the [Hindsight](https://github.com/vectorize-io/hindsight) MCP
memory server into a per-repo + global "auto memory" for a coding agent:

- `coding-<repo>` bank per git repo (name recorded in `<repo>/.bank`)
- `coding-knowledge` global bank, always recalled, seeded with cross-project rules
- explicit-only retain (no heuristic auto-retain)
- hard scope guard: never touches a bank not prefixed `coding-`
- kill switches: env var, global enable flag, per-repo `.bank` opt-out

It depends on the Hindsight MCP server running locally (Docker, `localhost:8888`).

## Decisions (locked)

1. **Statusline** → ship as opt-in snippet (`adapters/claude-code/statusline-hindsight.sh`),
   documented. Do NOT auto-edit the user's statusline.
2. **MCP server** → `check + instruct + helper`. `install.sh` probes `localhost:8888`;
   a `scripts/hindsight-server.sh` helper runs the Docker stack and registers the
   `hindsight` MCP entry in `~/.claude.json`. Never silently pulls/runs without consent.
3. **Seed rules** → keep the 16 default `coding-knowledge` rules, clearly marked
   "edit for your stack" (some are opinionated: bun/uv/ethers-v6).
4. **Repo** → `tcsenpai/hindcode`, public.
5. **Payload delivery** → BOTH: (a) repo-relative copy is primary (`git clone && ./install.sh`,
   offline-capable); (b) a `bootstrap.sh` remote one-liner (`curl -fsSL .../bootstrap.sh | bash`)
   that clones the repo to a temp/cache dir then runs `install.sh`.

## Repo layout

```
hindcode/
├── README.md                         # what/why/quickstart/uninstall
├── LICENSE                           # MIT
├── bootstrap.sh                      # remote one-liner: clone repo to cache, run install.sh
├── install.sh                        # idempotent installer (Claude Code target)
├── uninstall.sh                      # reverse it, leave banks + MCP alone
├── VERSION
├── skill/                            # the portable skill payload (verbatim source of truth)
│   ├── SKILL.md
│   ├── bootstrap.sh
│   ├── user-prompt-check.sh
│   ├── lib-config.sh
│   ├── hindsight-memory.yaml.example
│   ├── hindsight-memory-operations.md   # slash command body
│   └── README.md                     # skill-internal readme
├── config/
│   └── hindsight-memory.yaml         # default global config (installed if absent)
├── scripts/
│   ├── hindsight-server.sh           # start/stop/status Hindsight Docker + register MCP
│   └── lib-merge.sh                  # idempotent settings.json + hook merge helpers
├── adapters/
│   └── claude-code/
│       ├── inject-snippet.sh         # the hindsight block for inject-local-context.sh
│       ├── statusline-hindsight.sh   # opt-in statusline fragment
│       └── settings-hooks.json       # the SessionStart/UserPromptSubmit hook entries
└── docs/
    ├── INSTALL.md                    # detailed install + MCP setup
    ├── AGNOSTIC.md                   # how to port to pi/opencode (design notes)
    └── UNINSTALL.md
```

## Install targets (Claude Code)

`install.sh` performs, all idempotent + additive:

| Step | Action | Idempotency guard |
|---|---|---|
| 1 | copy `skill/` → `~/.claude/skills/hindsight-memory/` | overwrite skill files (they're ours) |
| 2 | copy slash cmd → `~/.claude/commands/hindsight-memory-operations.md` | overwrite (ours) |
| 3 | install `config/hindsight-memory.yaml` → `~/.claude/.hindsight-memory.yaml` | skip if exists (user config) |
| 4 | `touch ~/.claude/hindsight-memory.enabled` | idempotent |
| 5 | merge SessionStart + UserPromptSubmit hooks into `~/.claude/settings.json` | marker-guarded jq merge; skip if present |
| 6 | append hindsight block to `~/.claude/hooks/inject-local-context.sh` | `<!-- hindcode:start -->`-style marker; create file if absent |
| 7 | MCP check: probe `localhost:8888`; if down, print helper instructions | no auto-run |
| 8 | print "enable statusline (optional)" instructions | manual |

Notes:
- Need a `jq` dependency for the settings.json merge. Check + instruct if missing.
- The inject hook (`inject-local-context.sh`) is shared with other tools in my setup;
  on a fresh machine it won't exist → installer creates a minimal one with just the
  hindsight block, marker-guarded so re-runs/other tools can coexist.
- `settings.json` hooks: the source paths use `$HOME/.claude/skills/hindsight-memory/...`
  exactly as the live config does — portable across machines.

## Hooks to register (settings.json)

```json
{
  "hooks": {
    "SessionStart": [
      { "matcher": "startup|resume|clear",
        "hooks": [
          { "type": "command", "command": "$HOME/.claude/skills/hindsight-memory/bootstrap.sh" },
          { "type": "command", "command": "$HOME/.claude/hooks/inject-local-context.sh startup" }
        ] } ],
    "UserPromptSubmit": [
      { "hooks": [
          { "type": "command", "command": "$HOME/.claude/skills/hindsight-memory/user-prompt-check.sh" }
        ] } ]
  }
}
```

Merge logic must APPEND these into existing arrays without dropping the user's
other hooks. Guard by checking if a command string already contains
`hindsight-memory/bootstrap.sh` etc.

## hindsight-server.sh (the MCP helper)

Subcommands:
- `start`   → `docker run` the Hindsight stack (pinned image/compose from upstream), detach
- `stop`    → stop the container
- `status`  → probe `localhost:8888`, report up/down
- `register`→ write `mcpServers.hindsight = {type:http, url:"http://localhost:8888/mcp/"}`
              into `~/.claude.json` (jq, idempotent)
- `install` → `start` + `register` + wait-for-healthy

Upstream run command (from vectorize-io/hindsight docs) — confirm exact image/tag at
build time; placeholder:
```
docker run -d --name hindsight -p 8888:8888 vectorizeio/hindsight:latest   # VERIFY tag
```
If exact invocation is uncertain, helper prints the upstream guide URL and the
known-good `docker run`/compose snippet rather than guessing.

## Agnostic design (docs/AGNOSTIC.md)

The skill core is just:
- a SKILL.md (markdown instructions) + 3 shell hooks + 1 config lib + 1 yaml
- it speaks to the agent via `mcp__hindsight__*` tool names

Porting to another agent = providing that agent's equivalent of:
1. a "skill"/instruction-injection mechanism (SKILL.md → their format)
2. SessionStart-equivalent + UserPromptSubmit-equivalent hooks
3. the same Hindsight MCP connection

v1 ships only the `adapters/claude-code/` adapter. `pi` / `opencode` adapters are
stubs documented as TODO. The `skill/` payload stays agent-neutral; only `adapters/`
and `install.sh`'s target resolution are CC-specific.

## Out of scope (v1)

- pi / opencode actual adapters (documented, not built)
- statusline auto-edit
- bundling the Hindsight server image (external project, MIT, we just orchestrate it)
- mycelium synergy is preserved in SKILL.md but not a hindcode dependency

## Open questions / risks

- Exact Hindsight Docker image tag + run flags → verify against upstream at build.
- `settings.json` merge must not corrupt a complex existing config → use jq, back up
  to `settings.json.hindcode.bak` before writing.
- License: skill text is mine; Hindsight is MIT (separate). hindcode = MIT.

## Todo

### Phase 1: skeleton + payload
- [x] `git init`, MIT LICENSE, VERSION, .gitignore
- [x] copy live skill files -> `skill/` (verbatim), slash cmd, config yaml
- [x] audit machine-specific paths (only illustrative examples remain, OK)

### Phase 2: adapters + installer
- [x] `adapters/claude-code/settings-hooks.json` + `inject-snippet.sh` + `statusline-hindsight.sh`
- [x] `scripts/lib-merge.sh` (jq merge + marker append helpers)
- [x] `install.sh` (8 steps, idempotent, --dry-run)
- [x] `uninstall.sh`
- [x] `bootstrap.sh` remote one-liner

### Phase 3: MCP helper
- [x] `scripts/hindsight-server.sh` (start/stop/status/register/install)
- [x] verify upstream docker invocation (ghcr.io/vectorize-io/hindsight + uvx embedded)

### Phase 4: docs + publish
- [x] README.md (no em dashes, no emoji), docs/INSTALL.md, docs/AGNOSTIC.md, docs/UNINSTALL.md
- [x] test install on a scratch dir: dry-run + real merge + idempotency + uninstall round-trip all pass
- [ ] `gh repo create tcsenpai/hindcode --public --source . --push`
