# Example: Self-hosted Worker Mode

This transcript shows a Hermes agent dispatching a coding task to a **self-hosted worker** via the Cursor API, then polling for status and retrieving the result.

---

## Scenario

The user asks: *"Fix the failing tests in `your-org/your-repo`. The repo is on my worker machine."*

The agent knows a worker named `dev-worker` is registered and online. It dispatches an agent to that worker via the Cursor API.

---

## Step 1: Dispatch Agent to Worker

### terminal() Call

```bash
curl -s -X POST https://api.cursor.com/v1/agents \
  -H "Authorization: Bearer $CURSOR_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "type": "machine",
    "name": "dev-worker",
    "prompt": "Fix the failing tests in the test/ directory. Run the test suite, identify failures, and fix them.",
    "repo": "your-org/your-repo"
  }'
```

### Sample Output

```json
{
  "id": "agt_8f3a2b1c9d4e5f6a",
  "status": "CREATING",
  "type": "machine",
  "worker_name": "dev-worker",
  "repo": "your-org/your-repo",
  "runs": [
    {
      "id": "run_7c2d1e0b3a4f5d6e",
      "status": "CREATING",
      "created_at": "2025-07-10T14:22:00Z"
    }
  ]
}
```

> **Agent ID:** `agt_8f3a2b1c9d4e5f6a`
> **Run ID:** `run_7c2d1e0b3a4f5d6e`

---

## Step 2: Poll for Status

The agent polls every `CURSOR_POLL_INTERVAL` (30s) seconds until a terminal status is reached.

### Poll 1 (CREATING)

```bash
curl -s -X GET https://api.cursor.com/v1/agents/agt_8f3a2b1c9d4e5f6a/runs/run_7c2d1e0b3a4f5d6e \
  -H "Authorization: Bearer $CURSOR_API_KEY"
```

```json
{
  "id": "run_7c2d1e0b3a4f5d6e",
  "status": "CREATING",
  "agent_id": "agt_8f3a2b1c9d4e5f6a",
  "created_at": "2025-07-10T14:22:00Z",
  "updated_at": "2025-07-10T14:22:15Z"
}
```

> Status: `CREATING` — the worker is spinning up the agent environment.

### Poll 2 (RUNNING — 30s later)

```json
{
  "id": "run_7c2d1e0b3a4f5d6e",
  "status": "RUNNING",
  "agent_id": "agt_8f3a2b1c9d4e5f6a",
  "created_at": "2025-07-10T14:22:00Z",
  "updated_at": "2025-07-10T14:22:45Z",
  "output": "Running test suite...\nFound 3 failing tests in test/auth.test.ts, test/api.test.ts\nFixing test/auth.test.ts..."
}
```

> Status: `RUNNING` — the agent is actively working on the codebase.

### Poll 3 (FINISHED — 60s later)

```json
{
  "id": "run_7c2d1e0b3a4f5d6e",
  "status": "FINISHED",
  "agent_id": "agt_8f3a2b1c9d4e5f6a",
  "created_at": "2025-07-10T14:22:00Z",
  "updated_at": "2025-07-10T14:23:45Z",
  "result": {
    "summary": "Fixed 3 failing tests across 2 files. All 87 tests now pass.",
    "branch": "cursor-fix-failing-tests-7c2d1e",
    "files_changed": [
      "test/auth.test.ts",
      "test/api.test.ts",
      "src/auth/validate.ts",
      "src/api/handler.ts"
    ],
    "pr_url": "https://github.com/your-org/your-repo/pull/142",
    "test_results": {
      "total": 87,
      "passed": 87,
      "failed": 0
    }
  }
}
```

---

## Status Progression

```
CREATING → RUNNING → FINISHED
```

Total wall-clock time: ~1m 45s (3 polls at 30s intervals, plus initial dispatch).

---

## Result Returned to User

> The agent has finished fixing the failing tests on your worker `dev-worker`. Here's the summary:
>
> **What was fixed:**
> - 3 failing tests in `test/auth.test.ts` and `test/api.test.ts`
> - Root cause fixes in `src/auth/validate.ts` and `src/api/handler.ts`
>
> **Test results:** 87/87 passing ✅
>
> **Branch:** `cursor-fix-failing-tests-7c2d1e`
> **Pull Request:** https://github.com/your-org/your-repo/pull/142
>
> You can review the PR and merge when ready.

---

## Notes

- **Worker must be online:** If the worker is offline, the agent stays in `CREATING` status until it times out.
- **Async pattern:** Submit → poll → result. Do not block waiting for completion.
- **Multiple worker dirs:** The worker was registered with `--worker-dir` for multiple repos. The `repo` field in the dispatch request selects which workspace to use.
- **Desktop dispatch bug:** Do not dispatch from the Cursor desktop app to a self-hosted worker — use the API (as shown above). See the [Troubleshooting](../README.md#troubleshooting) section in the README.