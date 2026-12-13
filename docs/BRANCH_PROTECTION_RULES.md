# Branch Protection Rules — reesey275/reesey275

## Current workflow and intended enforcement

The consolidated [Quality Gate](../.github/workflows/quality.yml) defines the
`quality` job. The previous `Lint` and `docs-quality` workflow names are
historical. Required check configuration must match the actual GitHub check
context for this job and retain existing protections.

The intended baseline is pull requests, strict required checks, no direct pushes
to `main`, and owner-controlled review and merge. Review-thread resolution is
human-only; see the [review policy](PR_THREAD_RESOLUTION_POLICY.md).

## Owner verification

The branch is reported as protected, but detailed settings were unavailable to
the integration during the December 2026 review. The owner must verify the
required contexts, strict mode, approvals, signature settings, conversation
resolution, and any exemptions in GitHub Settings. This document does not claim
that any particular setting is currently enabled beyond branch protection.

Do not change or weaken protection settings automatically. Preserve existing
checks and signatures unless the owner explicitly approves a separate change.
