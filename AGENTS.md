## Repository Purpose and Execution Boundaries

This repository is a public professional portfolio, not an application runtime,
developer provisioning environment, agent orchestration platform, or infrastructure
deployment repository.

Permitted automation is limited to maintaining professional documentation,
generating approved public profile statistics, validating repository content, and
enforcing repository quality and review requirements.

Do not introduce local software installers, shell startup modifications, credential
bootstrapping or synchronization, agent runtime provisioning, MCP server services,
or unrelated application scaffolding. Never automatically resolve review threads.
Missing local tools must cause a clear failure; do not download or install them
implicitly. Approved, version-pinned tool installation in isolated GitHub-hosted
CI runners remains permitted.

Any expansion of the executable or workflow inventory requires explicit owner
approval and a corresponding update to the repository boundary regression tests.
Do not change branch protection, credentials, or the existing profile content
without separate owner authorization. Human review and merge authority remain
with the repository owner; existing approved statistics automation is unchanged.

Setup commands Codex should run

Markdown checks: bash scripts/lint_markdown.sh (runs markdownlint-cli2 with the same patterns as CI; set RUN_LINE_CHECKS=1 to also flag long lines and trailing whitespace)

Profile link policy: python3 scripts/check_profile_links.py (validates relative
profile links and requires explicit public visibility for linked GitHub
repositories)

Broad external link audit: bash scripts/check_links.sh (manual; exit 1 means a
confirmed accessibility failure and exit 2 means verification was blocked or
transient)

PR rules

Title format: `<type>(<area>): <subject>`

No broken links; README passes lint.

## WakaTime Workflow Integration

The repository includes an automated WakaTime stats workflow for keeping README metrics current.

### Key Points for Agents

1. **Auto-Merge Enabled**: The `waka-readme` workflow creates PRs with auto-merge enabled. No manual intervention required.

2. **Schedule**: Runs daily at midnight UTC via cron trigger (`0 0 * * *`)

3. **Authentication**: Uses a Fine-Grained PAT (`WAKA_PAT` secret) to properly trigger dependent workflows.
   - **Do NOT** use regular `github.token` for this workflow
   - PAT enables automatic workflow execution on PR creation
   - See `.github/WAKA_AUTO_MERGE_GUIDE.md` for complete details

4. **Free Tier Behavior**: WakaTime free tier stats are 2-4 hours behind real-time data.
   - This is expected and acceptable with daily midnight runs
   - By next midnight run, cache will have refreshed
   - If real-time stats needed, only paid tier provides that

5. **Stats Included**:
   - Repository-hosted public GitHub summary
   - Public project code composition from GitHub Linguist bytes
   - Repository-hosted seven-day WakaTime editor activity dashboard
   - Daily activity chart with exact duration labels
   - Languages (top 5)
   - Editors (top 3)
   - Operating systems (top 3)
   - WakaTime categories like "AI Coding", "Coding", "Writing Docs"
   - Overall tracked time, daily average, and best day
   - Project names are intentionally omitted from public output

6. **Deliberately Omitted Sections**:
   - Separate weekday aggregates; the chart uses the seven dated summary entries
   - WakaTime project names, which may identify non-public work
   - Language-to-repository mappings, which are incomplete in GitHub data

### When Modifying the Workflow

- Never disable the fine-grained PAT - it's critical for auto-merge functionality
- Keep the midnight UTC schedule unless there's a specific reason to change
- Compute reporting dates in `WAKATIME_TIMEZONE` (defaults to
  `America/New_York`)
- Keep `scripts/generate_profile_stats.py` dependency-free so it runs on the
  standard GitHub Actions Python installation
- Keep `scripts/generate_waka_dashboard.py` dependency-free and generate its
  SVG and collapsed Markdown details from the same summaries response
- Debug with `gh workflow run waka-readme.yml` for manual testing
- Preview profile cards locally with
  `python3 scripts/generate_profile_stats.py --output-dir profile`
- Preview the WakaTime dashboard with
  `python3 scripts/generate_waka_dashboard.py --input <summaries.json>`
- Check recent runs: `gh run list --workflow=waka-readme.yml --limit 10`
- Reference `.github/WAKA_AUTO_MERGE_GUIDE.md` for troubleshooting

### Documentation Location

Full technical details: [.github/WAKA_AUTO_MERGE_GUIDE.md](.github/WAKA_AUTO_MERGE_GUIDE.md)

## PR Review Thread Governance

The repository uses `scripts/pr_threads_guard.sh` to enforce Copilot review thread resolution.

### Critical Policy for Agents

**AGENTS CANNOT RESOLVE REVIEW THREADS** - This is a mandatory human-in-the-loop checkpoint:
- Agents may push fixes to make threads outdated
- Agents may reply with rationale or explanations
- **Agents must NEVER** attempt to resolve threads
- Only humans can mark threads as resolved in GitHub UI

### When Review Threads Block Your Work

If Copilot leaves review comments and your PR shows active threads:

1. **Push fixes**: Address the issues raised and push new commits
2. **Verify threads become outdated**: Threads automatically mark as outdated when fixes are pushed
3. **Wait for human**: A human must manually resolve the threads in GitHub UI
4. **Do NOT**: Try to force-resolve or work around the system

### Complete Review Thread Workflow

**Before attempting to merge any PR**, always check for active review threads:

```bash
# Step 1: Check for blocking threads
scripts/pr_threads_guard.sh <PR_NUMBER>

# Exit codes:
# 0 = No current unresolved threads in standard mode
# 1 = Blocking unresolved threads under the selected mode
# 3 = API error (check network/auth)
```

**Step-by-step procedure**:

1. **Check thread status**:

   ```bash
   scripts/pr_threads_guard.sh 112
   ```

2. **Interpret results**:
   - Exit 0 in standard mode: no current unresolved threads; outdated
     unresolved threads may still require the human handoff
   - Exit 1: blocking unresolved threads were found under the selected mode
   - Script lists each thread with:
     - Thread ID
     - File path and line number
     - Comment preview
     - Status (active/outdated/resolved)

3. **If threads are blocking**:
   - Review each comment in GitHub UI
   - Push fixes to address the issues
   - Fixed threads become "outdated" automatically
   - Re-run check: `scripts/pr_threads_guard.sh <PR_NUMBER>`
   - Wait for human to resolve any remaining threads

4. **Merge when clear**:

   ```bash
   # Use explicit strict mode before merge; only continue after it exits 0
   scripts/pr_threads_guard.sh <PR_NUMBER> --check --strict
   # Stop for the owner to review and merge in GitHub UI.
   ```

### Script Modes and Options

**Default mode (--check)**:

```bash
scripts/pr_threads_guard.sh <PR_NUMBER>        # Read-only check
scripts/pr_threads_guard.sh <PR_NUMBER> --check  # Explicit check
```

Thread resolution is performed by the human owner in GitHub UI. The guard has no write mode.

**Strict mode** (selected explicitly for merge governance):

```bash
# Treats ALL unresolved threads as blocking (ignores outdated status)
scripts/pr_threads_guard.sh <PR_NUMBER> --strict
```

`CI=true` and `AGENT_CONTEXT=true` do not select strict mode implicitly. The
Quality Gate passes `--strict` explicitly so its mode is visible and testable.

### Exit Codes Reference

The `pr_threads_guard.sh` script uses exit codes to indicate different outcomes:

- **0** - No threads block under the selected mode, or all threads resolved
- **1** - Unresolved threads block under the selected mode; output distinguishes
  current technical feedback from an outdated-thread human handoff
- **2** - Usage error (incorrect command syntax or missing arguments)
- **3** - API error (network issues, authentication failure, GitHub API problems)

**Usage in Scripts**:

```bash
if scripts/pr_threads_guard.sh "$PR_NUMBER" --check --strict; then
  echo "No blocking threads, safe to merge"
  echo "Owner review and merge required"
else
  echo "Blocking threads exist, cannot merge"
  exit 1
fi
```

## CI Workflow Management

### Workflow Consolidation Strategy

When multiple workflows perform duplicate checks, consolidate them to reduce CI minutes and maintenance burden.

#### Example: Consolidating Quality Checks

- **Problem**: `lint.yml` and `docs-quality.yml` both run markdown linting
- **Solution**: Merge into single `quality.yml` with sequential steps
- **Benefit**: ~50% reduction in CI minutes, single workflow to maintain

### Updating Branch Protection After Workflow Changes

Only the repository owner may authorize settings changes. Compare the actual
required checks in GitHub Settings with the current `quality` job and preserve
all other protections. Do not replace or weaken checks automatically. See
[Branch Protection Rules](docs/BRANCH_PROTECTION_RULES.md).

### Workflow Best Practices

1. **Sequential Steps in Single Job**: Faster than multiple jobs (single checkout, one runner)
2. **Fail-Fast**: Configure steps to stop on first failure
3. **Conditional Steps**: Use `if` for PR-only checks (e.g., thread governance)
4. **Tool Installation**: Pin versions, install once at beginning
5. **Clear Naming**: Use descriptive job and workflow names for required status checks

### Common Workflow Patterns

**Quality Gate Pattern** (sequential validation):

```yaml
jobs:
  quality:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout
      - name: Install tools
      - name: ShellCheck
      - name: Codespell
      - name: Markdownlint
      - name: Vale
      - name: PR Thread Governance
        if: github.event_name == 'pull_request'
```

**Parallel Execution Pattern** (independent checks):

```yaml
jobs:
  lint:
    runs-on: ubuntu-latest
    steps: [linting steps]
  
  test:
    runs-on: ubuntu-latest
    steps: [testing steps]
  
  security:
    runs-on: ubuntu-latest
    steps: [security steps]
```

## WakaTime OAuth authentication

WakaTime reads use the `WAKATIME_OAUTH_TOKEN` Actions secret, distinct from
GitHub `WAKA_PAT`. Do not rotate editor/plugin keys for read authentication.
See the OAuth migration section of `.github/WAKA_AUTO_MERGE_GUIDE.md`.
Manual WakaTime workflow dispatch publishes generated changes and requests
auto-merge; it is not a read-only test. Use offline regressions first.
