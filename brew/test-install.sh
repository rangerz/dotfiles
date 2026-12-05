#!/usr/bin/env bash
# Self-check for install.sh's persisted brew shellenv line, run against a throwaway HOME (no real files touched)
set -euo pipefail

CUR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
TMP_HOME="$(mktemp -d)"
trap 'rm -rf "$TMP_HOME"' EXIT

fail() {
    echo "[brew test] FAIL: $1" >&2
    exit 1
}

# Fake brew so the test needs no Homebrew
mkdir -p "$TMP_HOME/bin"
printf '#!/bin/sh\necho %s\n' "$TMP_HOME" >"$TMP_HOME/bin/brew"
chmod +x "$TMP_HOME/bin/brew"
LINE="eval \"\$($TMP_HOME/bin/brew shellenv)\""

# Runs persist_brew_shellenv as if on OS $1
persist() {
    HOME="$TMP_HOME" PATH="$TMP_HOME/bin:$PATH" bash -c "
        source '$CUR_DIR/install.sh'
        uname() { echo '$1'; }
        unset ZDOTDIR
        persist_brew_shellenv" >"$TMP_HOME/out" 2>&1 || {
        cat "$TMP_HOME/out" >&2
        fail "persist_brew_shellenv exited non-zero on $1"
    }
}
count() { grep -cxF "$LINE" "$TMP_HOME/$1" 2>/dev/null || true; }

# Sourcing install.sh must not run main
out="$(HOME="$TMP_HOME" bash -c "source '$CUR_DIR/install.sh'" 2>&1)"
[[ -z "$out" ]] || fail "sourcing install.sh ran something: $out"

# macOS: .zshenv (non-interactive ssh, e.g. mosh-server) and .zprofile, once even on rerun
persist Darwin
persist Darwin
for rc in .zshenv .zprofile .bash_profile; do
    [[ "$(count "$rc")" == 1 ]] || fail "Darwin: expected the line once in $rc, got $(count "$rc")"
done

# Linux: .zshenv and .bashrc
rm -f "$TMP_HOME"/.z* "$TMP_HOME"/.bash*
persist Linux
for rc in .zshenv .bashrc; do
    [[ "$(count "$rc")" == 1 ]] || fail "Linux: expected the line once in $rc, got $(count "$rc")"
done
[[ ! -e "$TMP_HOME/.zprofile" ]] || fail "Linux: wrote .zprofile"

echo "[brew test] OK"
