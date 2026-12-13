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

# GitHub Copilot Instructions for reesey275

## Project Overview

reesey275 is a personal knowledge management and productivity system with automated WakaTime stats integration.

## Critical Systems

### WakaTime Auto-Merge Workflow
- **Status**: Production, fully operational
- **Schedule**: Daily at midnight UTC (cron: `0 0 * * *`)
- **Automation**: Zero-touch - creates PRs with auto-merge enabled
- **Documentation**: `.github/WAKA_AUTO_MERGE_GUIDE.md`

**Key Points**:
- Uses Fine-Grained PAT (`WAKA_PAT` secret) for proper workflow triggering
- Free tier stats are 2-4 hours behind (expected behavior, acceptable with daily runs)
- All checks run automatically and merge when passing
- Never disable the PAT - it's critical for functionality

## PR Guidelines

### Title Format

```text
<type>(<area>): <subject>
```

Examples:
- `FEAT(waka): add timezone to stats`
- `FIX(workflow): resolve stale stats issue`
- `DOCS(readme): update installation guide`

### Quality Requirements
- ✅ No broken links (external link checks must pass)
- ✅ README passes markdown lint
- ✅ All tests pass before merge
- ✅ Conventional commit messages

### Before Creating PRs
Always verify:
1. Markdown lint passes: `bash scripts/lint_markdown.sh`
2. Profile links satisfy public-access policy: `python3 scripts/check_profile_links.py`
3. Broad external links are valid: `bash scripts/check_links.sh`
4. No broken internal links in documentation

## WakaTime Stats Management

### What Gets Updated
The `waka-readme.yml` workflow automatically updates:
- Repository-hosted public GitHub summary
- Public project code composition from GitHub Linguist bytes
- Repository-hosted seven-day WakaTime editor activity dashboard
- Daily editor activity chart and collapsed accessible details
- WakaTime language classifications (top 5)
- Editors used (top 3)
- Operating systems
- WakaTime activity classifications (AI Coding, Coding, Writing Docs)
- Time zone and date range
- Project names are intentionally omitted from public output

### What's NOT Included
- Separate weekday aggregates; the chart uses the seven dated summary entries
- WakaTime project names, which may identify non-public work
- Language-to-repository mappings, which are incomplete in GitHub data

### Data Freshness
- **Updated**: Once daily at midnight UTC
- **Reporting Time Zone**: `WAKATIME_TIMEZONE` repository variable, defaulting
  to `America/New_York`
- **Freshness**: 2-4 hours behind real-time (WakaTime free tier caching)
- **Refresh Strategy**: Daily runs allow cache to naturally update between runs

### If You Need To Debug

```bash
# Manual workflow trigger
gh workflow run waka-readme.yml

# Regenerate the profile cards locally
python3 scripts/generate_profile_stats.py --output-dir profile

# Regenerate the WakaTime dashboard from a summaries response
python3 scripts/generate_waka_dashboard.py --input <summaries.json>

# Check run status
gh run list --workflow=waka-readme.yml --limit 5

# View detailed logs
gh run view <RUN_NUMBER> --log

# Check for stuck PRs
gh pr list --search "is:pr is:open"
```

## Development Standards

### Commit Message Format
Required format (enforced):

```text
TYPE(scope): description

Types: FEAT, FIX, DOCS, STYLE, REFACTOR, TEST, CHORE, CI
```

### Testing Before Commit

```bash
# Full verification
bash scripts/lint_markdown.sh
python3 scripts/check_profile_links.py
bash scripts/check_links.sh

# If changes affect WakaTime workflow
gh workflow run waka-readme.yml --wait  # Test mode
gh pr view <PR_NUMBER>  # Verify auto-merge works
```

## Common Tasks

### Adding/Updating Documentation
1. Write markdown files
2. Run lint: `bash scripts/lint_markdown.sh`
3. Check profile links: `python3 scripts/check_profile_links.py`
4. Audit broad external links: `bash scripts/check_links.sh`
5. Commit with `DOCS(section): description`

### Modifying WakaTime Stats Display
1. Edit `.github/workflows/waka-readme.yml`
2. Test with `gh workflow run waka-readme.yml`
3. Verify PR creation and auto-merge
4. Commit with `FEAT(waka): description of change`

### Troubleshooting Auto-Merge
First check: `.github/WAKA_AUTO_MERGE_GUIDE.md` (complete troubleshooting guide)

Quick diagnostics:

```bash
# Verify PAT secret exists
gh secret list | grep WAKA_PAT

# Check workflow has PAT available
grep "WAKA_PAT" .github/workflows/waka-readme.yml

# Test manual workflow run
gh workflow run waka-readme.yml
```

## Repository Structure

```text
.github/
├── workflows/
│   ├── quality.yml              # Consolidated quality gate (lint + docs + governance)
│   └── waka-readme.yml          # Auto-merge WakaTime stats workflow
├── WAKA_AUTO_MERGE_GUIDE.md    # Complete technical documentation
└── copilot-instructions.md     # This file
scripts/
├── generate_profile_stats.py    # Repository-hosted profile card generator
├── generate_waka_dashboard.py   # Seven-day WakaTime SVG and Markdown generator
├── lint_markdown.sh             # Markdown linting
├── check_profile_links.py       # Deterministic public profile link policy
├── check_links.sh               # Broad external link audit
├── pr_threads_guard.sh          # Review thread governance enforcement
└── tests/                       # Profile card renderer tests
```

## CI Workflow Management

### Quality Gate Workflow

The `quality.yml` workflow consolidates all quality checks into a single sequential job:

1. **ShellCheck**: Validates shell script syntax
2. **Codespell**: Checks spelling across all files
3. **Python regression tests**: Validates profile rendering and link-policy behavior
4. **Profile link policy**: Validates relative paths and public GitHub visibility
5. **Markdownlint CLI2**: Enforces markdown formatting rules
6. **Vale**: Validates prose style and quality
7. **PR Thread Governance**: Ensures review threads are resolved (PR-only)

**Status Check Name**: `Quality Gate / quality`

### Modifying Workflows

When modifying a workflow, preserve the current required check names. If a
change is necessary, the owner must verify the settings and approve any
protection updates separately. Do not change branch protection from agent tasks.

## When Something Breaks

1. **Stats not updating**: Check `gh run list --workflow=waka-readme.yml` for failures
2. **Auto-merge not triggering**: Verify PAT exists: `gh secret list | grep WAKA_PAT`
3. **PR stuck open**: Check GitHub Actions logs for workflow failures
4. **Lint failures**: Run `bash scripts/lint_markdown.sh` locally to see issues
5. **Required checks failing**: Verify branch protection matches current workflow job names

## Security Notes

- PAT is scoped to this repository only
- PAT has minimal required permissions (contents write, pull-requests write)
- PAT has 90-day expiration (GitHub best practice)
- PAT should be regenerated when it expires

## PR Review Thread Governance

### Critical: Agents Cannot Resolve Threads

The repository enforces **mandatory human-in-the-loop review** through `scripts/pr_threads_guard.sh`:

**What Agents CAN Do**:
- ✅ Push fixes to address Copilot's raised issues
- ✅ Reply to threads with explanations or rationale
- ✅ Check thread status with `scripts/pr_threads_guard.sh <PR_NUMBER>`

**What Agents CANNOT Do**:
- ❌ Resolve/close review threads
- ❌ Force-merge PRs with active threads
- ❌ Use programmatic review-thread resolution

### When Copilot Leaves Review Comments

**Complete Workflow**:

1. **Check thread status first**:

```bash
scripts/pr_threads_guard.sh <PR_NUMBER>
```

- Exit 0 in standard mode = no current unresolved threads; inspect the output
  for any outdated-thread human handoff
- Exit 1 = unresolved threads block under the selected mode

1. **Review Copilot comments** in GitHub UI:
   - Navigate to PR → Files changed
   - Read each comment thread carefully
   - Understand the root cause, not just symptoms

1. **Push fixes** to address the issues:

```bash
# Make changes to fix the issues
# Stage only the reviewed files.
git commit -m "FIX(component): address Copilot review feedback"
git push
```

- Fixed threads can become "outdated" automatically
- Outdated does not mean resolved; the owner still inspects the audit reply and
  resolves the thread before merge

1. **Re-check thread status**:

```bash
scripts/pr_threads_guard.sh <PR_NUMBER>
```

- Verify the technical disposition, audit reply, and current thread state

1. **STOP and wait** - a human must resolve threads in GitHub UI:
   - Only humans can mark threads as "Resolved"
   - Do not attempt workarounds or force options
   - The guard is read-only; no mutation flags are supported

1. **Merge only when clear**:

```bash
# Use explicit strict mode before merge; only continue after it exits 0
scripts/pr_threads_guard.sh <PR_NUMBER> --check --strict
# Stop for the owner to review and merge in GitHub UI.
```

**Result**: The standard check distinguishes current feedback from a human
handoff. Explicit strict mode blocks every unresolved thread before merge.

**Exit Codes Reference**:
- `0` - No threads block under the selected mode
- `1` - Unresolved threads block under the selected mode
- `2` - Usage error (check command syntax)
- `3` - API error (check network/authentication)

---

**Last Updated**: 2025-12-21
**Status**: Operational
**Workflows**: quality.yml (consolidated), waka-readme.yml (auto-merge)
**Emergency Contact**: `.github/WAKA_AUTO_MERGE_GUIDE.md` for WakaTime issues

## WakaTime OAuth authentication

WakaTime reads use the `WAKATIME_OAUTH_TOKEN` Actions secret, distinct from
GitHub `WAKA_PAT`. Do not rotate editor/plugin keys for read authentication.
See the OAuth migration section of `.github/WAKA_AUTO_MERGE_GUIDE.md`.
Manual WakaTime workflow dispatch publishes generated changes and requests
auto-merge; it is not a read-only test. Use offline regressions first.
