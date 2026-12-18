#!/usr/bin/env bash
# SessionStart hook: install the tools that AGENTS.md checks need, in Claude Code cloud sessions only
set -euo pipefail

# Local machines get these tools from brew/Brewfile, so do nothing outside the cloud
if [[ "${CLAUDE_CODE_REMOTE:-}" != true ]]; then
    exit 0
fi

cd "${CLAUDE_PROJECT_DIR:-.}"

# shfmt: same pinned release binary as CI; a failure must not skip the steps below
SHFMT_VERSION=v3.14.1
if ! command -v shfmt >/dev/null 2>&1; then
    if curl -fsSL -o /usr/local/bin/shfmt \
        "https://github.com/mvdan/sh/releases/download/$SHFMT_VERSION/shfmt_${SHFMT_VERSION}_linux_amd64"; then
        chmod +x /usr/local/bin/shfmt
    else
        rm -f /usr/local/bin/shfmt
        echo "[session-start] shfmt install failed, continuing" >&2
    fi
fi

# actionlint (.githooks/pre-commit on staged workflows): pinned release tarball, same version as brew
ACTIONLINT_VERSION=1.7.12
if ! command -v actionlint >/dev/null 2>&1; then
    if ! curl -fsSL "https://github.com/rhysd/actionlint/releases/download/v$ACTIONLINT_VERSION/actionlint_${ACTIONLINT_VERSION}_linux_amd64.tar.gz" |
        tar -xz -C /usr/local/bin actionlint; then
        rm -f /usr/local/bin/actionlint
        echo "[session-start] actionlint install failed, continuing" >&2
    fi
fi

# yq (agents/codex/test-install.sh): mikefarah's Go binary; apt's yq is a different Python tool, so check the version string
YQ_VERSION=v4.54.3
if ! grep -qF mikefarah <<<"$(yq --version 2>/dev/null)"; then
    if curl -fsSL -o /usr/local/bin/yq \
        "https://github.com/mikefarah/yq/releases/download/$YQ_VERSION/yq_linux_amd64"; then
        chmod +x /usr/local/bin/yq
    else
        rm -f /usr/local/bin/yq
        echo "[session-start] yq install failed, continuing" >&2
    fi
fi

# Install the missing ones of shellcheck, jq and zsh (oh-my-zsh/test-install.sh) from apt
missing=()
for cmd in shellcheck jq zsh; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
done
if ((${#missing[@]} > 0)); then
    apt-get update -q
    apt-get install -y -q "${missing[@]}"
fi

# Enable this repo's pre-commit hook only; git/install.sh would also override the cloud's commit signing
git config core.hooksPath .githooks
