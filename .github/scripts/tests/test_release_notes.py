"""릴리스 노트 해석(deploy_release_notes)과 테스트 빌드 노트(test_build_notes) 단위 테스트
실행: python3 -m unittest discover -s .github/scripts/tests -t .github/scripts -p "test_*.py"
"""
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

SCRIPTS_DIRECTORY = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS_DIRECTORY))
import deploy_release_notes  # noqa: E402
import test_build_notes  # noqa: E402

CHANGELOG_WITH_ENTRY = {
    "metadata": {"currentVersion": "1.0.0", "totalReleases": 1},
    "releases": [{"version": "1.0.0", "parsed_changes": {"a": {"title": "새 기능", "items": ["영상 저장"]}}}],
}


def run_git(repo: str, *arguments: str) -> None:
    subprocess.run(["git", *arguments], cwd=repo, check=True, capture_output=True)


def commit_file(repo: str, name: str, message: str) -> None:
    Path(repo, name).write_text(name, encoding="utf-8")
    run_git(repo, "add", name)
    run_git(repo, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-m", message)


class IssueNumberExtractionTest(unittest.TestCase):
    def test_collects_from_url_merge_branch_and_subject(self):
        log = "\n".join([
            "필드 개선 : feat : 내용 https://github.com/o/r/issues/62",
            "Merge pull request #87 from o/20261202_#62_기능개선_x",
            "Merge pull request #86 from o/20261203_#82_기능추가_y",
            "중계 프리셋 #79 반영",
        ])
        self.assertEqual(test_build_notes.extract_issue_numbers(log), ["62", "82", "79"])

    def test_pull_request_number_in_merge_subject_is_not_an_issue(self):
        self.assertEqual(test_build_notes.extract_issue_numbers("Merge pull request #87 from o/main"), [])


class DefaultBranchBuildNotesTest(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.repo = self.directory.name
        run_git(self.repo, "init", "-q", "-b", "main")
        commit_file(self.repo, "a", "초기 : chore : 시작")
        # 마지막 배포 지점 = origin/deploy
        run_git(self.repo, "update-ref", "refs/remotes/origin/deploy", "HEAD")
        commit_file(self.repo, "b", "영상 저장 : feat : 저장 버튼 https://github.com/o/r/issues/64")
        commit_file(self.repo, "c", "버전 정보 관리: chore: 버전 0.2.0 [skip ci]")

    def tearDown(self):
        self.directory.cleanup()

    def test_default_branch_uses_deploy_branch_tip_as_base(self):
        base = test_build_notes.pick_base_ref(self.repo, "HEAD", "main", "main", "develop", "deploy")
        self.assertEqual(base, "origin/deploy")

    def test_notes_list_commits_and_issues_since_last_deploy(self):
        output = str(Path(self.repo, "notes.txt"))
        exit_code = test_build_notes.main(["write", "--target", "firebase", "--output", output, "--branch", "main",
                                           "--commit", "HEAD", "--repo-root", self.repo, "--repo", ""])
        text = Path(output).read_text(encoding="utf-8")
        self.assertEqual(exit_code, 0)
        self.assertIn("저장 버튼", text)
        self.assertIn("- #64", text)
        self.assertNotIn("버전 0.2.0", text)  # 버전 기록 커밋은 제외

    def test_notes_fit_firebase_character_limit(self):
        for index in range(60):
            commit_file(self.repo, f"f{index}", f"기능 {index} : feat : " + "가" * 100)
        output = str(Path(self.repo, "notes.txt"))
        test_build_notes.main(["write", "--target", "firebase", "--output", output, "--branch", "main",
                               "--commit", "HEAD", "--repo-root", self.repo, "--repo", ""])
        self.assertLessEqual(len(Path(output).read_text(encoding="utf-8")), 4000)


class ReleaseNotesResolutionTest(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.previous_directory = os.getcwd()
        os.chdir(self.directory.name)
        run_git(".", "init", "-q", "-b", "main")
        commit_file(".", "a", "초기 : chore : 시작")
        commit_file(".", "b", "영상 저장 : feat : 저장 버튼")
        self.output_path = Path("notes.txt")

    def tearDown(self):
        os.chdir(self.previous_directory)
        self.directory.cleanup()

    def test_changelog_entry_wins(self):
        Path("CHANGELOG.json").write_text(json.dumps(CHANGELOG_WITH_ENTRY), encoding="utf-8")
        source = deploy_release_notes.resolve_release_notes("1.0.0", self.output_path, "고정", "deploy")
        self.assertEqual(source, "changelog")
        self.assertIn("영상 저장", self.output_path.read_text(encoding="utf-8"))

    def test_deploy_pull_request_body_is_recorded_when_changelog_misses_version(self):
        Path("CHANGELOG.json").write_text(json.dumps(CHANGELOG_WITH_ENTRY), encoding="utf-8")
        pull_request = {"number": 75, "body": "## Summary by CodeRabbit\n\n* **개선**\n  * 소리 없이 자동 확정\n"}
        with mock.patch.object(deploy_release_notes, "fetch_merged_deploy_pull_request", return_value=pull_request):
            source = deploy_release_notes.resolve_release_notes("1.0.1", self.output_path, "고정", "deploy")
        self.assertEqual(source, "pull_request")
        self.assertIn("소리 없이 자동 확정", self.output_path.read_text(encoding="utf-8"))

    def test_commit_list_replaces_fixed_text_with_warning(self):
        with mock.patch.object(deploy_release_notes, "fetch_merged_deploy_pull_request", return_value=None):
            source = deploy_release_notes.resolve_release_notes("9.9.9", self.output_path, "고정", "deploy")
        self.assertEqual(source, "commits")
        self.assertIn("저장 버튼", self.output_path.read_text(encoding="utf-8"))

    def test_fixed_text_only_when_nothing_else_exists(self):
        run_git(".", "checkout", "-q", "--orphan", "empty")
        run_git(".", "rm", "-rqf", ".")
        with mock.patch.object(deploy_release_notes, "fetch_merged_deploy_pull_request", return_value=None), \
                mock.patch.object(deploy_release_notes, "collect_commit_lines", return_value=[]):
            source = deploy_release_notes.resolve_release_notes("9.9.9", self.output_path, "고정", "deploy")
        self.assertEqual(source, "fixed_text")
        self.assertEqual(self.output_path.read_text(encoding="utf-8").strip(), "고정")


if __name__ == "__main__":
    unittest.main()
