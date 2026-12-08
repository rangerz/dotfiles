#!/usr/bin/env bash
set -euo pipefail

CUR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

# $1: rc file, $2: file sourced from it
remove_source_line() {
    local rc="$1" line="source $2"
    if grep -qxsF "$line" "$rc"; then
        # Fixed-string match: the line holds a path whose "/" breaks a sed address; `|| true` keeps an emptied file
        grep -vxF "$line" "$rc" >"$rc.tmp" || true
        # cat (not mv) keeps the original file's mode and any symlink
        cat "$rc.tmp" >"$rc"
        rm -f "$rc.tmp"
        echo "Shell config successfully removed from $rc"
    else
        echo "No shell config found in $rc. No changes made."
    fi
}

remove_source_line "$HOME/.zshrc" "$CUR_DIR/shell.sh"
# Line of the removed zshenv.sh, on machines that never reran install.sh
remove_source_line "$HOME/.zshenv" "$CUR_DIR/zshenv.sh"

echo "[Shell] Uninstallation completed."
