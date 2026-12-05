# shellcheck shell=bash disable=SC2034 # copied into ~/.zshrc by install.sh
plugins=(
    # --- Environment / System level ---
    aws    # AWS CLI completions
    brew   # Homebrew completions
    docker # Docker completions
    direnv # Load/unload .envrc automatically
    sudo   # Press Esc twice to add sudo to the current or last command

    # --- Shell usability level ---
    history-substring-search # Search history with arrows
    fzf                      # Fuzzy finder (files, dirs, history, git, etc.)
    zoxide                   # Smarter cd command
    tmux                     # tmux aliases (tl, ta, tad, tkss, tksv) + completions

    # --- Dev / Project level ---
    git     # Git aliases + completions
    extract # Extract any archive with x
    npm     # NPM completions
    pip     # Pip completions
    mise    # Mise completions
)
