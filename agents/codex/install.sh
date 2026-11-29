#!/usr/bin/env bash
set -euo pipefail

CUR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Honor CODEX_HOME so a second account can get the same setup
CODEX_DIR="${CODEX_HOME:-$HOME/.codex}"
HOOKS_DIR="$CODEX_DIR/hooks"
HOOK_SCRIPT="$HOOKS_DIR/next_steps.sh"
HOOK_CONFIG="$CODEX_DIR/hooks.json"
# Global instructions shared with Claude and agy
AGENTS_SRC="$(cd "$CUR_DIR/.." && pwd)/global.md"
AGENTS_MD="$CODEX_DIR/AGENTS.md"
CODEX_CONFIG="$CODEX_DIR/config.toml"
STATUS_LINE_CONFIG="$CUR_DIR/config/status-line.toml"
FEATURES_CONFIG="$CUR_DIR/config/features.toml"
HOOK_COMMAND="bash \"$HOOK_SCRIPT\""

if ! command -v yq >/dev/null 2>&1; then
    echo "[codex] yq is required to apply TOML settings; install the brew module first" >&2
    exit 1
fi
if ! command -v jq >/dev/null 2>&1; then
    echo "[codex] jq is required to update hooks.json; install the brew module first" >&2
    exit 1
fi

AGENT=codex
# shellcheck source=agents/link.sh
source "$CUR_DIR/../link.sh"

link "$AGENTS_SRC" "$AGENTS_MD"
link "$CUR_DIR/hooks/next_steps.sh" "$HOOK_SCRIPT"

trap '[[ -z "${TEMP_CONFIG:-}" ]] || rm -f "$TEMP_CONFIG"; [[ -z "${TEMP_HOOK_CONFIG:-}" ]] || rm -f "$TEMP_HOOK_CONFIG"' EXIT
# A symlink here is shared with another config dir (a clausona profile); mv would replace it with a copy
if [[ -L "$CODEX_CONFIG" ]]; then
    echo "[codex] $CODEX_CONFIG is a symlink (shared config), skipping."
else
    # yq emits nothing for an empty file, so seed a missing or empty config before merging
    [[ -s "$CODEX_CONFIG" ]] || cp "$STATUS_LINE_CONFIG" "$CODEX_CONFIG"
    TEMP_CONFIG="$(mktemp "$CODEX_DIR/config.toml.XXXXXX")"
    # Replace the status line, and merge our feature flags over the user's other [features] keys
    yq ea -p toml -o toml '
        select(fileIndex == 0).tui.status_line = select(fileIndex == 1).tui.status_line |
        select(fileIndex == 0).features = ((select(fileIndex == 0).features // {}) * select(fileIndex == 2).features) |
        select(fileIndex == 0)
    ' "$CODEX_CONFIG" "$STATUS_LINE_CONFIG" "$FEATURES_CONFIG" >"$TEMP_CONFIG"
    mv "$TEMP_CONFIG" "$CODEX_CONFIG"
    TEMP_CONFIG=""
fi

if [[ -L "$HOOK_CONFIG" ]]; then
    echo "[codex] $HOOK_CONFIG is a symlink (shared config), skipping the hook."
else
    if [[ ! -f "$HOOK_CONFIG" ]]; then
        printf '{}\n' >"$HOOK_CONFIG"
    fi
    TEMP_HOOK_CONFIG="$(mktemp "$CODEX_DIR/hooks.json.XXXXXX")"
    jq --arg command "$HOOK_COMMAND" '
        .hooks = (.hooks // {}) |
        .hooks.Stop = (
            (.hooks.Stop // [])
            | if any(.[]; any(.hooks[]?; .command == $command)) then . else . + [{"hooks": [{"type": "command", "command": $command, "timeout": 10, "statusMessage": "Preparing next steps"}]}] end
        )
    ' "$HOOK_CONFIG" >"$TEMP_HOOK_CONFIG"
    mv "$TEMP_HOOK_CONFIG" "$HOOK_CONFIG"
    TEMP_HOOK_CONFIG=""

    echo "[codex] Next steps hook installed. Review and trust it with /hooks before it runs."
fi

if ! command -v codex >/dev/null 2>&1; then
    echo "[codex] codex not found, skipping plugins."
else
    # </dev/null: keep codex from reading the list files the loops feed on stdin
    marketplaces="$(codex plugin marketplace list --json </dev/null 2>/dev/null | jq -r '.marketplaces[]?.name // empty' || true)"
    while read -r name source || [[ -n "$name" ]]; do
        case "$name" in
        "" | \#*) continue ;;
        esac
        if grep -qxF "$name" <<<"$marketplaces"; then
            echo "[codex] Marketplace $name already added."
        else
            codex plugin marketplace add "$source" </dev/null || echo "[codex] Failed to add marketplace $name, continuing."
        fi
    done <"$CUR_DIR/marketplaces.txt"

    installed_plugins="$(codex plugin list --json </dev/null 2>/dev/null | jq -r '.installed[]?.pluginId // empty' || true)"
    # shortcut: `codex plugin list` omits shopify@openai-curated, so a [plugins."<id>"] key in config.toml also counts
    # (disabled plugins too); a stale key blocks a reinstall, drop this once the list shows every installed plugin
    # A dangling config.toml symlink (skipped above) has nothing to read
    [[ ! -e "$CODEX_CONFIG" ]] || installed_plugins+=$'\n'"$(yq -p toml -o yaml '.plugins // {} | keys | .[]' "$CODEX_CONFIG")"
    while read -r plugin || [[ -n "$plugin" ]]; do
        case "$plugin" in
        "" | \#*) continue ;;
        esac
        if grep -qxF "$plugin" <<<"$installed_plugins"; then
            echo "[codex] Plugin $plugin already installed."
        else
            codex plugin add "$plugin" </dev/null || echo "[codex] Failed to install plugin $plugin, continuing."
        fi
    done <"$CUR_DIR/plugins.txt"

    # Same list and format as agents/claude/install.sh; read -ra splits on whitespace without glob expansion
    while read -ra parts || [[ ${#parts[@]} -gt 0 ]]; do
        name="${parts[0]:-}"
        case "$name" in
        "" | \#*) continue ;;
        esac
        if codex mcp get "$name" >/dev/null 2>&1 </dev/null; then
            echo "[codex] MCP server $name already added."
        elif [[ "${parts[1]:-}" == http*://* ]]; then
            codex mcp add "$name" --url "${parts[1]}" </dev/null || echo "[codex] Failed to add MCP server $name, continuing."
        else
            # shortcut: args cannot contain spaces (no quoting support); edit config.toml directly if one does
            codex mcp add "$name" -- "${parts[@]:1}" </dev/null || echo "[codex] Failed to add MCP server $name, continuing."
        fi
    done <"$CUR_DIR/../mcps.txt"
fi
