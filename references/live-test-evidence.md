# Live Test Evidence (July 2026)

Verified end-to-end test results for all 3 modes, run on beast
(cursor-agent v2026.07.09-a3815c0, worker `beast-fleet`).

## Mode 1: Local CLI

- **Task**: "Add a function called sayHello to index.js that prints 'Hello from Cursor!'"
- **Repo**: temp git repo at `/tmp/cursor-test-XXXXXX`
- **Duration**: ~112 seconds
- **Exit code**: 0
- **Result**: Cursor successfully edited `index.js`:

```diff
+function sayHello() {
+  console.log('Hello from Cursor!');
+}
+
 console.log('hello');
```

- **Worker health**: `cursor-worker.service` stayed `active` throughout.
  `CURSOR_DATA_DIR=$HOME/.cursor-run-data` isolation worked — no worker collision.

## Mode 2: Self-hosted Worker

- **Task**: "Read the README.md and report the first 3 lines. Do not modify any files."
- **Target**: `beast-fleet` worker (`env.type=machine`)
- **Agent ID**: `bc-8f1df126-5c3b-4b84-bc60-2cd933539568`
- **Run ID**: `run-b38ee76c-83d2-44e8-9b33-52bfc773c12d`
- **Submit latency**: ~90 seconds (API waits for worker acknowledgment)
- **Total duration**: 335s (~5.5 min) from submit to FINISHED
- **Final status**: `FINISHED`
- **Result**:
  > The first three lines of `/home/devops/code/dayla/README.md` are:
  > ```
  > # Dayla
  >
  > > AI-native Time OS. v1 ships **My Dayla**: a public booking + presence page with a live AI concierge at `dayla.com/username`.
  > ```

## Mode 3: Cursor Cloud (managed)

- **Task**: Same as Mode 2
- **Target**: Cursor managed cloud (`env.type=cloud`)
- **Agent ID**: `bc-24361521-f64b-4dd3-a886-799f2cd1112d`
- **Run ID**: `run-3b74906e-c4cc-41ed-99de-843231b9ad95`
- **Submit latency**: ~2 seconds
- **Total duration**: 22.5 seconds from submit to FINISHED
- **Final status**: `FINISHED`
- **Result**:
  > The first three lines of `README.md` are:
  > 1. `# Dayla`
  > 2. *(blank line)*
  > 3. `> AI-native Time OS. v1 ships **My Dayla**: a public booking + presence page with a live AI concierge at `dayla.com/username`.`

## Worker health (non-regression)

- `cursor-worker.service`: `active (running)` — uptime 4h 30min, no disruption
  from any of the three test runs.

## Key timing comparison

| Mode | Submit latency | Total duration | Notes |
|---|---|---|---|
| Local CLI | N/A (sync) | ~112s | Blocks the terminal |
| Self-hosted Worker | ~90s | ~335s | Async but slow |
| Cursor Cloud | ~2s | ~22s | Fastest async path |

## Commands used

```bash
# Mode 1
bash scripts/cursor-dispatch.sh local "Add a function called sayHello..."

# Mode 2
bash scripts/cursor-dispatch.sh submit --mode worker \
  --repo "github.com/org/repo" --ref main --prompt "..." --auto-pr
bash scripts/cursor-dispatch.sh result --agent-id <id> --run-id <id>

# Mode 3
bash scripts/cursor-dispatch.sh submit --mode cloud \
  --repo "github.com/org/repo" --ref main --prompt "..." --auto-pr
bash scripts/cursor-dispatch.sh result --agent-id <id> --run-id <id>
```