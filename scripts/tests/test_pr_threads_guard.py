from __future__ import annotations

import os
import pathlib
import subprocess
import tempfile
import textwrap
import unittest


PROJECT_ROOT = pathlib.Path(__file__).resolve().parents[2]
GUARD = PROJECT_ROOT / "scripts" / "pr_threads_guard.sh"


class ReviewThreadGuardTests(unittest.TestCase):
    def run_guard(
        self,
        state: str = "active",
        *,
        strict: bool = False,
        ci: bool = False,
        raw_response: tuple[str, str, int] | None = None,
    ) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temporary_directory:
            fake_bin = pathlib.Path(temporary_directory)
            fake_gh = fake_bin / "gh"
            fake_gh.write_text(
                textwrap.dedent(
                    """\
                    #!/usr/bin/env bash
                    set -euo pipefail

                    if [[ "${1:-}" == "repo" && "${2:-}" == "view" ]]; then
                      printf '%s\\n' '{"owner":{"login":"example"},"name":"repo"}'
                      exit 0
                    fi

                    if [[ "${1:-}" == "api" && "${2:-}" == "graphql" ]]; then
                      if [[ -n "${TEST_GH_RAW+x}" ]]; then
                        printf '%s' "${TEST_GH_STDOUT}"
                        printf '%s' "${TEST_GH_STDERR}" >&2
                        exit "${TEST_GH_EXIT}"
                      fi
                      case "${TEST_THREAD_STATE:?}" in
                        active)
                          resolved=false
                          outdated=false
                          ;;
                        outdated)
                          resolved=false
                          outdated=true
                          ;;
                        resolved)
                          resolved=true
                          outdated=false
                          ;;
                        *)
                          exit 2
                          ;;
                      esac
                      printf '{"data":{"repository":{"pullRequest":{'
                      printf '"title":"Fixture PR","reviewThreads":{'
                      printf '"pageInfo":{"hasNextPage":false,"endCursor":null},'
                      printf '"nodes":[{"id":"THREAD_1","isResolved":%s,' "${resolved}"
                      printf '"isOutdated":%s,"path":"file.md","line":1,' "${outdated}"
                      printf '"comments":{"nodes":[{"author":{"login":"bot"},'
                      printf '"body":"Review concern"}]}}]}}}}}\\n'
                      exit 0
                    fi

                    exit 2
                    """
                ),
                encoding="utf-8",
            )
            fake_gh.chmod(0o755)

            environment = os.environ.copy()
            environment["PATH"] = f"{fake_bin}:{environment['PATH']}"
            environment["TEST_THREAD_STATE"] = state
            if raw_response is not None:
                stdout, stderr, exit_code = raw_response
                environment["TEST_GH_RAW"] = "1"
                environment["TEST_GH_STDOUT"] = stdout
                environment["TEST_GH_STDERR"] = stderr
                environment["TEST_GH_EXIT"] = str(exit_code)
            if ci:
                environment["CI"] = "true"
            else:
                environment.pop("CI", None)

            command = ["bash", str(GUARD), "123", "--check"]
            if strict:
                command.append("--strict")
            return subprocess.run(
                command,
                cwd=PROJECT_ROOT,
                env=environment,
                check=False,
                capture_output=True,
                text=True,
            )

    def test_current_unresolved_feedback_is_actionable(self) -> None:
        result = self.run_guard("active")

        self.assertEqual(result.returncode, 1)
        self.assertIn("ACTIONABLE REVIEW FEEDBACK", result.stdout)
        self.assertIn("technical disposition before rerunning checks", result.stdout)
        self.assertIn("Human thread resolution remains required before merge", result.stdout)

    def test_outdated_unresolved_is_handoff_in_standard_mode(self) -> None:
        result = self.run_guard("outdated")

        self.assertEqual(result.returncode, 0)
        self.assertIn("HUMAN HANDOFF PENDING", result.stdout)
        self.assertIn("STANDARD", result.stdout)

    def test_outdated_unresolved_blocks_in_explicit_strict_mode(self) -> None:
        result = self.run_guard("outdated", strict=True)

        self.assertEqual(result.returncode, 1)
        self.assertIn("HUMAN HANDOFF REQUIRED", result.stdout)
        self.assertIn("not a code or test failure", result.stdout)
        self.assertIn("resolve each thread in the GitHub UI", result.stdout)
        self.assertIn("before rerunning strict governance checks", result.stdout)

    def test_resolved_thread_passes_strict_mode(self) -> None:
        result = self.run_guard("resolved", strict=True)

        self.assertEqual(result.returncode, 0)
        self.assertIn("No unresolved review threads", result.stdout)

    def test_ci_environment_does_not_implicitly_select_strict_mode(self) -> None:
        result = self.run_guard("outdated", ci=True)

        self.assertEqual(result.returncode, 0)
        self.assertIn("Mode: STANDARD", result.stdout)

    def assert_api_failure(
        self, result: subprocess.CompletedProcess[str], *expected_stderr: str
    ) -> None:
        self.assertEqual(result.returncode, 3)
        self.assertNotIn("❌", result.stdout)
        self.assertNotIn("Thread States", result.stdout)
        for text in expected_stderr:
            self.assertIn(text, result.stderr)

    def test_gh_cli_failure_is_reported_on_stderr_with_credentials_redacted(self) -> None:
        token = "ghp_" + "A1b2C3d4E5f6G7h8I9j0"
        fine_grained = "github_pat_" + "11AAAAAAA0_secretvalue"
        result = self.run_guard(
            raw_response=(
                "",
                "HTTP 401: Bad credentials (https://api.github.com/graphql)\n"
                f"Authorization: token {token}\n"
                f"Bearer {fine_grained}\n",
                1,
            )
        )

        self.assert_api_failure(
            result,
            "GitHub CLI GraphQL request failed (page 1, exit 1)",
            "HTTP 401: Bad credentials",
            "Authorization: [REDACTED]",
            "Bearer [REDACTED]",
        )
        combined = result.stdout + result.stderr
        self.assertNotIn(token, combined)
        self.assertNotIn(fine_grained, combined)
        self.assertNotIn("secretvalue", combined)

    def test_graphql_errors_with_nonzero_exit_are_reported_on_stderr(self) -> None:
        result = self.run_guard(
            raw_response=(
                '{"data":null,"errors":[{"message":"Field \'bogus\' doesn\'t exist"}]}',
                "gh: Field 'bogus' doesn't exist\n",
                1,
            )
        )

        self.assert_api_failure(
            result,
            "GitHub CLI GraphQL request failed",
            "   - Field 'bogus' doesn't exist",
        )

    def test_graphql_errors_with_zero_exit_are_reported_on_stderr(self) -> None:
        result = self.run_guard(
            raw_response=(
                '{"data":null,"errors":[{"message":"API rate limit exceeded"}]}',
                "",
                0,
            )
        )

        self.assert_api_failure(
            result,
            "GitHub GraphQL API returned errors (page 1)",
            "   - API rate limit exceeded",
        )

    def test_missing_pull_request_is_reported_on_stderr(self) -> None:
        result = self.run_guard(
            raw_response=('{"data":{"repository":{"pullRequest":null}}}', "", 0)
        )

        self.assert_api_failure(
            result,
            "Pull request #123 not found in example/repo",
            "insufficient permissions",
        )

    def test_non_json_response_is_reported_on_stderr(self) -> None:
        result = self.run_guard(raw_response=("<html>Bad gateway</html>", "", 0))

        self.assert_api_failure(result, "expected a JSON object")

    def test_malformed_review_threads_are_reported_on_stderr(self) -> None:
        result = self.run_guard(
            raw_response=(
                '{"data":{"repository":{"pullRequest":{"title":"Fixture",'
                '"reviewThreads":{"nodes":"invalid"}}}}}',
                "",
                0,
            )
        )

        self.assert_api_failure(result, "malformed reviewThreads structure")

    def test_missing_data_object_is_reported_on_stderr(self) -> None:
        result = self.run_guard(raw_response=("{}", "", 0))

        self.assert_api_failure(result, "missing data object")

    def test_successful_check_keeps_diagnostics_off_stderr(self) -> None:
        result = self.run_guard("resolved", strict=True)

        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stderr, "")
        self.assertIn("Mode: STRICT", result.stdout)

    def test_quality_workflow_selects_strict_mode_explicitly(self) -> None:
        workflow = (PROJECT_ROOT / ".github" / "workflows" / "quality.yml").read_text(
            encoding="utf-8"
        )

        self.assertRegex(
            workflow,
            r"bash\s+scripts/pr_threads_guard\.sh(?:\s*\\)?\s+"
            r'"\$\{\{\s*github\.event\.pull_request\.number\s*\}\}"'
            r"\s+--check\s+--strict\b",
        )


if __name__ == "__main__":
    unittest.main()
