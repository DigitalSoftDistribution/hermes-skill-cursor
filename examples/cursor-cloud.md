# Example: Cursor Cloud (Managed) Mode

This transcript shows a Hermes agent dispatching a coding task to **Cursor's managed cloud infrastructure** — no worker setup required.

---

## Scenario

The user asks: *"Add input validation to the signup form in `your-org/your-repo`. I don't have a worker set up — just use Cursor's cloud."*

The agent dispatches a managed cloud agent via the Cursor API with `"type": "cloud"`.

---

## Step 1: Dispatch Cloud Agent

### terminal() Call

```bash
curl -s -X POST https://api.cursor.com/v1/agents \
  -H "Authorization: Bearer $CURSOR_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "type": "cloud",
    "prompt": "Add input validation to the signup form in src/components/SignupForm.tsx. Validate email format, password strength (min 8 chars, 1 uppercase, 1 number), and display user-friendly error messages. Add corresponding tests.",
    "repo": "your-org/your-repo"
  }'
```

### Sample Output

```json
{
  "id": "agt_3a7b9c2d1e8f4a5b",
  "status": "CREATING",
  "type": "cloud",
  "repo": "your-org/your-repo",
  "agent_url": "https://cursor.com/agents/agt_3a7b9c2d1e8f4a5b",
  "runs": [
    {
      "id": "run_9e1d3c5b7a2f8d4c",
      "status": "CREATING",
      "created_at": "2025-07-10T15:05:00Z"
    }
  ]
}
```

> **Agent ID:** `agt_3a7b9c2d1e8f4a5b`
> **Run ID:** `run_9e1d3c5b7a2f8d4c`
> **Agent URL:** https://cursor.com/agents/agt_3a7b9c2d1e8f4a5b

---

## Step 2: Poll for Status

The agent polls every `CURSOR_POLL_INTERVAL` (30s) seconds.

### Poll 1 (CREATING — immediate)

```bash
curl -s -X GET https://api.cursor.com/v1/agents/agt_3a7b9c2d1e8f4a5b/runs/run_9e1d3c5b7a2f8d4c \
  -H "Authorization: Bearer $CURSOR_API_KEY"
```

```json
{
  "id": "run_9e1d3c5b7a2f8d4c",
  "status": "CREATING",
  "agent_id": "agt_3a7b9c2d1e8f4a5b",
  "created_at": "2025-07-10T15:05:00Z",
  "updated_at": "2025-07-10T15:05:10Z"
}
```

> Status: `CREATING` — Cursor is provisioning a cloud environment.

### Poll 2 (RUNNING — 30s later)

```json
{
  "id": "run_9e1d3c5b7a2f8d4c",
  "status": "RUNNING",
  "agent_id": "agt_3a7b9c2d1e8f4a5b",
  "created_at": "2025-07-10T15:05:00Z",
  "updated_at": "2025-07-10T15:05:40Z",
  "output": "Analyzing SignupForm.tsx...\nIdentifying validation requirements...\nAdding email validation with regex pattern...\nAdding password strength validation..."
}
```

> Status: `RUNNING` — the cloud agent is actively working.

### Poll 3 (RUNNING — 60s later)

```json
{
  "id": "run_9e1d3c5b7a2f8d4c",
  "status": "RUNNING",
  "agent_id": "agt_3a7b9c2d1e8f4a5b",
  "created_at": "2025-07-10T15:05:00Z",
  "updated_at": "2025-07-10T15:06:30Z",
  "output": "Adding error message components...\nWriting tests for SignupForm validation...\nRunning test suite...\n✓ 12 tests passed"
}
```

### Poll 4 (FINISHED — 90s later)

```json
{
  "id": "run_9e1d3c5b7a2f8d4c",
  "status": "FINISHED",
  "agent_id": "agt_3a7b9c2d1e8f4a5b",
  "created_at": "2025-07-10T15:05:00Z",
  "updated_at": "2025-07-10T15:07:30Z",
  "agent_url": "https://cursor.com/agents/agt_3a7b9c2d1e8f4a5b",
  "result": {
    "summary": "Added comprehensive input validation to SignupForm.tsx: email format validation, password strength requirements (min 8 chars, 1 uppercase, 1 number), and user-friendly inline error messages. Added 12 unit tests covering all validation paths.",
    "branch": "cursor-signup-validation-9e1d3c",
    "files_changed": [
      "src/components/SignupForm.tsx",
      "src/components/SignupForm.test.tsx",
      "src/utils/validation.ts"
    ],
    "pr_url": "https://github.com/your-org/your-repo/pull/87",
    "test_results": {
      "total": 12,
      "passed": 12,
      "failed": 0
    }
  }
}
```

---

## Status Progression

```
CREATING → RUNNING → RUNNING → FINISHED
```

Total wall-clock time: ~2m 30s (4 polls at 30s intervals).

---

## Result Returned to User

> The cloud agent has finished adding input validation to your signup form. Here's the summary:
>
> **What was added:**
> - Email format validation (regex pattern check)
> - Password strength validation (min 8 chars, at least 1 uppercase, at least 1 number)
> - User-friendly inline error messages displayed below each field
>
> **Files changed:**
> - `src/components/SignupForm.tsx` — added validation logic and error display
> - `src/utils/validation.ts` — new shared validation utility functions
> - `src/components/SignupForm.test.tsx` — 12 new tests covering all validation paths
>
> **Test results:** 12/12 passing ✅
>
> **Branch:** `cursor-signup-validation-9e1d3c`
> **Pull Request:** https://github.com/your-org/your-repo/pull/87
> **Agent dashboard:** https://cursor.com/agents/agt_3a7b9c2d1e8f4a5b
>
> You can review and merge the PR when ready.

---

## Notes

- **No worker needed:** Cloud mode runs entirely on Cursor's managed infrastructure. Just dispatch and poll.
- **Agent URL:** The response includes an `agent_url` for viewing the agent in Cursor's web dashboard — useful for debugging and monitoring.
- **Same poll pattern:** Cloud mode uses the identical submit → poll → result pattern as self-hosted worker mode.
- **Cost:** Cloud agents run on Cursor's infrastructure and may be subject to Cursor's pricing/quotas. See Cursor's documentation for details.