#!/usr/bin/env bash
# Self-check for Codex hook installation and removal in a throwaway HOME.
set -euo pipefail

CUR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
TMP_HOME="$(mktemp -d)"
trap 'rm -rf "$TMP_HOME"' EXIT

CODEX_DIR="$TMP_HOME/.codex"
HOOK_SCRIPT="$CODEX_DIR/hooks/next_steps.sh"
HOOK_CONFIG="$CODEX_DIR/hooks.json"
AGENTS_MD="$CODEX_DIR/AGENTS.md"
AGENTS_SRC="$(cd "$CUR_DIR/.." && pwd)/global.md"
HOOK_COMMAND="bash \"$HOOK_SCRIPT\""
MOCK_BIN="$TMP_HOME/mock-bin"
PLUGIN_LOG="$TMP_HOME/plugin.log"
MCP_LOG="$TMP_HOME/mcp.log"

fail() {
    echo "[codex test] FAIL: $1" >&2
    exit 1
}

MISSING_JQ_HOME="$TMP_HOME/missing-jq-home"
MISSING_JQ_BIN="$TMP_HOME/missing-jq-bin"
mkdir -p "$MISSING_JQ_BIN"
for command_name in dirname mkdir mv ln cp mktemp yq; do
    ln -s "$(command -v "$command_name")" "$MISSING_JQ_BIN/$command_name"
done
if PATH="$MISSING_JQ_BIN" HOME="$MISSING_JQ_HOME" /bin/bash "$CUR_DIR/install.sh" >"$TMP_HOME/missing-jq.log" 2>&1; then
    fail "install succeeded without jq"
fi
grep -qF 'jq is required to update hooks.json' "$TMP_HOME/missing-jq.log" || fail "missing jq error was not clear"
[[ ! -e "$MISSING_JQ_HOME/.codex" ]] || fail "install changed files before checking jq"

mkdir -p "$MOCK_BIN"
cat >"$MOCK_BIN/codex" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
# Swallow stdin like an interactive prompt would; install.sh must not feed it the list files
cat >/dev/null
case "$*" in
    "plugin marketplace list --json")
        printf '{"marketplaces":[{"name":"ponytail"}]}\n'
        ;;
    "plugin marketplace add "*)
        printf 'marketplace %s\n' "${4:?}" >>"$PLUGIN_LOG"
        ;;
    "plugin list --json")
        printf '{"installed":[{"pluginId":"ponytail@ponytail"}]}\n'
        ;;
    "plugin add "*)
        printf '%s\n' "${3:?}" >>"$PLUGIN_LOG"
        ;;
    "mcp get "*)
        # A server exists once a previous run added it
        grep -qF "mcp add ${3:?} " "$MCP_LOG" 2>/dev/null
        ;;
    "mcp add "*)
        printf '%s\n' "$*" >>"$MCP_LOG"
        ;;
    *)
        exit 1
        ;;
esac
EOF
chmod +x "$MOCK_BIN/codex"

mkdir -p "$CODEX_DIR"
mkdir -p "$CODEX_DIR/hooks"
echo "my instructions" >"$AGENTS_MD"
cat >"$CODEX_DIR/config.toml" <<'EOF'
model = "gpt-5-codex"

[tui]
theme = "my-theme"
status_line = [
    "old-model",
]
status_line_use_colors = true

[features]
multi_agent = true
my_flag = true

# Installed, but missing from the mock `codex plugin list` (as the real one omits it)
[plugins."shopify@openai-curated"]
enabled = true
EOF
cat >"$HOOK_CONFIG" <<'EOF'
{
  "hooks": {
    "Stop": [
      {"hooks": [{"type": "command", "command": "echo custom"}]}
    ],
    "OtherEvent": [
      {"hooks": [{"type": "command", "command": "echo keep"}]}
    ]
  }
}
EOF

PATH="$MOCK_BIN:$PATH" PLUGIN_LOG="$PLUGIN_LOG" MCP_LOG="$MCP_LOG" HOME="$TMP_HOME" "$CUR_DIR/install.sh" >"$TMP_HOME/install.log"
grep -qF '[codex] Marketplace ponytail already added.' "$TMP_HOME/install.log" || fail "added marketplace was not skipped"
grep -qF '[codex] Plugin ponytail@ponytail already installed.' "$TMP_HOME/install.log" || fail "installed plugin was not skipped"
grep -qF '[codex] Plugin shopify@openai-curated already installed.' "$TMP_HOME/install.log" || fail "plugin listed only in config.toml was not skipped"
[[ "$(cat "$PLUGIN_LOG")" == $'marketplace https://github.com/GoogleChrome/modern-web-guidance.git\nmodern-web-guidance@googlechrome' ]] || fail "marketplaces and plugins were not installed in order"
# One add per server in mcps.txt; http servers use --url, stdio servers keep their args after --
MCP_COUNT="$(grep -cvE '^[[:space:]]*(#|$)' "$CUR_DIR/../mcps.txt")"
[[ "$(wc -l <"$MCP_LOG")" -eq "$MCP_COUNT" ]] || fail "not every MCP server in mcps.txt was added"
grep -qxF 'mcp add chrome-devtools -- npx -y chrome-devtools-mcp@latest' "$MCP_LOG" || fail "stdio MCP server was not added with its args"
grep -qxF 'mcp add atlassian --url https://mcp.atlassian.com/v2/mcp' "$MCP_LOG" || fail "http MCP server was not added with --url"
[[ "$(readlink "$AGENTS_MD")" == "$AGENTS_SRC" ]] || fail "AGENTS.md was not linked to the shared file"
[[ "$(cat "$AGENTS_MD.bak")" == "my instructions" ]] || fail "existing AGENTS.md was not backed up"
[[ -L "$HOOK_SCRIPT" ]] || fail "hook script was not symlinked"
[[ "$(readlink "$HOOK_SCRIPT")" == "$CUR_DIR/hooks/next_steps.sh" ]] || fail "hook points to the wrong repo path"
[[ "$(jq -r --arg command "$HOOK_COMMAND" '[.hooks.Stop[].hooks[] | select(.command == $command)] | length' "$HOOK_CONFIG")" == 1 ]] || fail "hook command was not registered once"
grep -qF 'model = "gpt-5-codex"' "$CODEX_DIR/config.toml" || fail "existing Codex config was changed"
grep -qF 'theme = "my-theme"' "$CODEX_DIR/config.toml" || fail "existing TUI config was changed"
grep -qF '"model-with-reasoning"' "$CODEX_DIR/config.toml" || fail "status line was not installed"
grep -qF '"five-hour-limit"' "$CODEX_DIR/config.toml" || fail "status line config was not copied"
[[ "$(yq -p toml -o json '.tui.status_line_use_colors' "$CODEX_DIR/config.toml")" == true ]] || fail "following TUI setting was changed"
# Our flags override the user's, and the user's other flags stay
[[ "$(yq -p toml -o json -I0 '.features' "$CODEX_DIR/config.toml" | jq -cS .)" == '{"multi_agent":false,"multi_agent_v2":true,"my_flag":true}' ]] ||
    fail "feature flags were not merged"

PATH="$MOCK_BIN:$PATH" PLUGIN_LOG="$PLUGIN_LOG" MCP_LOG="$MCP_LOG" HOME="$TMP_HOME" "$CUR_DIR/install.sh" >"$TMP_HOME/rerun.log"
grep -qF '[codex] MCP server atlassian already added.' "$TMP_HOME/rerun.log" || fail "added MCP server was not skipped"
[[ "$(wc -l <"$MCP_LOG")" -eq "$MCP_COUNT" ]] || fail "rerun added an MCP server again"
[[ "$(cat "$AGENTS_MD.bak")" == "my instructions" ]] || fail "rerun overwrote the AGENTS.md backup"

# A real file in place of the link (e.g. after `sed -i`) goes to .bak; the older .bak is kept under a timestamp
rm "$AGENTS_MD"
echo "edited" >"$AGENTS_MD"
PATH="$MOCK_BIN:$PATH" PLUGIN_LOG="$PLUGIN_LOG" MCP_LOG="$MCP_LOG" HOME="$TMP_HOME" "$CUR_DIR/install.sh" >/dev/null
[[ "$(cat "$AGENTS_MD.bak")" == edited ]] || fail "install did not move the edited AGENTS.md to .bak"
stamped=("$AGENTS_MD".bak.*)
[[ ${#stamped[@]} -eq 1 && "$(cat "${stamped[0]}")" == "my instructions" ]] || fail "install did not keep the older AGENTS.md.bak under a timestamp"
[[ "$(readlink "$AGENTS_MD")" == "$AGENTS_SRC" ]] || fail "install did not relink AGENTS.md"
[[ "$(jq -r '[.hooks.Stop[].hooks[] | select(.command == "echo custom")] | length' "$HOOK_CONFIG")" == 1 ]] || fail "custom Stop hook was changed"
[[ "$(jq -r --arg command "$HOOK_COMMAND" '[.hooks.Stop[].hooks[] | select(.command == $command)] | length' "$HOOK_CONFIG")" == 1 ]] || fail "rerun duplicated the Codex hook"
[[ "$(grep -c '^status_line =' "$CODEX_DIR/config.toml")" == 1 ]] || fail "rerun duplicated status line"
[[ "$(grep -c '^\[features\]' "$CODEX_DIR/config.toml")" == 1 ]] || fail "rerun duplicated [features]"
yq -p toml -o json '.' "$CODEX_DIR/config.toml" >/dev/null || fail "resulting Codex TOML is invalid"
# The hook only asks for next steps on answers of 200+ characters, counted as characters, not bytes
run_hook() { jq -cn --arg m "$1" --argjson extra "${2:-null}" '{last_assistant_message: $m} + ($extra // {})' | bash "$HOOK_SCRIPT"; }
long="$(printf 'x%.0s' {1..200})"
[[ "$(run_hook "$long" | jq -r '.decision')" == block ]] || fail "hook did not block a 200-character answer"
[[ -z "$(run_hook "${long:1}")" ]] || fail "hook blocked a 199-character answer"
[[ -z "$(run_hook "$(printf '字%.0s' {1..199})")" ]] || fail "hook counted bytes instead of characters"
[[ -z "$(run_hook "$long

Next steps:")" ]] || fail "hook blocked an answer that already has next steps"
hook_output="$(run_hook "$long" '{"stop_hook_active": true}')"
[[ -z "$hook_output" ]] || fail "hook continued an already-continued turn"

HOME="$TMP_HOME" "$CUR_DIR/uninstall.sh" >/dev/null
[[ ! -e "$HOOK_SCRIPT" && ! -L "$HOOK_SCRIPT" ]] || fail "uninstall left the repo symlink"
[[ ! -L "$AGENTS_MD" && "$(cat "$AGENTS_MD")" == edited ]] || fail "uninstall did not restore AGENTS.md from .bak"
[[ ! -e "$AGENTS_MD.bak" ]] || fail "uninstall left AGENTS.md.bak"
[[ "$(jq -r '[.hooks.Stop[].hooks[] | select(.command == "echo custom")] | length' "$HOOK_CONFIG")" == 1 ]] || fail "uninstall removed the custom Stop hook"
[[ "$(jq -r '.hooks.OtherEvent[0].hooks[0].command' "$HOOK_CONFIG")" == "echo keep" ]] || fail "uninstall changed another event hook"

# Fresh install: no config.toml yet, so it gets both the status line and the feature flags
FRESH_HOME="$TMP_HOME/fresh-home"
PATH="$MOCK_BIN:$PATH" PLUGIN_LOG="$TMP_HOME/fresh-plugin.log" MCP_LOG="$TMP_HOME/fresh-mcp.log" HOME="$FRESH_HOME" "$CUR_DIR/install.sh" >/dev/null
[[ "$(yq -p toml -o json -I0 '.tui.status_line' "$FRESH_HOME/.codex/config.toml")" == "$(yq -p toml -o json -I0 '.tui.status_line' "$CUR_DIR/config/status-line.toml")" ]] ||
    fail "fresh install did not write the status line"
[[ "$(yq -p toml -o json -I0 '.features' "$FRESH_HOME/.codex/config.toml" | jq -cS .)" == '{"multi_agent":false,"multi_agent_v2":true}' ]] ||
    fail "fresh install did not write the feature flags"

# Empty config.toml: seeded like a fresh install instead of staying empty
EMPTY_HOME="$TMP_HOME/empty-home"
mkdir -p "$EMPTY_HOME/.codex"
: >"$EMPTY_HOME/.codex/config.toml"
PATH="$MOCK_BIN:$PATH" PLUGIN_LOG="$TMP_HOME/empty-plugin.log" MCP_LOG="$TMP_HOME/empty-mcp.log" HOME="$EMPTY_HOME" "$CUR_DIR/install.sh" >/dev/null
[[ "$(yq -p toml -o json -I0 '.tui.status_line' "$EMPTY_HOME/.codex/config.toml")" == "$(yq -p toml -o json -I0 '.tui.status_line' "$CUR_DIR/config/status-line.toml")" ]] ||
    fail "empty config did not get the status line"
[[ "$(yq -p toml -o json -I0 '.features' "$EMPTY_HOME/.codex/config.toml" | jq -cS .)" == '{"multi_agent":false,"multi_agent_v2":true}' ]] ||
    fail "empty config did not get the feature flags"
grep -qxF 'shopify@openai-curated' "$TMP_HOME/fresh-plugin.log" || fail "fresh install did not add a plugin missing from config.toml"

echo "[codex test] OK"
