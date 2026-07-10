# Cursor Cloud Agents API Reference

Verified by live inspection (July 2026). Base URL: `https://api.cursor.com`
(set `CURSOR_CLOUD_API_BASE` to override).

Auth: `Authorization: Bearer <CURSOR_API_KEY>` header on all requests.

## Create Agent

`POST /v1/agents`

### Request body

```json
{
  "prompt": {
    "text": "Add input validation to the login form"
  },
  "model": {
    "id": "composer-2.5",
    "params": [
      {"id": "fast", "value": "true"}
    ]
  },
  "repos": [
    {
      "url": "github.com/org/repo",
      "startingRef": "main"
    }
  ],
  "autoCreatePR": true,
  "mode": "agent",
  "env": {
    "type": "machine",
    "name": "beast-fleet"
  },
  "envVars": {
    "MY_KEY": "my_value"
  }
}
```

### Fields

| Field | Required | Description |
|---|---|---|
| `prompt.text` | Yes | Task prompt |
| `model.id` | Yes | Model identifier (e.g. `composer-2.5`) |
| `model.params` | No | Array of `{id, value}` param overrides |
| `repos` | Yes | Array of repo objects |
| `repos[].url` | Yes | GitHub repo URL (without `https://`) |
| `repos[].startingRef` | Yes | Branch/ref to start from |
| `autoCreatePR` | No | Boolean — auto-create PR when done |
| `mode` | No | `agent` (default) |
| `env` | Yes | Execution environment (see below) |
| `envVars` | No | Key-value env vars for the agent run |

### `env` types

| Type | Body | Meaning |
|---|---|---|
| Self-hosted worker | `{"type": "machine", "name": "<worker-name>"}` | Targets a specific registered worker |
| Cursor managed cloud | `{"type": "cloud"}` | Cursor handles infra |
| Pool assignment | `{"type": "pool"}` | Assigns to a pool of workers |

### Response

```json
{
  "agent": {
    "id": "agt_abc123",
    "url": "https://cursor.com/agents/agt_abc123"
  },
  "run": {
    "id": "run_xyz789"
  }
}
```

Store `agent.id` (agentId) and `run.id` (runId) — needed for poll/result.

## List Agents

`GET /v1/agents`

### Response

```json
{
  "items": [
    {
      "id": "agt_abc123",
      "name": "Fix login validation",
      "status": "ACTIVE",
      "env": {"type": "cloud"},
      "repos": [{"url": "github.com/org/repo", "startingRef": "main"}],
      "url": "https://cursor.com/agents/agt_abc123",
      "latestRunId": "run_xyz789",
      "createdAt": "2026-07-10T12:00:00Z",
      "updatedAt": "2026-07-10T12:05:00Z",
      "autoCreatePR": true
    }
  ],
  "nextCursor": "cursor_string_for_pagination"
}
```

Agent status values: `ACTIVE`, `ARCHIVED`.

Paginate with `?cursor=<nextCursor>` if `nextCursor` is present.

## Get Agent

`GET /v1/agents/{agentId}`

Returns a single agent object (same fields as items[] above).

## Trigger Run

`POST /v1/agents/{agentId}/runs`

### Request body

```json
{
  "prompt": {"text": "Now also add rate limiting to the login endpoint"}
}
```

### Response

```json
{
  "run": {
    "id": "run_def456",
    "agentId": "agt_abc123",
    "status": "CREATING",
    "createdAt": "2026-07-10T13:00:00Z",
    "updatedAt": "2026-07-10T13:00:00Z"
  }
}
```

## Get Run Status

`GET /v1/agents/{agentId}/runs/{runId}`

### Response

```json
{
  "id": "run_xyz789",
  "agentId": "agt_abc123",
  "status": "FINISHED",
  "createdAt": "2026-07-10T12:00:00Z",
  "updatedAt": "2026-07-10T12:45:00Z",
  "durationMs": 2700000,
  "result": "Successfully added input validation to src/auth/login.ts and updated tests.",
  "git": {
    "branches": [
      {
        "repoUrl": "github.com/org/repo",
        "branch": "cursor/fix-login-validation",
        "prUrl": "https://github.com/org/repo/pull/42"
      }
    ]
  }
}
```

### Run status values

| Status | Mapped (helper script) | Meaning |
|---|---|---|
| `CREATING` | `running` | Run is being provisioned |
| `RUNNING` | `running` | Agent is executing the task |
| `FINISHED` | `done` | Run completed successfully |
| `ERROR` | `error` | Run failed with an error |
| `CANCELLED` | `error` | Run was cancelled |
| `EXPIRED` | `error` | Run expired (timed out on Cursor side) |

Terminal states: `FINISHED`, `ERROR`, `CANCELLED`, `EXPIRED`.

### Key result fields

| Field | Location | Description |
|---|---|---|
| `status` | top-level | Current run status |
| `result` | top-level | Result text / summary from the agent |
| `durationMs` | top-level | Total run duration in milliseconds |
| `git.branches[].repoUrl` | nested | Repo URL for the run |
| `git.branches[].branch` | nested | Branch created by the agent |
| `git.branches[].prUrl` | nested | Pull request URL (if `autoCreatePR` was true) |

## Polling Pattern

```
submit → get agentId + runId
loop:
  GET /v1/agents/{agentId}/runs/{runId}
  if status is terminal: break
  sleep CURSOR_POLL_INTERVAL (default 30s)
  if elapsed >= CURSOR_TIMEOUT (default 2700s): timeout
```

The helper script `scripts/cursor-dispatch.sh` implements this in the `poll` subcommand.

## Worker Subcommand (for reference)

The `cursor-agent worker` subcommand registers a self-hosted worker:

```
cursor-agent worker start \
  --worker-dir /path/to/workspace \
  --name my-worker-name \
  --data-dir /path/to/data
```

Worker options:
- `--auth-token-file` — Worker auth token file
- `--worker-dir` — Workspace root to expose (repeatable; first = assignment identity)
- `--management-addr` — Listen for HTTP: GET /healthz, /readyz, /metrics
- `--label key=value` — Add labels (repeatable)
- `--labels-file` — JSON/TOML labels file (env: `CURSOR_WORKER_LABELS_FILE`)
- `--idle-release-timeout` — Idle release timeout seconds (env: `CURSOR_WORKER_IDLE_RELEASE_TIMEOUT`)
- `--pool` — Register for pool assignment
- `--pool-name` — Pool label (requires `--pool`)
- `--name` — Display name (env: `CURSOR_WORKER_NAME`)
- `--data-dir` — Base dir for logs/artifacts (env: `CURSOR_DATA_DIR`)
- `--debug` — Print worker debug diagnostics
- `start --verbose` — Start with verbose logging
- `debug` — Run preflight diagnostics

## cursor-agent CLI (main agent) flags

```
Usage: agent [options] [command] [prompt...]

Options:
  -v, --version                Output the version number
  --api-key <key>              API key (can also use CURSOR_API_KEY env var)
  -H, --header <header>        Add custom header (format: 'Name: Value')
  -p, --print                  Print responses to console (non-interactive)
  --output-format <format>     Output format (only with --print): text | json | stream-json
  --stream-partial-output      Stream partial output as text deltas
  --mode <mode>                plan: read-only/planning. ask: Q&A style (read-only)
  --plan                       Start in plan mode (shorthand for --mode=plan)
  --resume [chatId]            Select a session to resume
  --continue                   Continue previous session
  --model <model>              Model to use (e.g., gpt-5, sonnet-4-thinking)
  --list-models                List available models and exit
  -f, --force                  Force allow commands unless explicitly denied
  --yolo                       Alias for --force (Run Everything)
  --auto-review                Smart Auto: server classifier auto-runs safe tool calls
  --sandbox <mode>             Explicitly enable/disable sandbox (choices: "enabled", "disabled")
  --approve-mcps               Automatically approve all MCP servers
  --trust                      Trust the current workspace without prompting
  --workspace <path-or-name>   Workspace directory or saved workspace name
  --add-dir <path>             Add additional workspace root directory (repeatable)
  --plugin-dir <path>          Load local plugin directory (repeatable)
  -w, --worktree [name]        Start in isolated git worktree
  --worktree-base <branch>     Branch/ref to base worktree on
  --skip-worktree-setup        Skip worktree setup scripts
```

**Note:** `--data-dir` is NOT in the main agent `--help` output. It IS on the `worker`
subcommand. For data isolation on local runs, use the `CURSOR_DATA_DIR` env var rather
than passing `--data-dir` to the main agent command.