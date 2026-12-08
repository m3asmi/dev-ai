"""`<base>_staging`: the committed tasks of a base in one place to test (2026-12-05, 31 lost unmerged)."""

from __future__ import annotations

from pathlib import Path

from conftest import sh

from devai import commands


def committed(repo: Path, slug: str, name: str, text: str = "x\n") -> None:
    """Landed on its branch, not merged: descriptive documentation, which lands on its tests alone."""
    worktree = Path(commands.start(repo, slug, "g", [name], None, "claude", author_model="m").worktree)
    (worktree / name).write_text(text, encoding="utf-8")
    assert commands.check(repo, slug)["verdict"] == "pass"
    commands.land(repo, slug, f"docs: {slug}", merge=False)


def staged(repo: Path) -> list[str]:
    return sh(repo, "git", "log", "--format=%s", "main..main_staging").split()


def test_no_staging_branch_changes_nothing(repo: Path) -> None:
    committed(repo, "one", "one.md")
    assert commands.drop(repo, "one", destroy=True)["staging"] is None
    assert not (repo / ".dev-ai/staging/main").exists()


def test_staging_holds_the_committed_tasks_and_loses_a_dropped_one(repo: Path) -> None:
    sh(repo, "git", "branch", "main_staging")
    committed(repo, "one", "one.md")
    committed(repo, "two", "two.md")
    assert "dev-ai/one" in staged(repo) and "dev-ai/two" in staged(repo)
    record = commands.drop(repo, "one", destroy=True)
    assert record["staging"]["merged"] == ["two"] and "dev-ai/one" not in staged(repo)
    assert (repo / ".dev-ai/staging/main/two.md").is_file()


def test_a_conflict_is_named_and_the_others_still_go_in(repo: Path) -> None:
    sh(repo, "git", "branch", "main_staging")
    committed(repo, "one", "app.md", "a 1\n")
    committed(repo, "two", "app.md", "a 2\n")
    committed(repo, "three", "three.md")
    committed(repo, "four", "four.md")
    result = commands.drop(repo, "four", destroy=True)["staging"]
    assert (result["merged"], result["skipped"]) == (["one", "three"], ["two"])


def test_a_task_merged_by_hand_is_not_counted_again(repo: Path) -> None:
    sh(repo, "git", "branch", "main_staging")
    committed(repo, "one", "one.md")
    committed(repo, "two", "two.md")
    sh(repo, "git", "merge", "-q", "--no-ff", "-m", "by hand", "dev-ai/one")
    assert commands.drop(repo, "two", destroy=True)["staging"]["merged"] == []


def test_a_stranger_directory_there_is_left_alone(repo: Path) -> None:
    sh(repo, "git", "branch", "main_staging")
    (stranger := repo / ".dev-ai/staging/main").mkdir(parents=True)
    (stranger / "keep.txt").write_text("mine\n", encoding="utf-8")
    committed(repo, "one", "one.md")
    assert "not this repository's worktree" in commands.drop(repo, "one", destroy=True)["staging"]["error"]
    assert (stranger / "keep.txt").is_file()


def test_an_edit_in_staging_is_never_destroyed(repo: Path) -> None:
    sh(repo, "git", "branch", "main_staging")
    committed(repo, "one", "one.md")
    (repo / ".dev-ai/staging/main/note.txt").write_text("mine\n", encoding="utf-8")
    result = commands.drop(repo, "one", destroy=True)["staging"]
    assert "not rebuilt" in result["error"]
    assert (repo / ".dev-ai/staging/main/note.txt").read_text(encoding="utf-8") == "mine\n"
