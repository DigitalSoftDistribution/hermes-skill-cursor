---
name: cursor
description: "Use when delegating coding tasks to Cursor (the AI code editor) via its CLI or Cloud Agents API. Supports three modes: local headless CLI, self-hosted worker cloud agents, and Cursor managed cloud agents. Replaces the opencode-bridge cursor tools with a native skill."
version: 1.0.0
author: Hermes Agent
license: Apache-2.0
platforms: [linux, macos]
metadata:
  hermes:
    tags: [Coding-Agent, Cursor, Autonomous, Cloud-Agents, CLI]
    related_skills: [opencode, claude-code, codex, coding-agent-dispatch]
---

# Cursor (CLI + Cloud Agents)

## Overview

Cursor is an AI code editor with a headless CLI (`cursor-agent`) and a Cloud Agents API
that can run coding tasks on self-hosted workers or Cursor-managed cloud infrastructure.
This skill drives Cursor in three modes so Hermes can delegate coding work — feature
implementation, bug fixes, refactors, PRs — to Cursor the same way it delegates to Claude
Code, Codex, or OpenCode.

- **Mode 1 — Local CLI**: Runs `cursor-agent --print` headless in a repo directory.
  Synchronous, blocking, full tool access (read + write + shell).
- **Mode 2 — Self-hosted Worker**: Dispatches to a private Cursor worker (e.g. a beefy
  self-hosted machine registered as a worker). Asynchronous submit → poll → result.
- **Mode 3 — Cursor Cloud (managed)**: Dispatches to Cursor's managed cloud. Asynchronous
  submit → poll → result. No infra to manage.

All modes use `CURSOR_API_KEY` for authentication. The helper script
`scripts/cursor-dispatch.sh` wraps the API calls and local invocation so the skill body
stays focused on *when* and *how* to use each mode.

## When to Use

- User asks to "use Cursor", "run Cursor", "cursor-agent", or explicitly references Cursor.
- You need a second coding agent for parallel work alongside Claude Code / Codex / OpenCode.
- The task involves large repo refactors where Cursor's codebase awareness is an advantage.
- You want to dispatch to a powerful self-hosted worker (e.g. GPU box) without local resources.
- You want a fire-and-forget cloud agent that creates a PR when done (`autoCreatePR: true`).

**Mode selection table:**

| Criterion | Mode 1: Local CLI | Mode 2: Worker | Mode 3: Cloud |
|---|---|---|---|
| Execution location | This machine | Self-hosted worker | Cursor cloud |
| Blocking? | Yes (synchronous) | No (async poll) | No (async poll) |
| Needs local resources? | Yes | No | No |
| Best for | Quick edits, interactive work | Long jobs on beefy box | Fire-and-forget PRs |
| Setup complexity | Low (binary + API key) | Medium (worker running) | Low (API key only) |
| PR auto-creation | N/A | Yes (via API) | Yes (via API) |

## Prerequisites

**Binary**: `cursor-agent` on PATH (or set `CURSOR_AGENT_BIN` to its path).
Verify: `cursor-agent --version`

**Auth**: `CURSOR_API_KEY` environment variable — required for all three modes.
For headless/systemd contexts, **only** the API key works (OAuth interactive login will
fail). Verify: `cursor-agent status` or check the env var.

**Env vars (all optional except CURSOR_API_KEY):**

| Var | Default | Purpose |
|---|---|---|
| `CURSOR_API_KEY` | *(required)* | Auth token for all modes |
| `CURSOR_AGENT_BIN` | `cursor-agent` | Binary path for local mode |
| `CURSOR_LOCAL_DATA_DIR` | `$HOME/.cursor-run-data` | Data dir isolation for local runs |
| `CURSOR_WORKER_NAME` | *(unset)* | Worker name to target (Mode 2) |
| `CURSOR_CLOUD_API_BASE` | `https://api.cursor.com` | Cloud API base URL |
| `CURSOR_POLL_INTERVAL` | `30` | Seconds between poll calls |
| `CURSOR_TIMEOUT` | `2700` | Max seconds (45 min) for local/poll |

**Helper script**: `scripts/cursor-dispatch.sh` (bundled with this skill).

## Mode 1: Local CLI

Run Cursor headless in a repo directory. Synchronous — blocks until the task completes
or `CURSOR_TIMEOUT` is hit.

### Terminal recipe

```bash
# From the repo directory (workdir = repo root):
export CURSOR_API_KEY="${CURSOR_API_KEY:?auth required}"
export CURSOR_DATA_DIR="${CURSOR_LOCAL_DATA_DIR:-$HOME/.cursor-run-data}"
BIN="${CURSOR_AGENT_BIN:-cursor-agent}"
timeout -k 10s "${CURSOR_TIMEOUT:-2700}s" \
  "$BIN" --print --force --yolo --model auto \
  --workspace "$PWD" \
  "Implement <task description here>"
```

**Flags used:**
- `--print` — non-interactive headless mode; prints responses to console.
- `--force` / `--yolo` — auto-approve tool calls (write + shell).
- `--workspace "$PWD"` — explicit workspace isolation (preferred over `--data-dir`).
- `--model auto` — let Cursor pick the model. Override with e.g. `--model gpt-5`.

**Using the helper script:**
```bash
bash scripts/cursor-dispatch.sh local "Implement a /health endpoint in src/server.ts"
```

### Safety invariants

1. **Always set `CURSOR_DATA_DIR`** to a path separate from any running worker's data dir.
   Sharing a data dir with a worker **knocks the worker offline** (identity collision).
2. **Always wrap in `timeout`** — local CLI can hang on interactive prompts.
3. **Never run without `--print`** in headless contexts — it enters interactive TUI mode.
4. **Always run from the repo directory** so file paths resolve correctly.

## Mode 2: Self-hosted Worker

Dispatch to a private Cursor worker registered as `CURSOR_WORKER_NAME`. Asynchronous:
submit, then poll, then fetch result.

```bash
export CURSOR_API_KEY="${CURSOR_API_KEY:?}"
export CURSOR_WORKER_NAME="beast-fleet"  # must match a registered worker

# Submit (returns agentId + runId, saves to /tmp/cursor-agent-<runId>.json):
bash scripts/cursor-dispatch.sh submit \
  --mode worker \
  --repo "github.com/myorg/myrepo" \
  --ref main \
  --prompt "Add input validation to the login form" \
  --auto-pr

# Poll (blocks until done/timeout):
bash scripts/cursor-dispatch.sh poll --run-id <runId> --agent-id <agentId>

# Get final result (PR URL, result text):
bash scripts/cursor-dispatch.sh result --run-id <runId> --agent-id <agentId>
```

The `submit` subcommand creates an agent via `POST /v1/agents` with
`"env": {"type": "machine", "name": "$CURSOR_WORKER_NAME"}`. See
`references/cursor-cloud-api.md` for full request/response schemas and
`references/live-test-evidence.md` for verified timing data from July 2026.

## Mode 3: Cursor Cloud (managed)

Same flow as Mode 2, but with `"env": {"type": "cloud"}` — Cursor manages the
infrastructure entirely.

```bash
export CURSOR_API_KEY="${CURSOR_API_KEY:?}"

# Submit to Cursor managed cloud:
bash scripts/cursor-dispatch.sh submit \
  --mode cloud \
  --repo "github.com/myorg/myrepo" \
  --ref main \
  --prompt "Fix the flaky test in test/auth.spec.ts" \
  --auto-pr

# Poll + result: same as Mode 2.
```

## Mode Selection Guide

| Scenario | Mode | Why |
|---|---|---|
| Quick edit on local machine, want immediate result | Local CLI | Synchronous, low setup |
| Long-running build on a powerful self-hosted box | Worker | Offload to beefy machine |
| Fire-and-forget PR creation, no infra concerns | Cloud | Cursor handles everything |
| Need to run multiple agents in parallel | Worker/Cloud | Async, don't block local |
| Interactive debugging / exploration | Local CLI | Can use `--mode plan` or `--mode ask` for read-only |
| Read-only code review (no writes) | Local CLI | `--mode plan` is read-only |

## Common Pitfalls

1. **Desktop-app dispatch to self-hosted worker is BROKEN** (confirmed Cursor bug).
   Dispatching a worker job from the Cursor desktop app does not work. Use the API
   (this skill) or the web UI only.
2. **Worker identity collisions**: Running `cursor-agent` locally while sharing a data dir
   with a running worker knocks the worker offline. **Always** isolate local runs with a
   separate `CURSOR_DATA_DIR` (via `CURSOR_LOCAL_DATA_DIR` env var).
3. **Headless auth**: Only `CURSOR_API_KEY` works from non-interactive contexts (systemd,
   CI, Hermes). Never rely on OAuth `cursor-agent login` for automated runs.
4. **Async nature of cloud/worker**: `submit` returns immediately with IDs. You must
   `poll` until `FINISHED`, then call `result`. Do not treat submit as blocking.
5. **`--data-dir` undocumented on main agent**: `--data-dir` is NOT in the main
   `cursor-agent --help` output (only on the `worker` subcommand). The opencode-bridge
   used it on the main agent command — this may be an undocumented/removed flag.
   **Use `CURSOR_DATA_DIR` env var instead** for data isolation. If you must pass a
   workspace path, use `--workspace`.
6. **Worker submit latency**: `POST /v1/agents` targeting a self-hosted worker
   (`env.type=machine`) can take **60–90 seconds** to return the agentId/runId —
   the API waits for the worker to acknowledge the assignment. Cursor Cloud
   (`env.type=cloud`) returns in ~2s. When dispatching to a worker, use a timeout
   of at least 90s for the submit call itself. Verified July 2026 on
   cursor-agent v2026.07.09.
7. **Worker vs Cloud speed**: A simple read-only task on a self-hosted worker
   took ~335s end-to-end (submit → FINISHED); the same task on Cursor Cloud
   took ~22s. If speed matters and you don't need on-prem execution, prefer
   `--mode cloud`.
8. **`--trust` for workspace trust**: The bridge used `--force` (skips command
   approvals) but did not handle workspace trust prompting. Use `--trust` for
   headless workspace trust (only valid with `--print`). The helper script
   currently uses `--force --yolo` — add `--trust` manually if you hit workspace
   trust prompts in headless mode.

9. **Model parameter region restrictions (MCP bridge)**: When dispatching via
   the `cursor_cloud_run` MCP bridge tool, passing `model: "grok-4.5"` can fail
   with `{"error":{"code":"invalid_model","message":"This model provider is not
   supported in your region"}}`. The fix is to **omit the `model` parameter
   entirely** — the default (Composer 2.5) works in all regions. Only pass an
   explicit model if you have confirmed it is available in your deployment
   region. Verified July 2026 on beast (EU region).

10. **Cloud agents commit directly to the specified branch**: When you pass
    `branch` to `cursor_cloud_run`, the agent commits its work **directly to
    that branch** — it does NOT create a separate branch or PR. Plan your
    workflow accordingly: push the branch first, dispatch agents that add
    commits to it, then `git pull` after agents finish to sync their commits
    locally. The orchestrator opens the draft PR after all agents complete.

## Verification Checklist

- [ ] `cursor-agent --version` succeeds and prints version.
- [ ] `CURSOR_API_KEY` is set: `echo "${CURSOR_API_KEY:+set}"` prints `set`.
- [ ] `cursor-agent status` shows authenticated.
- [ ] Local: `bash scripts/cursor-dispatch.sh local "echo hello world"` exits 0.
- [ ] Cloud: `bash scripts/cursor-dispatch.sh list` returns agent items.
- [ ] Poll reaches `FINISHED` (or `ERROR`/`CANCELLED` with a reason) — no infinite spin.