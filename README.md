# dev-ai

Contain the work, prove the patch. A small deterministic tool for one developer
working with frontier models (Claude Code, Codex, OpenCode, oh-my-pi). It does not plan,
execute or route models: the harness does that. It keeps four promises. MIT licence (`LICENSE`).

| Promise | How |
|---|---|
| The work is contained | one branch and one worktree per task, `.dev-ai/worktrees/<NNN>-<slug>` in the checkout |
| The patch stays on target | every changed file must fall inside the task's `scope_paths` |
| The patch is tested | the host runs the repository's own test command on the exact patch |
| No change of behaviour lands unread | anything but descriptive documentation needs one review by another harness, its blocking findings confirmed or refuted with evidence |

## Quick start

You need Python 3.10 or later, git, and Claude Code, codex, opencode or oh-my-pi (`omp`). The review is read by another
harness when one is installed, else by yours with another model.

```
git clone https://github.com/m3asmi/dev-ai && cd dev-ai
bash scripts/install.sh          # the command, then asks for skills, rules, tools; --dry-run changes nothing
cd ~/my-project && dev-ai init --test-command "pytest -q"   # the command that runs your tests
```

Then, in your harness, from that repository: `/dev-ai <what you want done>` (`$dev-ai` in codex, `@dev-ai` in
opencode, `/skill:dev-ai` in oh-my-pi). The skill carries the task through `start`, `check`, `review` and `land`; `docs/howto.md` walks through
one. Claude Code reads `AGENTS.md` only where no `CLAUDE.md` stands: a `CLAUDE.md` of yours starts with
`@AGENTS.md`, or the note `init` wrote goes unread. A defect in dev-ai: open a GitHub issue with the exact command
and the message it printed.

## Use

```
dev-ai init --test-command "pytest -q"   # once per repository: dev-ai.json, the AGENTS.md note, .dev-ai/ excluded
dev-ai start fix-answer --goal "make the answer right" --paths src/app.py tests/ \
    --author claude --author-model claude-opus-5-5 --author-effort medium --delivery merge
cd <printed worktree>            # develop here, with the harness's model of your choice
dev-ai check                     # scope, tests, what needs a review — on the exact patch
dev-ai review --model gpt-6-sol  # beside the check: another harness reads the exact patch, its model named
dev-ai review --resolve 1 --resolution refuted --evidence "…"   # each blocking finding
dev-ai land -m "fix: the answer" --merge   # within the mandate recorded at start
dev-ai status                    # every task, its evidence against the repository, the next step; a last line to track use by
dev-ai scope-add src/other.py --reason "…"; dev-ai drop <task> [--destroy]   # no path: a dated decision, reviewed with
dev-ai clean [--yes]             # after merges: lists, then with --yes removes, landed worktrees and test databases
```

Every command runs under the harness's own permission rules, in the repository
where it runs (Permissions): its prompt is where the operator approves a
destruction; dev-ai asks for no terminal of its own and takes no flag as a
signature. Exit codes: `0` done, `1` blocked (the message says how to recover),
`2` the tool or git failed. Every command can be run again after any failure. A
worktree's ignored files that are not a cache are kept under `.dev-ai/tasks/<task>/kept/`. Never a push.
`start` names every open or committed task whose scope overlaps the new one's: resume it rather than start over.
From a task's 7th review run, `review` advises a split by frame-task or a hand-over; advice only, its verdict unchanged.

**Evidence is bound to the exact patch, its base and the test command that
judged it.** A check of another patch, on another base or under another
`test_command`, is stale: `status` says so, `land` refuses. If the base branch
moved, `land --merge` refuses until it is merged in the worktree and the patch
checked again; a commit landing merges nothing, and waits for no base. A review
needs no check and runs beside it: it is bound to the diff it read, its fingerprint
on a base that leaves the patch's files as they were.

**Models and mandate.** The harness chooses the author's model; `review --model`,
named every time, asks the reviewer's CLI for its own, and `--effort` (`high` unless named) for its
reasoning effort. dev-ai holds no model catalogue and observes none: the review records the model and
effort asked for and calls the one that answered
unknown. `start --delivery merge`, the operator's word and never assumed, lets
`land --merge` merge into the base and clean up; `commit`, the default, commits on the
branch only, as does a task from before mandates. Push and deployment are never in it.

**Staging.** Once the operator creates `<base>_staging` (`git branch 20.0_staging 20.0`), every `land` and
`drop` rebuilds it in `.dev-ai/staging/<base>`: the base, then each task of that base committed and
neither merged nor dropped, in number order, one that conflicts skipped and named. Test the committed tasks
there together, then merge the validated ones into the base. An edit left there stops the rebuild, never lost;
staging never fails a land or a drop, and dev-ai never pushes or merges it. It holds what each committed
task holds: a dropped task merged into another one's worktree stays in through that one.

## Review

`dev-ai review` is the one model call in the tool. Another harness than the author's
reads the exact patch, read-only, once, beside the check: `--author claude` is read by codex,
codex by claude, opencode and omp by codex unless `--reviewer` names another, its `--model` named every time, a harness's default being nobody's choice; the author's
own harness only with a model other than the recorded `--author-model`, which is refused everywhere. With no
`--reviewer` and the other harness's CLI not on `PATH`, the author's own harness reviews, under that same rule.
For oh-my-pi: `dev-ai review --reviewer omp --model <provider/model> --effort high`. Its headless run receives the
brief on stdin with `--no-tools`, leaving the launcher's approval policy in effect.
It answers in JSON, each finding with a file, a line, the failure scenario and
the evidence, and `dev-ai` computes the verdict: a `critical` or `high` finding
is `pending` until `review --resolve` records it `confirmed` (the patch fails;
fix, check, review again) or `refuted` with evidence; a run of the same patch never
erases a pending or confirmed finding, and a refuted one goes back to a reviewer: the next
`dev-ai review` sends it the patch and the author's evidence, in one call, and it answers
`maintained` (now confirmed) or `withdrawn`; any other answer leaves it open. Nobody types an
approval. A timeout, a provider error or an answer that is not the JSON
asked for is `unavailable`, never `pass`, and its message names every reviewer left to run
the command again with. The reviewer runs on its harness's login, never on `ANTHROPIC_API_KEY`.
The output is kept in `review.log`; `start --spec <file>` records up to 80 lines of invariants.

## For the agent

`dev-ai` instructs nobody; the repository does. The note is the `Working with
dev-ai` section of this repository's own `AGENTS.md`, live there rather than
quoted here: `dev-ai init` copies its bullets into the `AGENTS.md` of a repository
that uses dev-ai. One copy, and the tool obeys the note it hands out.

## Permissions

The flow runs unprompted for `status`, `start`, `check`, `scope-add` and `review`; `land`, which commits or
merges, asks (the owner, 2026-11-11), as `drop`, `clean` and `init` do, what destroys (2026-09-21), unless a broader rule of the
operator's own allows them (`Bash(dev-ai:*)` or `Bash(dev-ai land *)`, an earlier release's, is his to remove). Claude Code: the
operator's user settings, `~/.claude/settings.json`, where the installer adds them after his own, none changed,
a file of another shape left as it is and said, a write that fails ending the install: `"permissions": {"allow": ["Bash(dev-ai check *)", …]}` and
`"sandbox": {"excludedCommands": ["dev-ai *"]}`, so the reviewer reaches its login and `drop` is not a
sandboxed command that `autoAllowBashIfSandboxed` runs unasked; `dev-ai` without `*` matches the bare command
only. codex: `~/.codex/rules/dev-ai.rules`, a copy of `scripts/dev-ai.rules`, read in every project where a
project's own rules wait for codex to trust it: the five verbs `allow`, outside its sandbox, and `land`, `drop`, `clean`,
`init` `prompt` by default; `--allow-land` makes only `land` `allow` in the same managed file. Its strictest matching
rule wins, so a `forbidden` of his stands. opencode, which has no sandbox
and runs any command no rule asks about: `"dev-ai land *": "ask"`, `drop`, `clean` and `init` alike, added to
`~/.config/opencode/opencode.json` right after his last rule that allows the verb, as its last matching rule wins, so
every later rule of his still wins; none where his rules ask or deny it, his own key for it kept, an `opencode.jsonc` or another shape left as it is and said. `init` writes no
rule in a repository: Claude's trust prompt warned on every one that held them (the owner, 2026-11-04), and codex
read none it did not trust. oh-my-pi: the installer offers `scripts/omp-rules.json` as global `bash.patterns`,
using `omp config` for the default profile only when the native rule list is empty; it leaves existing custom rules
untouched and reports them. In a custom profile or existing list, merge these rules yourself, keeping your stricter
rules first: OMP uses first-match order. Bare `land`, `drop`, `clean` and `init` and their arguments prompt.
These patterns govern the bash tool, not a sandbox; keep `tools.approval.eval` at `prompt` or `deny` if using eval.
Whatever the harness, run each `dev-ai` command bare: behind `cd …&&`, `env`, a
redirect or `&`, no rule matches it, and Claude Code's sandbox keeps a call with a `cd` or a redirect.

## Install

`bash scripts/install.sh` installs; `--dry-run` prints what it would change and changes nothing. For Codex,
`--allow-land` installs an opt-in managed rule that allows `dev-ai land`: where approvals are off, codex refuses a
`prompt` before the command runs. The installer says what codex's checker decides for a bare `dev-ai land` over the rules there, a rule on its arguments aside,
never that a session lands: one already open keeps the rules it started with, and its harness's policy still decides;
`drop`, `clean` and `init` still prompt, and an operator's stricter rule still wins. An ordinary
reinstall keeps this choice when the installed rules still match the known managed variant;
`--prompt-land` restores the default prompt; both flags explicitly opt in, including with `--managed`. A custom rule or symlink is left
untouched for the operator to update. It links
the main checkout's `bin/dev-ai` onto `PATH` as `dev-ai`, copies `docs/skill.md` from `main`'s commit
where Claude Code, codex (`~/.agents/skills`, its docs), opencode (`~/.config/opencode/skills`) and oh-my-pi
(`~/.omp/agent/skills`, default profile) read skills:
`/dev-ai`, `$dev-ai` in codex, `@dev-ai` in opencode, `/skill:dev-ai` in oh-my-pi, is the one entry point; beside it `skills/frame-task`, which
frames a task before `start`. It deletes nothing: what an earlier release wrote stays where it is,
the operator's to remove. At the command's path it replaces nothing either: whatever stands there, but the link
an install wrote (an earlier one's, to `dev-ai.stable`, is re-pointed, that worktree named for him to remove), is refused, his to move; a skill or rules file of his that is a link is left, said. It adds each harness's rules (Permissions). It names rtk and context-mode when absent,
with their own install command, and runs neither. The skill for each harness found, each one's rules and the context tools
are each asked on stdin, `[Y/n]`: no answer keeps yes, and `--yes` asks nothing. `--managed` installs the command,
skills and an absent Codex rule without prompts or other rule edits. Existing Codex rules stay unless a policy flag is explicit;
custom files stay; cooperative updates retain ACLs/attributes and check identity before atomic rename. New-path collisions fail. Tasks use their
worktrees, so the main checkout holds `main`: what lands there, or a `git pull` brings, runs at once (the owner,
2026-11-12). The launcher ignores Python bytecode caches; keep this checkout on `main`, with no hand edits.

To update: `git pull`; rerun for new skills/rules. `--expected-revision=SHA` checks `main` before writes. No tag to make or push.

## Configure

`dev-ai.json` at the repository root, read from the **main checkout**, never from
the task's worktree: a patch cannot change the test command that judges it. The test
files and their configuration are part of the patch, and reviewed with it. `dev-ai init
--test-command "…"` writes it; a dev-pipeline `dp-project.json` is not read.

| Key | Meaning |
|---|---|
| `test_command` | required; one command, run with the worktree as working directory, `DEV_AI_WORKTREE` and `DEV_AI_TASK` exported. Several suites and any scanner the repository wants are chained here: `"unit && e2e && semgrep --config auto --error ."` (gitleaks, trivy alike) — `dev-ai` runs no scanner itself |
| `test_timeout` | seconds for that whole command, default 1800 |
| `review_timeout` | seconds, default 900 |
| `base` | branch tasks start from; default: the main checkout's current branch |
| `disposable` | globs over `<worktree>/<path>` of what the suite writes and git ignores (`["*/.next/*", "*.tsbuildinfo"]`), which `drop`, `land` and `clean` may delete beside the usual caches; every other ignored file is kept. Written by `init --disposable`, from the agent that read the repository |
| `test_databases` | a regex of the names of the databases the test command leaves, e.g. `^oai_dp_(ci\|e2e)_`; `dev-ai clean --yes` drops those no session uses; unset, it touches none |

## What is recorded, and what is next

Under `.dev-ai/` in the main checkout, excluded from git locally: one directory
per task, and `log.jsonl`, one row per command with its time, outcome, tool
version and, when blocked, the kind of blocker. Preparation, run and waiting
times fall out of those rows, and so does which check ever fired. Formats,
invariants and the threat model: `docs/design.md`. The budget, enforced as tests:
`AGENTS.md`. Tracking your own use, and what is not planned: `docs/roadmap.md`. Measures name
repositories by role: *the bench* is the Odoo addons repository dev-ai was
measured on first; the others are a localisation repository and a Next.js site.
