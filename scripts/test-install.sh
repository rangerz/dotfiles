#!/usr/bin/env bash
# Self-check for the top-level install.sh/uninstall.sh and the cloud SessionStart hook,
# run against a throwaway HOME with stub modules (no network, no real files touched)
set -euo pipefail

CUR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$CUR_DIR/.."
TMP_HOME="$(mktemp -d)"
trap 'rm -rf "$TMP_HOME"' EXIT

MODULES=(wsl zsh oh-my-zsh brew shell git ssh vim tmux mise topgrade claude codex agy)
LOG="$TMP_HOME/log"
DOTFILES="$TMP_HOME/.dotfiles"

fail() {
    echo "[scripts test] FAIL: $1" >&2
    exit 1
}

# Commit with a throwaway identity and no signing, so the host's git config does not matter
git_commit() { git -C "$1" -c user.name=test -c user.email=test@example.com -c commit.gpgSign=false commit -qm "$2" "${@:3}"; }

# A real repo pushed to a local bare remote: install.sh's pull is a no-op, uninstall.sh sees no local work
make_dotfiles() {
    rm -rf "$DOTFILES" "$TMP_HOME/remote.git"
    git init -q --bare "$TMP_HOME/remote.git"
    mkdir -p "$DOTFILES"
    git -C "$DOTFILES" init -q -b main
    git -C "$DOTFILES" remote add origin "$TMP_HOME/remote.git"
    local mod
    for mod in "${MODULES[@]}"; do
        local mod_dir="$DOTFILES/$mod"
        [[ "$mod" != claude ]] || mod_dir="$DOTFILES/agents/claude"
        [[ "$mod" != codex ]] || mod_dir="$DOTFILES/agents/codex"
        [[ "$mod" != agy ]] || mod_dir="$DOTFILES/agents/agy"
        mkdir -p "$mod_dir"
        printf '#!/bin/sh\necho "install %s" >>"%s"\n' "$mod" "$LOG" >"$mod_dir/install.sh"
        printf '#!/bin/sh\necho "uninstall %s" >>"%s"\n' "$mod" "$LOG" >"$mod_dir/uninstall.sh"
    done
    # Failures here must not stop the rest
    printf '#!/bin/sh\necho "install wsl" >>"%s"\nexit 1\n' "$LOG" >"$DOTFILES/wsl/install.sh"
    printf '#!/bin/sh\necho "uninstall oh-my-zsh" >>"%s"\nexit 1\n' "$LOG" >"$DOTFILES/oh-my-zsh/uninstall.sh"
    chmod +x "$DOTFILES"/*/*.sh "$DOTFILES"/agents/claude/*.sh "$DOTFILES"/agents/codex/*.sh "$DOTFILES"/agents/agy/*.sh
    git -C "$DOTFILES" add -A
    git_commit "$DOTFILES" stubs
    # push.negotiate (if the host sets it) only warns against a local bare repo
    git -C "$DOTFILES" -c push.negotiate=false push -q -u origin main
}

# A stub zsh records the final `exec zsh -l`
mkdir -p "$TMP_HOME/bin"
printf '#!/bin/sh\necho "exec zsh" >>"%s"\n' "$LOG" >"$TMP_HOME/bin/zsh"
chmod +x "$TMP_HOME/bin/zsh"

# Run with POSIX sh, as the README's curl | sh does; print the log on one line
run() {
    : >"$LOG"
    HOME="$TMP_HOME" PATH="$TMP_HOME/bin:$PATH" sh "$@" >/dev/null 2>&1
}
logged() { tr '\n' ' ' <"$LOG" | sed 's/ $//'; }
expect_log() {
    [[ "$(logged)" == "$2" ]] || fail "$1: expected [$2], got [$(logged)]"
}

make_dotfiles

# Full install: every module in order (wsl failing does not stop it), then switch to zsh
run "$REPO/install.sh" || fail "full install failed"
expect_log "full install" "$(printf "install %s " "${MODULES[@]}")exec zsh"

# --only keeps install order, accepts spaces after commas, and does not switch to zsh
run "$REPO/install.sh" --only "claude, git" || fail "--only failed"
expect_log "--only 'claude, git'" "install git install claude"

# Bad --only input exits non-zero before running any module
for args in "--only" "--only ," "--only foo" "--only git claude" "--bogus"; do
    # shellcheck disable=SC2086 # split args on purpose
    if run "$REPO/install.sh" $args; then
        fail "install.sh $args should fail"
    fi
    expect_log "install.sh $args" ""
done

# Uninstall: answer y, every module in order (oh-my-zsh failing does not stop it), then remove the repo
expected="$(printf 'uninstall %s ' shell git ssh vim tmux mise topgrade claude codex agy oh-my-zsh zsh wsl brew | sed 's/ $//')"
run "$REPO/uninstall.sh" <<<y || fail "uninstall failed"
expect_log "uninstall" "$expected"
[[ ! -e "$DOTFILES" ]] || fail "uninstall did not remove $DOTFILES"

# Uninstall refuses while the repo has uncommitted work
make_dotfiles
touch "$DOTFILES/local-change"
if run "$REPO/uninstall.sh" <<<y; then
    fail "uninstall should refuse with uncommitted changes"
fi
expect_log "uninstall with local work" ""
[[ -f "$DOTFILES/local-change" ]] || fail "uninstall removed local work"

# Uninstall refuses with a commit on a branch that has no upstream, or with a stash
make_dotfiles
git -C "$DOTFILES" checkout -q -b local-only
git_commit "$DOTFILES" local --allow-empty
if run "$REPO/uninstall.sh" <<<y; then
    fail "uninstall should refuse with a commit on a branch without upstream"
fi
[[ -d "$DOTFILES" ]] || fail "uninstall removed a branch without upstream"
make_dotfiles
echo change >>"$DOTFILES/git/install.sh"
git -C "$DOTFILES" -c user.name=test -c user.email=test@example.com stash -q
if run "$REPO/uninstall.sh" <<<y; then
    fail "uninstall should refuse with a stash"
fi
[[ -d "$DOTFILES" ]] || fail "uninstall removed a stash"

# Uninstall refuses while a file is skip-worktree: git status hides its local edits
make_dotfiles
echo "[user]" >>"$DOTFILES/git/install.sh"
git -C "$DOTFILES" update-index --skip-worktree git/install.sh
if run "$REPO/uninstall.sh" <<<y; then
    fail "uninstall should refuse with a skip-worktree file"
fi
[[ -d "$DOTFILES" ]] || fail "uninstall removed a skip-worktree file"

# The SessionStart hook does nothing outside Claude Code cloud sessions
project="$TMP_HOME/project"
git init -q "$project"
out="$(env -u CLAUDE_CODE_REMOTE CLAUDE_PROJECT_DIR="$project" "$REPO/.claude/hooks/session-start.sh" 2>&1)" ||
    fail "session-start hook failed outside the cloud"
[[ -z "$out" ]] || fail "session-start hook printed output outside the cloud: $out"
if git -C "$project" config core.hooksPath >/dev/null; then
    fail "session-start hook set core.hooksPath outside the cloud"
fi

# `git commit -- <paths>` sets GIT_INDEX_FILE to a temp index; the pre-commit hook must not leak it
# into the module tests, which run git in their own repos
hooked="$TMP_HOME/hooked"
git init -q -b main "$hooked"
git -C "$hooked" config core.hooksPath "$REPO/.githooks"
mkdir -p "$hooked/mod"
cat >"$hooked/mod/test-install.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
repo="$(mktemp -d)"
trap 'rm -rf "$repo"' EXIT
git init -q "$repo"
touch "$repo/f"
git -C "$repo" add f
git -C "$repo" -c user.name=test -c user.email=test@example.com -c commit.gpgSign=false commit -qm inner
EOF
chmod +x "$hooked/mod/test-install.sh"
git -C "$hooked" add -A
git_commit "$hooked" base --no-verify
echo a >"$hooked/a.txt"
echo b >"$hooked/b.txt"
git -C "$hooked" add a.txt b.txt
git_commit "$hooked" partial -- a.txt >/dev/null 2>&1 || fail "pre-commit hook broke a 'git commit -- <paths>' commit"
[[ "$(git -C "$hooked" show --name-only --format= HEAD)" == a.txt ]] || fail "partial commit did not commit only a.txt"

# In a linked worktree git exports GIT_DIR to the hook; a leaked GIT_DIR makes the module test's
# `git init` reinitialize the main repo as bare
git -C "$hooked" worktree add -q "$TMP_HOME/wt"
echo c >"$TMP_HOME/wt/c.txt"
git -C "$TMP_HOME/wt" add c.txt
git_commit "$TMP_HOME/wt" worktree >/dev/null 2>&1 || fail "pre-commit hook broke a commit in a linked worktree"
[[ "$(git -C "$hooked" config core.bare)" == false ]] || fail "pre-commit hook in a linked worktree made the main repo bare"

# Staged workflows go through actionlint; skipped where it is not installed (the Ubuntu CI image)
if command -v actionlint >/dev/null 2>&1; then
    mkdir -p "$hooked/.github/workflows"
    printf 'on: push\njobs:\n  a:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo ok\n' \
        >"$hooked/.github/workflows/ok.yml"
    git -C "$hooked" add .github
    git_commit "$hooked" good-workflow >/dev/null 2>&1 || fail "pre-commit hook rejected a valid workflow"
    printf 'on: push\njobs:\n  a:\n    steps:\n      - run: echo ok\n' >"$hooked/.github/workflows/bad.yml"
    git -C "$hooked" add .github
    if out="$(git_commit "$hooked" bad-workflow 2>&1)"; then
        fail "pre-commit hook accepted a workflow without runs-on"
    fi
    [[ "$out" == *runs-on* ]] || fail "pre-commit hook rejected the bad workflow for another reason: $out"
fi

echo "[scripts test] OK"
