#!/usr/bin/env bash
# Desktop notification for Claude Code hooks: notify.sh <message> [macOS sound name]
# Uses the first tool found (macOS osascript, WSL powershell.exe, Linux notify-send); none found is a no-op
# Toggles, set in the "env" of ~/.claude/settings.json or the shell: CLAUDE_NOTIFY=0 turns alerts off, CLAUDE_NOTIFY_SOUND=1 turns sound on
set -euo pipefail

if [[ "${CLAUDE_NOTIFY:-1}" == 0 ]]; then
    exit 0
fi

msg="${1:-Done}"
sound="${2:-}"
if [[ "${CLAUDE_NOTIFY_SOUND:-0}" != 1 ]]; then
    sound=""
fi

if command -v osascript >/dev/null; then
    script="display notification \"$msg\" with title \"Claude Code\""
    if [[ -n "$sound" ]]; then
        script+=" sound name \"$sound\""
    fi
    osascript -e "$script" >/dev/null 2>&1 || true
elif command -v powershell.exe >/dev/null; then
    # Toasts from an unregistered app ID are dropped, so borrow PowerShell's; detached because powershell.exe starts slowly
    ps_msg="${msg//\'/\'\'}"
    # Toasts play the Windows default sound unless marked silent
    ps_audio=""
    if [[ -z "$sound" ]]; then
        ps_audio="\$a = \$x.CreateElement('audio'); \$a.SetAttribute('silent', 'true'); [void]\$x.DocumentElement.AppendChild(\$a)"
    fi
    powershell.exe -NoProfile -NonInteractive -Command "
        [void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
        \$x = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02)
        \$t = \$x.GetElementsByTagName('text')
        [void]\$t.Item(0).AppendChild(\$x.CreateTextNode('Claude Code'))
        [void]\$t.Item(1).AppendChild(\$x.CreateTextNode('$ps_msg'))
        $ps_audio
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe').Show([Windows.UI.Notifications.ToastNotification]::new(\$x))
    " </dev/null >/dev/null 2>&1 &
elif command -v notify-send >/dev/null; then
    notify-send 'Claude Code' "$msg" >/dev/null 2>&1 || true
fi
