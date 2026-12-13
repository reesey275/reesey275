# Documentation Quality Gate

The current [Quality Gate](../.github/workflows/quality.yml) runs a consolidated
`quality` job for pull requests, pushes, and manual dispatch. It uses ShellCheck,
Codespell, Python regression tests, the profile link policy, Markdownlint and
Vale. Strict PR thread inspection runs according to the workflow conditions.

## Local validation

Use existing approved tools only. Missing dependencies must fail clearly;
profile maintenance helpers must not install software on the workstation.
Hosted CI provisions its pinned validation dependencies in the runner.

## Merge verification

Inspect the PR Checks tab, address failures, and obtain the owner's manual
review and thread resolution before merge. The owner verifies required checks
against [Branch Protection Rules](BRANCH_PROTECTION_RULES.md).

## Historical record

The earlier smoke-test and separate documentation workflow procedures are
preserved in [Git history][history]. They are not current instructions and must
not be used to push directly to `main`.

[history]: https://github.com/reesey275/reesey275/blob/fd6d30bb2058f748bcc7d953fb367ec60054d880/docs/DOCS_QUALITY_GATE.md
