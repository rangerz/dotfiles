#!/usr/bin/env bash
# Self-check for Codex installation and removal in a throwaway HOME.
set -euo pipefail

CUR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# A caller's CODEX_HOME would send install.sh into the real config dir
unset CODEX_HOME
TMP_HOME="$(mktemp -d)"
trap 'rm -rf "$TMP_HOME"' EXIT

CODEX_DIR="$TMP_HOME/.codex"
AGENTS_MD="$CODEX_DIR/AGENTS.md"
AGENTS_SRC="$(cd "$CUR_DIR/.." && pwd)/global.md"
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
grep -qF 'jq is required to read plugin lists' "$TMP_HOME/missing-jq.log" || fail "missing jq error was not clear"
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
multi_agent_v2 = false
my_flag = true

# Installed, but missing from the mock `codex plugin list` (as the real one omits it)
[plugins."shopify@openai-curated"]
enabled = true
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
grep -qF 'model = "gpt-5-codex"' "$CODEX_DIR/config.toml" || fail "existing Codex config was changed"
# [tui] is the user's: install leaves it alone
[[ "$(yq -p toml -o json -I0 '.tui' "$CODEX_DIR/config.toml" | jq -cS .)" == '{"status_line":["old-model"],"status_line_use_colors":true,"theme":"my-theme"}' ]] ||
    fail "existing TUI config was changed"
# Our flags override the user's, and the user's other flags stay
[[ "$(yq -p toml -o json -I0 '.features' "$CODEX_DIR/config.toml" | jq -cS .)" == '{"multi_agent_v2":true,"my_flag":true}' ]] ||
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
[[ "$(grep -c '^\[features\]' "$CODEX_DIR/config.toml")" == 1 ]] || fail "rerun duplicated [features]"
yq -p toml -o json '.' "$CODEX_DIR/config.toml" >/dev/null || fail "resulting Codex TOML is invalid"

HOME="$TMP_HOME" "$CUR_DIR/uninstall.sh" >/dev/null
[[ ! -L "$AGENTS_MD" && "$(cat "$AGENTS_MD")" == edited ]] || fail "uninstall did not restore AGENTS.md from .bak"
[[ ! -e "$AGENTS_MD.bak" ]] || fail "uninstall left AGENTS.md.bak"

# Fresh install: no config.toml yet, so it gets the feature flags
FRESH_HOME="$TMP_HOME/fresh-home"
PATH="$MOCK_BIN:$PATH" PLUGIN_LOG="$TMP_HOME/fresh-plugin.log" MCP_LOG="$TMP_HOME/fresh-mcp.log" HOME="$FRESH_HOME" "$CUR_DIR/install.sh" >/dev/null
[[ "$(yq -p toml -o json -I0 '.features' "$FRESH_HOME/.codex/config.toml" | jq -cS .)" == '{"multi_agent_v2":true}' ]] ||
    fail "fresh install did not write the feature flags"

# Empty config.toml: seeded like a fresh install instead of staying empty
EMPTY_HOME="$TMP_HOME/empty-home"
mkdir -p "$EMPTY_HOME/.codex"
: >"$EMPTY_HOME/.codex/config.toml"
PATH="$MOCK_BIN:$PATH" PLUGIN_LOG="$TMP_HOME/empty-plugin.log" MCP_LOG="$TMP_HOME/empty-mcp.log" HOME="$EMPTY_HOME" "$CUR_DIR/install.sh" >/dev/null
[[ "$(yq -p toml -o json -I0 '.features' "$EMPTY_HOME/.codex/config.toml" | jq -cS .)" == '{"multi_agent_v2":true}' ]] ||
    fail "empty config did not get the feature flags"
grep -qxF 'shopify@openai-curated' "$TMP_HOME/fresh-plugin.log" || fail "fresh install did not add a plugin missing from config.toml"

# CODEX_HOME: install and uninstall use it instead of ~/.codex
ALT_HOME="$TMP_HOME/alt-home"
ALT_DIR="$TMP_HOME/codex-work"
alt() { PATH="$MOCK_BIN:$PATH" PLUGIN_LOG="$TMP_HOME/alt-plugin.log" MCP_LOG="$TMP_HOME/alt-mcp.log" HOME="$ALT_HOME" CODEX_HOME="$ALT_DIR" "$@" >/dev/null; }
alt "$CUR_DIR/install.sh" || fail "install failed with CODEX_HOME"
[[ "$(readlink "$ALT_DIR/AGENTS.md")" == "$AGENTS_SRC" ]] || fail "AGENTS.md not linked in CODEX_HOME"
[[ -s "$ALT_DIR/config.toml" ]] || fail "config.toml not written to CODEX_HOME"
[[ ! -e "$ALT_HOME/.codex" ]] || fail "install touched ~/.codex despite CODEX_HOME"
alt "$CUR_DIR/uninstall.sh" || fail "uninstall failed with CODEX_HOME"
[[ ! -e "$ALT_DIR/AGENTS.md" && ! -L "$ALT_DIR/AGENTS.md" ]] || fail "uninstall left AGENTS.md in CODEX_HOME"
# A config.toml symlink (a clausona profile sharing the primary's) is left alone by install and uninstall
SHARED_DIR="$TMP_HOME/shared"
mkdir -p "$SHARED_DIR"
printf 'model = "shared"\n' >"$SHARED_DIR/config.toml"
cp "$SHARED_DIR/config.toml" "$TMP_HOME/"
ln -sfn "$SHARED_DIR/config.toml" "$ALT_DIR/config.toml"
alt "$CUR_DIR/install.sh" || fail "install failed on a shared config.toml symlink"
alt "$CUR_DIR/uninstall.sh" || fail "uninstall failed on a shared config.toml symlink"
[[ "$(readlink "$ALT_DIR/config.toml")" == "$SHARED_DIR/config.toml" ]] || fail "config.toml symlink was replaced"
cmp -s "$SHARED_DIR/config.toml" "$TMP_HOME/config.toml" || fail "shared config.toml was written through the symlink"
# A dangling config.toml symlink: install still runs the plugin step and does not create the target
rm -f "$TMP_HOME/alt-plugin.log"
ln -sfn "$TMP_HOME/missing.toml" "$ALT_DIR/config.toml"
alt "$CUR_DIR/install.sh" || fail "install failed on a dangling config.toml symlink"
[[ -L "$ALT_DIR/config.toml" && ! -e "$ALT_DIR/config.toml" ]] || fail "install wrote through a dangling config.toml symlink"
grep -qxF 'shopify@openai-curated' "$TMP_HOME/alt-plugin.log" || fail "plugin step did not run with a dangling config.toml"
# Uninstall does not need jq
for command_name in readlink rm; do ln -sf "$(command -v "$command_name")" "$MISSING_JQ_BIN/$command_name"; done
PATH="$MISSING_JQ_BIN" HOME="$ALT_HOME" CODEX_HOME="$ALT_DIR" /bin/bash "$CUR_DIR/uninstall.sh" >/dev/null 2>&1 ||
    fail "uninstall required jq"
[[ ! -e "$ALT_DIR/AGENTS.md" && ! -L "$ALT_DIR/AGENTS.md" ]] || fail "uninstall without jq left AGENTS.md"

echo "[codex test] OK"
