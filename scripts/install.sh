#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="$(dirname "$(git -C "$HERE" rev-parse --path-format=absolute --git-common-dir)")"
OLD="$(dirname "$REPO")/dev-ai.stable"  # the worktree installs put there before 2026-11-12, its link ours
BIN="${DEV_AI_BIN:-$HOME/.local/bin/dev-ai}"
say() { printf '%s\n' "$*"; }
act() { if [ -n "$APPLY" ]; then say "  $1"; else say "  would $1"; fi; }
applying() { [ -n "$APPLY" ]; }  # a bare `[ -n "$APPLY" ] && cmd` would end a function on 1
APPLY=1 ASK=1 LAND_MODE=auto MANAGED=0 EXPECTED=""
for arg in "$@"; do case "$arg" in --dry-run) APPLY="" ;; --yes) ASK="" ;; --managed) ASK="" MANAGED=1 ;;
    --allow-land) LAND_MODE=allow ;; --prompt-land) LAND_MODE=prompt ;;
    --expected-revision=*) EXPECTED=${arg#*=}; [[ $EXPECTED =~ ^[0-9a-f]{40}$ ]] || { say "expected revision must be a full commit ID"; exit 1; } ;;
    *) say "usage: install.sh [--dry-run] [--yes|--managed] [--allow-land|--prompt-land] [--expected-revision=SHA]"; exit 1 ;; esac; done
wants() {  # <question>: yes unless answered n; read on stdin, an empty answer or none keeps yes, --yes asks nothing
    local answer=""
    if [ -n "$ASK" ]; then printf '%s [Y/n] ' "$1"; read -r answer || echo; fi
    case "$answer" in [nN]*) return 1 ;; *) return 0 ;; esac
}
REV="$(git -C "$REPO" rev-parse --verify --quiet 'refs/heads/main^{commit}')" || { say "no branch main in $REPO"; exit 1; }
[ -z "$EXPECTED" ] || [ "$REV" = "$EXPECTED" ] || { say "main differs from the expected revision"; exit 1; }
TAG="$(git -C "$REPO" describe --tags --always "$REV")"  # a name to read, never what is checked out
say "dev-ai $TAG from $REPO${APPLY:+ (applying)}"
LINK="$(readlink "$BIN" 2>/dev/null || true)"
[ ! -e "$BIN" ] && [ ! -L "$BIN" ] || [ "$LINK" = "$REPO/bin/dev-ai" ] || [ "$LINK" = "$OLD/bin/dev-ai" ] || {
    say "$BIN is not the link this install writes: move it, or name another with DEV_AI_BIN"; exit 1; }
if [ "$LINK" = "$REPO/bin/dev-ai" ]; then
    say "  $BIN already points at $REPO"
elif [ "$LINK" = "$OLD/bin/dev-ai" ]; then
    act "re-point $BIN from $OLD to $REPO"
    if applying; then [ "$(readlink "$BIN")" = "$LINK" ] || { say "$BIN changed: inspect it before retrying"; exit 1; }; ln -sfnT "$REPO/bin/dev-ai" "$BIN"; fi
else
    act "link $BIN -> $REPO/bin/dev-ai"
    if applying; then mkdir -p "$(dirname "$BIN")"; ln -sT "$REPO/bin/dev-ai" "$BIN"; fi
fi
[ ! -d "$OLD" ] || say "  $OLD is no longer used: git -C $REPO worktree remove $OLD, yours to run"
managed_file() (  # <destination> <git path> <original stat>
    local copy
    copy="$(mktemp "$(dirname "$1")/.dev-ai.XXXXXXXX")"
    trap 'rm -f -- "$copy"' EXIT
    git -C "$REPO" show "$REV:$2" > "$copy"
    if [ -z "$3" ]; then chmod =rw "$copy"; ln -T -- "$copy" "$1" || { say "$1 could not be published: inspect it before retrying"; exit 1; }
    else
        [ -f "$1" ] && [ ! -L "$1" ] && [ -O "$1" ] || { say "$1 is not an owned regular file: inspect it"; exit 1; }
        cp --attributes-only --preserve=mode,ownership,xattr --no-dereference -- "$1" "$copy"
        [ "$(stat -c '%d:%i:%h:%s:%y:%z %u:%g %a' -- "$1")" = "$3" ] || {
            say "$1 changed: inspect it before retrying"; exit 1; }
        mv -T -- "$copy" "$1"
    fi
)
shipped_skill() {  # Match only this explicit path's committed history through the pinned release.
    local revision; [ -f "$1" ] || return 1
    while read -r revision; do
        git -C "$REPO" show "$revision:$2" 2>/dev/null | cmp -s - "$1" && return 0
    done < <(git -C "$REPO" log --first-parent --format=%H "$REV" -- "$2")
    return 1
}
install_file() {  # <harness home> <label> <what> <destination> <git path> [managed rule]
    [ -d "$1" ] || { say "  $2 not installed, skipped"; return 0; }
    git -C "$REPO" cat-file -e "$REV:$5" 2>/dev/null || { say "  $2: $TAG carries no $5, land it on main first"; return 0; }
    local before=""; [ "$MANAGED" = 0 ] || before="$(stat -c '%d:%i:%h:%s:%y:%z %u:%g %a' -- "$4" 2>/dev/null || true)"
    if [ "$MANAGED" = 0 ] || [ -n "$before" ]; then
        if [ -L "$4" ] || { [ "$MANAGED" = 1 ] && [ "${6:-}" = managed ] && [ "$LAND_MODE" = auto ]; }; then
            say "  $2 $3: existing $4 left as it is: his to update"; return 0
        elif { [ "$MANAGED" = 1 ] && [ "${6:-}" != managed ] && ! shipped_skill "$4" "$5"; } || { [ "${6:-}" = managed ] && [ -f "$4" ] &&
            ! git -C "$REPO" show "$REV:scripts/dev-ai.rules" 2>/dev/null | cmp -s - "$4" &&
            ! git -C "$REPO" show "$REV:scripts/dev-ai-allow-land.rules" 2>/dev/null | cmp -s - "$4"; }; then
            say "  $2 $3: $4 has custom content, left as it is: his to update"; return 0
        elif [ -f "$4" ] && git -C "$REPO" show "$REV:$5" | cmp -s - "$4"; then
            say "  $2 $3 already current"; return 0
        fi
    fi
    wants "Install the $3 for $2?" || { say "  $2 $3 skipped"; return 0; }
    act "copy $TAG's $5 to $4"
    if applying; then
        mkdir -p "$(dirname "$4")"
        if [ "$MANAGED" = 1 ]; then managed_file "$4" "$5" "$before"
        else git -C "$REPO" show "$REV:$5" > "$4"; fi
    fi
}
OPENCODE="$HOME/.config/opencode" OMP="$HOME/.omp/agent"
for skill in "dev-ai docs/skill.md" "frame-task skills/frame-task/SKILL.md"; do read -r name file <<< "$skill"
    install_file "$HOME/.claude" "Claude Code" "$name skill" "$HOME/.claude/skills/$name/SKILL.md" "$file"
    install_file "$HOME/.codex" "codex" "$name skill" "$HOME/.agents/skills/$name/SKILL.md" "$file"  # its docs
    install_file "$OPENCODE" "opencode" "$name skill" "$OPENCODE/skills/$name/SKILL.md" "$file"
    install_file "$OMP" "oh-my-pi" "$name skill" "$OMP/skills/$name/SKILL.md" "$file"
done
CODEX_RULES=scripts/dev-ai.rules
CODEX_TARGET="$HOME/.codex/rules/dev-ai.rules"
if [ "$LAND_MODE" = allow ] || { [ "$MANAGED" = 0 ] && [ "$LAND_MODE" = auto ] && [ -f "$CODEX_TARGET" ] && [ ! -L "$CODEX_TARGET" ] &&
    git -C "$REPO" show "$REV:scripts/dev-ai-allow-land.rules" 2>/dev/null | cmp -s - "$CODEX_TARGET"; }; then
    CODEX_RULES=scripts/dev-ai-allow-land.rules
fi
install_file "$HOME/.codex" "codex" "dev-ai rules" "$CODEX_TARGET" "$CODEX_RULES" managed
POLICY=(); for file in "$HOME/.codex/rules/"*.rules; do [ ! -f "$file" ] || POLICY+=(--rules "$file"); done
if [ "${#POLICY[@]}" -gt 0 ] && command -v codex >/dev/null; then
    case "$(codex execpolicy check "${POLICY[@]}" dev-ai land 2>/dev/null | sed -n 's/.*"decision":"\([a-z]*\)"}$/\1/p')" in
        allow) say "  codex allows a bare 'dev-ai land', a rule on its arguments aside; unproven: a new session's policy decides" ;;
        prompt) say "  codex asks for a bare 'dev-ai land': BLOCKED where approvals are off; --allow-land, then a new session" ;;
        forbidden) say "  codex forbids a bare 'dev-ai land'" ;; *) say "  codex: 'dev-ai land' not decided or not evaluated" ;; esac
fi
RULES=""  # Claude Code's allow rules for five verbs and its sandbox exclusion (README, Permissions)
if [ "$MANAGED" = 0 ] && [ -d "$HOME/.claude" ]; then wants "Add dev-ai's Claude Code rules?" && RULES=1 || say "  Claude Code rules skipped"; fi
[ -z "$RULES" ] || python3 -I - "$HOME/.claude/settings.json" "$APPLY" <<'PY' || { say "  Claude Code rules not written, the error above: fix it, then install again"; exit 1; }
import json, os, sys, tempfile
path, apply = os.path.realpath(sys.argv[1]), sys.argv[2] == "1"  # a link is kept: its target is written
verbs = ("status", "start", "check", "scope-add", "review")  # never land (the owner, 2026-11-11), drop, clean, init
try:  # after his own, none changed; another shape is said, an I/O error fails the install (the owner, 2026-11-04)
    data, added = json.load(open(path, encoding="utf-8")) if os.path.exists(path) else {}, 0
    for section, key, rules in (("permissions", "allow", [f"Bash(dev-ai {v} *)" for v in verbs]),
                                ("sandbox", "excludedCommands", ["dev-ai *"])):
        held = data.setdefault(section, {}).setdefault(key, [])
        held += (new := [rule for rule in rules if rule not in held]) if all(  # TypeError unless a list of strings
            isinstance(rule, str) for rule in held) else None
        added += len(new)
    text = json.dumps(data, indent=2, ensure_ascii=False, allow_nan=False) + "\n"  # plain JSON, or ValueError
    print(f"  {'' if apply else 'would '}add {added} Claude Code rules to {path}" if added else "  rules already there")
    if added and apply:  # a new 0600 file of its own, swapped in: never a half-written one (codex, task 006)
        fd, copy = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".settings-dev-ai-")
        with os.fdopen(fd, "w", encoding="utf-8") as out: out.write(text)
        os.replace(copy, path)
except (ValueError, AttributeError, TypeError) as error:  # not plain JSON, or not the shape these rules fit
    print(f"  {path} left as it is ({error}): the rules are in the README (Permissions)")
PY
if [ "$MANAGED" = 0 ] && [ -d "$OPENCODE" ] && wants "Add dev-ai's opencode rules?"; then
python3 -I - "$OPENCODE/opencode.json" "$APPLY" <<'PY' || { say "  opencode rules not written, the error above: fix it, then install again"; exit 1; }
import fnmatch, json, os, sys, tempfile
path, apply = os.path.realpath(sys.argv[1]), sys.argv[2] == "1"
try:
    if os.path.exists(sys.argv[1] + "c"): raise ValueError("an opencode.jsonc stands beside it")  # beside the link
    data = json.load(open(path, encoding="utf-8")) if os.path.exists(path) else {}
    held = data.setdefault("permission", {}).setdefault("bash", {})
    if not isinstance(held, dict): raise TypeError("its bash permission is not a map of patterns")
    rules, new = list(held.items()), []
    for key in (f"dev-ai {v} *" for v in ("land", "drop", "clean", "init")):
        hits = [i for i, (k, _) in enumerate(rules) if fnmatch.fnmatchcase(key[:-1] + "x", k)]
        if key not in held and (not hits or rules[hits[-1]][1] == "allow"):  # his ask, deny or own key stands
            rules.insert(hits[-1] + 1 if hits else 0, (key, "ask")); new.append(key)
    held.clear(); held.update(rules)
    text = json.dumps(data, indent=2, ensure_ascii=False, allow_nan=False) + "\n"
    print(f"  {'' if apply else 'would '}add {len(new)} opencode rules to {path}" if new else "  rules already there")
    if new and apply:
        fd, copy = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".opencode-dev-ai-")
        with os.fdopen(fd, "w", encoding="utf-8") as out: out.write(text)
        os.replace(copy, path)
except (ValueError, AttributeError, TypeError) as error:
    print(f"  {path} left as it is ({error}): the rules are in the README (Permissions)")
PY
elif [ -d "$OPENCODE" ]; then say "  opencode rules skipped"; fi
if [ "$MANAGED" = 0 ] && [ -d "$OMP" ] && wants "Add dev-ai's oh-my-pi rules?"; then
    act "configure oh-my-pi bash.patterns if empty (custom rules: see README, Permissions)"
    if applying; then policy="$(git -C "$REPO" show "$REV:scripts/omp-rules.json")"
        if command -v omp >/dev/null && [ "$(omp config path)" = "$OMP" ] &&
            state="$(omp config list --scope global --json | python3 -I -c 'import json,sys; held=json.load(sys.stdin).get("bash.patterns",{"value":[]})["value"]; print("current" if held==json.loads(sys.argv[1]) else "empty" if held==[] else "custom")' "$policy")"; then
            case "$state" in empty) omp config set bash.patterns "$policy" >/dev/null || { say "  oh-my-pi rules not written: see README, Permissions"; exit 1; } ;; current) say "  oh-my-pi rules already there" ;; *) say "  oh-my-pi custom rules left as they are: see README" ;; esac
        else say "  oh-my-pi rules not installed: cannot read the default OMP configuration; see README, Permissions"; fi
    fi
fi
suggest() {  # <probe> <label> <gain> <the project's own install command>
    if eval "$1" >/dev/null 2>&1; then say "  $2 present"; return 0; fi
    say "  $2 missing, $3; to install it:"
    say "    $4"
}
if [ "$MANAGED" = 0 ] && wants "Look for rtk and context-mode, which keep a harness's context small?"; then
    suggest 'command -v rtk' "rtk" "81.9 % of tool output kept out of context, then rtk init -g" \
        'curl -fsSL https://raw.githubusercontent.com/rtk-ai/rtk/refs/heads/master/install.sh | sh'
    suggest 'grep -q "\"context-mode@" "$HOME/.claude/plugins/installed_plugins.json"' "context-mode (Claude Code)" \
        "72 % of a session kept out of context" \
        'claude plugin marketplace add mksglu/context-mode && claude plugin install context-mode@context-mode'
fi
applying || say "dry run: nothing changed. Run it without --dry-run to install."
