#!/usr/bin/env bash
set -euo pipefail

CUR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Global instructions shared with Codex and agy
AGENTS_MD="$(cd "$CUR_DIR/.." && pwd)/global.md"

AGENT=claude
# Honor CLAUDE_CONFIG_DIR so a second account can get the same setup
CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
# shellcheck source=agents/link.sh
source "$CUR_DIR/../link.sh"

link "$CUR_DIR/ccstatusline.json" "${XDG_CONFIG_HOME:-$HOME/.config}/ccstatusline/settings.json"
link "$AGENTS_MD" "$CLAUDE_DIR/CLAUDE.md"

# brew's bin is not on PATH yet when called from the top-level install.sh; claude may come from elsewhere, so check jq too
if ! command -v claude >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
    for prefix in /opt/homebrew /usr/local /home/linuxbrew/.linuxbrew; do
        if [[ -x "$prefix/bin/brew" ]]; then
            eval "$("$prefix/bin/brew" shellenv)"
            break
        fi
    done
fi

# Merge tracked settings into the live file (repo wins); not a symlink because Claude rewrites this file
SETTINGS="$CLAUDE_DIR/settings.json"
if ! command -v jq >/dev/null 2>&1; then
    echo "[claude] jq not found, skipping settings merge."
elif [[ -L "$SETTINGS" ]]; then
    # Shared with another config dir (a clausona profile); mv would replace the link with a copy
    echo "[claude] $SETTINGS is a symlink (shared config), skipping settings merge."
else
    [[ -f "$SETTINGS" ]] || echo '{}' >"$SETTINGS"
    # Same dir keeps mv atomic; mktemp creates 0600, so restore 0644
    tmp="$(mktemp "$SETTINGS.XXXXXX")"
    # `*` replaces arrays, so union permissions.deny and each hooks event instead: a local deny rule or hook must never be dropped
    # Except commands running this repo's agents/claude/hooks/ scripts: the repo owns them, so a renamed one must not linger
    if jq -s 'def union: reduce .[] as $x ([]; if any(.[]; . == $x) then . else . + [$x] end);
        (.[0] | if .hooks then .hooks |= (map_values(map(.hooks |= map(select(.command? // "" | contains("/.dotfiles/agents/claude/hooks/") | not)) | select(.hooks != []))) | with_entries(select(.value != []))) else . end) as $local
        | .[1] as $repo | ($local * $repo)
        | if ($local.permissions.deny // $repo.permissions.deny) == null then . else
            .permissions.deny = (($local.permissions.deny // []) + ($repo.permissions.deny // []) | union)
          end
        | reduce ($repo.hooks // {} | keys[]) as $event (.;
            .hooks[$event] = (($local.hooks[$event] // []) + $repo.hooks[$event] | union))' "$SETTINGS" "$CUR_DIR/settings.json" >"$tmp"; then
        chmod 644 "$tmp"
        mv "$tmp" "$SETTINGS"
        echo "[claude] Merged settings into $SETTINGS"
    else
        rm -f "$tmp"
        echo "[claude] Could not merge settings (see jq error above), skipping."
    fi
fi

if ! command -v claude >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
    echo "[claude] claude or jq not found, skipping plugins."
else
    # Match marketplaces by repo (case-insensitive): their local name comes from the repo, not from us
    installed_markets="$(claude plugin marketplace list --json </dev/null | jq -r '.[].repo // empty' | tr '[:upper:]' '[:lower:]' || true)"
    installed_plugins="$(claude plugin list --json </dev/null | jq -r '.[].id' || true)"

    # `|| [[ -n "$kind" ]]` keeps a last line that has no trailing newline; </dev/null keeps claude off the loop's stdin
    while read -r kind value || [[ -n "$kind" ]]; do
        case "$kind" in
        marketplace)
            if grep -qxF "$(tr '[:upper:]' '[:lower:]' <<<"$value")" <<<"$installed_markets"; then
                echo "[claude] Marketplace $value already added."
            else
                claude plugin marketplace add "$value" </dev/null || echo "[claude] Failed to add marketplace $value, continuing."
            fi
            ;;
        plugin)
            if grep -qxF "$value" <<<"$installed_plugins"; then
                echo "[claude] Plugin $value already installed."
            else
                claude plugin install "$value" </dev/null || echo "[claude] Failed to install plugin $value, continuing."
            fi
            ;;
        "" | \#*) ;;
        *) echo "[claude] Unknown entry in plugins.txt: $kind $value" ;;
        esac
    done <"$CUR_DIR/plugins.txt"

    # `claude mcp get` exits non-zero when the server is not configured; </dev/null keeps claude off the loop's stdin
    # read -ra splits on whitespace without glob expansion
    while read -ra parts || [[ ${#parts[@]} -gt 0 ]]; do
        name="${parts[0]:-}"
        case "$name" in
        "" | \#*) continue ;;
        esac
        if claude mcp get "$name" >/dev/null 2>&1 </dev/null; then
            echo "[claude] MCP server $name already added."
        elif [[ "${parts[1]:-}" == http*://* ]]; then
            claude mcp add --scope user --transport http "$name" "${parts[1]}" </dev/null || echo "[claude] Failed to add MCP server $name, continuing."
        else
            # shortcut: args cannot contain spaces (no quoting support); switch to `claude mcp add-json` if one does
            claude mcp add --scope user "$name" -- "${parts[@]:1}" </dev/null || echo "[claude] Failed to add MCP server $name, continuing."
        fi
    done <"$CUR_DIR/../mcps.txt"
fi

echo "[claude] Installation completed."
