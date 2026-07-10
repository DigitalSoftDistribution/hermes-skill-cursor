# Example: Local CLI Mode

This transcript shows a Hermes agent using the Cursor skill in **Local CLI** mode to refactor a module in a local repository.

---

## Scenario

The user asks: *"Can you refactor the auth module in `your-org/your-repo` to use async/await?"*

The Hermes agent loads the `cursor` skill, determines that the repo is local and the task is a self-contained refactor, and decides to use **Local CLI** mode.

---

## Agent Decision

> The repo is already cloned locally at `/home/user/repos/your-repo`. This is a synchronous coding task that fits Local CLI mode. I'll run `cursor-agent --print` headlessly with an isolated data directory to avoid worker collisions.

---

## terminal() Call

```bash
CURSOR_DATA_DIR="$HOME/.cursor-run-data" \
cursor-agent --print --yolo --trust \
  --model gpt-4o \
  --workspace /home/user/repos/your-repo \
  "Refactor the auth module in src/auth/ to use async/await instead of callbacks. Ensure all tests pass."
```

---

## Sample Output

```
⚡ Cursor Agent — headless mode

Model: gpt-4o
Workspace: /home/user/repos/your-repo
Prompt: Refactor the auth module in src/auth/ to use async/await instead of callbacks. Ensure all tests pass.

─────────────────────────────────────────────
Planning...
  • Scanning src/auth/ for callback-based patterns
  • Found 6 files with callback usage: index.ts, session.ts, token.ts, validate.ts, refresh.ts, middleware.ts
  • Planning refactoring strategy...

Executing...
  [1/6] Refactoring src/auth/index.ts — converted 3 callback functions to async/await
  [2/6] Refactoring src/auth/session.ts — converted 2 callback functions to async/await
  [3/6] Refactoring src/auth/token.ts — converted 4 callback functions to async/await
  [4/6] Refactoring src/auth/validate.ts — converted 2 callback functions to async/await
  [5/6] Refactoring src/auth/refresh.ts — converted 3 callback functions to async/await
  [6/6] Refactoring src/auth/middleware.ts — converted 1 callback function to async/await

Verifying...
  • Running test suite: npm test
  ✓ All 42 tests passed

Summary:
  Files modified: 6
  Callback functions converted: 15
  Tests passing: 42/42
  Time elapsed: 2m 18s
─────────────────────────────────────────────

✅ Done. All changes applied to /home/user/repos/your-repo
```

---

## Result Returned to User

> The refactor is complete. Cursor's agent converted all 15 callback-based functions in `src/auth/` to async/await across 6 files. All 42 tests pass. The changes are applied directly to your local working tree at `/home/user/repos/your-repo` — you can review them with `git diff` and commit when ready.
>
> **Files changed:**
> - `src/auth/index.ts`
> - `src/auth/session.ts`
> - `src/auth/token.ts`
> - `src/auth/validate.ts`
> - `src/auth/refresh.ts`
> - `src/auth/middleware.ts`
>
> Would you like me to commit these changes or open a PR?

---

## Notes

- **Data isolation:** `CURSOR_DATA_DIR` is set to `$HOME/.cursor-run-data` to prevent identity collisions with any running worker.
- **`--yolo --trust`** flags allow the agent to make file changes without interactive confirmation (required for headless operation).
- **Synchronous execution:** Local CLI mode blocks until the task completes. For long-running tasks, consider using Worker or Cloud mode instead.