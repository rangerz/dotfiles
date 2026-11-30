#!/usr/bin/env bash
# Stop hook: notify "Done" unless the turn was woken by a background task (<task-notification>) rather than by the user
# Reads the hook JSON on stdin; without jq or a readable transcript it notifies as usual
set -euo pipefail

CUR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

input="$(cat)"
if command -v jq >/dev/null; then
    transcript="$(jq -r '.transcript_path // empty' <<<"$input" 2>/dev/null || true)"
    if [[ -n "$transcript" && -r "$transcript" ]]; then
        # Last prompt that started a turn: string content, or array content that is not a tool result
        # One true/false per prompt (content may span lines, so do not print it)
        woken="$(grep -F '"type":"user"' "$transcript" | jq 'select(.type == "user") | .message.content
            | if type == "string" then .
              elif any(.[]; .type? == "tool_result") then empty
              else map(select(.type? == "text"))[0].text // "" end
            | startswith("<task-notification>")' 2>/dev/null | tail -n 1 || true)"
        if [[ "$woken" == true ]]; then
            exit 0
        fi
    fi
fi
exec bash "$CUR_DIR/notify.sh" Done Glass
