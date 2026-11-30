#!/usr/bin/env bash
# Self-check for install.sh's settings.json merge and CLAUDE.md link (to the shared agents/global.md), run against a throwaway HOME (no network, no real files touched)
set -euo pipefail

CUR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# A caller's CLAUDE_CONFIG_DIR would send install.sh into the real config dir
unset CLAUDE_CONFIG_DIR
TMP_HOME="$(mktemp -d)"
trap 'rm -rf "$TMP_HOME"' EXIT

# A stub claude that logs what install.sh asks of it, so the plugin/MCP loops stay offline
# It reports one marketplace (in different case) and one plugin as already installed
CLAUDE_LOG="$TMP_HOME/claude.log"
mkdir -p "$TMP_HOME/bin" "$TMP_HOME/.claude"
cat >"$TMP_HOME/bin/claude" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
# Swallow stdin like an interactive prompt would; install.sh must not feed it the list files
cat >/dev/null
case "$*" in
    "plugin marketplace list --json") printf '[{"repo":"dietrichgebert/PONYTAIL"}]\n' ;;
    "plugin list --json") printf '[{"id":"ponytail@ponytail"}]\n' ;;
    # A server exists once a previous run added it
    "mcp get "*) grep -q "^mcp add .* ${3:?} " "$CLAUDE_LOG" 2>/dev/null ;;
    "plugin marketplace add "* | "plugin install "* | "mcp add "*) printf '%s\n' "$*" >>"$CLAUDE_LOG" ;;
    *) exit 1 ;;
esac
EOF
chmod +x "$TMP_HOME/bin/claude"

SETTINGS="$TMP_HOME/.claude/settings.json"
REPO="$CUR_DIR/settings.json"
run_install() { env -u XDG_CONFIG_HOME HOME="$TMP_HOME" PATH="$TMP_HOME/bin:$PATH" CLAUDE_LOG="$CLAUDE_LOG" "$CUR_DIR/install.sh" >/dev/null 2>&1; }
fail() {
    echo "[claude test] FAIL: $1" >&2
    exit 1
}
key() { jq -c "$1" "$SETTINGS"; }

# Fresh machine: no settings.json yet
run_install
[[ "$(jq -S . "$SETTINGS")" == "$(jq -S . "$REPO")" ]] || fail "fresh install does not match the repo file"

# Plugins: installed ones are skipped (marketplaces matched case-insensitively), the rest are added in file order
grep -qi 'ponytail' "$CLAUDE_LOG" && fail "installed marketplace or plugin was added again"
last_plugin="$(grep '^plugin ' "$CUR_DIR/plugins.txt" | tail -n 1 | cut -d' ' -f2)"
grep -qxF "plugin install $last_plugin" "$CLAUDE_LOG" || fail "last plugin in plugins.txt ($last_plugin) was not installed"
[[ "$(grep -c '^plugin install ' "$CLAUDE_LOG")" -eq "$(($(grep -c '^plugin ' "$CUR_DIR/plugins.txt") - 1))" ]] ||
    fail "not every missing plugin was installed"
[[ "$(grep -c '^plugin marketplace add ' "$CLAUDE_LOG")" -eq "$(($(grep -c '^marketplace ' "$CUR_DIR/plugins.txt") - 1))" ]] ||
    fail "not every missing marketplace was added"
# MCP: one add per server in mcps.txt; http servers use --transport http, stdio servers keep their args after --
MCP_COUNT="$(grep -cvE '^[[:space:]]*(#|$)' "$CUR_DIR/../mcps.txt")"
[[ "$(grep -c '^mcp add ' "$CLAUDE_LOG")" -eq "$MCP_COUNT" ]] || fail "not every MCP server in mcps.txt was added"
grep -qxF 'mcp add --scope user chrome-devtools -- npx -y chrome-devtools-mcp@latest' "$CLAUDE_LOG" ||
    fail "stdio MCP server was not added with its args"
grep -qxF 'mcp add --scope user --transport http atlassian https://mcp.atlassian.com/v2/mcp' "$CLAUDE_LOG" ||
    fail "http MCP server was not added with --transport http"
run_install
[[ "$(grep -c '^mcp add ' "$CLAUDE_LOG")" -eq "$MCP_COUNT" ]] || fail "rerun added an MCP server again"

# Existing settings with local-only keys and a value the repo overrides
cat >"$SETTINGS" <<'EOF'
{
  "model": "local-model",
  "permissions": { "defaultMode": "local-mode", "allow": ["Bash(ls)"], "deny": ["Read(./local-secret)"] },
  "hooks": { "Stop": [{ "hooks": [{ "type": "command", "command": "local-stop" }] }, { "hooks": [{ "type": "command", "command": "bash ~/.dotfiles/agents/claude/hooks/notify.sh Done Glass || true" }, { "type": "command", "command": "local-mixed" }] }] },
  "localOnly": true
}
EOF
chmod 600 "$SETTINGS"
run_install
cp "$SETTINGS" "$TMP_HOME/first"
run_install

# Merging the repo file again changes nothing only if every repo value is already applied (deny and hooks aside, which are unions, checked below)
[[ "$(jq -s 'map(del(.permissions.deny, .hooks)) | .[0] * .[1] == .[0]' "$SETTINGS" "$REPO")" == true ]] || fail "repo values not applied"
jq -e '.hooks.Stop | map(.hooks[].command) | index("local-stop")' "$SETTINGS" >/dev/null || fail "dropped a local Stop hook"
jq -e '.hooks.Stop | map(.hooks[].command) | index("bash ~/.dotfiles/agents/claude/hooks/notify.sh Done Glass || true") | not' "$SETTINGS" >/dev/null ||
    fail "kept a stale hook from this repo"
jq -e '.hooks.Stop | map(.hooks[].command) | index("local-mixed")' "$SETTINGS" >/dev/null || fail "dropped a local hook sharing a group with a repo hook"
[[ "$(jq -s '.[0].hooks as $live | [(.[1].hooks // {}) | to_entries[] | .key as $e | .value[] | select(. as $h | ($live[$e] // []) | any(. == $h) | not)] | length' "$SETTINGS" "$REPO")" == 0 ]] ||
    fail "a repo hook is missing"
[[ "$(jq '[.hooks[] | length == (unique | length)] | all' "$SETTINGS")" == true ]] || fail "hooks are duplicated"
[[ "$(key .permissions.allow)" == '["Bash(ls)"]' ]] || fail "lost local permissions.allow (shallow merge?)"
jq -e '.permissions.deny | index("Read(./local-secret)")' "$SETTINGS" >/dev/null || fail "dropped a local-only deny rule"
[[ "$(jq -s '.[1].permissions.deny - .[0].permissions.deny' "$SETTINGS" "$REPO")" == '[]' ]] || fail "a repo deny rule is missing"
[[ "$(jq '.permissions.deny | length == (unique | length)' "$SETTINGS")" == true ]] || fail "deny rules are duplicated"
[[ "$(key .localOnly)" == true ]] || fail "lost local-only key"
cmp -s "$SETTINGS" "$TMP_HOME/first" || fail "rerun changed settings.json"
[[ -n "$(find "$SETTINGS" -perm 644)" ]] || fail "settings.json is not 0644"
compgen -G "$SETTINGS.*" >/dev/null && fail "temp file left behind"

# Invalid local JSON: left untouched and install still succeeds
echo '{oops' >"$SETTINGS"
run_install || fail "install failed on invalid settings.json"
[[ "$(cat "$SETTINGS")" == '{oops' ]] || fail "invalid settings.json was modified"

# CLAUDE.md: a link to somewhere else is backed up, our own link is not, on rerun
CLAUDE_MD="$TMP_HOME/.claude/CLAUDE.md"
AGENTS_MD="$(cd "$CUR_DIR/.." && pwd)/global.md"
rm -f "$CLAUDE_MD" "$CLAUDE_MD.bak"
ln -s "$TMP_HOME/other.md" "$CLAUDE_MD"
run_install
run_install
[[ "$(readlink "$CLAUDE_MD")" == "$AGENTS_MD" ]] || fail "install did not link CLAUDE.md to the shared global.md"
[[ "$(readlink "$CLAUDE_MD.bak")" == "$TMP_HOME/other.md" ]] || fail "install did not back up the other CLAUDE.md link"

# The file moved away last goes to .bak; an existing .bak is kept under a timestamp
rm -f "$CLAUDE_MD.bak"
ln -s "$TMP_HOME/other.md" "$CLAUDE_MD.bak"
rm "$CLAUDE_MD"
echo "edited" >"$CLAUDE_MD"
run_install
[[ ! -L "$CLAUDE_MD.bak" && "$(cat "$CLAUDE_MD.bak")" == edited ]] || fail "install did not move the edited CLAUDE.md to .bak"
stamped=("$CLAUDE_MD".bak.*)
[[ ${#stamped[@]} -eq 1 && "$(readlink "${stamped[0]}")" == "$TMP_HOME/other.md" ]] || fail "install did not keep the older CLAUDE.md.bak under a timestamp"

# Uninstall removes our link and puts the .bak back
env -u XDG_CONFIG_HOME HOME="$TMP_HOME" "$CUR_DIR/uninstall.sh" >/dev/null
[[ ! -L "$CLAUDE_MD" && "$(cat "$CLAUDE_MD")" == edited ]] || fail "uninstall did not restore CLAUDE.md from .bak"
[[ ! -e "$CLAUDE_MD.bak" && ! -L "$CLAUDE_MD.bak" ]] || fail "uninstall left CLAUDE.md.bak"

# ccstatusline: with no .bak, uninstall leaves a real copy so the status line survives removing the repo
CCSTATUS="$TMP_HOME/.config/ccstatusline/settings.json"
CCSTATUS_SRC="$CUR_DIR/ccstatusline.json"
[[ ! -L "$CCSTATUS" ]] || fail "uninstall did not leave a copy of ccstatusline.json (still a link)"
cmp -s "$CCSTATUS" "$CCSTATUS_SRC" || fail "uninstall did not leave a copy of ccstatusline.json"

# A real .bak (the user's own config, backed up by install) is put back
echo '{"mine":true}' >"$CCSTATUS"
run_install
[[ "$(readlink "$CCSTATUS")" == "$CCSTATUS_SRC" ]] || fail "install did not link ccstatusline.json"
env -u XDG_CONFIG_HOME HOME="$TMP_HOME" "$CUR_DIR/uninstall.sh" >/dev/null
[[ ! -L "$CCSTATUS" && "$(cat "$CCSTATUS")" == '{"mine":true}' ]] || fail "uninstall did not restore ccstatusline .bak"
[[ ! -e "$CCSTATUS.bak" && ! -L "$CCSTATUS.bak" ]] || fail "uninstall left ccstatusline .bak"

# A dangling .bak is not restored (it would break the status line); a copy is made instead
rm "$CCSTATUS"
run_install
ln -s "$TMP_HOME/gone.json" "$CCSTATUS.bak"
env -u XDG_CONFIG_HOME HOME="$TMP_HOME" "$CUR_DIR/uninstall.sh" >/dev/null
[[ ! -L "$CCSTATUS" ]] || fail "uninstall restored a dangling ccstatusline .bak (still a link)"
cmp -s "$CCSTATUS" "$CCSTATUS_SRC" || fail "uninstall restored a dangling ccstatusline .bak"

# A link that is not ours is left alone
rm -f "$CCSTATUS" "$CCSTATUS.bak"
ln -s "$TMP_HOME/elsewhere.json" "$CCSTATUS"
env -u XDG_CONFIG_HOME HOME="$TMP_HOME" "$CUR_DIR/uninstall.sh" >/dev/null || fail "uninstall failed on a foreign ccstatusline link"
[[ "$(readlink "$CCSTATUS")" == "$TMP_HOME/elsewhere.json" ]] || fail "uninstall changed a ccstatusline link it did not create"

# CLAUDE_CONFIG_DIR: install and uninstall use it instead of ~/.claude
ALT_HOME="$TMP_HOME/alt-home"
ALT_DIR="$TMP_HOME/claude-work"
mkdir -p "$ALT_HOME"
alt() { env -u XDG_CONFIG_HOME HOME="$ALT_HOME" CLAUDE_CONFIG_DIR="$ALT_DIR" PATH="$TMP_HOME/bin:$PATH" CLAUDE_LOG="$TMP_HOME/alt.log" "$@" >/dev/null 2>&1; }
alt "$CUR_DIR/install.sh" || fail "install failed with CLAUDE_CONFIG_DIR"
[[ "$(readlink "$ALT_DIR/CLAUDE.md")" == "$AGENTS_MD" ]] || fail "CLAUDE.md not linked in CLAUDE_CONFIG_DIR"
[[ "$(jq -S . "$ALT_DIR/settings.json")" == "$(jq -S . "$REPO")" ]] || fail "settings.json not written to CLAUDE_CONFIG_DIR"
[[ ! -e "$ALT_HOME/.claude" ]] || fail "install touched ~/.claude despite CLAUDE_CONFIG_DIR"
alt "$CUR_DIR/uninstall.sh" || fail "uninstall failed with CLAUDE_CONFIG_DIR"
[[ ! -e "$ALT_DIR/CLAUDE.md" && ! -L "$ALT_DIR/CLAUDE.md" ]] || fail "uninstall left CLAUDE.md in CLAUDE_CONFIG_DIR"
# A settings.json symlink (a clausona profile sharing the primary's) is left alone, not replaced with a copy
echo '{"shared":true}' >"$TMP_HOME/shared-settings.json"
ln -sfn "$TMP_HOME/shared-settings.json" "$ALT_DIR/settings.json"
alt "$CUR_DIR/install.sh" || fail "install failed on a settings.json symlink"
[[ "$(readlink "$ALT_DIR/settings.json")" == "$TMP_HOME/shared-settings.json" ]] || fail "install replaced the settings.json symlink"
[[ "$(cat "$TMP_HOME/shared-settings.json")" == '{"shared":true}' ]] || fail "install wrote through the settings.json symlink"

# notify.sh: uses the first tool found (osascript, powershell.exe, notify-send) and is a no-op with none
NOTIFY="$CUR_DIR/hooks/notify.sh"
NBIN="$TMP_HOME/notify-bin"
NLOG="$TMP_HOME/notify.log"
mkdir -p "$NBIN"
for tool in osascript powershell.exe notify-send; do
    # Args first: the log line is what callers wait for
    printf '#!/bin/sh\necho "$*" >"%s.args"\necho %s >>"%s"\n' "$NLOG" "$tool" "$NLOG" >"$NBIN/$tool"
    chmod +x "$NBIN/$tool"
done
# PATH holds only the stubs, so the real osascript on macOS is hidden; the toggles start unset whatever the caller has
run_notify() { env -u CLAUDE_NOTIFY -u CLAUDE_NOTIFY_SOUND PATH="$NBIN" "$@" "$BASH" "$NOTIFY" 'Claude needs input' Ping </dev/null || fail "notify.sh failed"; }
# Defaults: on, no sound
rm -f "$NLOG.args"
run_notify
grep -qxF -- '-e display notification "Claude needs input" with title "Claude Code"' "$NLOG.args" ||
    fail "notify.sh default is not on without sound"
run_notify CLAUDE_NOTIFY_SOUND=1
grep -qF 'sound name "Ping"' "$NLOG.args" || fail "CLAUDE_NOTIFY_SOUND=1 did not turn sound on"
rm "$NLOG.args"
run_notify CLAUDE_NOTIFY=0
[[ ! -e "$NLOG.args" ]] || fail "CLAUDE_NOTIFY=0 did not turn notifications off"
notified_by() {
    : >"$NLOG"
    run_notify
    # powershell.exe runs detached, so give it a moment
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        [[ -s "$NLOG" ]] && break
        sleep 0.1
    done
    [[ "$(cat "$NLOG")" == "$1" ]] || fail "notify.sh used '$(cat "$NLOG")', expected '$1'"
}

# stop.sh: notifies unless the turn was woken by a background task; tool results and a missing transcript do not change that
for tool in jq grep tail cat dirname bash; do
    ln -sf "$(command -v "$tool")" "$NBIN/$tool"
done
TRANSCRIPT="$TMP_HOME/transcript.jsonl"
user_line() { jq -cn --argjson c "$1" '{type: "user", message: {role: "user", content: $c}}'; }
stop_notifies() {
    : >"$NLOG"
    jq -cn --arg t "$TRANSCRIPT" '{hook_event_name: "Stop", transcript_path: $t}' |
        env -u CLAUDE_NOTIFY PATH="$NBIN" "$BASH" "$CUR_DIR/hooks/stop.sh" || fail "stop.sh failed"
    [[ "$(cat "$NLOG")" == "$1" ]] || fail "stop.sh: $2"
}
{
    user_line '"<task-notification>\n<status>completed</status>"'
    user_line '"fix the bug"'
    user_line '[{"type": "tool_result", "content": "ok"}]'
} >"$TRANSCRIPT"
stop_notifies osascript "did not notify after a user prompt"
{
    user_line '"<task-notification>\n<status>completed</status>"'
    user_line '[{"type": "tool_result", "content": "ok"}]'
    echo '{"type": "assistant", "message": {"content": "done"}}'
} >>"$TRANSCRIPT"
stop_notifies "" "notified after a task-notification turn"
user_line '[{"type": "text", "text": "look at this"}, {"type": "image"}]' >>"$TRANSCRIPT"
stop_notifies osascript "did not notify after a prompt with an image"
rm "$TRANSCRIPT"
stop_notifies osascript "did not notify without a transcript"
jq -r '.hooks.Stop[].hooks[].command' "$REPO" | grep -q 'agents/claude/hooks/stop.sh' || fail "settings.json Stop hook does not call stop.sh"

notified_by osascript
rm "$NBIN/osascript"
notified_by powershell.exe
grep -qF "SetAttribute('silent', 'true')" "$NLOG.args" || fail "WSL toast is not silent by default"
rm "$NBIN/powershell.exe"
notified_by notify-send
rm "$NBIN/notify-send"
notified_by ""
jq -r '.hooks[][].hooks[].command' "$REPO" | grep -q 'agents/claude/hooks/notify.sh' || fail "settings.json hooks do not call notify.sh"

echo "[claude test] OK"
