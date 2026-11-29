#!/usr/bin/env bash
set -euo pipefail

CUR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GEMINI_MD="$HOME/.gemini/GEMINI.md"

if [[ -L "$GEMINI_MD" && "$(readlink "$GEMINI_MD")" == "$(cd "$CUR_DIR/.." && pwd)/global.md" ]]; then
    rm "$GEMINI_MD"
    echo "[agy] Removed symlink $GEMINI_MD"
    # Put back the file install.sh backed up
    if [[ -e "$GEMINI_MD.bak" || -L "$GEMINI_MD.bak" ]]; then
        mv "$GEMINI_MD.bak" "$GEMINI_MD"
        echo "[agy] Restored $GEMINI_MD from $GEMINI_MD.bak"
    fi
fi

HOOKS_JSON="$HOME/.gemini/config/hooks.json"
SETTINGS="$HOME/.gemini/antigravity-cli/settings.json"
if [[ -f "$HOOKS_JSON" || -f "$SETTINGS" ]] && ! command -v jq >/dev/null 2>&1; then
    echo "[agy] jq is required to update hooks.json and settings.json; install the brew module first" >&2
    exit 1
fi
trap 'rm -f "${TEMP_HOOKS_JSON:-}" "${TEMP_SETTINGS:-}"' EXIT

# The status line runs a script inside this repo, which the top-level uninstall deletes; other settings stay
# Invalid JSON reads as no match, so it is left untouched like install.sh does
if [[ -f "$SETTINGS" && "$(jq -r '.statusLine.command? // empty' "$SETTINGS" 2>/dev/null)" == "$(jq -r '.statusLine.command' "$CUR_DIR/settings.json")" ]]; then
    TEMP_SETTINGS="$(mktemp "$SETTINGS.XXXXXX")"
    jq 'del(.statusLine)' "$SETTINGS" >"$TEMP_SETTINGS"
    mv "$TEMP_SETTINGS" "$SETTINGS"
    TEMP_SETTINGS=""
    echo "[agy] Removed the status line from $SETTINGS"
fi

if [[ -f "$HOOKS_JSON" ]]; then
    TEMP_HOOKS_JSON="$(mktemp "$HOOKS_JSON.XXXXXX")"
    jq 'del(.["dotfiles-next-steps"])' "$HOOKS_JSON" >"$TEMP_HOOKS_JSON"
    mv "$TEMP_HOOKS_JSON" "$HOOKS_JSON"
    TEMP_HOOKS_JSON=""
    echo "[agy] Next steps hook removed."
fi

# Imported plugins and MCP servers stay, like the Claude and Codex uninstallers
