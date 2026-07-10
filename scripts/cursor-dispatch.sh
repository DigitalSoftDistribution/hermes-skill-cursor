#!/usr/bin/env bash
# cursor-dispatch.sh — Drive Cursor in 3 modes: local CLI, self-hosted worker, Cursor cloud.
#
# Subcommands:
#   local    [prompt]                      — Run local Cursor CLI headless (synchronous)
#   submit   --mode <worker|cloud> ...     — Submit cloud agent, print agentId + runId
#   poll     --agent-id <id> --run-id <id> — Poll run status until terminal
#   result   --agent-id <id> --run-id <id> — Get final result (PR URL, result text)
#   list                                    — List cloud agents
#
# Exit codes: 0=success, 1=error, 2=timeout, 3=auth failure
#
# Env vars (all optional except CURSOR_API_KEY):
#   CURSOR_API_KEY          — Required auth token
#   CURSOR_AGENT_BIN        — cursor-agent binary path (default: cursor-agent)
#   CURSOR_LOCAL_DATA_DIR   — Data dir for local runs (default: $HOME/.cursor-run-data)
#   CURSOR_WORKER_NAME      — Worker name for --mode worker
#   CURSOR_CLOUD_API_BASE   — API base URL (default: https://api.cursor.com)
#   CURSOR_POLL_INTERVAL    — Seconds between polls (default: 30)
#   CURSOR_TIMEOUT          — Max seconds for local/poll (default: 2700)
#   CURSOR_DEFAULT_MODEL    — Model id for cloud agents (default: composer-2.5)

set -euo pipefail

# ── Defaults ──────────────────────────────────────────────────────────────────
API_BASE="${CURSOR_CLOUD_API_BASE:-https://api.cursor.com}"
POLL_INTERVAL="${CURSOR_POLL_INTERVAL:-30}"
TIMEOUT_SEC="${CURSOR_TIMEOUT:-2700}"
AGENT_BIN="${CURSOR_AGENT_BIN:-cursor-agent}"
LOCAL_DATA_DIR="${CURSOR_LOCAL_DATA_DIR:-$HOME/.cursor-run-data}"
DEFAULT_MODEL="${CURSOR_DEFAULT_MODEL:-composer-2.5}"

# ── Helpers ───────────────────────────────────────────────────────────────────

die() { echo "ERROR: $*" >&2; exit 1; }

require_auth() {
  [[ -n "${CURSOR_API_KEY:-}" ]] || { echo "ERROR: CURSOR_API_KEY not set" >&2; exit 3; }
}

# Minimal jq fallback: extract a top-level field from JSON.
# Usage: json_get '{"a":1}' a  → 1
json_get() {
  local json="$1" key="$2"
  if command -v jq &>/dev/null; then
    printf '%s' "$json" | jq -r ".${key} // empty" 2>/dev/null
  else
    # Fallback: crude regex for "key": "value" or "key": value
    local val
    val="$(printf '%s' "$json" | sed -n "s/.*\"${key}\":[[:space:]]*\"\([^\"]*\)\".*/\1/p")"
    [[ -n "$val" ]] && { printf '%s' "$val"; return; }
    val="$(printf '%s' "$json" | sed -n "s/.*\"${key}\":[[:space:]]*\([0-9]*\).*/\1/p")"
    printf '%s' "$val"
  fi
}

# Extract nested field: json_nested "$json" ".run.id"
json_nested() {
  local json="$1" path="$2"
  if command -v jq &>/dev/null; then
    printf '%s' "$json" | jq -r "${path} // empty" 2>/dev/null
  else
    # Fallback: split path into keys and try sequential gets
    local field
    field="$(printf '%s' "$path" | sed 's/^\.//' | sed 's/\./ /g' | awk '{print $NF}')"
    json_get "$json" "$field"
  fi
}

api_post() {
  local endpoint="$1" body="$2"
  local tmp
  tmp="$(mktemp)"
  local http_code
  http_code="$(curl -sS -w '%{http_code}' -o "$tmp" \
    -X POST "${API_BASE}${endpoint}" \
    -H "Authorization: Bearer ${CURSOR_API_KEY}" \
    -H "Content-Type: application/json" \
    -d "$body" 2>/dev/null)" || { rm -f "$tmp"; die "curl POST failed: ${endpoint}"; }
  if [[ "$http_code" == "401" || "$http_code" == "403" ]]; then
    cat "$tmp" >&2; rm -f "$tmp"; echo "ERROR: auth failed ($http_code)" >&2; exit 3
  fi
  if [[ "$http_code" -ge 400 ]]; then
    cat "$tmp" >&2; rm -f "$tmp"; die "API error $http_code on POST ${endpoint}"
  fi
  cat "$tmp"
  rm -f "$tmp"
}

api_get() {
  local endpoint="$1"
  local tmp
  tmp="$(mktemp)"
  local http_code
  http_code="$(curl -sS -w '%{http_code}' -o "$tmp" \
    -X GET "${API_BASE}${endpoint}" \
    -H "Authorization: Bearer ${CURSOR_API_KEY}" 2>/dev/null)" || { rm -f "$tmp"; die "curl GET failed: ${endpoint}"; }
  if [[ "$http_code" == "401" || "$http_code" == "403" ]]; then
    cat "$tmp" >&2; rm -f "$tmp"; echo "ERROR: auth failed ($http_code)" >&2; exit 3
  fi
  if [[ "$http_code" -ge 400 ]]; then
    cat "$tmp" >&2; rm -f "$tmp"; die "API error $http_code on GET ${endpoint}"
  fi
  cat "$tmp"
  rm -f "$tmp"
}

usage() {
  cat <<'EOF'
Usage: cursor-dispatch.sh <subcommand> [options]

Subcommands:
  local    [prompt]                          Run local Cursor CLI headless (sync)
  submit   --mode <worker|cloud>              Submit cloud agent
           --repo <github.com/org/repo>
           --ref <branch>
           --prompt <text>
           [--model <id>]    (default: composer-2.5)
           [--auto-pr]
           [--env KEY=VAL]   (repeatable)
  poll     --agent-id <id> --run-id <id>       Poll until terminal status
  result   --agent-id <id> --run-id <id>       Get final result + PR URL
  list                                      List cloud agents

Env vars: CURSOR_API_KEY (req), CURSOR_AGENT_BIN, CURSOR_LOCAL_DATA_DIR,
  CURSOR_WORKER_NAME, CURSOR_CLOUD_API_BASE, CURSOR_POLL_INTERVAL, CURSOR_TIMEOUT

Exit codes: 0=success, 1=error, 2=timeout, 3=auth failure
EOF
}

# ── Subcommand: local ─────────────────────────────────────────────────────────

cmd_local() {
  require_auth
  local prompt="${1:-}"
  [[ -n "$prompt" ]] || die "local: prompt argument required"
  [[ -x "$(command -v "$AGENT_BIN")" ]] || die "local: '$AGENT_BIN' not found on PATH (set CURSOR_AGENT_BIN)"

  mkdir -p "$LOCAL_DATA_DIR"
  export CURSOR_DATA_DIR="$LOCAL_DATA_DIR"

  echo "Running local Cursor CLI (timeout=${TIMEOUT_SEC}s, data-dir=${LOCAL_DATA_DIR})..."
  if timeout -k 10s "${TIMEOUT_SEC}s" \
    "$AGENT_BIN" --print --force --yolo --model auto --workspace "$PWD" "$prompt"; then
    echo "--- local: done (exit 0) ---"
    exit 0
  else
    local rc=$?
    if [[ "$rc" -eq 124 ]]; then
      echo "ERROR: local Cursor CLI timed out after ${TIMEOUT_SEC}s" >&2
      exit 2
    else
      echo "ERROR: local Cursor CLI exited with code ${rc}" >&2
      exit 1
    fi
  fi
}

# ── Subcommand: submit ───────────────────────────────────────────────────────

cmd_submit() {
  require_auth

  local mode="" repo="" ref="main" prompt="" model="$DEFAULT_MODEL" auto_pr=false
  local -a env_vars=()

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --mode)    mode="$2"; shift 2 ;;
      --repo)    repo="$2"; shift 2 ;;
      --ref)     ref="$2"; shift 2 ;;
      --prompt)  prompt="$2"; shift 2 ;;
      --model)   model="$2"; shift 2 ;;
      --auto-pr) auto_pr=true; shift ;;
      --env)     env_vars+=("$2"); shift 2 ;;
      *)         die "submit: unknown option: $1" ;;
    esac
  done

  [[ -n "$mode" && ("$mode" == "worker" || "$mode" == "cloud") ]] || die "submit: --mode <worker|cloud> required"
  [[ -n "$repo" ]]    || die "submit: --repo required"
  [[ -n "$prompt" ]]  || die "submit: --prompt required"

  # Build env object
  local env_json
  if [[ "$mode" == "worker" ]]; then
    [[ -n "${CURSOR_WORKER_NAME:-}" ]] || die "submit: --mode worker requires CURSOR_WORKER_NAME env var"
    env_json="{\"type\":\"machine\",\"name\":\"${CURSOR_WORKER_NAME}\"}"
  else
    env_json='{"type":"cloud"}'
  fi

  # Build envVars object (optional)
  local env_vars_json="null"
  if [[ ${#env_vars[@]} -gt 0 ]]; then
    local pairs=""
    for kv in "${env_vars[@]}"; do
      local k v
      k="${kv%%=*}"; v="${kv#*=}"
      pairs+="\"$k\":\"$v\","
    done
    pairs="${pairs%,}"
    env_vars_json="{$pairs}"
  fi

  # Build body
  local body
  if [[ "$env_vars_json" == "null" ]]; then
    body=$(cat <<EOF
{
  "prompt": {"text": $(printf '%s' "$prompt" | jq -Rs . 2>/dev/null || printf '"%s"' "$prompt")},
  "model": {"id": "$model"},
  "repos": [{"url": "$repo", "startingRef": "$ref"}],
  "autoCreatePR": $auto_pr,
  "mode": "agent",
  "env": $env_json
}
EOF
)
  else
    body=$(cat <<EOF
{
  "prompt": {"text": $(printf '%s' "$prompt" | jq -Rs . 2>/dev/null || printf '"%s"' "$prompt")},
  "model": {"id": "$model"},
  "repos": [{"url": "$repo", "startingRef": "$ref"}],
  "autoCreatePR": $auto_pr,
  "mode": "agent",
  "env": $env_json,
  "envVars": $env_vars_json
}
EOF
)
  fi

  echo "Submitting $mode agent to ${API_BASE}/v1/agents ..."
  local resp
  resp="$(api_post "/v1/agents" "$body")"

  local agent_id run_id
  agent_id="$(json_nested "$resp" '.agent.id')"
  run_id="$(json_nested "$resp" '.run.id')"

  [[ -n "$agent_id" && -n "$run_id" ]] || { echo "ERROR: unexpected response:" >&2; printf '%s\n' "$resp" >&2; exit 1; }

  # Save for later retrieval
  local state_file
  state_file="$(mktemp -t cursor-agent-XXXXXX.json)"
  printf '%s\n' "$resp" > "$state_file"

  echo "--- submit: agentId=${agent_id}"
  echo "--- submit: runId=${run_id}"
  echo "--- submit: state saved: ${state_file}"
  echo "${agent_id} ${run_id} ${state_file}"
}

# ── Subcommand: poll ──────────────────────────────────────────────────────────

map_status() {
  # $1 = cloud status (CREATING, RUNNING, FINISHED, ERROR, CANCELLED, EXPIRED)
  case "$1" in
    FINISHED)            echo "done" ;;
    RUNNING|CREATING)    echo "running" ;;
    ERROR|CANCELLED|EXPIRED) echo "error" ;;
    *)                   echo "unknown" ;;
  esac
}

is_terminal() {
  case "$1" in
    FINISHED|ERROR|CANCELLED|EXPIRED) return 0 ;;
    *) return 1 ;;
  esac
}

cmd_poll() {
  require_auth
  local agent_id="" run_id=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --agent-id) agent_id="$2"; shift 2 ;;
      --run-id)   run_id="$2"; shift 2 ;;
      *)          die "poll: unknown option: $1" ;;
    esac
  done
  [[ -n "$agent_id" && -n "$run_id" ]] || die "poll: --agent-id and --run-id required"

  local start elapsed resp status mapped
  start="$(date +%s)"

  while true; do
    resp="$(api_get "/v1/agents/${agent_id}/runs/${run_id}")"
    status="$(json_get "$resp" "status")"
    mapped="$(map_status "$status")"
    elapsed=$(( $(date +%s) - start ))

    echo "[${elapsed}s] status=${status} → ${mapped}"

    if is_terminal "$status"; then
      if [[ "$status" == "FINISHED" ]]; then
        exit 0
      else
        echo "ERROR: run terminated with status ${status}" >&2
        exit 1
      fi
    fi

    if [[ "$elapsed" -ge "$TIMEOUT_SEC" ]]; then
      echo "ERROR: poll timed out after ${TIMEOUT_SEC}s (last status: ${status})" >&2
      exit 2
    fi

    sleep "$POLL_INTERVAL"
  done
}

# ── Subcommand: result ────────────────────────────────────────────────────────

cmd_result() {
  require_auth
  local agent_id="" run_id=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --agent-id) agent_id="$2"; shift 2 ;;
      --run-id)   run_id="$2"; shift 2 ;;
      *)          die "result: unknown option: $1" ;;
    esac
  done
  [[ -n "$agent_id" && -n "$run_id" ]] || die "result: --agent-id and --run-id required"

  local resp
  resp="$(api_get "/v1/agents/${agent_id}/runs/${run_id}")"

  local status result_text pr_url
  status="$(json_get "$resp" "status")"
  result_text="$(json_nested "$resp" '.result')"
  pr_url="$(json_nested "$resp" '.git.branches[0].prUrl')"

  echo "status:   ${status}"
  echo "pr_url:   ${pr_url:-<none>}"
  echo "result:   ${result_text:-<none>}"
  echo "---"
  printf '%s\n' "$resp"
}

# ── Subcommand: list ──────────────────────────────────────────────────────────

cmd_list() {
  require_auth
  local cursor_param=""
  local resp
  resp="$(api_get "/v1/agents")"

  if command -v jq &>/dev/null; then
    local count
    count="$(printf '%s' "$resp" | jq '.items | length' 2>/dev/null || echo 0)"
    echo "Agents (${count}):"
    printf '%s' "$resp" | jq -r '.items[] | "  \(.id)  \(.name // "<unnamed>")  \(.status)  env=\(.env.type)  latestRun=\(.latestRunId // "none")"' 2>/dev/null || true
    local next
    next="$(printf '%s' "$resp" | jq -r '.nextCursor // empty' 2>/dev/null)"
    [[ -n "$next" ]] && echo "nextCursor: ${next}"
  else
    echo "Raw response (jq not available):"
    printf '%s\n' "$resp"
  fi
}

# ── Dispatch ──────────────────────────────────────────────────────────────────

main() {
  local sub="${1:-}"
  [[ -n "$sub" ]] || { usage; exit 1; }
  shift

  case "$sub" in
    local)  cmd_local "$@" ;;
    submit) cmd_submit "$@" ;;
    poll)   cmd_poll "$@" ;;
    result) cmd_result "$@" ;;
    list)   cmd_list "$@" ;;
    -h|--help|help) usage; exit 0 ;;
    *)      echo "ERROR: unknown subcommand: $sub" >&2; usage; exit 1 ;;
  esac
}

main "$@"