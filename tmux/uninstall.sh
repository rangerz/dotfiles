#!/usr/bin/env bash
set -euo pipefail

DOTFILES="$HOME/.dotfiles"
SOURCE_LINE="source-file $DOTFILES/tmux/tmux.conf"
TMUX_CONF="$HOME/.tmux.conf"

if grep -qxsF "$SOURCE_LINE" "$TMUX_CONF"; then
    # Fixed-string match: the line holds a path whose "/" breaks a sed address; `|| true` keeps an emptied file
    grep -vxF "$SOURCE_LINE" "$TMUX_CONF" >"$TMUX_CONF.tmp" || true
    # cat (not mv) keeps the original file's mode and any symlink
    cat "$TMUX_CONF.tmp" >"$TMUX_CONF"
    rm -f "$TMUX_CONF.tmp"
    echo "Tmux config successfully removed from $TMUX_CONF"
else
    echo "No tmux config found in $TMUX_CONF. No changes made."
fi

echo "[TMUX] Uninstallation completed."
