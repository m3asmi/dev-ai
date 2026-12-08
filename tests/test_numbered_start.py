"""Numbered worktrees, the related tasks `start` names, the advice after many reviews, staging that never fails."""

from __future__ import annotations

import json
from pathlib import Path

import pytest
from conftest import sh
from test_review import CLAIMS_PASS_HOLDS_HIGH, MODEL, PASS, reviewable_task, reviewer_says

from devai import cli, commands, gitops
from devai.task import load

ADVICE = "split it with frame-task"


def started(repo: Path, slug: str, *paths: str) -> str:
    assert cli.main(["start", slug, "--goal", "g", "--paths", *paths, "--author-model", "m"], repo) == 0
    return load(repo, slug).worktree


def landed(repo: Path, slug: str, name: str) -> Path:
    """Committed on its branch, not merged: descriptive documentation lands on its tests alone."""
    worktree = Path(load(repo, slug).worktree)
    (worktree / name).write_text("x\n", encoding="utf-8")
    assert commands.check(repo, slug)["verdict"] == "pass"
    commands.land(repo, slug, f"docs: {slug}", merge=False)
    return worktree


def test_a_worktree_is_named_by_its_number_its_branch_by_its_slug(repo: Path) -> None:
    """Invariant 1: two tasks named alike sort apart; every consumer reads the recorded path, never the slug."""
    first, second = started(repo, "one", "a.md"), started(repo, "two", "b.md")
    under = (repo / ".dev-ai/worktrees").resolve()
    assert (first, second) == (str(under / "001-one"), str(under / "002-two"))
    assert sh(Path(second), "git", "rev-parse", "--abbrev-ref", "HEAD").strip() == "dev-ai/two"
    old = under / "two"  # a task opened before numbering: its recorded worktree stands, check and land read it
    sh(repo, "git", "worktree", "move", second, str(old))
    record = repo / ".dev-ai/tasks/two/task.json"
    record.write_text(json.dumps({**json.loads(record.read_text(encoding="utf-8")), "worktree": str(old)}))
    landed(repo, "one", "a.md")
    assert landed(repo, "two", "b.md") == old
    sh(repo, "git", "merge", "-q", "--no-edit", "dev-ai/one", "dev-ai/two")
    assert commands.clean(repo, True) == 0  # clean finds both, the numbered one and the one on record
    assert not Path(first).exists() and not old.exists()


def test_start_names_every_open_or_committed_task_whose_scope_overlaps(
    repo: Path, capsys: pytest.CaptureFixture[str]) -> None:
    """Invariant 2: printed, never blocking; dropped and merged tasks, and disjoint scopes, are never named."""
    started(repo, "open-one", "src/app.py")
    started(repo, "done", "src/notes.md")
    landed(repo, "done", "src/notes.md")
    started(repo, "gone", "src")
    commands.drop(repo, "gone", destroy=True)
    started(repo, "merged", "src/m.md")
    landed(repo, "merged", "src/m.md")
    started(repo, "stacked", "src/s.md", "--base", "dev-ai/merged")  # its base, a branch clean deletes once merged
    landed(repo, "stacked", "src/s.md")
    sh(repo, "git", "merge", "-q", "--no-edit", "dev-ai/stacked")  # merged by hand: on record as committed only
    assert commands.clean(repo, True) == 0 and not gitops.git(repo, "branch", "--list", "dev-ai/merged").strip()
    started(repo, "near", "srcx")  # a sibling name, not a directory below: no overlap
    capsys.readouterr()
    worktree = started(repo, "wide", "./src/")
    out = capsys.readouterr().out
    assert f"001 open-one open, worktree {load(repo, 'open-one').worktree}" in out
    assert f"002 done committed, worktree {load(repo, 'done').worktree}" in out
    assert "resume it instead of starting over" in out and Path(worktree).is_dir()
    assert not any(name in out for name in ("gone", "merged", "stacked", "near", "006"))
    started(repo, "elsewhere", "docs")
    assert "resume" not in capsys.readouterr().out


def test_start_names_tasks_beneath_a_scope_of_the_whole_repository(
    repo: Path, capsys: pytest.CaptureFixture[str]) -> None:
    """Invariant 2 (codex): a scope of the repository root overlaps every path, whichever side holds it."""
    started(repo, "deep", "src/app.py")
    capsys.readouterr()
    started(repo, "everything", ".")
    assert "001 deep open" in capsys.readouterr().out
    started(repo, "after", "docs/a.md")
    assert "002 everything open" in capsys.readouterr().out


def test_a_numbered_path_an_older_worktree_holds_is_skipped(repo: Path) -> None:
    """Invariant 1 (codex): an older task whose slug is shaped 001-foo holds that path; foo takes the next free one."""
    held = repo / ".dev-ai/worktrees/001-foo"
    held.mkdir(parents=True)
    started(repo, "foo", "f.md")
    assert load(repo, "foo").number == 2 and load(repo, "foo").worktree.endswith("002-foo") and held.is_dir()


def test_start_skips_an_open_task_merged_by_hand(repo: Path, capsys: pytest.CaptureFixture[str]) -> None:
    """Invariant 2 (codex, task 007): an open task's own commits merged by hand make it merged; with none, named."""
    worktree = Path(started(repo, "hand", "src/h.md"))
    (worktree / "src/h.md").write_text("x\n", encoding="utf-8")
    sh(worktree, "git", "add", "-A")
    sh(worktree, "git", "commit", "-qm", "hand")
    sh(repo, "git", "merge", "-q", "--no-edit", "dev-ai/hand")
    started(repo, "idle", "src/i.md")
    capsys.readouterr()
    started(repo, "later", "src")
    out = capsys.readouterr().out
    assert "hand" not in out and "002 idle open" in out


def test_clean_removes_a_merged_worktree_left_on_a_detached_head(repo: Path) -> None:
    """Clean (codex, task 007): a detached worktree is linked to its own undropped task by its recorded path."""
    started(repo, "det", "d.md")
    worktree = landed(repo, "det", "d.md")
    sh(repo, "git", "merge", "-q", "--no-edit", "dev-ai/det")
    sh(worktree, "git", "checkout", "-q", "--detach")
    started(repo, "early", "e.md")  # not merged: its detached worktree, on a commit of the base, stays
    early = landed(repo, "early", "e.md")
    sh(early, "git", "checkout", "-q", "--detach", "main")
    started(repo, "other", "o.md")  # a record placed at twin's path too: no detached worktree is linked to either
    started(repo, "twin", "t.md")
    twin = landed(repo, "twin", "t.md")
    sh(repo, "git", "merge", "-q", "--no-edit", "dev-ai/twin")
    sh(twin, "git", "checkout", "-q", "--detach")
    record = repo / ".dev-ai/tasks/other/task.json"
    record.write_text(json.dumps({**json.loads(record.read_text(encoding="utf-8")), "worktree": str(twin)}))
    started(repo, "gone", "g.md")  # landed, merged, dropped: a detached worktree made later at its path is not its
    freed = landed(repo, "gone", "g.md")
    sh(repo, "git", "merge", "-q", "--no-edit", "dev-ai/gone")
    commands.drop(repo, "gone", destroy=True)
    sh(repo, "git", "worktree", "add", "-q", "--detach", str(freed), "main")
    assert commands.clean(repo, True) == 0 and not worktree.exists() and early.exists() and twin.exists()
    assert freed.exists()


def test_start_names_the_unmerged_task_it_stacks_on(repo: Path, capsys: pytest.CaptureFixture[str]) -> None:
    """Invariant 2 (codex): based on another task's unmerged branch, its head is in this base, and it is still named."""
    started(repo, "under", "src/u.md")
    landed(repo, "under", "src/u.md")
    capsys.readouterr()
    started(repo, "over", "src/u.md", "--base", "dev-ai/under")
    assert f"001 under committed, worktree {load(repo, 'under').worktree}" in capsys.readouterr().out


def test_clean_never_takes_an_open_worktree_for_an_older_task_at_the_same_path(repo: Path) -> None:
    """Invariant 1 (codex): an older, unnumbered task named 002-foo, landed then dropped, recorded the path a new 002
    foo now holds; clean matches a worktree to the task whose branch it has checked out, and keeps the open one."""
    started(repo, "002-foo", "f.md")
    landed(repo, "002-foo", "f.md")
    commands.drop(repo, "002-foo", destroy=True)
    under, record = (repo / ".dev-ai/worktrees").resolve(), repo / ".dev-ai/tasks/002-foo/task.json"
    old = {key: value for key, value in json.loads(record.read_text(encoding="utf-8")).items() if key != "number"}
    record.write_text(json.dumps({**old, "worktree": str(under / "002-foo")}), encoding="utf-8")
    started(repo, "pad", "p.md")
    assert started(repo, "foo", "f.md") == str(under / "002-foo")
    assert commands.clean(repo, True) == 0
    assert (under / "002-foo").is_dir() and gitops.git(repo, "branch", "--list", "dev-ai/foo").strip()


def test_from_the_seventh_review_run_the_output_advises_a_split(
    repo: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]) -> None:
    """Invariant 3: advice only, the verdict and the exit code as they were (2026-12-08: late reviews still find)."""
    worktree = reviewable_task(repo)
    reviewer_says(monkeypatch, PASS)
    for _ in range(6):
        assert cli.main(["review", "--model", MODEL], cwd=worktree) == 0
    assert ADVICE not in capsys.readouterr().out
    reviewer_says(monkeypatch, CLAIMS_PASS_HOLDS_HIGH)
    assert cli.main(["review", "--model", MODEL], cwd=worktree) == 1
    out = capsys.readouterr().out
    assert ADVICE in out and "hand it to the operator" in out and "review pending by codex" in out
    assert cli.main(["review", "--resolve", "1", "--resolution", "refuted", "--evidence", "x"], cwd=worktree) == 1
    assert ADVICE not in capsys.readouterr().out  # a resolution is no review run


def test_a_staging_path_that_cannot_be_resolved_never_fails_the_drop(
    repo: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    """Invariant 4: resolving the staging worktree's path is inside the try that returns {"error": …}."""
    sh(repo, "git", "branch", "main_staging")
    started(repo, "one", "one.md")

    def unreadable(root: Path) -> Path:
        raise OSError("state directory unreadable")

    monkeypatch.setattr(commands, "state_dir", unreadable)
    record = commands.drop(repo, "one", destroy=True)
    assert record["staging"]["error"] == "state directory unreadable"
    assert not gitops.git(repo, "branch", "--list", "dev-ai/one").strip()
