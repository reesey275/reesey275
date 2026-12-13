"""Regression checks for the public portfolio execution boundary."""
from __future__ import annotations

import os
import pathlib
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
APPROVED_SCRIPTS = {
    "scripts/add_journal_entry.sh",
    "scripts/check_links.sh",
    "scripts/check_profile_links.py",
    "scripts/generate_profile_stats.py",
    "scripts/generate_waka_dashboard.py",
    "scripts/lint_markdown.sh",
    "scripts/pr_threads_guard.sh",
    "scripts/tests/test_check_profile_links.py",
    "scripts/tests/test_generate_profile_stats.py",
    "scripts/tests/test_generate_waka_dashboard.py",
    "scripts/tests/test_pr_threads_guard.py",
    "scripts/tests/test_profile_boundary.py",
}
APPROVED_WORKFLOWS = {
    ".github/workflows/quality.yml",
    ".github/workflows/waka-readme.yml",
}
SCRIPT_SUFFIXES = {".sh", ".bash", ".zsh", ".ps1", ".bat", ".cmd", ".py",
                   ".js", ".mjs", ".cjs", ".ts", ".rb", ".pl"}
INSTALL_PATTERN = re.compile(
    r"\bnpx\b|\bnpm\s+(?:install|i|exec)\b|"
    r"\b(?:pip3?|apt(?:-get)?)\s+install\b|"
    r"\bgh\s+auth\s+login\b|\bsource\s+.*force_registry|"
    r"\b(?:curl|wget)\b[^\n]*\|\s*(?:ba)?sh\b",
    re.IGNORECASE,
)


class ProfileBoundaryTests(unittest.TestCase):
    def test_tracked_executable_inventory(self) -> None:
        paths = subprocess.check_output(
            ["git", "ls-files", "-z"], cwd=ROOT
        ).decode().split("\0")
        for path in filter(None, paths):
            p = pathlib.PurePosixPath(path)
            with self.subTest(path=path):
                self.assertNotIn(".codex", p.parts)
                self.assertNotIn(p.name.lower(), {"mcp.json", "dockerfile"})
                self.assertFalse(p.name == ".env" or p.name.startswith(".env."))
                self.assertFalse(path.startswith(("codex/tasks/", "templates/")))
                if p.suffix.lower() in SCRIPT_SUFFIXES:
                    self.assertIn(path, APPROVED_SCRIPTS)
                if path.startswith(".github/workflows/"):
                    self.assertIn(path, APPROVED_WORKFLOWS)

    def test_maintenance_helpers_do_not_bootstrap_dependencies(self) -> None:
        for path in sorted(APPROVED_SCRIPTS):
            if path.startswith("scripts/tests/"):
                continue
            with self.subTest(path=path):
                content = (ROOT / path).read_text(encoding="utf-8")
                self.assertIsNone(INSTALL_PATTERN.search(content))
        guard = (ROOT / "scripts/pr_threads_guard.sh").read_text(encoding="utf-8")
        self.assertNotIn("resolveReviewThread", guard)
        self.assertNotIn("addPullRequestReviewThreadReply", guard)
        self.assertNotIn("force_registry", guard)

    def test_linter_missing_dependency_fails_without_installing(self) -> None:
        bash = shutil.which("bash")
        self.assertIsNotNone(bash)
        with tempfile.TemporaryDirectory() as directory:
            env = dict(os.environ, PATH=directory, RUN_LINE_CHECKS="0")
            result = subprocess.run(
                [bash, str(ROOT / "scripts/lint_markdown.sh"), "README.md"],
                cwd=ROOT, env=env, capture_output=True, text=True, check=False,
            )
        self.assertEqual(result.returncode, 127)
        self.assertIn("markdownlint-cli2 is required", result.stderr)

    def test_guard_rejects_mutation_options_before_api_access(self) -> None:
        bash = shutil.which("bash")
        self.assertIsNotNone(bash)
        for flag in ("--resolve-bot-threads", "--annotate", "--force"):
            with self.subTest(flag=flag):
                result = subprocess.run(
                    [bash, str(ROOT / "scripts/pr_threads_guard.sh"), "123", flag],
                    cwd=ROOT, env=dict(os.environ, PATH=""),
                    capture_output=True, text=True, check=False,
                )
                self.assertEqual(result.returncode, 2)
                self.assertIn("unsupported option", result.stderr)


if __name__ == "__main__":
    unittest.main()
