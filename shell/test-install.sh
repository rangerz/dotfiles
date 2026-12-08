#!/usr/bin/env bash
# Self-check for install.sh/uninstall.sh's ~/.zshrc source line, run against a throwaway HOME (no real files touched)
set -euo pipefail

CUR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
TMP_HOME="$(mktemp -d)"
trap 'rm -rf "$TMP_HOME"' EXIT

ZSHRC="$TMP_HOME/.zshrc"
LINE="source $CUR_DIR/shell.sh"
fail() {
    echo "[shell test] FAIL: $1" >&2
    exit 1
}
# Output is kept quiet but shown when an installer fails
run() { HOME="$TMP_HOME" "$CUR_DIR/$1" >"$TMP_HOME/out" 2>&1 || {
    cat "$TMP_HOME/out" >&2
    fail "$1 exited non-zero"
}; }
count() { grep -cxF "$LINE" "$ZSHRC" || true; }

# No ~/.zshrc yet: install creates it with the line once, even on rerun
run install.sh
run install.sh
[[ "$(count)" == 1 ]] || fail "expected the source line once, got $(count)"

# Uninstall drops only that line and keeps a symlinked ~/.zshrc a symlink
printf 'alias keep=me\n' >"$TMP_HOME/real-zshrc"
ln -sf "$TMP_HOME/real-zshrc" "$ZSHRC"
run install.sh
run uninstall.sh
[[ -L "$ZSHRC" ]] || fail "uninstall replaced the ~/.zshrc symlink"
[[ "$(count)" == 0 ]] || fail "uninstall left the source line"
grep -qx 'alias keep=me' "$ZSHRC" || fail "uninstall lost user lines"

# Rerunning uninstall is a no-op
run uninstall.sh
[[ "$(cat "$ZSHRC")" == 'alias keep=me' ]] || fail "second uninstall changed ~/.zshrc"

# A commented-out copy of the line does not count as installed
printf '# %s\n' "$LINE" >"$ZSHRC"
run install.sh
[[ "$(count)" == 1 ]] || fail "install skipped the line because of a commented-out copy"

# install drops the old zshenv.sh line from ~/.zshenv and keeps the user lines
ZSHENV="$TMP_HOME/.zshenv"
printf 'export KEEP=me\nsource %s\n' "$CUR_DIR/zshenv.sh" >"$ZSHENV"
run install.sh
[[ "$(cat "$ZSHENV")" == 'export KEEP=me' ]] || fail "install did not leave just the user lines in ~/.zshenv"

# shell.sh sets a UTF-8 locale
out="$(env -i HOME="$TMP_HOME" PATH="/usr/bin:/bin" zsh -fic "source '$CUR_DIR/shell.sh'; echo \$LANG" 2>/dev/null)"
[[ "$out" == *UTF-8 ]] || fail "shell.sh did not set a UTF-8 LANG: $out"

# Sourcing shell.sh in a bare interactive zsh prints nothing to stderr, perl included (catches a missing locale)
err="$(env -u HOMEBREW_PREFIX HOME="$TMP_HOME" zsh -fic "source '$CUR_DIR/shell.sh'; command -v perl >/dev/null && perl -e1" 2>&1 >/dev/null)" ||
    fail "sourcing shell.sh failed: $err"
[[ -z "$err" ]] || fail "sourcing shell.sh printed to stderr: $err"

# GNU ls: the fallback alias must not pass -G (--no-group there, not color)
if command ls --color=auto -d . >/dev/null 2>&1; then
    ls_alias="$(env -u HOMEBREW_PREFIX HOME="$TMP_HOME" PATH="/usr/bin:/bin" zsh -fic "source '$CUR_DIR/shell.sh'; alias ls" 2>/dev/null)"
    [[ "$ls_alias" != *-G* ]] || fail "GNU ls alias uses -G: $ls_alias"
fi

# t: iTerm2 control mode only when local; a fake tmux prints the args it gets
mkdir -p "$TMP_HOME/bin"
printf '#!/bin/sh\necho "$*"\n' >"$TMP_HOME/bin/tmux"
chmod +x "$TMP_HOME/bin/tmux"
# A fake security: the keychain is locked when LOCKED is set; other commands print their args
# shellcheck disable=SC2016 # $1 and $LOCKED belong to the fake script
printf '#!/bin/sh\n[ "$1" = show-keychain-info ] && { [ -z "$LOCKED" ]; exit; }\necho "security $1"\n' >"$TMP_HOME/bin/security"
chmod +x "$TMP_HOME/bin/security"
t_args() { env -u SSH_CONNECTION -u TERM_PROGRAM HOME="$TMP_HOME" PATH="$TMP_HOME/bin:$PATH" "$@" \
    zsh -fic "source '$CUR_DIR/shell.sh'; t ${T_NAME:-}" 2>/dev/null; }
[[ "$(t_args TERM_PROGRAM=iTerm.app)" == "-CC new -A -s dev" ]] || fail "t in local iTerm2 did not use -CC"
[[ "$(t_args TERM_PROGRAM=iTerm.app SSH_CONNECTION='1 2 3 4')" == "new -A -s dev" ]] || fail "t over ssh used -CC"
[[ "$(t_args SSH_CONNECTION='1 2 3 4' LOCKED=1)" == $'security unlock-keychain\nnew -A -s dev' ]] ||
    fail "t over ssh did not unlock a locked keychain"
[[ "$(t_args LOCKED=1)" == "new -A -s dev" ]] || fail "t unlocked the keychain outside ssh"
[[ "$(T_NAME=work t_args)" == "new -A -s work" ]] || fail "t did not take the session name"

echo "[shell test] OK"
