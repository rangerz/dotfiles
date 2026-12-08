# shellcheck shell=bash
# Sourced from ~/.zshrc only (shell/install.sh); there is no bash support
# Basics
export CLICOLOR=1
export EDITOR=vim
# Many Linux installs have no en_US.UTF-8 (perl, apt etc. then warn); C.UTF-8 is built into glibc 2.35+
if [[ "$OSTYPE" != linux* ]] || locale -a 2>/dev/null | grep -qixE 'en_US\.utf-?8'; then
    export LC_ALL=en_US.UTF-8
    export LANG=en_US.UTF-8
else
    export LC_ALL=C.UTF-8
    export LANG=C.UTF-8
fi

# Set block size for ls/df/du (BSD vs GNU)
export BLOCKSIZE=1k  # macOS BSD ls
export BLOCK_SIZE=1K # GNU coreutils

# Homebrew analytics off and env hints off
export HOMEBREW_NO_ANALYTICS=1
export HOMEBREW_NO_ENV_HINTS=1

# Shopify AI Toolkit telemetry off (its hook sends prompt text to shopify.dev)
export OPT_OUT_INSTRUMENTATION=true

# Disable Oh My Zsh auto update
export DISABLE_AUTO_UPDATE=true

# Shell flags
_is_zsh=$([[ -n "${ZSH_VERSION:-}" ]] && echo 1 || echo 0)
_is_interactive=$([[ $- == *i* ]] && echo 1 || echo 0)

# Utils functions
has() { command -v "$1" >/dev/null 2>&1; }
is_macos() { [[ "$(uname -s)" == "Darwin" ]]; }                     # macOS check
is_linux() { [[ "$(uname -s)" == "Linux" ]]; }                      # Linux check
is_wsl() { grep -qiE "(microsoft|wsl)" /proc/version 2>/dev/null; } # WSL check

if ((_is_interactive)); then
    # navigation
    alias ..="cd .."
    alias cd..="cd ../"
    alias ...="cd ../.."
    alias ....="cd ../../.."
    alias .....="cd ../../../.."
    alias ~="cd ~" # `cd` is probably faster to type though
    alias -- -="cd -"

    # common dirs
    alias dl="cd ~/Downloads"
    alias ws="cd ~/Workspaces"
    alias dt="cd ~/Desktop"
    alias dfs="cd ~/.dotfiles"

    # common bins
    alias c="clear"
    alias q="exit"
    alias vi="vim"
    alias h="history"
    alias vf="vimdiff"
    alias help="tldr"
    alias f="fzf"

    # ls family
    if has lsd; then
        alias ls="lsd -Fh --group-dirs=first --icon=auto --date '+%Y-%m-%d %H:%M:%S'"
        alias ll="ls -l"
        alias la="ls -lA"
    elif command ls --color=auto -d . >/dev/null 2>&1; then
        # GNU ls: -G means --no-group there, not color
        alias ls="ls --color=auto -Fh"
        alias ll="ls -lp"
        alias la="ls -lA"
    else
        alias ls="ls -GFh"
        alias ll="ls -FGlhp"
        alias la="ls -lAh"
    fi

    # grep/rg
    # No --color=always: it would put ANSI codes into pipes and redirects (rg/bat color a TTY by default)
    alias rg="rg --smart-case"
    alias grep="grep --color=auto --binary-files=without-match"
    alias egrep="egrep --color=auto --binary-files=without-match"
    alias fgrep="fgrep --color=auto --binary-files=without-match"

    if has bat; then
        alias cat="bat --style=plain --paging=never"
    fi

    alias df="df -H"
    alias du="du -ch"
    alias rm="rm -iv"
    alias cp="cp -iv"
    alias mv="mv -iv"
    alias mkdir="mkdir -pv"
    alias less="less -FSRXc"
    alias wget="wget -c"
    alias ping="ping -c 5"
    alias ps="ps aux"
fi

# sudo alias: keep alias expansion after sudo
if ((_is_interactive)); then
    alias sudo="sudo "
    alias sudoe="sudo -E"
fi

# small utils
alias path='echo "$PATH" | tr ":" "\n"'
alias resh='exec "$SHELL" -l'

alias editHosts="sudo vim /etc/hosts"

if is_wsl && has wslview; then
    alias open="wslview"
elif is_linux && has xdg-open; then
    alias open="xdg-open"
fi

flushdns() {
    # flush DNS cache
    if is_macos; then
        dscacheutil -flushcache
        sudo killall -HUP mDNSResponder
    elif is_linux; then
        if has resolvectl; then
            sudo resolvectl flush-caches
        elif has systemd-resolve; then
            sudo systemd-resolve --flush-caches
        elif has systemctl; then
            # may work on systemd-resolved systems
            sudo systemctl restart systemd-resolved || return 1
        else
            echo "no supported DNS flush command found" >&2
            return 1
        fi
    fi
}

alias openPorts="sudo lsof -i | grep LISTEN"
alias lsock="sudo lsof -i -P"
alias lsockU="sudo lsof -nP | grep UDP"
alias lsockT="sudo lsof -nP | grep TCP"

alias sha256="shasum -a 256 "
alias sha1="shasum "
alias hg="history | grep "

myip() {
    local results=()

    try() {
        local name="$1"
        local cmd="$2"
        local ip

        ip=$(eval "$cmd" 2>/dev/null | tr -d '\n')
        if [[ -n "$ip" ]]; then
            results+=("$(printf '%-15s %s' "$name" "$ip")")
        fi
    }

    try "ip.gs" "curl -fsS --max-time 2 https://ip.gs"
    try "opendns" "dig +short myip.opendns.com @resolver1.opendns.com"
    try "ifconfig.me" "curl -fsS --max-time 2 https://ifconfig.me"
    try "icanhazip" "curl -fsS --max-time 2 https://icanhazip.com"

    if ((${#results[@]} == 0)); then
        echo "No IP source available" >&2
        return 1
    fi

    printf "%s\n" "${results[@]}"
}

localip() {
    if has ipconfig; then
        # MacOS
        ipconfig getifaddr en0
    elif has ip; then
        # Linux / WSL
        ip -o -4 addr show | awk '{print $4}' | cut -d/ -f1
    else
        echo "No supported method to get local IP" >&2
        return 1
    fi
}

ips() {
    if has ip; then
        # Linux / WSL
        ip -o addr show | awk '{print $4}' | cut -d/ -f1
    elif has ifconfig; then
        # macOS fallback
        ifconfig | grep -oE 'inet6? ([0-9a-fA-F:.]+)' | awk '{print $2}'
    else
        echo "No supported network tool found" >&2
        return 1
    fi
}

# Homebrew and APT updates
alias brewery="brew update && brew upgrade && brew upgrade --cask && brew autoremove && brew cleanup && brew doctor"
alias brewdeps="brew deps --tree --installed"
alias aptup="sudo apt update && sudo apt full-upgrade -y && sudo apt autoremove -y && sudo apt clean"
alias update="brew upgrade topgrade && topgrade && brew cleanup && brew doctor"

# Functions
if ((_is_interactive)); then
    # override cd only in interactive shell
    cd() {
        builtin cd "$@" || return
        ls -al
    }
fi
mcd() { mkdir -p "$1" && cd "$1" || return; }
# Attach to (or create) a tmux session; use iTerm2 control mode locally (docs/remote-access.md)
t() {
    local s="${1:-dev}" kc="$HOME/Library/Keychains/login.keychain-db"
    # Over ssh the login keychain starts locked, so claude and agy look logged out
    if [[ -n "${SSH_CONNECTION:-}" ]] && has security && ! security show-keychain-info "$kc" >/dev/null 2>&1; then
        security unlock-keychain "$kc"
    fi
    if [[ "${TERM_PROGRAM:-}" == "iTerm.app" && -z "${SSH_CONNECTION:-}" ]]; then
        tmux -CC new -A -s "$s"
    else
        tmux new -A -s "$s"
    fi
}
zipf() { zip -r "$1".zip "$1"; }
edit() {
    if has subl; then
        subl "$@"
    elif has code; then
        code -w "$@"
    else
        "$EDITOR" "$@"
    fi
}

# Git
alias g="git"
# shellcheck disable=SC2142 # \$1 belongs to awk, not the alias
alias glf="git log --oneline | fzf \
  --preview \"echo {} | awk '{print \\\$1}' | xargs -I % git show --color=always % \" \
  --preview-window=right:70%:wrap"
# shellcheck disable=SC2142 # \$2 belongs to awk, not the alias
alias gsf="git status -s | fzf \
  --preview \"echo {} | awk '{print \\\$2}' | xargs -I % git diff --color=always % \" \
  --preview-window=right:70%:wrap"

# zoxide, mise and direnv hooks come from the oh-my-zsh plugins (oh-my-zsh/plugins.sh)

# DIRENV
if has direnv; then
    export VIRTUAL_ENV_DISABLE_PROMPT=1

    # venv prompt
    if ! typeset -f venv_prompt >/dev/null 2>&1; then
        venv_prompt() {
            # Print "(venv) " if VIRTUAL_ENV is set
            [ -n "${VIRTUAL_ENV:-}" ] || return 0
            printf '(%s) ' "${VIRTUAL_ENV##*/}"
        }
    fi

    # Only modify prompt in interactive shells
    if ((_is_interactive)); then
        # shellcheck disable=SC2016 # must expand at prompt time
        case "${PROMPT:-}" in
        *'$(venv_prompt)'*) : ;;
        *) PROMPT='$(venv_prompt)'"${PROMPT:-}" ;;
        esac
    fi
fi

# PIP: refuse install/uninstall outside a virtualenv (pip and pip3 alike)
export PIP_REQUIRE_VIRTUALENV=true

# NPM
# Env vars instead of `npm config set`: no npm startup on every shell, and they always apply
export NPM_CONFIG_FUND=false
export NPM_CONFIG_AUDIT=false
if has npm; then
    alias nr="npm run"
    alias ni="npm install"
fi

# oh-my-zsh
# HOMEBREW_PREFIX comes from the `brew shellenv` that brew/install.sh puts in ~/.zprofile (macOS) or ~/.zshenv (Linux)
if ((_is_zsh)) && [ -n "${HOMEBREW_PREFIX:-}" ]; then
    ZSH_CUSTOM_PLUGINS="$HOMEBREW_PREFIX/share"

    # zsh-completions
    if [ -d "$ZSH_CUSTOM_PLUGINS/zsh-completions" ]; then
        FPATH="$ZSH_CUSTOM_PLUGINS/zsh-completions:$FPATH"
        autoload -Uz compinit
        compinit -u -C
    fi

    # zsh-autosuggestions
    if [ -f "$ZSH_CUSTOM_PLUGINS/zsh-autosuggestions/zsh-autosuggestions.zsh" ]; then
        # shellcheck source=/dev/null
        source "$ZSH_CUSTOM_PLUGINS/zsh-autosuggestions/zsh-autosuggestions.zsh"
    fi

    # zsh-syntax-highlighting
    if [ -f "$ZSH_CUSTOM_PLUGINS/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ]; then
        # shellcheck source=/dev/null
        source "$ZSH_CUSTOM_PLUGINS/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
    fi
fi

if ((_is_zsh)); then
    # history-substring-search
    export HISTORY_SUBSTRING_SEARCH_ENSURE_UNIQUE=1
    export HISTORY_SUBSTRING_SEARCH_HIGHLIGHT_FOUND='fg=green,bold'
    export HISTORY_SUBSTRING_SEARCH_HIGHLIGHT_NOT_FOUND='fg=red,bold'
    zstyle ':history-substring-search:*' case-sensitive no
fi

# fzf
if has bat; then
    export FZF_PREVIEW_CMD="bat --style=numbers --color=always {} | head -100"
else
    export FZF_PREVIEW_CMD="sed -n '1,100p' {}"
fi
export FZF_DEFAULT_OPTS="--height 40% --layout=reverse --border --info=inline --multi --preview '$FZF_PREVIEW_CMD'"

# clipboard for chatGPT (macOS, WSL, Linux on Wayland or X11)
clip() {
    if has pbcopy; then
        pbcopy
        return
    elif has clip.exe; then
        if has iconv; then
            iconv -f UTF-8 -t UTF-16LE | clip.exe
            return
        fi
        clip.exe
        return
    elif [[ -n "${WAYLAND_DISPLAY:-}" ]] && has wl-copy; then
        wl-copy
        return
    elif has xclip; then
        xclip -selection clipboard
        return
    elif has xsel; then
        xsel --clipboard --input
        return
    fi

    echo "clipboard command not found (need pbcopy, clip.exe, wl-copy, xclip or xsel)" >&2
    return 1
}

alias clip-review='(printf "Review the staged diff below. Point out potential bugs, readability issues, and improvements. Reply in Traditional Chinese.\n\n"; git diff --cached) | clip'
alias clip-commit='(printf "Write a clear, concise Conventional Commits message for the staged diff below.\n\n"; git diff --cached) | clip'
alias clip-pr='(printf "Write an English GitHub pull request description in Markdown for the commit below, ready to paste.\n\n"; git show HEAD) | clip'
