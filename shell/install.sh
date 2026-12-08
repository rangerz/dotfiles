#!/usr/bin/env bash
set -euo pipefail

CUR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

# $1: rc file, $2: file to source from it
add_source_line() {
    local rc="$1" line="source $2"
    if ! grep -qxsF "$line" "$rc"; then
        echo "$line" >>"$rc"
        echo "Shell config successfully updated into $rc"
    else
        echo "Shell config already exists in $rc. No changes made."
    fi
}

add_source_line "$HOME/.zshrc" "$CUR_DIR/shell.sh"

# zshenv.sh was removed: drop its line, or every zsh errors on the missing file
legacy="source $CUR_DIR/zshenv.sh" env_rc="$HOME/.zshenv"
if grep -qxsF "$legacy" "$env_rc"; then
    # Same as uninstall.sh: fixed-string match, and cat keeps the file's mode and any symlink
    grep -vxF "$legacy" "$env_rc" >"$env_rc.tmp" || true
    cat "$env_rc.tmp" >"$env_rc"
    rm -f "$env_rc.tmp"
    echo "Removed the old zshenv.sh line from $env_rc"
fi

echo "[Shell] Installation completed."
echo "[Shell] Please restart your terminal or run 'exec zsh'"
