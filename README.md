# hermes-skill-cursor

A native Hermes Agent skill that lets a Hermes agent drive [Cursor](https://cursor.sh) — the AI code editor — in three modes: local CLI, self-hosted worker, and Cursor's managed cloud. Once installed, the skill is progressively disclosed to the agent and available via `hermes skills list`.

> **Disclaimer:** This is a community-maintained skill with no affiliation to Cursor Inc. "Cursor" is a trademark of its respective owner. This project independently wraps Cursor's public CLI and API for use within the Hermes Agent ecosystem.

---

## Features / Modes

| Mode | Description |
|------|-------------|
| **Local CLI** | Run `cursor-agent --print` headlessly on the host machine for instant, synchronous coding tasks. |
| **Self-hosted Worker** | Register your own machine as a worker, then dispatch cloud agents to it via the Cursor API — giving you on-prem execution with cloud orchestration. |
| **Cursor Cloud (managed)** | Dispatch agents to Cursor's own managed infrastructure — no worker setup required. |

---

## Prerequisites

1. **Cursor Agent binary** — Install the `cursor-agent` CLI (bundled with Cursor or available separately). Verify:
   ```bash
   cursor-agent --version
   ```
2. **Cursor API key** — Obtain from your Cursor account settings. Export it:
   ```bash
   export CURSOR_API_KEY="ck-your-api-key-here"
   ```
3. **Hermes Agent** — This skill requires [Hermes Agent](https://hermes-agent.nousresearch.com) to be installed and running. See the [Hermes docs](https://hermes-agent.nousresearch.com/docs) for setup.

---

## Installation

```bash
git clone https://github.com/your-org/hermes-skill-cursor.git ~/.hermes/skills/autonomous-ai-agents/cursor
hermes update
```

After `hermes update`, the skill appears in `hermes skills list` and is progressively disclosed to the agent when relevant.

---

## Configuration

All configuration is via environment variables — no config files required.

| Variable | Required | Default | Description |
|----------|----------|---------|-------------|
| `CURSOR_API_KEY` | **Yes** (all modes) | — | Your Cursor API key for authentication. |
| `CURSOR_AGENT_BIN` | No | `cursor-agent` | Path to the `cursor-agent` binary. Override if it's not on `PATH`. |
| `CURSOR_LOCAL_DATA_DIR` | No | `$HOME/.cursor-run-data` | Isolated data directory for local CLI runs. Prevents worker identity collisions. |
| `CURSOR_WORKER_NAME` | No | — | Name for your self-hosted worker registration. |
| `CURSOR_CLOUD_API_BASE` | No | `https://api.cursor.com` | Base URL for the Cursor API. Override for self-hosted API endpoints. |
| `CURSOR_POLL_INTERVAL` | No | `30` | Seconds between status polls when waiting for async agent runs. |
| `CURSOR_TIMEOUT` | No | `2700` | Max seconds to wait for an agent run to finish (45 min default). |

Set them in your shell profile (`.bashrc`, `.zshrc`) or in your Hermes environment:

```bash
export CURSOR_API_KEY="ck-xxxxxxxxxxxxxxxx"
export CURSOR_AGENT_BIN="cursor-agent"
export CURSOR_LOCAL_DATA_DIR="$HOME/.cursor-run-data"
export CURSOR_WORKER_NAME="my-worker"
export CURSOR_POLL_INTERVAL=30
export CURSOR_TIMEOUT=2700
```

---

## Usage Examples

### Mode 1: Local CLI

Run a coding task headlessly on the host:

```bash
cursor-agent --print --yolo --trust --model gpt-4o \
  --workspace /path/to/your-repo \
  "Refactor the auth module to use async/await"
```

From a Hermes agent, this is executed via `terminal()`:

```python
terminal(command=f"""
  {CURSOR_AGENT_BIN} --print --yolo --trust \
    --model {model} \
    --workspace {repo_dir} \
    "{prompt}"
""")
```

> **Tip:** Set `CURSOR_LOCAL_DATA_DIR` to an isolated directory to avoid identity collisions with any running worker (see Troubleshooting).

See [examples/local-cli.md](examples/local-cli.md) for a full transcript.

---

### Mode 2: Self-hosted Worker

#### Step 1: Register a worker

On your worker machine:

```bash
cursor-agent worker \
  --name my-worker \
  --worker-dir /path/to/repo-a \
  --worker-dir /path/to/repo-b \
  --management-addr 127.0.0.1:8080 \
  start --verbose
```

This registers the machine with Cursor and makes the specified directories available as workspaces for dispatched agents.

#### Step 2: Dispatch an agent to the worker

```bash
curl -X POST https://api.cursor.com/v1/agents \
  -H "Authorization: Bearer $CURSOR_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "type": "machine",
    "name": "my-worker",
    "prompt": "Fix the failing tests in src/auth/",
    "repo": "your-org/your-repo"
  }'
```

#### Step 3: Poll for status

```bash
curl -X GET https://api.cursor.com/v1/agents/{agent_id}/runs/{run_id} \
  -H "Authorization: Bearer $CURSOR_API_KEY"
```

Statuses progress: `CREATING` → `RUNNING` → `FINISHED` (or `ERROR` / `CANCELLED` / `EXPIRED`).

See [examples/self-hosted-worker.md](examples/self-hosted-worker.md) for a full transcript.

---

### Mode 3: Cursor Cloud (managed)

Dispatch to Cursor's own infrastructure — no worker setup needed:

```bash
curl -X POST https://api.cursor.com/v1/agents \
  -H "Authorization: Bearer $CURSOR_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "type": "cloud",
    "prompt": "Add input validation to the signup form",
    "repo": "your-org/your-repo"
  }'
```

Poll the same way as Mode 2. See [examples/cursor-cloud.md](examples/cursor-cloud.md) for a full transcript.

---

## Worker Setup Guide

### Registering a self-hosted worker

1. **Install `cursor-agent`** on the worker machine and ensure `CURSOR_API_KEY` is set.
2. **Choose worker directories** — these are the repos the worker can operate on:
   ```bash
   export WORKER_DIRS="/home/user/projects/app:/home/user/projects/api"
   ```
3. **Start the worker**:
   ```bash
   cursor-agent worker \
     --name "$CURSOR_WORKER_NAME" \
     --worker-dir /home/user/projects/app \
     --worker-dir /home/user/projects/api \
     --management-addr 127.0.0.1:8080 \
     start --verbose
   ```
4. **Verify registration** — check that the worker shows as online in your Cursor dashboard or via:
   ```bash
   curl -X GET https://api.cursor.com/v1/agents \
     -H "Authorization: Bearer $CURSOR_API_KEY"
   ```
5. **Keep the worker running** — use a systemd service, tmux, or similar to ensure the worker stays online.

### Systemd service example

```ini
[Unit]
Description=Cursor Worker
After=network.target

[Service]
Type=simple
Environment=CURSOR_API_KEY=ck-your-key
ExecStart=/usr/local/bin/cursor-agent worker \
  --name my-worker \
  --worker-dir /opt/repos/app \
  --management-addr 127.0.0.1:8080 \
  start --verbose
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
```

> **Note:** Only `CURSOR_API_KEY` authentication works from systemd — interactive OAuth flows do not.

---

## Troubleshooting

### 1. Desktop-app dispatch to self-hosted worker fails

**Symptom:** Dispatching from the Cursor desktop app to your self-hosted worker silently fails or the agent never starts.

**Cause:** This is a confirmed Cursor bug. Desktop-app dispatch to self-hosted workers does not work reliably.

**Fix:** Use the Cursor API (web or `curl`) to dispatch agents to your worker instead of the desktop app.

### 2. Worker goes offline when running local CLI

**Symptom:** Running `cursor-agent --print` locally causes your registered worker to disconnect or go offline.

**Cause:** Local CLI runs and the worker share the same Cursor data directory, causing an identity collision. The local run steals the worker's session.

**Fix:** Always set `CURSOR_LOCAL_DATA_DIR` (or `CURSOR_DATA_DIR`) to an isolated directory for local CLI runs:
```bash
export CURSOR_LOCAL_DATA_DIR="$HOME/.cursor-run-data"
```
This keeps local runs and the worker in separate identity spaces.

### 3. Headless authentication fails from systemd

**Symptom:** `cursor-agent` fails to authenticate when started from a systemd service or cron job.

**Cause:** Interactive OAuth flows cannot run in headless environments.

**Fix:** Use `CURSOR_API_KEY` exclusively for headless/service contexts. This is the only auth method that works without a browser.

### 4. Agent run appears to hang

**Symptom:** After dispatching an agent, the status stays `RUNNING` forever.

**Cause:** Agent runs are asynchronous — you must poll, not block. The default timeout is 2700 seconds (45 min).

**Fix:** Use the submit → poll → result pattern:
```bash
# Submit
AGENT_ID=$(curl -s -X POST ... | jq -r '.id')

# Poll until terminal status
while true; do
  STATUS=$(curl -s .../agents/$AGENT_ID/runs/$RUN_ID | jq -r '.status')
  if [ "$STATUS" = "FINISHED" ] || [ "$STATUS" = "ERROR" ]; then break; fi
  sleep $CURSOR_POLL_INTERVAL
done
```

### 5. `--data-dir` flag not found

**Symptom:** `cursor-agent --help` does not list `--data-dir`, but you need to set a custom data directory.

**Cause:** `--data-dir` is not exposed in the main agent help text.

**Fix:** Use the `CURSOR_DATA_DIR` environment variable instead of a CLI flag:
```bash
CURSOR_DATA_DIR=/path/to/data cursor-agent --print ...
```

---

## Security Model

- **Secrets from environment only.** All credentials (`CURSOR_API_KEY`) are read from environment variables — never hardcoded in config files or committed to repos.
- **Never logged.** The skill does not log API keys, tokens, or other secrets. Agent output is sanitized before display.
- **Isolated data dirs.** Local CLI runs use a separate data directory (`CURSOR_LOCAL_DATA_DIR`) to prevent session/identity leakage between concurrent processes.
- **Worker auth.** Workers authenticate via `CURSOR_API_KEY` only — no interactive OAuth in headless contexts.
- **No secret sharing.** The skill does not transmit secrets to third parties. All API calls go directly to the Cursor API endpoint (`CURSOR_CLOUD_API_BASE`).

---

## License

Apache License 2.0. See [LICENSE](LICENSE) for the full text.

---

## Acknowledgements

This is a community skill for [Hermes Agent](https://hermes-agent.nousresearch.com). It is not affiliated with, endorsed by, or sponsored by Cursor Inc. All product names and trademarks are property of their respective owners.