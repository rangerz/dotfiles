#!/usr/bin/env bash
# Self-check for install.sh/uninstall.sh's ~/.tmux.conf source line, run against a throwaway HOME (no real files touched)
set -euo pipefail

CUR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
TMP_HOME="$(mktemp -d)"
trap 'rm -rf "$TMP_HOME"' EXIT

CONF="$TMP_HOME/.tmux.conf"
# The installers point at ~/.dotfiles, not at this checkout
LINE="source-file $TMP_HOME/.dotfiles/tmux/tmux.conf"
fail() {
    echo "[tmux test] FAIL: $1" >&2
    exit 1
}
# Output is kept quiet but shown when an installer fails
run() { HOME="$TMP_HOME" "$CUR_DIR/$1" >"$TMP_HOME/out" 2>&1 || {
    cat "$TMP_HOME/out" >&2
    fail "$1 exited non-zero"
}; }
count() { grep -cxF "$LINE" "$CONF" || true; }

# Uninstall before any install: no ~/.tmux.conf, no error
run uninstall.sh
[[ ! -e "$CONF" ]] || fail "uninstall created ~/.tmux.conf"

# Install creates a missing ~/.tmux.conf with the line, once even on rerun
run install.sh
run install.sh
[[ "$(count)" == 1 ]] || fail "expected the source line once, got $(count)"

# Uninstall drops only that line
printf 'set -g base-index 1\n%s\n' "$LINE" >"$CONF"
run uninstall.sh
[[ "$(cat "$CONF")" == 'set -g base-index 1' ]] || fail "uninstall did not leave just the user lines"

# iTerm2 control mode (the t function's tmux -CC) refuses to attach with aggressive-resize on
! grep -qE '^[^#]*aggressive-resize +on' "$CUR_DIR/tmux.conf" || fail "tmux.conf turns on aggressive-resize, which breaks tmux -CC"

# tmux.conf parses (skipped where tmux is not installed)
if command -v tmux >/dev/null 2>&1; then
    sock="$TMP_HOME/sock"
    # source-file, not -f: tmux exits 0 on a bad -f config
    err="$(tmux -S "$sock" -f /dev/null new -d -s check \; source-file "$CUR_DIR/tmux.conf" 2>&1)" || fail "tmux.conf failed to load: $err"
    tmux -S "$sock" kill-server 2>/dev/null || true
fi

echo "[tmux test] OK"
