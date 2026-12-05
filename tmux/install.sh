#!/usr/bin/env bash
set -euo pipefail

DOTFILES="$HOME/.dotfiles"
SOURCE_LINE="source-file $DOTFILES/tmux/tmux.conf"
TMUX_CONF="$HOME/.tmux.conf"

if [ ! -f "$TMUX_CONF" ]; then
    touch "$TMUX_CONF"
    echo "Created $TMUX_CONF"
fi

if ! grep -qxF "$SOURCE_LINE" "$TMUX_CONF"; then
    echo "$SOURCE_LINE" >>"$TMUX_CONF"
    echo "Tmux config successfully updated into $TMUX_CONF"
else
    echo "Tmux config already exists in $TMUX_CONF. No changes made."
fi

echo "[TMUX] Installation completed."
