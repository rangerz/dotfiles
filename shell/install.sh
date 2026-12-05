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
add_source_line "$HOME/.zshenv" "$CUR_DIR/zshenv.sh"

echo "[Shell] Installation completed."
echo "[Shell] Please restart your terminal or run 'exec zsh'"
